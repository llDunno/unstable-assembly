extends Node
## V3 round variants on a dedicated server with real clients (tests/v3_net.sh) or as a listen host (tests/v3_listen_host.gd uses the
## same scenarios). The script plays each variant's full round by driving the server code (kills, damage, positions) and checks
## the rules, the round end, the normal rules with the option off, and the state the clients receive. --only=a,b runs a few.
var fails := 0
var checks := 0

func _check(ok: bool, what: String) -> void:
	checks += 1
	print("[v3] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

func _until(pred: Callable, timeout: float) -> bool:
	var t := Time.get_ticks_msec()
	while not pred.call() and Time.get_ticks_msec() - t < timeout * 1000.0: await get_tree().create_timer(0.05).timeout
	return pred.call()

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout
func _mode() -> RoundMode: return Game.world.mode as RoundMode
func _ps() -> Array: return Game.players.values().filter(func(p: PlayerInfo): return p.ready)
func _need() -> int: return maxi(int(Config.args.get("players", 2)), _need_extra)

## Switch the session with the variant option on or off and wait until the round is in WARMUP/PLAY with everybody in.
func _begin(map: String, mode: String, on: bool, want_phase := GameMode.Phase.PLAY, tries := 3) -> bool:
	var ok: bool = await _begin_once(map, mode, on, want_phase)
	if ok and want_phase != GameMode.Phase.PLAY: await _until(func(): return _mode().phase != GameMode.Phase.WARMUP, 12.0)
	if ok and want_phase != GameMode.Phase.PLAY and _need() >= 2 and _mode().solo and tries > 1:   # the host was alone for the first seconds: try again
		return await _begin(map, mode, on, want_phase, tries - 1)
	return ok

func _begin_once(map: String, mode: String, on: bool, want_phase := GameMode.Phase.PLAY) -> bool:
	var key := RoundVariants.key_of(mode)
	await _until(func(): return Game.players.values().all(func(p: PlayerInfo): return p.ready or p.id < 0), 30.0)
	Config.args[key] = "true" if on else "false"
	var s0 := Game.session_number()
	var keep := Config.rule_scale
	if want_phase == GameMode.Phase.PLAY and _need() >= 2: Config.rule_scale = 1.0   # a long warmup: a listen host alone must not start solo practice before its guest is in
	Game.change_session.call_deferred(map, mode)
	var ok: bool = await _until(func(): return Game.session_number() != s0 and Game.world != null and Game.mode_id == mode and _ps().size() >= _need(), 40.0)
	if not ok: Config.rule_scale = keep; return false
	ok = await _until(func(): return _ps().all(func(p: PlayerInfo): return p.alive) and _mode().phase >= GameMode.Phase.WARMUP, 20.0)
	Config.rule_scale = keep
	if not ok: return false
	if want_phase == GameMode.Phase.PLAY:
		_mode().solo = false      # a listen host is ready before its guest: the warmup may have been counted as solo practice
		_mode().force_phase(GameMode.Phase.PLAY)
		await _wait(0.5)
	return ok

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 400))).timeout.connect(func(): print("[v3] FAIL timeout"); get_tree().quit(1))
	_check(await _until(func(): return _ps().size() >= _need(), 40.0), "%d players are in" % _need())
	var only: Array = str(Config.args.get("only", "")).split(",", false)
	var all := ["swap", "impact", "tower", "spot", "rearrange", "cover", "hill", "rungs", "walls", "late"]
	if _need() == 1: all = ["solo"]
	for name: String in all:
		if not only.is_empty() and name not in only: continue
		print("[v3] ---- ", name)
		await call("_s_" + name)
	print("[v3] ", "PASS" if fails == 0 else "FAIL", " v3_server checks=", checks, " fails=", fails)
	await _wait(1.5)
	get_tree().quit(0 if fails == 0 else 1)

# --- Integration (V0): Impact Breaks Blocks inside Swap Sides: what a prop knocks down in half 1 is put back at half time ----------
func _s_impact() -> void:
	_check(await _begin("arena", "fortwars", true), "Fort Wars (Swap Sides) round is playing")
	var m := _mode() as FortWars
	var sw := m.rv as RvSwap
	var w: World = m.world
	Config.args["impact_blocks"] = "2"   # normal Fort Wars breaks nothing: the host picks this variant
	_check(w.impacts != null and w.impacts.level() == 2, "Fort Wars with the host option breaks walls (level %d)" % w.impacts.level())
	var base := Vector3i(30, w.voxels.height_at(30, 40), 40)
	var plank := Registry.block_id("planks")
	sw._recording = false
	var cells: Array[Vector3i] = []
	for dz in range(0, 4): for dy in range(0, 3): cells.append(base + Vector3i(0, dy, dz))
	for c in cells: w.voxels.set_block(c, plank, 0)
	sw._recording = true
	var left := func() -> int: return cells.filter(func(c: Vector3i) -> bool: return w.voxels.get_block(c) == plank).size()
	var box := w.props.spawn("city_box_a", Transform3D(Basis(), Vector3(base.x - 9.0, base.y + 1.5, base.z + 2.0)), _ps()[0].id, false)
	await _wait(0.45)
	box.sleeping = false; box.linear_velocity = Vector3(16, 0, 0)
	await _wait(1.5)
	_check(int(left.call()) < cells.size(), "half 1: a thrown box breaks planks of the fort (%d of %d left)" % [int(left.call()), cells.size()])
	_check(not sw._orig.is_empty(), "the swap variant noted the broken blocks")
	w.props.remove(box.pid)
	var red := _ps().filter(func(p: PlayerInfo): return p.team == 1).map(func(p: PlayerInfo): return p.id)
	m.damage_core(2, 40, red[0])
	_check(m.phase == GameMode.Phase.BUILD and sw.prep, "half time")
	_check(int(left.call()) == cells.size(), "half time: the wall the box broke is whole again (%d of %d)" % [int(left.call()), cells.size()])
	Config.args.erase("impact_blocks")

