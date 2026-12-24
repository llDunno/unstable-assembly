extends Node
## P3 robot league over the network: a dedicated server in Robot League mode, a client that enters a machine (the server builds it in the
## client's bay and takes it in), watches the fights from the tiers, and a late joiner that sees the bracket. Run through tests/p3_net_robots.sh.
var role := "server"
var _done := false
var _checks := 0
var _client_peer := 0
var _late_peer := 0
var _end_seen := false
var _end_title := ""

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(85.0).timeout.connect(func(): _finish(false, "timeout"))
	if role == "server":
		Game.player_changed.connect(_on_player)
		Game.player_removed.connect(_on_removed)
	else:
		Game.session_ready.connect(func(): _client.call_deferred())
		Game.session_ended.connect(func(r: String): if role == "client": _finish(true, "server closed (%s)" % r) else: _finish(false, "session ended: " + r))

func _process(_dt: float) -> void:
	if role == "server" and Game.world != null and Game.world.mode != null and Game.world.mode.phase == GameMode.Phase.END: _end_seen = true

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func _until(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call(): return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return false

func _check(ok: bool, what: String) -> bool:
	_checks += 1
	print("[p3_net_robots:", role, "] ", "ok   " if ok else "FAIL ", what)
	if not ok: _finish(false, what)
	return ok

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	print("[p3_net_robots:", role, "] ", "PASS" if ok else "FAIL", " ", why, " (", _checks, " checks)")
	get_tree().quit(0 if ok else 1)

func _robots() -> Dictionary: return Game.mode_state.get("robots", {})

func _on_player(p: PlayerInfo) -> void:
	if not p.ready or not p.alive: return
	var w := Game.world
	if p.name.begins_with("RLate"): _late_peer = p.id; return
	if _client_peer != 0: return
	_client_peer = p.id
	var mode := w.mode as RobotLeague
	while mode.phase != GameMode.Phase.BUILD: await wait(0.2)
	var bp := RobotExamples.blueprint("dodger", RobotArena.CX, RobotArena.CZ)
	var res := Blueprint.paste(w, bp, 0, Vector3(RobotArena.bay_x0(int(p.meta.bay)) + 6.0, RobotArena.G + 0.02, RobotArena.BAY_Z0 + 5.0), 0.0, false)
	for pid in res.pids: w.props.give_to(w.props.get_prop(pid), p.id)
	var r := mode.submit(p)
	print("[p3_net_robots] server entered the client's machine: ", r.ok, " ", mode.entry_of(p.id).get("summary", r.problems))

func _on_removed(p: PlayerInfo) -> void:
	if p.id == _late_peer:
		var mode := Game.world.mode as RobotLeague
		print("[p3_net_robots] server: late joiner left in phase ", mode.phase, " sub ", mode.sub)
		while not _end_seen: await wait(0.3)
		await wait(0.5)
		_finish(mode.entries.size() == 4, "late joiner left; %d entries, %d pools" % [mode.entries.size(), mode.pools.size()])

func _client() -> void:
	var w := Game.world
	var lm := w.logic
	Game.mode_state_changed.connect(func(st: Dictionary): if int(st.get("phase", 0)) == GameMode.Phase.END: _end_title = str((st.get("result", {}) as Dictionary).get("title", "")))
	if not await _until(func(): return Game.mode_state.get("mode", "") == "robots", 10.0):
		_check(false, "mode state never arrived"); return
	if role == "late":
		_check(await _until(func(): return not (_robots().get("pools", []) as Array).is_empty(), 25.0), "the late joiner is told the brackets")
		_check((_robots().get("entries", {}) as Dictionary).size() == 4, "with four entries (%d)" % (_robots().get("entries", {}) as Dictionary).size())
		var hud := false
		for c in w.get_children(): if c is RobotHud: hud = true
		_check(hud, "and has the league board")
		await wait(0.5)
		_finish(true, "late join sees the league"); return
	var hud := false
	var panel := false
	for c in w.get_children():
		if c is RobotHud: hud = true
		if c is RobotPanel: panel = true
	_check(hud and panel, "the league board and the garage panel exist on the client")
	_check(await _until(func(): return int(Game.mode_state.get("phase", 0)) == GameMode.Phase.BUILD, 20.0), "the build phase starts")
	var bays := [0]
	_check(await _until(func():
		bays[0] = 0
		for pid: int in lm.arcade.pics: if (lm.arcade.pics[pid] as PixelBuffer).drawn: bays[0] += 1
		return bays[0] >= 8, 8.0), "the eight bay terminals show their status as pictures (%d)" % bays[0])
	# polish wave 8: the state names every player's garage and who has a robot in (the garage mark of the HUD reads both)
	_check(Net.my_id() != 0 and (_robots().get("bays", {}) as Dictionary).has(Net.my_id()), "the state names my own garage: %s" % [_robots().get("bays", {})])
	_check(await _until(func(): return (_robots().get("entries", {}) as Dictionary).size() >= 1, 40.0), "the entry arrives in the league state")
	_check(await _until(func(): return Net.my_id() in (_robots().get("owners", []) as Array), 5.0), "and says my robot is entered: %s" % [_robots().get("owners", [])])
	var entry: Array = (_robots().entries as Dictionary).values()[0]
	_check(str(entry[0]).contains("RClient") or str(entry[2]).contains("RClient"), "it is the client's machine: %s" % [entry])
	_check(await _until(func(): return str(_robots().get("sub", "")) == "fight", 50.0), "a fight starts")
	print("[p3_net_robots:client] fight seen")
	var wheels := 0
	for pr: Prop in w.props.props.values(): if pr.def_id == "gadget_wheel": wheels += 1
	_check(wheels >= 4, "the two robots are on the client's screen as props (%d wheels)" % wheels)
	_check((_robots().get("pools", []) as Array).size() >= 1, "a bracket is on the board (%d pool)" % (_robots().get("pools", []) as Array).size())
	_check(await _until(func(): return _end_title != "", 60.0), "the tournament ends")
	_check(_end_title.begins_with("Champions"), "with champions named: %s" % _end_title)
	await get_tree().create_timer(25.0).timeout
	_finish(true, "client done")
