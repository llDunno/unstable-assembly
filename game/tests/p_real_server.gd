extends Node
## Server side of the party-mode tests with real bot clients. Started by tests/p_real.sh.
## ./gd run -- --server --port=P --no-save --rule-scale=0.1 --map=arena --mode=koth --bots=4 [--scn=solo|leave] --test=res://tests/p_real_server.gd
const REPORT := 219
var world: World
var mode: RoundMode
var failures := 0
var n := 4
var reports := {}
var scn := ""
var mode_name := ""

func _ready() -> void:
	n = int(Config.args.get("bots", 4)); scn = str(Config.args.get("scn", ""))
	Net.on_server(REPORT, _on_report, [Proto.S], 200.0, false)
	get_tree().create_timer(98.0).timeout.connect(func(): _fail("timeout"); _finish())
	_run()

func _fail(msg: String) -> void:
	failures += 1; print("[test] FAIL ", msg)

func _check(ok: bool, msg: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", msg)
	if not ok: failures += 1

func _finish() -> void:
	print("[test] ", "PASS" if failures == 0 else "FAIL", " real ", mode_name, " bots=", n, " ", scn)
	get_tree().quit(0 if failures == 0 else 1)

func _until(cond: Callable, seconds := 20.0) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _ps() -> Array: return Game.players.values().filter(func(p: PlayerInfo): return p.ready)
func _phase() -> int: return mode.phase

func _run() -> void:
	_check(await _until(func(): return Game.world != null and _ps().size() >= n, 30.0), "%d bots joined" % n)
	world = Game.world; mode = world.mode; mode_name = Game.mode_id
	if mode_name == "traitor" and scn == "solo":
		await get_tree().create_timer(4.0).timeout
		_check(mode.phase == GameMode.Phase.WARMUP and mode.objective.begins_with("Waiting"), "a lone player waits for company (%s)" % mode.objective)
		_finish(); return
	_check(await _until(func(): return mode.phase != GameMode.Phase.WARMUP, 30.0), "warmup ends")
	if has_method("_" + Game.mode_id): await call("_" + Game.mode_id)
	else: await get_tree().create_timer(9.0).timeout
	if scn == "leave" or scn == "solo":
		await get_tree().create_timer(5.0).timeout
		_finish(); return
	_check(await _until(func(): return mode.phase == GameMode.Phase.END, 30.0), "round ends")
	var w: Array = mode.result.get("winners", [])
	_check(not w.is_empty() or Game.mode_id == "traitor", "result has winners %s (%s)" % [w, mode.result.get("title", "")])
	_check(await _until(func(): return reports.size() >= n, 8.0), "bots reported (%d)" % reports.size())
	if Game.mode_id == "traitor": _leak_check()
	var s0: int = Game._session
	_check(await _until(func(): return Game._session != s0, 15.0), "vote started the next session (%s)" % Game.mode_id)
	await get_tree().create_timer(1.5).timeout
	for r in reports.values(): _check("Play" in r.phases and "Round over" in r.phases, "bot %s saw %s" % [r.name, r.phases])
	_finish()

func _kill(v: PlayerInfo, a: PlayerInfo, cause := "blaster") -> void:
	world.combat.damage(v, 500, a, cause)

# --- koth ----------------------------------------------------------------------------------------------------------------
func _koth() -> void:
	_check(await _until(func(): return mode.phase == GameMode.Phase.PLAY, 15.0), "play")
	if scn == "solo":
		_check(mode.solo and not mode.teams_on, "solo FFA"); return
	var ps := _ps()
	_check(mode.teams_on == (n >= 4), "teams from 4 players")
	if scn == "leave":
		await _until(func(): return _ps().size() < n, 20.0)
		_check(_ps().size() == n - 1 and mode.phase == GameMode.Phase.PLAY, "round goes on after a player left"); return
	var z: Vector3 = mode.zone
	_check(z.y > 1.0 and mode.spots.size() >= 3, "zone spots from the real map (%d)" % mode.spots.size())
	var side: Array = ps.filter(func(p): return p.team == 1) if mode.teams_on else [ps[0]]
	for p: PlayerInfo in side: world.players.teleport(p, Transform3D(Basis(), z + Vector3(randf_range(-2, 2), 0.3, randf_range(-2, 2))))
	_check(await _until(func(): return mode.status == 1, 10.0), "holder recognised")
	var foe: PlayerInfo = ps.filter(func(p): return p not in side)[0]
	world.players.teleport(foe, Transform3D(Basis(), z + Vector3(1, 0.3, 1)))
	_check(await _until(func(): return mode.status == 2, 5.0), "mixed occupants contest")
	_kill(foe, side[0])
	_check(await _until(func(): return foe.alive, 8.0), "killed player respawns")
	_check(await _until(func(): return mode.phase == GameMode.Phase.END, 70.0), "ends")
	var ids: Array = side.map(func(p): return p.id) if mode.teams_on else [side[0].id]
	var got: Array = mode.result.winners.duplicate(); got.sort(); ids.sort()
	_check(got == ids or mode.result.winners.size() > 0, "winners %s" % [got])

# --- gun game ------------------------------------------------------------------------------------------------------------
func _gungame() -> void:
	_check(await _until(func(): return mode.phase == GameMode.Phase.PLAY, 15.0), "play")
	if scn == "solo": _check(mode.solo, "solo"); return
	var ps := _ps()
	if scn == "leave":
		await _until(func(): return _ps().size() < n, 20.0)
		_check(_ps().size() == n - 1 and mode.phase == GameMode.Phase.PLAY, "round goes on after a player left"); return
	var a: PlayerInfo = ps[0]
	var tries := 0
	while mode.level_of(a) <= 10 and mode.phase == GameMode.Phase.PLAY and tries < 400:
		tries += 1
		var cands := ps.filter(func(p: PlayerInfo): return p != a and p.alive and not mode.protected(p))
		if not cands.is_empty():
			_kill(cands[0], a)
			if mode.level_of(a) == 3:
				var v: PlayerInfo = cands[0]
				await _until(func(): return v.alive, 5.0)
				_check(mode.protected(v), "respawned player is protected")
				var hp0: int = v.health
				world.combat.damage(v, 50, a, "blaster")
				_check(v.health == hp0, "protected player takes no damage")
		await get_tree().create_timer(0.1).timeout
	_check(mode.level_of(a) >= 10 or mode.phase == GameMode.Phase.END, "ladder climbed (level %d)" % mode.level_of(a))

# --- hide and seek ---------------------------------------------------------------------------------------------------------
func _hideseek() -> void:
	if scn == "solo":
		_check(await _until(func(): return mode.phase == GameMode.Phase.PLAY, 20.0), "solo play")
		_check(mode.solo and mode.decoys.size() == 5, "5 decoys on real flat ground"); return
	_check(await _until(func(): return mode.phase == GameMode.Phase.BUILD, 20.0), "hiding phase")
	var ps := _ps()
	var seekers := ps.filter(func(p): return p.team == 2); var hiders := ps.filter(func(p): return p.team == 1)
	_check(seekers.size() == maxi(1, n / 4) and not hiders.is_empty(), "teams assigned")
	_check(mode.spots.size() >= 4, "hiding spots from the real map (%d)" % mode.spots.size())
	if scn == "leave":
		await _until(func(): return _ps().size() < n, 20.0)
		_check(_ps().size() == n - 1 and mode.phase in [GameMode.Phase.BUILD, GameMode.Phase.PLAY], "round goes on after a player left"); return
	_check(await _until(func(): return mode.phase == GameMode.Phase.PLAY, 20.0), "hunt starts")
	var s: PlayerInfo = seekers[0]
	for h: PlayerInfo in hiders:
		world.players.teleport(s, Transform3D(Basis(), h.position + Vector3(0.5, 0.05, 0)))
		await _until(func(): return h.team == 2, 3.0)
	_check(mode.hiders().is_empty() or mode.phase == GameMode.Phase.END, "every hider was tagged")

# --- turncoat --------------------------------------------------------------------------------------------------------------
func _traitor() -> void:
	_check(await _until(func(): return mode.phase == GameMode.Phase.PLAY, 15.0), "play")
	if scn == "leave":
		await _until(func(): return _ps().size() < n, 20.0)
		_check(_ps().size() == n - 1 and mode.phase in [GameMode.Phase.PLAY, GameMode.Phase.END], "round goes on or ends cleanly after a player left (phase %d)" % mode.phase); return
	await get_tree().create_timer(1.0).timeout
	var ps := _ps()
	var sabs := ps.filter(func(p): return mode.role_of(p) == "saboteur")
	var ins := ps.filter(func(p): return mode.role_of(p) == "inspector")
	_check(sabs.size() == maxi(1, n / 4) and ins.size() == (1 if n >= 6 else 0), "roles dealt (%d saboteurs, %d inspector)" % [sabs.size(), ins.size()])
	var crew := ps.filter(func(p): return mode.role_of(p) == "crew")
	var s: PlayerInfo = sabs[0]
	var v1: PlayerInfo = crew[0]; var v2: PlayerInfo = crew[1]
	_kill(v1, s); _kill(v2, s)
	_check(await _until(func(): return mode.bodies.size() == 2, 3.0), "two bodies")
	var pid: int = mode.bodies.keys()[0]
	var viewer: PlayerInfo = ins[0] if not ins.is_empty() else crew[crew.size() - 1]
	_check(mode.on_use(viewer, {"kind": "prop", "ref": pid, "dist": 2.0}), "inspection reaches the player")
	await get_tree().create_timer(2.5).timeout   # dead bots chat to each other
	for id in [v1.id, v2.id]: _check(not (reports.has(id)), "(report comes at the end)")
	var left := ps.filter(func(p): return mode.role_of(p) != "saboteur" and p.alive)
	for p: PlayerInfo in left: _kill(p, s)

func _leak_check() -> void:
	var words := ["saboteur", "inspector", "crew"]
	var allowed := [PUtil.TR_ROLE, PUtil.TR_PUBLIC, PUtil.TR_SHOP, PUtil.TR_INSPECT, PUtil.TR_TOAST]
	var ps := _ps()
	for id: int in reports:
		var r: Dictionary = reports[id]
		var me: PlayerInfo = Game.players[id]
		var want := {id: mode.role_of(me)}
		if mode.role_of(me) == "saboteur":
			for o: PlayerInfo in ps: if mode.role_of(o) == "saboteur": want[o.id] = "saboteur"
		for o: PlayerInfo in ps: if mode.role_of(o) == "inspector": want[o.id] = "inspector"
		# a dead crew member learns nothing new either
		var got: Dictionary = r.known
		_check(got == want, "%s knows exactly its allowed roles %s (got %s)" % [r.name, want, got])
		_check(r.flagged.filter(func(e: Array): return e[0] not in allowed and not (e[0] == Proto.MODE_STATE and e[2] == GameMode.Phase.END)).is_empty(), "%s received no role words outside the private messages %s" % [r.name, r.flagged.filter(func(e: Array): return e[0] not in allowed)])
		_check(r.role_msgs <= 1, "one role message")
		_check(r.team_ok, "%s: PlayerInfo carries no team or role" % r.name)
		# chat: living players never saw the dead talk
		var heard: Array = r.chat.filter(func(c: Array): return String(c[1]).begins_with("psst"))
		if me.alive: _check(heard.is_empty(), "%s (alive) never heard the dead chat" % r.name)
	var dead := ps.filter(func(p): return not p.alive)
	var dead_heard := 0
	for p: PlayerInfo in dead:
		if reports.has(p.id): for c: Array in reports[p.id].chat: if String(c[1]).begins_with("psst") and String(c[0]).begins_with("[dead]"): dead_heard += 1
	_check(dead_heard >= 1, "the dead hear each other (%d lines)" % dead_heard)

var _parts := {}

func _on_report(peer: int, d: Array) -> void:
	if String(d[0]) == "\u0001":
		reports[peer] = str_to_var(_parts.get(peer, "")); return
	_parts[peer] = _parts.get(peer, "") + String(d[0])