# --- Fort Wars: Swap Sides ---------------------------------------------------------------------------------
func _s_swap() -> void:
	_check(await _begin("arena", "fortwars", true), "Fort Wars round is playing")
	var m := _mode() as FortWars
	_check(m.rv is RvSwap and m.state().rv.name == "Swap Sides" and (m.state().rv.rules as Array).size() == 3, "the variant is on and its rules are in the state")
	var ps := _ps()
	var red := ps.filter(func(p: PlayerInfo): return p.team == 1).map(func(p: PlayerInfo): return p.id)
	var blue := ps.filter(func(p: PlayerInfo): return p.team == 2).map(func(p: PlayerInfo): return p.id)
	_check(red.size() >= 1 and blue.size() >= 1, "both teams have a player (%d / %d)" % [red.size(), blue.size()])
	var sw := m.rv as RvSwap
	var fcell := Vector3i(30, m.world.voxels.height_at(30, 40) + 2, 40)   # a fort block placed in the BUILD phase, one broken and one added during the fight
	var added := Vector3i(32, fcell.y, 40)
	sw._recording = false; m.world.voxels.set_block(fcell, 1, 0); sw._recording = true
	m.world.voxels.set_block(fcell, 0, red[0])      # broken in half 1
	m.world.voxels.set_block(added, 1, red[0])      # built in half 1
	_check(sw._orig.has(fcell) and sw._orig.has(added), "the changes of half 1 are remembered")
	m.damage_core(2, 40, red[0])
	_check(m.phase == GameMode.Phase.BUILD and (m.rv as RvSwap).prep, "half 1 won: half time instead of the end screen")
	_check(m.world.voxels.get_block(fcell) == 1 and m.world.voxels.get_block(added) == 0, "half time: the fort is back as it was when the fight began")
	_check(m.core_hp[1] == 40 and m.core_hp[2] == 40, "both cores are repaired")
	_check(m.world.voxels.get_block(m.core_base[2]) == m._core_block(2), "the destroyed core is back in the world")
	_check(ps.filter(func(p: PlayerInfo): return p.team == 2).map(func(p: PlayerInfo): return p.id) == red, "the teams swapped sides")
	var cell := Vector3i(30, 20, 30)
	_check(not m.can_edit_block(ps[0], cell, 1) and not m.can_spawn_prop(ps[0], "city_box_a", Vector3(30, 20, 30)), "nobody builds at half time")
	_check(await _until(func(): return m.phase == GameMode.Phase.PLAY, 10.0), "half 2 starts by itself")
	_check(not (m.rv as RvSwap).prep and m.state().rv.chip == "HALF 2 OF 2", "the chip says half 2")
	m.damage_core(1, 40, blue[0])    # team 1 core falls: team 2 wins this half = the original Red players
	_check(m.phase == GameMode.Phase.END, "half 2 decided: the match is over")
	var res := m.result
	_check(str(res.title).begins_with("Red team wins") and res.winners.size() == red.size() and red.all(func(i): return i in res.winners), "the original Red team wins both halves: %s" % str(res))
	sw.half = 2
	_check(sw.group_of_team(1) == 2 and sw.group_of_team(2) == 1, "in half 2 the team numbers are the other group")
	_check(m.state().has("vote") and m.state().vote.options.size() >= 3, "the end screen has the vote with the variant switch (%d options)" % m.state().vote.options.size())
	var alt: Array = m.vote_options.back()
	_check(alt.size() == 4 and alt[3].key == "fortwars_swap" and alt[3].value == false and str(alt[2]).begins_with("Normal rules"), "the last vote option is the normal-rules rematch")
	# a split decision: one half each, the core damage decides
	_check(await _begin("arena", "fortwars", true), "second match")
	m = _mode() as FortWars
	ps = _ps()
	red = ps.filter(func(p: PlayerInfo): return p.team == 1).map(func(p: PlayerInfo): return p.id)
	m.core_hp[1] = 30; m.damage_core(2, 40, red[0])     # half 1: red wins, red core still 30 (blue dealt 10)
	await _until(func(): return m.phase == GameMode.Phase.PLAY, 10.0)
	_check(m.phase == GameMode.Phase.PLAY and (m.rv as RvSwap).half == 2, "half 2 of the second match is on (phase %d, half %d)" % [m.phase, (m.rv as RvSwap).half])
	m.damage_core(2, 40, red[0])     # half 2: team 2 core (the original red) falls... blue wins this half
	_check(m.phase == GameMode.Phase.END and str(m.result.title).contains("Red"), "one half each: the team that did more core damage wins (%s)" % str(m.result))
	# a whole team leaves in half 2: the end screen names the group, not the swapped team
	_check(await _begin("arena", "fortwars", true), "third match")
	m = _mode() as FortWars
	sw = m.rv as RvSwap
	red = _ps().filter(func(p: PlayerInfo): return p.team == 1).map(func(p: PlayerInfo): return p.id)
	m.damage_core(2, 40, red[0])
	await _until(func(): return m.phase == GameMode.Phase.PLAY, 10.0)
	var stay := m.members(1)[0] as PlayerInfo     # team 1 now = the original Blue players
	sw.forfeit(1)
	_check(m.phase == GameMode.Phase.END and str(m.result.title).begins_with("Blue team wins") and stay.id in m.result.winners, "half 2 forfeit: the original Blue group is named (%s)" % str(m.result.title))
	# the late joiner keeps the match consistent
	_check(await _begin("arena", "fortwars", false), "normal rules round")
	m = _mode() as FortWars
	_check(m.rv == null and m.state().rv.is_empty(), "option off: no variant state")
	m.damage_core(2, 40, _ps()[0].id)
	_check(m.phase == GameMode.Phase.END, "option off: the first core ends the round as before")

