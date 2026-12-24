extends Node
## Full round of one mode on a dedicated server with fake players and fake managers.
## ./gd run -- --server --port=25510 --no-save --rule-scale=0.03 --mode=fortwars --test=res://tests/e_mode_round.gd [--solo]
## The mode comes from --mode; --solo=1 runs with one player. Exit code 0 = pass.
const Fakes := preload("res://tests/e_fakes.gd")
var world: World
var mode: RoundMode
var props: Fakes.FakeProps
var voxels: Fakes.FakeVoxels
var combat: Fakes.FakeCombat
var pl: Fakes.FakePlayers
var cons: Fakes.FakeConstraints
var logic: Fakes.FakeLogic
var fmap: Fakes.FakeMap
var ps: Array[PlayerInfo] = []
var failures := 0
var mode_id := ""
var solo := false

func _ready() -> void:
	mode_id = str(Config.args.get("mode", "fortwars")); solo = Config.args.has("solo")
	get_tree().create_timer(55.0).timeout.connect(func(): _fail("timeout in phase " + (mode.PHASE_NAMES[mode.phase] if mode else "?")); _finish())
	_run()

func _fail(msg: String) -> void:
	failures += 1; print("[test] FAIL ", msg)

func _check(ok: bool, msg: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", msg)
	if not ok: failures += 1

func _finish() -> void:
	print("[test] ", "PASS" if failures == 0 else "FAIL", " mode round ", mode_id, " solo=", solo)
	get_tree().quit(0 if failures == 0 else 1)

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _until(cond: Callable, seconds := 20.0) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _swap(old: Node, fresh: Node, nm: String) -> void:
	world.remove_child(old); old.queue_free()
	fresh.name = nm; world.add_child(fresh)

func _install() -> void:
	await _frames(3)
	world = Game.world
	fmap = Fakes.FakeMap.new(); fmap.id = "fake"
	fmap.pts = {
		"core_1": [Vector3(20, 8, 60)], "core_2": [Vector3(108, 8, 60)],
		"pads": [Vector3(10, 4, 10), Vector3(30, 4, 10), Vector3(50, 4, 10)],
		"pickups": [Vector3(40, 4, 40), Vector3(44, 4, 40), Vector3(48, 4, 40), Vector3(52, 4, 40)],
		"drone_spawns": [Vector3(64, 30, 64)]}
	world.map = fmap
	voxels = Fakes.FakeVoxels.new(); _swap(world.voxels, voxels, "Voxels"); world.voxels = voxels
	voxels.block_changed.connect(func(c, o, n, by): mode.on_block_changed(c, o, n, by))
	props = Fakes.FakeProps.new(); _swap(world.props, props, "Props"); world.props = props
	cons = Fakes.FakeConstraints.new(); _swap(world.constraints, cons, "Constraints"); world.constraints = cons
	combat = Fakes.FakeCombat.new(); _swap(world.combat, combat, "Combat"); world.combat = combat
	pl = Fakes.FakePlayers.new(); _swap(world.players, pl, "Players"); world.players = pl
	logic = Fakes.FakeLogic.new(); _swap(world.logic, logic, "Logic"); world.logic = logic
	var old := world.mode
	world.remove_child(old); old.queue_free()
	mode = Registry.new_mode(mode_id)
	mode.name = "Mode"; mode.world = world; world.add_child(mode); world.mode = mode
	mode.on_start()
	await _frames(2)

func _join(n: int) -> void:
	for i in n:
		var p := PlayerInfo.new()
		p.id = 2001 + i; p.name = "Bot%d" % i; p.ready = true; p.alive = true; p.health = 100; p.alias = "alias%d" % i
		p.position = Vector3(30 + i * 60, 10, 64)
		Game.players[p.id] = p
		ps.append(p)
		mode.on_player_join(p)
		mode.on_player_spawned(p)

func _run() -> void:
	await _install()
	if mode.has_rounds():
		_check(mode.phase == GameMode.Phase.WARMUP, "starts in warmup")
		await _frames(20)
		_check(mode.phase == GameMode.Phase.WARMUP and mode.time_left < 0.0, "waits for players")
	_join(1 if solo or mode_id == "sandbox" else 2)
	if mode_id == "sandbox": await _sandbox()
	else:
		var expect: Array = ["Warmup", "Build", "Play", "Round over"] if mode_id in ["fortwars", "prophunt"] else ["Warmup", "Play", "Round over"]
		await call("_" + mode_id)
		_check(await _until(func(): return mode.phase == GameMode.Phase.END, 40.0), "reaches the end")
		_check(mode.phase_log == expect, "phase sequence %s" % [mode.phase_log])
		if mode_id == "brawl" and not solo: _brawl_records()
		await _vote()
	_finish()

## 0.6: the finished round is in the records and in Tonight.
func _brawl_records() -> void:
	var r: Dictionary = Game.services.records.server.get("%s|brawl|kill_run" % Game.map_id, {})
	_check(not r.is_empty() and r.name == "Bot0" and int(r.value) == 15, "kill run of 15 is the server record (%s)" % str(r))
	var t: Variant = JSON.parse_string(Game.services.records.tonight_for("alias0", ["alias0", "alias1"]).get_string_from_utf8())
	_check(t is Dictionary and t.get("alias1", []).map(func(x): return int(x)) == [1, 0], "Tonight: Bot0 leads Bot1 1-0 (%s)" % str(t))

# --- votes ------------------------------------------------------------------------------------------------
func _vote() -> void:
	var s := mode.state()
	_check(s.has("vote") and s.vote.options.size() == 3 + (1 if RoundVariants.has(mode_id) else 0), "vote offers 3 options (plus the variant switch for modes that have one): %s" % str(s.get("vote", {}).get("options", []).map(func(o): return o.size())))
	_check(logic.count("round_end") == 1, "round_end event sent")
	var pick := 1
	var target: Array = s.vote.options[pick]
	for p in ps: mode._sv_vote(p.id, [pick])
	_check(mode.state().vote.counts[pick] == ps.size(), "votes are counted")
	var old_session: int = Game._session
	var ok := await _until(func(): return Game._session != old_session, 10.0)
	_check(ok and Game.mode_id == target[1], "vote changed the session to %s" % target[1])

func _winners(expect: Array) -> void:
	var w: Array = mode.result.get("winners", [])
	w.sort(); expect.sort()
	_check(w == expect, "winners %s expected %s (%s)" % [w, expect, mode.result.get("title", "")])

# --- sandbox -----------------------------------------------------------------------------------------------------
func _sandbox() -> void:
	var p := ps[0]
	_check(mode.phase == GameMode.Phase.PLAY, "sandbox is always playing")
	_check(mode.get_loadout(p).size() == 9, "first loadout has 9 items")
	_check(mode.get_loadout(p).is_empty(), "no loadout on later spawns")
	_check(not mode.can_damage(null, p) and mode.can_noclip(p) and mode.can_edit_block(p, Vector3i.ZERO, 1), "sandbox rules")
	logic.overrides["can_damage"] = true; logic.overrides["can_noclip"] = false
	_check(mode.can_damage(null, p) and not mode.can_noclip(p), "world.logic.rule overrides hooks")
	mode.on_player_killed(p, null, "fall")
	_check(logic.count("player_killed") == 1 and logic.count("player_joined") == 1 and logic.count("player_spawned") == 1, "game events reach logic")
	_check(logic.count("phase") == 1, "phase event")

# --- fort wars ------------------------------------------------------------------------------------------------------
func _fortwars() -> void:
	var a := ps[0]
	if solo:
		_check(await _until(func(): return mode.phase == GameMode.Phase.PLAY, 30.0), "solo reaches play")
		_check(mode.solo and a.team == 1, "solo flag set, player on team 1")
		var late := PlayerInfo.new()   # someone arrives in the middle of the drone round: he defends the one core, not the empty enemy side
		late.id = 2099; late.name = "Late"; late.ready = true; late.alive = true; late.health = 100; late.alias = "late"; late.position = a.position
		Game.players[late.id] = late; mode.on_player_join(late); mode.on_player_spawned(late)
		_check(late.team == 1 and not mode.state().has("tab_groups"), "a late joiner in a solo round is on team 1 (%d); no team grouping for the Tab list" % late.team)
		Game.players.erase(late.id)
		await _until(func(): return mode.drones.count() > 0, 5.0)
		_check(mode.drones.count() > 0, "drone wave spawned")
		var d := mode.drones.spawn(a.position + Vector3(0, 3, 6))
		_check(await _until(func(): return combat.log.any(func(e): return e[0] == "damage" and e[4] == "drone"), 6.0), "drone shoots the player")
		for x: Drone in mode.drones.list(): x.take_damage(999.0, a.id)
		_check(a.score >= 3 and mode.drones.count() == 0, "drone kills score (%d)" % a.score)
		d = mode.drones.spawn(mode.core_center(1) + Vector3(5, 5, 0)); d.core_target = mode.core_center(1); d.core_hit = func(): mode.damage_core(1, 3, 0)
		_check(await _until(func(): return mode.core_hp[1] < 40, 15.0), "drones damage the core")
		return
	var b := ps[1]
	_check(a.team != b.team and a.team + b.team == 3, "teams balanced")
	var tg: Array = mode.state().get("tab_groups", [])   # no score chips, but the Tab list keeps its team blocks
	_check(not mode.state().uses_teams and tg.size() == 2 and str(tg[0][1]).begins_with("Red") and str(tg[1][1]).begins_with("Blue"), "Tab groups by team without chips: %s" % str(tg))
	_check(await _until(func(): return mode.phase == GameMode.Phase.BUILD, 10.0), "reaches build")
	var own := 20 if a.team == 1 else 108
	_check(mode.can_edit_block(a, Vector3i(own, 5, 5), 1) and not mode.can_edit_block(a, Vector3i(128 - own, 5, 5), 1), "build only on own half")
	_check(not mode.can_spawn_prop(a, "city_box_a", Vector3(128 - own, 5, 5)) and mode.can_spawn_prop(a, "city_box_a", Vector3(own, 5, 5)), "spawn only on own half")
	_check(not mode.can_use_weapon(a) and not mode.can_damage(b, a), "no weapons or damage while building")
	a.position = Vector3(64.0 + (1.0 if a.team == 1 else -1.0), 5, 5)
	_check(await _until(func(): return pl.count("teleport") > 0, 3.0), "crossing the midline teleports back")
	_check(not mode.can_edit_block(a, mode.core_base[b.team], 0), "cannot break a core during build")
	_check(await _until(func(): return mode.phase == GameMode.Phase.PLAY, 30.0), "reaches play")
	_check(mode.can_use_weapon(a) and mode.can_damage(b, a), "weapons enabled in play")
	var enemy: int = b.team
	var base: Vector3i = mode.core_base[enemy]
	voxels.set_block(base, 0, a.id)
	_check(mode.core_hp[enemy] == 35 and voxels.get_block(base) != 0, "breaking a core cell costs 5 HP and the cell is restored")
	_check(mode.team_scores[enemy] == 35, "team score shows core HP")
	_check(not mode.can_edit_block(b, mode.core_base[b.team] , 0) , "own core cannot be broken")
	for x in 2: for y in 2: for z in 2: voxels.set_block(base + Vector3i(x, y, z), 0, a.id)
	_check(mode.core_hp[enemy] == 0, "core destroyed")
	_winners(mode.winners_of(a.team))

# --- sky stack -----------------------------------------------------------------------------------------------------------
func _skystack() -> void:
	var a := ps[0]
	_check(await _until(func(): return mode.phase == GameMode.Phase.PLAY, 10.0), "reaches play")
	var corner: Vector3 = fmap.pts.pads[mode.pad_of(a)]
	_check(not mode.can_edit_block(a, Vector3i.ZERO, 1) and not mode.can_spawn_prop(a, "city_box_a", Vector3.ZERO) and mode.can_use_tool(a, "physgun", null) and not mode.can_use_tool(a, "paint", null), "tool and build rules")
	var low := props.spawn("city_box_a", Transform3D(Basis(), corner + Vector3(3, 0.5, 3)), a.id)
	var mid := props.spawn("city_box_a", Transform3D(Basis(), corner + Vector3(3, 1.5, 3)), a.id)
	var top := props.spawn("city_box_a", Transform3D(Basis(), corner + Vector3(3, 2.5, 3)), a.id)
	var loose := props.spawn("city_box_a", Transform3D(Basis(), corner + Vector3(5.5, 9.5, 3)), a.id)
	cons.links[low.pid] = [low.pid, mid.pid, top.pid]; cons.links[mid.pid] = cons.links[low.pid]; cons.links[top.pid] = cons.links[low.pid]
	_check(mode.welds_used(a) == 2 and mode.can_use_tool(a, "weld", null), "2 welds used, third allowed")
	cons.links[loose.pid] = [loose.pid, props.spawn("city_box_a", Transform3D(Basis(), Vector3(0, 90, 0)), a.id).pid]
	_check(mode.welds_used(a) == 3 and not mode.can_use_tool(a, "weld", null), "weld limit of 3 enforced")
	low.user_frozen = true
	_check(await _until(func(): return a.score > 0, 5.0), "score appears")
	_check(await _until(func(): return not low.user_frozen, 3.0), "freezing is undone")
	_check(await _until(func(): return props.props.values().any(func(q): return q != low and q.owner_peer == a.id and q.global_position.y > 8.0 and q.contact_monitor), 6.0), "prop stream spawns props")
	await _until(func(): return mode.phase == GameMode.Phase.END, 30.0)
	var h: int = a.score
	_check(h == 29, "score is the connected height in dm (%d)" % h)
	if solo: _check(String(mode.result.title).begins_with("Height") and mode.result.winners == [], "solo result below par")
	else: _winners([a.id])

# --- prop hunt --------------------------------------------------------------------------------------------------------------
func _prophunt() -> void:
	var a := ps[0]
	_check(PropHunt.look_name("proto_barrel_a") == "Barrel" and PropHunt.look_name("proto_barrel_c") == "Barrel", "a disguise reads as the thing, not its variant letter: %s" % PropHunt.look_name("proto_barrel_a"))
	if solo:
		_check(await _until(func(): return mode.phase == GameMode.Phase.PLAY, 30.0), "solo reaches play")
		_check(a.team == 2 and mode.decoys.size() == 5, "solo: seeker with 5 decoys")
		var pid: int = mode.decoys.keys()[0]
		mode.on_shot(a, {"kind": "prop", "ref": pid}, null)
		_check(mode.decoys_found == 1 and combat.count("damage") == 0, "decoy hit is a find, not a miss")
		mode.on_shot(a, {}, null)
		_check(combat.log.any(func(e): return e[0] == "damage" and e[2] == 5 and e[4] == "miss"), "miss costs 5 HP")
		for k in mode.decoys.keys(): mode.on_shot(a, {"kind": "prop", "ref": k}, null)
		_winners([a.id])
		return
	var b := ps[1]
	_check(await _until(func(): return mode.phase == GameMode.Phase.BUILD, 10.0), "reaches hiding phase")
	var seeker := a if a.team == 2 else b
	var hider := b if seeker == a else a
	_check(a.team != b.team and pl.log.any(func(e): return e[0] == "frozen" and e[1] == seeker.id and e[2]), "seeker frozen during hiding")
	var target := props.spawn("proto_barrel_a", Transform3D(Basis(), Vector3(5, 1, 5)), 0)
	_check(mode.on_use(hider, {"kind": "prop", "ref": target.pid, "dist": 2.0}) and hider.disguise == "proto_barrel_a", "hider becomes the prop")
	_check(not mode.on_use(seeker, {"kind": "prop", "ref": target.pid, "dist": 2.0}), "seekers cannot disguise")
	_check(not mode.can_use_weapon(seeker), "no shooting while hiding")
	_check(await _until(func(): return mode.phase == GameMode.Phase.PLAY, 30.0), "reaches play")
	_check(pl.log.any(func(e): return e[0] == "frozen" and e[1] == seeker.id and not e[2]), "seeker released")
	_check(mode.can_use_weapon(seeker) and not mode.can_use_weapon(hider) and mode.can_damage(seeker, hider), "weapon rules")
	mode.on_shot(seeker, {"kind": "block"}, null)
	_check(combat.log.any(func(e): return e[0] == "damage" and e[1] == seeker.id and e[2] == 5), "miss penalty applied to the seeker")
	hider.alive = false
	mode.on_player_killed(hider, seeker, "blaster")
	_winners([seeker.id])

# --- brawl -----------------------------------------------------------------------------------------------------------------------
func _brawl() -> void:
	var a := ps[0]
	_check(await _until(func(): return mode.phase == GameMode.Phase.PLAY, 30.0), "reaches play")
	if solo:
		_check(mode.solo, "solo flag")
		_check(await _until(func(): return mode.drones.count() >= 1, 8.0), "drones spawn")
		for i in 20:
			await _until(func(): return mode.drones.count() > 0 or mode.phase == GameMode.Phase.END, 10.0)
			for d: Drone in mode.drones.list(): d.take_damage(999.0, a.id)
			if mode.phase == GameMode.Phase.END: break
		_winners([a.id])
		return
	var b := ps[1]
	_check(mode.pickups.size() == 4, "pickups from the map")
	a.health = 40; a.position = fmap.pts.pickups[0]
	_check(await _until(func(): return combat.count("heal") > 0, 3.0), "health pack heals")
	b.position = fmap.pts.pickups[1]
	_check(await _until(func(): return b.meta.get("repeater", false), 3.0), "weapon pickup grants the repeater")
	_check(mode.get_loadout(b) == ["weapon:blaster", "weapon:repeater"], "loadout shows the repeater")
	_check(not mode.pickups[0].active, "pickup is consumed")
	var barrel: Prop = props.props.values().filter(func(q): return q.def_id == "proto_barrel_c")[0] if props.props.size() > 0 else null
	_check(barrel != null, "explosive barrels spawned")
	if barrel:
		var first := barrel.pid
		props.remove(first)   # PropManager explodes and removes it; the mode only brings a new one
		_check(await _until(func(): return props.props.values().any(func(q): return q.def_id == "proto_barrel_c" and q.pid > first), 6.0), "destroyed barrel respawns")
	for i in 15:
		mode.on_player_killed(b, a, "blaster")
	_winners([a.id])
	_check(a.score == 15, "score counts kills")

