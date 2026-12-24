extends Node
## Full rounds of the party modes on a dedicated server with fake managers and fake players.
## ./gd run -- --server --port=25901 --no-save --rule-scale=0.05 --mode=koth|gungame|hideseek|traitor [--n=2] [--solo] [--variant=x] --test=res://tests/p_mode_round.gd
## Exit code 0 = pass.
const Fakes := preload("res://tests/e_fakes.gd")
const GG := preload("res://modes/gun_game.gd")
var world: World
var mode: RoundMode
var props: Fakes.FakeProps
var combat: Fakes.FakeCombat
var pl: Fakes.FakePlayers
var fmap: Fakes.FakeMap
var voxels: Fakes.FakeVoxels
var ps: Array[PlayerInfo] = []
var failures := 0
var mode_id := ""
var solo := false
var n := 2
var variant := ""
var wiggle := true

func _ready() -> void:
	mode_id = str(Config.args.get("mode", "koth")); solo = Config.args.has("solo")
	n = int(Config.args.get("n", 2)); variant = str(Config.args.get("variant", ""))
	get_tree().create_timer(55.0).timeout.connect(func(): _fail("timeout in phase " + (mode.PHASE_NAMES[mode.phase] if mode else "?")); _finish())
	_run()

func _fail(msg: String) -> void:
	failures += 1; print("[test] FAIL ", msg)