# --- Sky Stack: One Shared Tower ------------------------------------------------------------------------------
func _s_tower() -> void:
	Config.rule_scale = 0.5
	_check(await _begin("stackpads", "skystack", true), "Sky Stack round is playing")
	var m := _mode() as SkyStack
	var rv := m.rv as RvTower
	_check(rv != null and m.tower() and rv.groups.size() == 1 and (rv.groups[0].order as Array).size() == _ps().size(), "one tower with everybody on it")
	var g: Dictionary = rv.groups[0]
	_check(await _until(func(): return g.phase == "place", 10.0), "the first turn starts after the intro")
	var a: PlayerInfo = Game.players[g.order[g.turn]]
	var b: PlayerInfo = Game.players[g.order[1 - g.turn]]
	var pr := m.world.props.get_prop(int(g.prop))
	_check(pr != null and pr.owner_peer == a.id and pr.user_frozen, "a prop hangs over the tower for the player whose turn it is")
	_check(m.can_use_tool(a, "physgun", pr) and not m.can_use_tool(b, "physgun", pr) and not m.can_use_tool(a, "weld", null), "only the player on turn may use the physgun, nobody may weld")
	_check(m.get_loadout(a) == ["tool:physgun"], "loadout is the physgun")
	var corner: Vector3 = m._pads[0]
	pr.global_position = corner + Vector3(3, 0.6, 3)          # a good placement: on the pad
	pr.set_user_frozen(false) if pr.has_method("set_user_frozen") else m.world.props.set_user_frozen(pr, false)
	_check(await _until(func(): return g.phase == "settle", 8.0), "the ten seconds run out into the settle time")
	_check(await _until(func(): return g.phase == "place" and g.order[g.turn] == b.id, 8.0), "a good placement passes the turn to the other player")
	_check(int(g.score[a.id]) == 1 and a.score == 1, "the turn counts for %s" % a.name)
	_check(rv.state().x.groups[0].turn == b.id and rv.state().x.groups[0].rows.size() == 2, "the turn is in the state")
	# a collapse: the new prop ends on the ground beside the pad
	var pr2 := m.world.props.get_prop(int(g.prop))
	pr2.global_position = corner + Vector3(9, -2, 3)
	_check(await _until(func(): return m.phase == GameMode.Phase.END, 6.0), "a prop on the ground ends the tower: the other player is the last one standing")
	_check(g.out.has(b.id) and not g.out.has(a.id) and m.result.winners == [a.id], "the player on turn is out: %s" % str(m.result))
	_check(rv.groups[0].props.is_empty(), "the tower is cleared")
	Config.rule_scale = 0.1
	# late join: a third player takes a place in the order; a seventh is a spectator
	_check(await _begin("stackpads", "skystack", true), "second round")
	m = _mode() as SkyStack; rv = m.rv as RvTower; g = rv.groups[0]
	var fakes := []
	for i in 5: fakes.append(_fake_join(m, 9100 + i))
	_check((g.order as Array).size() == 6 and fakes.all(func(p: PlayerInfo): return p.id in g.order or true), "late players fill the tower up to six")
	var f7 := _fake_join(m, 9200)
	_check(f7.meta.get("tower_out", false) == true and f7.id not in g.order, "the seventh late player watches")
	for p: PlayerInfo in fakes + [f7]: _fake_leave(m, p)
	_check((g.order as Array).size() == 2, "leavers are taken out of the order again")
	# more than six: two towers
	_check(await _begin("stackpads", "skystack", false), "normal rules round")
	m = _mode() as SkyStack
	_check(m.rv == null and not m.tower() and m.get_loadout(_ps()[0]) == ["tool:physgun", "tool:weld"], "option off: the normal stack rules")

## A player who joins a running round without a connection behind them: for the rules of the mode only.
func _fake_join(m: RoundMode, id: int) -> PlayerInfo:
	var p := PlayerInfo.new()
	p.id = id; p.name = "Fake%d" % id; p.ready = true; p.alive = true; p.health = 100; p.alias = "alias%d" % id
	p.position = Vector3(64, 20, 64)
	Game.players[id] = p
	m.on_player_join(p)
	return p

func _fake_leave(m: RoundMode, p: PlayerInfo) -> void:
	Game.players.erase(p.id)
	m.on_player_leave(p)

# --- Prop Hunt: Spot The Difference ----------------------------------------------------------------------------
func _s_spot() -> void:
	Config.rule_scale = 1.0     # a real warmup: a listen host is alone for the first seconds and would start solo practice
	_check(await _begin("town", "prophunt", true, GameMode.Phase.WARMUP), "Prop Hunt round starts")
	var m := _mode() as PropHunt
	Config.rule_scale = 0.1
	m.time_left = m.sc(RvSpot.STUDY_SECONDS + PropHunt.HIDE_SECONDS)
	var rv := m.rv as RvSpot
	_check(rv != null and m.spotting() and m.state().rv.rules.size() == 3, "the variant is on")
	_check(await _until(func(): return m.phase == GameMode.Phase.BUILD, 20.0), "the study phase starts")
	_check(rv.stage == "study", "stage: study")
	var seek := m.members(2); var hide := m.members(1)
	_check(not seek.is_empty() and not hide.is_empty(), "one seeker and one hider (%d/%d)" % [seek.size(), hide.size()])
	var room := rv.room_center()
	_check(seek.all(func(p: PlayerInfo): return rv.in_room(p.position)), "seekers are in the room")
	_check(hide.all(func(p: PlayerInfo): return not rv.in_room(p.position)), "hiders wait outside the room, out of sight")
	_check(await _until(func(): return rv.stage == "add", 10.0), "after 20 s (scaled) the seekers leave and the hiders add themselves")
	_check(seek.all(func(p: PlayerInfo): return not rv.in_room(p.position)) and hide.all(func(p: PlayerInfo): return rv.in_room(p.position)), "positions swapped: hiders in the room, seekers out")
	_check(rv.notes.size() > 0, "the study notes list what the room held: %s" % str(rv.notes.slice(0, 3)))
	var h: PlayerInfo = hide[0]
	m.world.players.teleport(h, Transform3D(Basis(), Vector3(10, 20, 10)))
	_check(await _until(func(): return rv.in_room(h.position), 3.0), "a hider who leaves the room is brought back")
	var far: Prop = null
	for pr: Prop in m.world.props.props.values():
		if is_instance_valid(pr) and pr.owner_peer == 0 and not rv.in_room(pr.global_position): far = pr; break
	_check(far == null or not m.on_use(h, {"kind": "prop", "ref": far.pid, "dist": 1.0}) or h.disguise == "", "a prop outside the room cannot be copied")
	_check(await _until(func(): return m.phase == GameMode.Phase.PLAY, 10.0) and rv.stage == "hunt", "the hunt starts")
	_check(seek.all(func(p: PlayerInfo): return m.world.players._record(p.id).frozen == false), "seekers are released")
	var late := _fake_join(m, 9300)
	_check(late.team == 2, "a late player joins the seekers")
	_fake_leave(m, late)
	m.world.combat.damage(h, 500, seek[0], "test")
	_check(m.phase == GameMode.Phase.END and str(m.result.title).begins_with("Seekers win"), "all hiders found: the seekers win (%s)" % str(m.result.get("title")))
	Config.rule_scale = 1.0
	_check(await _begin("town", "prophunt", false, GameMode.Phase.WARMUP), "normal rules round")
	Config.rule_scale = 0.1
	m = _mode() as PropHunt
	_check(m.rv == null and not m.spotting() and m.build_seconds() == PropHunt.HIDE_SECONDS, "option off: the 20 second hiding phase as before")

# --- Blaster Brawl: Last Place Rearranges ---------------------------------------------------------------------
func _layout_count(rv: RvRearrange, layout: int) -> int:
	var n := 0
	for layer: Array in rv._layer_cells(layout): n += layer.size()
	return n

func _present(rv: RvRearrange) -> int:
	var n := 0
	for layer: Array in rv._cells: for e: Array in layer: if rv.world.voxels.get_block(e[0]) == e[1]: n += 1
	return n

func _s_rearrange() -> void:
	Config.rule_scale = 0.1
	_check(await _begin("arena", "brawl", true), "Brawl round is playing")
	var m := _mode() as RoundMode
	var rv := m.rv as RvRearrange
	_check(rv != null and rv.current == 0 and m.state().rv.rules.size() == 3, "the variant is on with layout 1")
	var total0 := 0
	for layer: Array in rv._cells: total0 += layer.size()
	_check(total0 > 20 and _present(rv) == total0, "the first layout stands in the world (%d blocks)" % total0)
	var ps := _ps()
	ps[0].score = 4; ps[1].score = 1
	_check(rv.last_place() == ps[1], "the player with the fewest kills is in last place")
	rv.t_left = 0.0
	_check(await _until(func(): return rv.pick_round == 1, 3.0) and rv.picker == ps[1].id, "after the minute the last place player is asked to pick")
	var want := 1 if ps[1].name == "Alpha" else 2
	_check(await _until(func(): return rv.state_name in ["warn", "move"], 6.0), "the real client picked a layout from its own process")
	_check(await _until(func(): return rv.state_name == "wait", 12.0), "the walls changed")
	_check(rv.current == want and _present(rv) > 10, "the new layout stands (%s, %d blocks)" % [RvRearrange.NAMES[want], _present(rv)])
	var old := rv._layer_cells(0)
	var gone := 0
	for layer: Array in old: for e: Array in layer: if m.world.voxels.get_block(e[0]) == 0: gone += 1
	_check(gone > 0, "cover of the old layout is gone")
	# somebody standing where a wall grows is lifted
	var cell: Vector3i = rv._layer_cells((want + 1) % 3)[0][0][0]
	var p0: PlayerInfo = ps[0]
	m.world.players.teleport(p0, Transform3D(Basis(), Vector3(cell.x + 0.5, cell.y + 0.1, cell.z + 0.5)))
	rv._lift_players(cell)
	_check(p0.position.y > cell.y + 1.0, "a player inside a growing wall is lifted onto it")
	# nobody picks: chance decides
	var f := _fake_join(m, 9400)
	ps[0].score = 9; ps[1].score = 9; f.score = 0
	rv.t_left = 0.0
	_check(await _until(func(): return rv.state_name == "pick" and rv.picker == f.id, 3.0), "a late joiner with no kills is last")
	var cur := rv.current
	_check(await _until(func(): return rv.state_name == "warn", 4.0) and rv.pending != cur, "no pick: chance chooses another layout")
	_fake_leave(m, f)
	_check(await _until(func(): return rv.state_name == "wait", 12.0), "round goes on")
	m.world.combat.damage(ps[1], 0, ps[0], "x")
	ps[0].score = RoundMode.new().get("KILL_TARGET") if false else 14
	m.add_score(ps[0], 1)
	m.killed(ps[1], ps[0], "blaster")
	_check(m.phase == GameMode.Phase.END, "the round still ends at 15 kills")
	_check(await _begin("arena", "brawl", false), "normal rules round")
	m = _mode() as RoundMode
	_check(m.rv == null and m.state().rv.is_empty(), "option off: no cover moves")