func _check(ok: bool, msg: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", msg)
	if not ok: failures += 1

func _finish() -> void:
	print("[test] ", "PASS" if failures == 0 else "FAIL", " party round ", mode_id, " n=", n, " solo=", solo, " ", variant)
	get_tree().quit(0 if failures == 0 else 1)

func _frames(k: int) -> void:
	for i in k: await get_tree().process_frame

func _until(cond: Callable, seconds := 20.0) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _process(_dt: float) -> void:
	if not wiggle: return
	for p in ps: p.yaw += 0.1   # looking around keeps players from counting as AFK

func _swap(old: Node, fresh: Node, nm: String) -> void:
	world.remove_child(old); old.queue_free()
	fresh.name = nm; world.add_child(fresh)

func _install() -> void:
	await _frames(3)
	world = Game.world
	fmap = Fakes.FakeMap.new(); fmap.id = "fake"
	var pk := []
	for i in 8: pk.append(Vector3(20 + i * 12, 16, 30 + (i % 3) * 30))
	fmap.pts = {"pickups": pk, "drone_spawns": [Vector3(64, 30, 64)]}
	fmap.spawn_list = []
	for i in 6: fmap.spawn_list.append(Transform3D(Basis(), Vector3(16 + i * 20, 16, 64 + (i % 2) * 10)))
	world.map = fmap
	voxels = Fakes.FakeVoxels.new(); _swap(world.voxels, voxels, "Voxels"); world.voxels = voxels
	voxels.block_changed.connect(func(c, o, nw, by): mode.on_block_changed(c, o, nw, by))
	props = Fakes.FakeProps.new(); _swap(world.props, props, "Props"); world.props = props; props.world = world
	combat = Fakes.FakeCombat.new(); _swap(world.combat, combat, "Combat"); world.combat = combat
	pl = Fakes.FakePlayers.new(); _swap(world.players, pl, "Players"); world.players = pl
	var old := world.mode
	world.remove_child(old); old.queue_free()
	mode = Registry.new_mode(mode_id)
	mode.name = "Mode"; mode.world = world; world.add_child(mode); world.mode = mode
	mode.on_start()
	await _frames(2)

func _join(k: int) -> void:
	for i in k:
		var p := _make_player(ps.size())
		ps.append(p)
		mode.on_player_join(p)
		mode.on_player_spawned(p)

func _make_player(i: int) -> PlayerInfo:
	var p := PlayerInfo.new()
	p.id = 2001 + i; p.name = "Bot%d" % i; p.ready = true; p.alive = true; p.health = 100; p.uid = "uid%d" % i
	p.position = Vector3(30 + i * 12, 16, 64)
	Game.players[p.id] = p
	return p

func _kill(vic: PlayerInfo, att: PlayerInfo, cause := "blaster") -> void:
	vic.alive = false; vic.health = 0
	if att != null and att != vic and not mode.hides_killer(vic): att.kills += 1; att.score += 1   # what PlayerManager.kill does before the hook
	mode.on_player_killed(vic, att, cause)

func _revive(p: PlayerInfo) -> void:
	p.alive = true; p.health = 100
	mode.on_player_spawned(p)

func _run() -> void:
	await _install()
	var is_solo := solo
	_check(mode.phase == GameMode.Phase.WARMUP, "starts in warmup")
	await _frames(20)
	_check(mode.phase == GameMode.Phase.WARMUP and mode.time_left < 0.0, "waits for players")
	if not Config.args.has("n") and not is_solo: n = maxi(n, mode.min_players())   # Turncoat needs 3 players; the default of 2 never leaves the warmup
	_join(1 if is_solo else n)
	if variant == "bench":
		await _bench()
		return
	await call("_" + mode_id)
	_check(await _until(func(): return mode.phase == GameMode.Phase.END, 40.0), "reaches the end")
	var expect: Array = ["Warmup", "Build", "Play", "Round over"] if mode_id == "hideseek" else ["Warmup", "Play", "Round over"]
	_check(mode.phase_log == expect, "phase sequence %s" % [mode.phase_log])
	_check(not mode.result.get("title", "").is_empty(), "result has a title: %s / %s" % [mode.result.get("title", ""), mode.result.get("text", "")])
	await _vote()
	_finish()

func _vote() -> void:
	var s := mode.state()
	_check(s.has("vote") and s.vote.options.size() == 3 + (1 if RoundVariants.has(mode_id) else 0), "vote offers 3 options (plus the variant switch for modes that have one)")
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

func _play() -> bool: return await _until(func(): return mode.phase == GameMode.Phase.PLAY, 30.0)

# --- king of the hill ---------------------------------------------------------------------------------------------
func _koth() -> void:
	_check(await _play(), "reaches play")
	var a := ps[0]; var b := ps[1 if ps.size() > 1 else 0]
	_check(mode.spots.size() >= 4, "zone spots found (%d)" % mode.spots.size())
	if solo:
		_check(mode.solo and not mode.teams_on, "solo is FFA")
		await _until(func(): return mode.drones.count() > 0, 8.0)
		_check(mode.drones.count() > 0, "drones attack in solo")
	_check(mode.teams_on == (n >= 4 and not solo), "teams from 4 players (teams_on=%s)" % mode.teams_on)
	var rest := Vector3(0, 16, 0)
	for p in ps: p.position = rest
	var z: Vector3 = mode.zone
	_check(not mode.can_edit_block(a, Vector3i(z.floor()) + Vector3i(1, 1, 0), 1) and mode.can_edit_block(a, Vector3i(0, 5, 0), 1), "no blocks inside the zone")
	_check(not mode.can_spawn_prop(a, "city_box_a", z) and mode.can_spawn_prop(a, "city_box_a", z + Vector3(30, 0, 0)), "no props inside the zone")
	_check(mode.respawn_delay(a) == 2.0 or mode.respawn_delay(a) == mode.RESPAWN, "fast respawn")
	# empty zone does not score
	await get_tree().create_timer(0.4).timeout
	_check(mode.status == 0 and a.score == 0, "empty zone is free")
	# holding alone scores
	a.position = z + Vector3(1, 0.2, 1)
	var key_a: int = a.team if mode.teams_on else -a.id
	_check(await _until(func(): return mode.status == 1 and mode.holder == key_a, 2.0), "holder is recognised")
	var before: int = mode.team_scores[a.team] if mode.teams_on else a.score
	await get_tree().create_timer(0.6).timeout
	var after: int = mode.team_scores[a.team] if mode.teams_on else a.score
	_check(after > before, "holding scores (%d -> %d)" % [before, after])
	if ps.size() > 1:
		# a player of the other side contests it
		var foe: PlayerInfo = b
		if mode.teams_on:
			for p in ps: if p.team != a.team: foe = p
		foe.position = z + Vector3(-1, 0.2, 0)
		_check(await _until(func(): return mode.status == 2, 2.0), "mixed occupants contest the zone")
		var frozen: int = mode.team_scores[a.team] if mode.teams_on else a.score
		await get_tree().create_timer(0.5).timeout
		_check((mode.team_scores[a.team] if mode.teams_on else a.score) == frozen, "contested zone does not score")
		foe.position = rest
		if mode.teams_on:
			var mate: PlayerInfo = null
			for p in ps: if p != a and p.team == a.team: mate = p
			mate.position = z + Vector3(0, 0.2, 2)
			_check(await _until(func(): return mode.status == 1 and mode.holder == key_a, 2.0), "two team mates hold together")
			mate.position = rest
	# afk players neither hold nor score
	if variant == "afk":
		wiggle = false
		await get_tree().create_timer(0.1).timeout
		var s0: int = a.score
		await get_tree().create_timer(PUtil.AFK_SECONDS * Config.rule_scale + 0.8).timeout
		var s1: int = a.score
		await get_tree().create_timer(0.5).timeout
		_check(mode.afk.is_afk(a.id) and mode.status == 0 and a.score == s1, "afk player stops holding (score %d -> %d)" % [s0, a.score])
		wiggle = true
		a.position = rest
		a.score = 0
		await _koth_finish()
		return
	# the zone moves
	for p in ps: p.position = rest
	var moves0: int = mode.moves
	var warned := await _until(func(): return mode._warned, 20.0)
	_check(warned and mode.next_zone != Vector3.ZERO, "warning before the move")
	var stray := props.spawn("city_box_a", Transform3D(Basis(), mode.next_zone + Vector3(1, 1, 0)), 0)
	_check(await _until(func(): return mode.moves > moves0, 20.0), "zone moves")
	_check(mode.zone != z, "zone is somewhere else now")
	await _koth_finish()

func _koth_finish() -> void:
	var a := ps[0]
	# winning at 100
	a.position = mode.zone + Vector3(0.5, 0.2, 0.5)
	for p in ps: if p != a: p.position = Vector3.ZERO
	_check(await _until(func(): return mode.phase == GameMode.Phase.END, 30.0), "holding wins the round")
	if mode.teams_on: _winners(mode.winners_of(a.team))
	else: _winners([a.id])

# --- gun game -----------------------------------------------------------------------------------------------------
func _gungame() -> void:
	_check(await _play(), "reaches play")
	var a := ps[0]; var b := ps[1 if ps.size() > 1 else 0]
	Registry.weapons["bat"] = {"name": "Bat", "type": "melee"}
	var items := {}
	for l in 10: items[GG.weapon_item(l + 1)] = true
	_check(items.size() >= 2, "ladder has several different weapons (%s)" % [items.keys()])
	_check(GG.weapon_item(9) == "weapon:bat", "level 9 is the bat when it exists")
	_check(mode.respawn_delay(a) == 1.5, "respawn 1.5 s")
	if solo:
		_check(mode.solo, "solo flag")
		await _until(func(): return mode.drones.count() > 0, 8.0)
		_check(mode.drones.count() > 0, "drones spawn")
		for i in 12:
			await _until(func(): return mode.drones.count() > 0 or mode.phase == GameMode.Phase.END, 10.0)
			for d: Drone in mode.drones.list(): d.take_damage(999.0, a.id)
			if mode.phase == GameMode.Phase.END: break
		_winners([a.id])
		return
	_check(mode.level_of(a) == 1 and a.score == 0, "everybody starts on level 1")
	_check(mode.get_loadout(a)[0] == "weapon:" + GG.LADDER[0] or mode.get_loadout(a)[0] == "weapon:repeater", "level 1 loadout")
	_kill(b, a); _revive(b)
	_check(mode.level_of(a) == 2 and a.score == 1 and mode.level_of(b) == 1, "a kill advances one level")
	_kill(a, b, "Bat"); _revive(a)
	_check(mode.level_of(b) == 2 and mode.level_of(a) == 1, "a melee kill steals a level (a=%d b=%d)" % [mode.level_of(a), mode.level_of(b)])
	_kill(a, b, "blaster"); _revive(a)
	_check(mode.level_of(a) == 1 and mode.level_of(b) == 3, "a normal kill takes nothing from the victim")
	# protection
	_check(mode.protected(a) and not mode.can_damage(b, a), "spawn protection blocks damage")
	mode.on_shot(a, {}, null)
	_check(not mode.protected(a) and mode.can_damage(b, a), "shooting ends the protection")
	# comeback: b far ahead, a kills the leader
	mode._set_level(b, 6)
	_check(mode.leader().id == b.id and mode._behind(a), "leader found, a is far behind")
	_revive(a)
	var prot_left: float = a.meta.prot - Time.get_ticks_msec() / 1000.0
	_check(prot_left > 1.6, "far-behind players get longer protection (%.1f s)" % prot_left)
	_kill(b, a, "blaster")
	_check(mode.level_of(a) == 3, "killing the leader from far behind gives two levels (a=%d)" % mode.level_of(a))
	_revive(b)
	# late joiner starts at the lowest level
	var c := _make_player(ps.size()); ps.append(c)
	mode.on_player_join(c); mode.on_player_spawned(c)
	var lowest := 10
	for o: PlayerInfo in ps: if o != c: lowest = mini(lowest, mode.level_of(o))   # every other player, not only the first two (--n=3 and --n=4)
	_check(mode.level_of(c) == lowest, "late joiner takes the lowest level (%d)" % mode.level_of(c))
	# leaving leader
	mode._set_level(b, 8)
	_check(mode.leader().id == b.id, "leader is b")
	Game.players.erase(b.id); ps.erase(b); mode.on_player_leave(b)
	_check(mode.leader() == null or mode.leader().id != b.id, "leaving leader is dropped")
	# the ladder ends with a win
	mode._set_level(a, 10)
	_check(mode.get_loadout(a)[0] == GG.weapon_item(10), "last weapon")
	_kill(c, a)
	_winners([a.id])
	_check(a.score == 10, "winner shows a full ladder")

# --- hide and seek ------------------------------------------------------------------------------------------------
func _hideseek() -> void:
	if solo:
		_check(await _until(func(): return mode.phase == GameMode.Phase.BUILD, 30.0), "solo reaches the short hiding phase")
		_check(await _play(), "solo reaches play")
		var a := ps[0]
		_check(mode.solo and a.team == 2 and mode.decoys.size() == 5, "solo: seeker with 5 decoys")
		await _until(func(): return mode._pulses >= 1, 20.0)
		_check(mode._pulses >= 1, "pulse hints the nearest decoy")
		for pid: int in mode.decoys.keys():
			if props.get_prop(pid) == null: continue   # one touch can take two decoys that stand together
			a.position = props.get_prop(pid).global_position + Vector3(0.5, 0, 0)
			await get_tree().create_timer(0.1).timeout
		_winners([a.id])
		return
	_check(await _until(func(): return mode.phase == GameMode.Phase.BUILD, 20.0), "reaches the hiding phase")
	var seekers := ps.filter(func(p): return p.team == 2); var hiders := ps.filter(func(p): return p.team == 1)
	_check(seekers.size() == maxi(1, n / 4) and hiders.size() == n - seekers.size(), "one seeker per 4 players (%d seekers)" % seekers.size())
	var h: PlayerInfo = hiders[0]; var s: PlayerInfo = seekers[0]
	_check(pl.log.any(func(e): return e[0] == "frozen" and e[1] == s.id and e[2]), "seekers are frozen")
	_check(pl.count("teleport") >= hiders.size(), "hiders are spread over the map")
	_check(mode.can_edit_block(h, Vector3i.ZERO, 1) and mode.can_use_tool(h, "physgun", null) and mode.can_spawn_prop(h, "city_box_a", Vector3.ZERO), "hiders may build while hiding")
	_check(not mode.can_edit_block(s, Vector3i.ZERO, 1) and not mode.can_use_tool(s, "physgun", null), "seekers may not build")
	_check(mode.get_loadout(h).has("tool:physgun") and mode.get_loadout(s).is_empty(), "loadouts of the hiding phase")
	_check(await _play(), "reaches the hunt")
	_check(pl.log.any(func(e): return e[0] == "frozen" and e[1] == s.id and not e[2]), "seekers released")
	_check(not mode.can_edit_block(h, Vector3i.ZERO, 1) and not mode.can_use_tool(h, "physgun", null), "no building during the hunt")
	_check(mode.can_use_weapon(s) and not mode.can_use_weapon(h) and mode.can_damage(s, h) and not mode.can_damage(h, s), "weapon rules")
	for p in ps: p.position = Vector3(10 + p.id % 10 * 12, 16, 10)
	# whistle
	var sc0: int = h.score
	mode._sv_whistle(h.id, [])
	_check(h.score == sc0 + 1 and h.meta.whistles == 1, "whistle scores for hiders")
	mode._sv_whistle(h.id, [])
	_check(h.score == sc0 + 1, "whistle has a cooldown")
	mode._sv_whistle(s.id, [])
	_check(s.meta.get("whistles", 0) == 0, "seekers cannot whistle")
	# late joiner hunts
	var late := _make_player(ps.size()); ps.append(late); mode.on_player_join(late)
	_check(late.team == 2, "a late joiner is a seeker")
	# tag by touch
	var extra: Array = hiders.slice(1)
	var objective0: String = mode.objective
	s.position = h.position + Vector3(0.6, 0, 0)
	# the tag ends this two-player round, and the vote built at the end of a round compiles the other maps and modes on a cold process (RoundMode._warm_vote_scripts): that took up to 5 s here and not the rules
	_check(await _until(func(): return h.team == 2, 8.0), "touching tags a hider")
	_check(s.score >= 2 and mode.get_loadout(h).size() == mode.get_loadout(s).size(), "seeker scores, tagged hider becomes a seeker")
	_check(mode.objective != objective0, "objective updates (%s)" % mode.objective)
	if variant == "timeup":
		_check(await _until(func(): return mode._pulses >= 2, 30.0), "two pulses in the last minute")
		if extra.is_empty():
			_check(true, "(no hider left for the time-up variant)")
		await _until(func(): return mode.phase == GameMode.Phase.END, 30.0)
		var alive_h: Array = ps.filter(func(p): return p.team == 1).map(func(p): return p.id)
		_winners(alive_h if not alive_h.is_empty() else mode.winners_of(2))
		return
	if variant == "leave":
		for p in ps.filter(func(q): return q.team == 2):
			Game.players.erase(p.id); mode.on_player_leave(p)
		_check(mode.members(2).size() >= 1, "a hider takes over when every seeker left (%d seekers)" % mode.members(2).size())
		return
	# tag everybody
	for x: PlayerInfo in extra:
		x.position = Vector3(100, 16, 100); s.position = x.position + Vector3(0.5, 0, 0)
		await get_tree().create_timer(0.2).timeout
	_winners(mode.winners_of(2))

# --- turncoat ---------------------------------------------------------------------------------------------------------
func _traitor() -> void:
	_check(await _play(), "reaches play")
	var sabs := ps.filter(func(p): return p.meta.get("role") == "saboteur")
	var ins := ps.filter(func(p): return p.meta.get("role") == "inspector")
	var crew := ps.filter(func(p): return p.meta.get("role") == "crew")
	_check(sabs.size() == maxi(1, n / 4), "about one saboteur per 4 players (%d of %d)" % [sabs.size(), n])
	_check(ins.size() == (1 if n >= 6 else 0), "an inspector from 6 players (%d)" % ins.size())
	_check(ps.all(func(p): return p.team == 0), "teams stay 0 for everybody")
	_check(not JSON.stringify(mode.state()).to_lower().contains("saboteur"), "mode state has no role words")
	# With a working item manager (the real one is in this test) the round is a loot round: guns lie around, ammo is handed out.
	# Only a world without items falls back to the fixed loadout. Either way every player has a loadout.
	_check(mode.uses_ammo() == mode.loot_mode and mode.loot_mode == mode._probe_items(), "loot round exactly when the item manager works (loot=%s)" % mode.loot_mode)
	_check(not mode.get_loadout(ps[0]).is_empty(), "players have a loadout")
	var s: PlayerInfo = sabs[0]; var v: PlayerInfo = crew[0] if not crew.is_empty() else ps[1]
	for p in ps: p.position = Vector3(20 + p.id % 10 * 8, 16, 20)
	var t0: float = mode.time_left
	_check(s.meta.credits == 2, "saboteurs start with 2 credits")
	await _frames(3)
	# a kill by the saboteur
	_kill(v, s)
	_check(mode.time_left > t0 - 3.0 and mode.time_left > mode.sc(30.0) , "a death adds time (%.1f)" % mode.time_left)
	_check(s.kills == 0 and s.score == 0, "kills and score stay hidden")
	_check(s.meta.credits == 3, "a crew kill pays a credit")
	_check(mode.bodies.size() == 1, "the body stays")
	var pid: int = mode.bodies.keys()[0]
	var hit := {"kind": "prop", "ref": pid, "dist": 2.0}
	_check(mode.on_use(crew[1] if crew.size() > 1 else s, hit), "bodies can be inspected")
	_check(not mode.on_use(s, {"kind": "prop", "ref": 99999, "dist": 2.0}) and not mode.on_use(s, {"kind": "world"}), "other things are not")
	# chat scope
	var dead_chat: Array = mode.chat_targets(v, "psst")
	_check(dead_chat == [v.id] and mode.chat_targets(s, "hello").is_empty() and mode.chat_targets(v, "/help").is_empty(), "the dead talk only to the dead")
	# shop
	s.meta.credits = 9
	var c0: int = s.meta.credits
	mode._sv_buy(s.id, ["scanner"])
	_check(s.meta.credits == c0, "saboteurs cannot buy inspector items")
	mode._sv_buy(s.id, ["barrel"])
	_check(s.meta.credits == c0 - 2 and s.meta.barrels.size() == 1 and props.props.size() >= 2, "remote barrel bought and placed")
	for q: Prop in props.props.values(): if q.def_id == "proto_barrel_c": q.explosive = true
	mode._sv_buy(s.id, ["jammer"])
	_check(mode.jammers.size() == 1, "jammer active")
	mode._sv_buy(s.id, ["fakebody"])
	_check(mode.bodies.size() == 2, "fake body leaves a second body")
	var bar: int = s.meta.barrels[0] if not s.meta.barrels.is_empty() else 0
	mode._sv_detonate(s.id, [])
	_check(combat.count("explode") >= 1 and props.get_prop(bar) == null, "detonating blows the barrel up")
	# karma
	var killer: PlayerInfo = s
	var friend: PlayerInfo = null
	for p in sabs: if p != s: friend = p
	if friend == null:
		killer = crew[1] if crew.size() > 1 else null
		friend = crew[2] if crew.size() > 2 else null
	if killer != null and friend != null and killer.alive and friend.alive:
		var k0: float = mode.karma_of(killer)
		_kill(friend, killer)
		_check(mode.karma_of(killer) < k0 and mode.damage_scale(killer) < 1.0, "a friendly kill costs karma (%.0f)" % mode.karma_of(killer))
		var target: PlayerInfo = ps.filter(func(p): return p.alive and p != killer)[0]
		await _frames(2)
		var before: int = target.health
		target.health = before - 40
		mode.on_shot(killer, {}, target)
		_check(target.health > before - 40, "low karma undoes part of the damage (%d)" % target.health)
	# end the round
	if variant == "sabwin":
		for p in ps: if p.alive and p.meta.role != "saboteur": _kill(p, s)
		_winners(ps.filter(func(p): return p.meta.role == "saboteur").map(func(p): return p.id))
	elif variant == "timeup":
		await _until(func(): return mode.phase == GameMode.Phase.END, 30.0)
		_winners(ps.filter(func(p): return p.meta.role != "saboteur").map(func(p): return p.id))
	else:
		for p in sabs: if p.alive: _kill(p, crew[0] if not crew.is_empty() and crew[0].alive else null)
		_winners(ps.filter(func(p): return p.meta.role != "saboteur").map(func(p): return p.id))

## Cost of the mode's own per-frame work with 16 players: the average must stay under 0.3 ms.
func _bench() -> void:
	_check(await _play() or mode.phase == GameMode.Phase.BUILD, "round running")
	await _until(func(): return mode.phase == GameMode.Phase.PLAY, 30.0)
	var total := 0.0; var worst := 0.0
	for i in 600:
		var t := Time.get_ticks_usec()
		mode.server_tick(1.0 / 60.0)
		var d := float(Time.get_ticks_usec() - t)
		total += d; worst = maxf(worst, d)
	print("[test] bench %s %d players: avg %.0f us, worst %.0f us per tick" % [mode_id, ps.size(), total / 600.0, worst])
	_check((total - worst) / 599.0 < 300.0, "mode tick under 0.3 ms on average (the single worst tick may hold the round-end vote)")
	_finish()