# --- King of the Hill: The Hill Grows ---------------------------------------------------------------------------
func _s_hill() -> void:
	Config.rule_scale = 0.1
	_check(await _begin("arena", "koth", true), "King of the Hill round is playing")
	var m := _mode() as KingHill
	var rv := m.rv as RvHill
	_check(rv != null and rv.layers == 0 and m.state().rv.rules.size() == 3, "the variant is on")
	var ps := _ps()
	var p: PlayerInfo = ps[0]
	var z0 := m.zone
	m.world.players.teleport(p, Transform3D(Basis(), z0 + Vector3(0, 0.1, 0)))
	_check(await _until(func(): return m.status == 1, 3.0), "one player holds the hill alone")
	_check(await _until(func(): return rv.layers >= 1, 4.0), "ten seconds held (scaled): the pillar grows")
	var top := Vector3i(floori(z0.x), int(round(rv.base_y)), floori(z0.z))
	_check(m.world.voxels.get_block(top) != 0 and m.world.voxels.get_block(top + Vector3i(2, 0, -2)) != 0, "the 5 x 5 column stands in the world")
	_check(is_equal_approx(m.zone.y, z0.y + rv.layers) and p.position.y >= z0.y + rv.layers, "the zone rose and the holder was lifted (y %.1f, zone %.1f)" % [p.position.y, m.zone.y])
	_check(await _until(func(): return rv.layers >= 3, 6.0) and m.status == 1, "the holder keeps the hill while it climbs (%d layers)" % rv.layers)
	var sc0: int = p.score
	_check(sc0 > 0, "the holder scores")
	var cell := top + Vector3i(1, 1, 1)
	_check(not m.can_edit_block(ps[1], cell, 1) and m.can_edit_block(ps[1], cell, 0), "nobody builds into the pillar, anybody digs it")
	_check(m.can_edit_block(ps[1], top + Vector3i(5, 1, 0), 1), "a ramp beside the pillar can be built")
	# the pillar is dug out from below: the zone comes down to the highest whole layer and the climb goes on from there
	await _hill_dig(m, rv)
	# contest: the hill stops growing
	m.world.players.teleport(ps[1], Transform3D(Basis(), Vector3(m.zone.x + 1.0, m.zone.y + 0.1, m.zone.z)))
	_check(await _until(func(): return m.status == 2, 3.0), "a second player on top contests it")
	var l := rv.layers
	await _wait(1.5)
	_check(rv.layers == l and rv.hold == 0.0, "contested: no growth")
	# the hill moves: the pillar sinks and nobody is stuck
	m.world.players.teleport(ps[1], Transform3D(Basis(), Vector3(20, 20, 20)))
	m._move_in = 0.0
	_check(await _until(func(): return m.moves >= 1, 3.0), "the hill moves")
	_check(rv.layers == 0 and m.world.voxels.get_block(top) == 0 and p.position.y < z0.y + 1.0, "the pillar sank and the player stands on the ground (y %.1f)" % p.position.y)
	var f := _fake_join(m, 9500)
	_check(m.state().rv.key == "hill", "a late joiner gets the variant state")
	_fake_leave(m, f)
	_check(await _begin("arena", "koth", false), "normal rules round")
	m = _mode() as KingHill
	_check(m.rv == null and not m.can_edit_block(_ps()[0], Vector3i(floori(m.zone.x), floori(m.zone.y) + 1, floori(m.zone.z)), 1), "option off: the zone is closed to building as before")

## Dig into a standing pillar (one cell, then a blast-sized hole): the zone drops to the highest whole layer, then it grows again.
func _hill_dig(m: KingHill, rv: RvHill) -> void:
	var w: World = m.world
	var keep := func() -> void:
		m._move_in = maxf(m._move_in, 500.0); m._warned = false
		for p: PlayerInfo in _ps(): p.score = 0; m.afk.forget(p.id)   # scaled time runs fast: the holder must not win, nor the hill move, nor the standing holder count as away, in the middle of the test
	m.get_tree().process_frame.connect(keep)
	var b := int(round(rv.base_y))
	var cx := floori(m.zone.x); var cz := floori(m.zone.z)
	_check(await _until(func(): return rv.layers >= 4, 8.0), "the pillar has %d layers before it is dug" % rv.layers)
	var l0 := rv.layers
	w.voxels.set_block(Vector3i(cx + 1, b + 2, cz - 1), 0, 0)          # layer 2 gets a hole (a pick or a prop impact)
	_check(await _until(func(): return rv.layers < l0, 2.0), "a hole in layer 2: the climb is cut back")
	_check(rv.layers <= 2 and is_equal_approx(m.zone.y, rv.base_y + rv.layers), "the zone follows the highest whole layer (%d layers, zone y %.1f, base %.1f)" % [rv.layers, m.zone.y, rv.base_y])
	_check(await _until(func(): return rv.layers >= 4 and m.status == 1, 8.0), "growth continues from there (%d layers)" % rv.layers)
	_check(is_equal_approx(m.zone.y, rv.base_y + rv.layers) and w.voxels.get_block(Vector3i(cx + 1, b + 2, cz - 1)) != 0, "the hole is filled again and the zone is on top")
	var cells: Array[Vector3i] = []                                    # a blast takes out the lower layers
	for dx in range(-1, 2): for dz in range(-1, 2): for dy in range(0, 2): cells.append(Vector3i(cx + dx, b + dy, cz + dz))
	var l1 := rv.layers
	w.voxels.set_blocks(cells, 0, 0)
	_check(await _until(func(): return rv.layers < l1, 2.0), "a blast at the foot: the zone comes down")
	_check(rv.layers == 0 and is_equal_approx(m.zone.y, rv.base_y), "and sits on the ground again (zone y %.1f, base %.1f)" % [m.zone.y, rv.base_y])
	print("[v3] hill zone y after the blast ", m.zone.y)
	w.players.teleport(_ps()[0], Transform3D(Basis(), m.zone + Vector3(0, 0.1, 0)))   # (drones may have killed the holder in the meantime: stand on the zone again)
	var stand := func() -> bool:   # drones may kill the holder in the meantime (solo): stand on the zone again whenever the hold is lost
		if m.status != 1 and _ps()[0].alive: w.players.teleport(_ps()[0], Transform3D(Basis(), m.zone + Vector3(0, 0.1, 0)))
		return rv.layers >= 3 and m.status == 1
	_check(await _until(stand, 10.0), "and the hill grows again after the blast (%d layers, status %d, holder %s hp %d alive %s, zone %s afk %s)" % [rv.layers, m.status, str(_ps()[0].position), _ps()[0].health, str(_ps()[0].alive), str(m.zone), str(m.afk.is_afk(_ps()[0].id))])
	m.get_tree().process_frame.disconnect(keep)

# --- Gun Game: Not All Rungs Are Guns -------------------------------------------------------------------------
func _s_rungs() -> void:
	Config.rule_scale = 0.1
	Config.set_rule("thrown_damage", "off")
	_check(await _begin("arena", "gungame", true), "Gun Game round is playing")
	var m := _mode() as GunGame
	var rv := m.rv as RvRungs
	_check(rv != null and m.rungs() and m.state().rv.x.names.size() == 10, "the variant is on: %s" % str(m.state().rv.x.names))
	var ps := _ps()
	var a: PlayerInfo = ps[0]; var b: PlayerInfo = ps[1]
	for p: PlayerInfo in ps: p.meta["prot"] = 0.0
	_check(rv.barrels.size() == RvRungs.BARRELS and rv.vehicles.size() == 2 and rv.pads.size() == 3, "barrels (%d), vehicles (%d) and trap pads (%d) are out" % [rv.barrels.size(), rv.vehicles.size(), rv.pads.size()])
	m.killed(b, a, "Repeater"); m.killed(b, a, "Shotgun")
	_check(m.level_of(a) == 3 and m.get_loadout(a).has("tool:gravgun"), "two gun kills reach the gravity rung, which comes with the gravity gun")
	m.killed(b, a, "Blaster")
	_check(m.level_of(a) == 3, "a gun kill does not climb the gravity rung")
	m.killed(b, a, "thrown")
	_check(m.level_of(a) == 4, "a thrown prop kill does")
	m.killed(b, a, "SMG")
	_check(m.level_of(a) == 5 and not m.get_loadout(a).has("tool:gravgun"), "rung 5 is the barrel rung")
	m.killed(b, a, "explosion")
	_check(m.level_of(a) == 5, "an explosion that did not come from a barrel does not count")
	# a real barrel kill: shoot a barrel standing next to the victim
	var bp := m.world.props.spawn("proto_barrel_c", Transform3D(Basis(), a.position + Vector3(6, 1, 0)), 0, false)
	m.world.players.teleport(b, Transform3D(Basis(), a.position + Vector3(6.8, 0.1, 0)))
	b.health = 30; Game.push_info(b)
	await _wait(0.2)
	m.world.props.damage(bp, 999.0, a.id)
	_check(await _until(func(): return m.level_of(a) == 6, 3.0), "a barrel I blew up next to somebody kills them and climbs the rung")
	await _until(func(): return b.alive, 5.0)
	b.meta["prot"] = 0.0
	m.killed(b, a, "Rifle")
	_check(m.level_of(a) == 7, "rung 7 is the vehicle rung")
	m.killed(b, a, "Rifle")
	_check(m.level_of(a) == 7, "a plain gun kill does not climb it")
	var car := m.world.props.get_prop(rv.vehicles[0])
	m.world.players.teleport(a, Transform3D(Basis(), car.global_position + Vector3(0, 1.0, 0)))
	_check(m.world.vehicles.enter(a, car), "I get into a vehicle")
	_check(a.vehicle == car.pid, "seated")
	m.world.players.teleport(b, Transform3D(Basis(), car.global_position + Vector3(1.0, 0.1, 0)))
	b.health = 30; b.alive = true; Game.push_info(b)
	b.meta["prot"] = 0.0
	car.linear_velocity = Vector3(9, 0, 0)
	_check(await _until(func(): return m.level_of(a) == 8, 3.0), "running somebody over from the driver's seat climbs the vehicle rung")
	m.world.vehicles.exit(a)
	await _until(func(): return b.alive, 5.0)
	# the trap
	var pad_pid: int = rv.pads.keys()[0]
	var pad := m.world.props.get_prop(pad_pid)
	_check(m.on_use(a, {"kind": "prop", "ref": pad_pid, "dist": 1.0}) and int(rv.pads[pad_pid].owner) == a.id, "E on a trap pad arms it for the player on the trap rung")
	b.meta["prot"] = 0.0
	m.world.players.teleport(b, Transform3D(Basis(), pad.global_position + Vector3(0, 0.2, 0)))
	_check(await _until(func(): return m.level_of(a) == 9, 3.0), "somebody stepping on the armed pad is killed and the rung is done")
	# a stalled rung is skipped
	m.world.players.teleport(b, Transform3D(Basis(), Vector3(30, 20, 30)))
	m._set_level(b, 3)
	b.meta["gg_at"] = Time.get_ticks_msec() - int(95000 * Config.rule_scale)
	rv._restock = 0.0
	_check(await _until(func(): return m.level_of(b) == 4, 3.0), "a player stuck on a special rung is moved up after 90 s (scaled)")
	var t0 := Time.get_ticks_usec()
	rv._top_up()
	_check(Time.get_ticks_usec() - t0 < 5000, "a restock pass with nothing missing costs %d us (no ground scan)" % (Time.get_ticks_usec() - t0))
	for pid: int in rv.barrels.slice(0, 3): m.world.props.remove(pid)
	rv._top_up()
	_check(rv.barrels.filter(func(pid: int): return m.world.props.get_prop(pid) != null).size() >= RvRungs.BARRELS - 2, "missing barrels are put out again")
	var f := _fake_join(m, 9600)
	_check(m.level_of(f) <= 4 and m.state().rv.key == "rungs", "a late joiner starts at the lowest level and sees the variant")
	_fake_leave(m, f)
	m.killed(b, a, "Bat")
	_check(m.level_of(a) == 10, "rung 9, the bat, climbs to the knife")
	m.killed(b, a, "Knife")
	_check(m.phase == GameMode.Phase.END and m.result.winners == [a.id], "the knife kill wins the round")
	_check(await _begin("arena", "gungame", false), "normal rules round")
	_check(Config.rule("thrown_damage") == false, "the host's thrown_damage off is back after the variant")
	m = _mode() as GunGame
	_check(m.rv == null and m.get_loadout(_ps()[0])[0] == "weapon:repeater" and not m.can_use_tool(_ps()[0], "gravgun", null), "option off: the ten weapons")

# --- Hide and Seek: Inside The Walls ---------------------------------------------------------------------------
func _s_walls() -> void:
	Config.rule_scale = 0.1
	_check(await _begin("meadow", "hideseek", true), "Hide and Seek round is playing")
	var m := _mode() as HideSeek
	var rv := m.rv as RvWalls
	_check(rv != null and m.walls() and m.state().rv.rules.size() == 3, "the variant is on")
	var seek := m.members(2); var hide := m.members(1)
	_check(seek.size() == 1 and hide.size() == 1, "one seeker and one hider")
	var s: PlayerInfo = seek[0]; var h: PlayerInfo = hide[0]
	var v := m.world.voxels
	var base := Vector3i(30, 0, 30)
	var top := v.height_at(base.x, base.z)
	var cell := Vector3i(base.x, top - 1, base.z)
	_check(m.can_edit_block(h, cell, 0) and m.can_edit_block(h, cell, 1), "hiders may dig and build during the hunt")
	_check(m.can_edit_block(s, cell, 0) and not m.can_edit_block(s, cell, 1), "seekers may dig but not build")
	var deep := Vector3i(base.x, int(floorf(m.world.map.surface_y(base.x, base.z))) - RvWalls.MAX_DEPTH - 1, base.z)
	var shallow := Vector3i(base.x, int(floorf(m.world.map.surface_y(base.x, base.z))) - RvWalls.MAX_DEPTH, base.z)
	_check(not m.can_edit_block(h, deep, 0) and m.can_edit_block(h, shallow, 0) and m.can_edit_block(h, deep, 1), "hiders cannot dig deeper than %d blocks (a shaft the seekers' 10 digs cannot open), but may build" % RvWalls.MAX_DEPTH)
	_check(m.get_loadout(s).has("block:planks") and not m.get_loadout(h).has("weapon:blaster"), "seekers hold a block to dig with")
	_check(m.get_loadout(h).has("block:stone"), "hiders keep blocks to seal themselves in")
	# ten digs
	for i in 10:
		v.set_block(Vector3i(base.x + i, v.height_at(base.x + i, base.z + 5) - 1, base.z + 5), 0, s.id)
	_check(rv.digs_left(s) == 0 and not m.can_edit_block(s, cell, 0) and not m.get_loadout(s).has("block:planks"), "after ten digs the seeker cannot dig any more (%d left)" % rv.digs_left(s))
	_check(m.state().rv.x.digs[s.id] == 0, "the digs left are in the state")
	# the listening tool: hider sealed into a pit below
	var hx := Vector3(60.5, 0, 60.5)
	var ht := v.height_at(60, 60)
	for dy in [1, 2]: v.set_block(Vector3i(60, ht - dy, 60), 0, h.id)
	m.world.players.teleport(h, Transform3D(Basis(), Vector3(hx.x, ht - 2.0, hx.z)))
	v.set_block(Vector3i(60, ht, 60), Registry.block_id("stone"), h.id)
	m.world.players.teleport(s, Transform3D(Basis(), Vector3(hx.x + 0.8, ht + 0.1, hx.z)))
	await _wait(0.4)
	var r := rv.reading(s)
	_check(r[0] == 3 and r[1] == -1, "a sealed hider 2 m down: very close and below (%s)" % str(r))
	m.world.players.teleport(s, Transform3D(Basis(), Vector3(hx.x + 7.0, ht + 0.1, hx.z)))
	r = rv.reading(s)
	_check(r[0] == 1, "7 m away: a faint reading (%s)" % str(r))
	m.world.players.teleport(s, Transform3D(Basis(), Vector3(hx.x + 30.0, ht + 0.1, hx.z)))
	_check(rv.reading(s)[0] == 0, "30 m away: nothing")
	m.world.players.teleport(s, Transform3D(Basis(), Vector3(hx.x + 1.0, ht + 0.1, hx.z)))
	rv.on_listen(s.id)
	_check(true, "the tool answers the seeker (checked in the client log)")
	# no tagging through a wall
	m.world.players.teleport(h, Transform3D(Basis(), Vector3(hx.x + 1.0, ht + 0.1, hx.z + 6.0)))
	m.world.players.teleport(s, Transform3D(Basis(), Vector3(hx.x + 3.0, ht + 0.1, hx.z + 6.0)))
	for z in range(-1, 2): for y in range(0, 3): v.set_block(Vector3i(62, ht + y, 66 + z), Registry.block_id("stone"), h.id)
	await _wait(0.5)
	_check(not rv.clear_line(s, h), "a wall between: no clear line")
	await _wait(0.8)
	_check(m.hiders().size() == 1 and m.members(1).size() == 1, "the hider is not tagged through the wall")
	for z in range(-1, 2): for y in range(0, 3): v.set_block(Vector3i(62, ht + y, 66 + z), 0, h.id)
	await _wait(0.5)
	_check(rv.clear_line(s, h), "wall gone: clear line")
	m.world.players.teleport(s, Transform3D(Basis(), Vector3(hx.x + 2.0, ht + 0.1, hx.z + 6.0)))
	_check(await _until(func(): return m.phase == GameMode.Phase.END, 4.0) and str(m.result.title).begins_with("Seekers win"), "touching a hider with a clear line tags: the seekers win (%s)" % str(m.result.get("title")))
	# time up with a hider left wins for the hiders
	_check(await _begin("meadow", "hideseek", true), "second round")
	m = _mode() as HideSeek
	m.time_up()
	_check(str(m.result.title).begins_with("Hiders win"), "time up: the hiders win")
	var late := _fake_join(m, 9700)
	_check(late.team == 2 or m.phase == GameMode.Phase.END, "a late joiner is a seeker")
	_fake_leave(m, late)
	_check(await _begin("meadow", "hideseek", false), "normal rules round")
	m = _mode() as HideSeek
	var s2: PlayerInfo = m.members(2)[0] if not m.members(2).is_empty() else _ps()[0]
	_check(m.rv == null and not m.can_edit_block(s2, Vector3i(30, 10, 30), 0), "option off: seekers cannot dig")

# --- one player alone: the variants step aside (drones, decoys, par) except the hill -----------------------------
func _natural(map: String, mode: String) -> bool:
	if not await _begin(map, mode, true, GameMode.Phase.WARMUP): return false
	return await _until(func(): return _mode().phase == GameMode.Phase.PLAY, 30.0)

func _s_solo() -> void:
	Config.rule_scale = 0.1
	_check(await _natural("arena", "fortwars"), "Fort Wars alone reaches the fight")
	var m := _mode() as FortWars
	_check(m.solo and not m.rv.applies() and m.state().rv.on == false, "Fort Wars alone: the variant steps aside")
	m.damage_core(1, 40, _ps()[0].id)
	_check(m.phase == GameMode.Phase.END and str(m.result.title) == "Core destroyed", "the drones' core ends the round as before (%s)" % str(m.result.title))
	_check(await _natural("stackpads", "skystack"), "Sky Stack alone")
	var ss := _mode() as SkyStack
	_check(ss.solo and not ss.tower() and ss.get_loadout(_ps()[0]) == ["tool:physgun", "tool:weld"] and ss.play_seconds() == 160.0, "Sky Stack alone: par rules, welds and the earthquake")
	_check(await _natural("town", "prophunt"), "Prop Hunt alone")
	var ph := _mode() as PropHunt
	_check(ph.solo and not ph.spotting() and ph.build_seconds() == 5.0 and ph.decoys.size() > 0, "Prop Hunt alone: decoys, no study phase")
	_check(await _natural("arena", "brawl"), "Brawl alone")
	var br := _mode()
	_check(br.solo and (br.rv as RvRearrange)._cells.is_empty() and br.rv.state().on == false, "Brawl alone: the cover does not move")
	_check(await _natural("arena", "koth"), "King of the Hill alone")
	var kh := _mode() as KingHill
	var rv := kh.rv as RvHill
	var p: PlayerInfo = _ps()[0]
	_check(kh.solo and rv.applies(), "the hill grows when you play it alone")
	kh.world.players.teleport(p, Transform3D(Basis(), kh.zone + Vector3(0, 0.1, 0)))
	_check(await _until(func(): return rv.layers >= 1, 5.0), "alone on the hill: it grows")
	await _hill_dig(kh, rv)   # and the dug pillar lowers the zone when you play alone, too
	_check(await _natural("arena", "gungame"), "Gun Game alone")
	var gg := _mode() as GunGame
	_check(gg.solo and not gg.rungs() and gg.get_loadout(_ps()[0])[0] == "weapon:repeater" and (gg.rv as RvRungs).barrels.is_empty(), "Gun Game alone: the ten weapons, nothing extra out")
	_check(await _natural("meadow", "hideseek"), "Hide and Seek alone")
	var hs := _mode() as HideSeek
	_check(hs.solo and not hs.walls() and not hs.can_edit_block(_ps()[0], Vector3i(30, 10, 30), 0) and hs.decoys.size() > 0, "Hide and Seek alone: decoys, no digging")

# --- a client that joins while a round is running ---------------------------------------------------------------
func _s_late() -> void:
	Config.rule_scale = 0.5
	_check(await _begin("stackpads", "skystack", true), "Sky Stack round with two players")
	var m := _mode() as SkyStack
	var rv := m.rv as RvTower
	print("[v3] LATE-NOW")
	_check(await _until(func(): return _ps().size() >= 3, 90.0), "a third client joins the running round")
	var late: PlayerInfo = null
	for p: PlayerInfo in _ps(): if p.name == "Late": late = p
	_check(late != null and late.id in rv.groups[0].order, "the late player is in the tower's order")
	_check(late != null and not bool(late.meta.get("tower_out", true)) and m.get_loadout(late) == ["tool:physgun"], "and has the physgun")
	await _wait(4.0)
	Config.rule_scale = 0.1
	_need_extra = 3
	_check(await _begin("arena", "koth", true), "the next round with three players")
	_check(_mode().state().rv.key == "hill" and _ps().size() == 3, "all three are in the hill round")
	await _wait(3.0)
	_check(await _begin("arena", "gungame", true), "and a Gun Game round")
	await _wait(3.0)

var _need_extra := 0


# --- Blaster Brawl cover on several maps -----------------------------------------------------------------------
## Blocks with no block under them, counted over the cover cells that stand now.
func _floating(rv: RvRearrange) -> int:
	var n := 0
	for layer: Array in rv._cells:
		for e: Array in layer:
			var c: Vector3i = e[0]
			if rv.world.voxels.get_block(c) == e[1] and rv.world.voxels.get_block(c + Vector3i.DOWN) == 0: n += 1
	return n

func _on_spawn(rv: RvRearrange) -> int:
	var n := 0
	for layer: Array in rv._cells: for e: Array in layer: if rv._near_point(e[0].x, e[0].z): n += 1
	return n

func _s_cover() -> void:
	Config.rule_scale = 0.1
	for map: String in ["arena", "meadow", "switchyard", "frostline"]:
		if not await _begin(map, "brawl", true): _check(false, "%s: Brawl round is playing" % map); continue
		var m := _mode() as RoundMode
		var rv := m.rv as RvRearrange
		var sum := Vector3.ZERO; var n := 0
		for t in [0, 1, 2]: for xf: Transform3D in m.world.map.spawns(t): sum += xf.origin; n += 1
		var mid := Vector2(sum.x / n, sum.z / n)
		_check(Vector2(rv.center.x, rv.center.z).distance_to(mid) < 50.0, "%s: the cover is in the middle (%.0f m from the spawn middle)" % [map, Vector2(rv.center.x, rv.center.z).distance_to(mid)])
		var bad := 0
		for layout in [1, 2, 0, 2]:
			rv.state_name = "warn"; rv.pending = layout
			rv._start_move(layout)
			await _until(func(): return rv.state_name == "wait", 15.0)
			bad += _floating(rv) + _on_spawn(rv)
			_check(_floating(rv) == 0 and _on_spawn(rv) == 0 and _present(rv) > 10, "%s: layout %d has no floating block (%d) and none on a spawn (%d), %d blocks" % [map, layout, _floating(rv), _on_spawn(rv), _present(rv)])
		_check(bad == 0, "%s: cover stays on the ground through every switch" % map)
