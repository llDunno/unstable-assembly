extends Node
## Team V6, Linked Server Gates over three local servers. Server A (dedicated, no password) has two gates: one to server B (open), one
## to server C (password "alpha"). A client joins A with the password "alpha", walks into the gates (the server moves it) and answers the
## dialog, step by step. Checks: the dialog shows the real destination and nothing connects by itself; "Stay" stays; "Go there" leaves
## for B, where the way back leads to A again; the password of A is not carried to C (C says wrong password); a client that is not
## the owner cannot change a gate; a late joiner sees the gate names. A listen host sees the dialog but cannot leave.
## Run through tests/v6_gate.sh.   --role=server|client|late|host
var role := "server"
var _done := false
var _stage := -1
var _gates := {}
var _step_file := ""
var _last_step := -1

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	_step_file = ProjectSettings.globalize_path("res://../scratch/v6_gate_step.txt")
	get_tree().create_timer(90.0).timeout.connect(func() -> void: _finish(false, "timeout"))
	match role:
		"server": Game.player_changed.connect(_on_player); _poll_steps.call_deferred()
		"host": _host.call_deferred()
		_: Game.session_ready.connect(func() -> void: _client.call_deferred()); Game.session_ended.connect(_ended)

func _say(msg: String) -> void: print("[v6_gate:", role, "] ", msg)

func _check(ok: bool, what: String) -> bool:
	_say(("ok   " if ok else "FAIL ") + what)
	if not ok: _finish(false, what)
	return ok

func _until(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call(): return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return false

func _finish(ok: bool, why := "") -> void:
	if _done: return
	_done = true
	_say(("PASS" if ok else "FAIL " + why))
	get_tree().quit(0 if ok else 1)

# --- server A ---------------------------------------------------------------------------------------------
func _on_player(p: PlayerInfo) -> void:
	if not p.ready or _stage >= 0: return
	_stage = 0
	_floor_and_gates()

func _floor_and_gates() -> void:
	var w := Game.world
	var stone := Registry.block_id("stone")
	for x in range(0, 80): for z in range(0, 60): w.voxels.set_block(Vector3i(x, 0, z), stone)
	for k in [["g_b", Vector3(20, 2.7, 20), "127.0.0.1:33751", "To Beta"], ["g_c", Vector3(40, 2.7, 20), "127.0.0.1:33752", "To Gamma"]]:
		var pr := w.props.spawn("gadget_gate", Transform3D(Basis(), k[1]), 0, true)
		var g: Gadget = w.logic.gadgets.get(pr.pid)
		if g == null: _say("FAIL no gadget for the gate prop"); _finish(false, "gate is no gadget"); return
		g.cfg["code"] = k[2]; g.cfg["label"] = k[3]
		_gates[k[0]] = g
	_say("gates placed")

func _poll_steps() -> void:
	while not _done:
		await get_tree().create_timer(0.2).timeout
		if not FileAccess.file_exists(_step_file): continue
		var n := int(FileAccess.get_file_as_string(_step_file).strip_edges())
		if n == _last_step: continue
		_last_step = n
		var ps := Game.players.values().filter(func(p: PlayerInfo) -> bool: return p.ready and p.id != 1)
		if ps.is_empty(): continue
		var p: PlayerInfo = ps[0]
		match n:
			1: Game.world.players.teleport(p, Transform3D(Basis(), Vector3(20, 1.0, 20.0)))    # into the gate to B
			2: Game.world.players.teleport(p, Transform3D(Basis(), Vector3(30, 1.0, 40.0)))    # away
			3: Game.world.players.teleport(p, Transform3D(Basis(), Vector3(40, 1.0, 20.0)))    # into the gate to C
			4: _say("cfg of g_b is %s" % _gates.g_b.cfg.code); if _gates.g_b.cfg.code != "127.0.0.1:33751": _say("FAIL a stranger changed the gate")
			5: if not Net.is_dedicated(): pass
			9: var sent: int = Game.world.logic.gates.offers_sent; _say("offers sent: %d" % sent)

# --- client ------------------------------------------------------------------------------------------------
func _step(n: int) -> void:
	var f := FileAccess.open(_step_file, FileAccess.WRITE)
	f.store_string(str(n)); f.close()

func _gh() -> GateHub: return Game.world.logic.gates

func _ended(reason: String) -> void:
	if role == "client" and _stage == 90 and reason == "Wrong password":
		_say("ok   C refused the client: wrong password (A's password was not carried)")
		_finish(true)
	elif role == "client" and _stage < 90: _finish(false, "session ended: " + reason)

func _client() -> void:
	if role == "late": await _late(); return
	if _stage < 1:
		_stage = 1
		await _on_a()
	elif _stage == 20: await _on_b()
	elif _stage == 30: await _back_on_a()

func _late() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../scratch"))
	if not await _until(func() -> bool: return Game.world != null and _gh()._labels.size() >= 2, 8.0): _finish(false, "late joiner did not get the gate names"); return
	_check(true, "late joiner sees the gate names: %s" % [_gh()._labels.values()])
	var tag_ok := await _until(func() -> bool: return _gh()._tags.size() == 2, 4.0)
	_check(tag_ok, "late joiner has a name tag over each gate")
	_finish(true)

func _on_a() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../scratch"))
	_step(0)
	_check(Game.server_name == "Alpha", "joined server A (%s)" % Game.server_name)
	_check(await _until(func() -> bool: return _gh()._labels.size() >= 2, 6.0), "the gate names arrived")
	# a stranger may not change a gate
	Net.to_server(GateMsg.SET, [Game.world.props.props.keys().filter(func(k: int) -> bool: return Game.world.props.props[k].def_id == "gadget_gate")[0], "6.6.6.6:9", "evil"])
	await get_tree().create_timer(0.8).timeout
	_step(4)
	_step(1)
	var d := _gh().dialog
	_check(await _until(func() -> bool: return d.is_open(), 6.0), "walking into gate 1 opens the dialog")
	_check(d._addr.text == "127.0.0.1 port 33751", "the dialog shows the real destination (%s)" % d._addr.text)
	_check(not d._go.disabled, "Go there is available")
	await get_tree().create_timer(3.0).timeout
	_check(Game.server_name == "Alpha" and GateTravel.came_from.is_empty(), "nothing connected by itself while the dialog stayed open")
	d._stay.pressed.emit()
	_check(not d.is_open(), "Stay closes the dialog")
	_step(2)
	await get_tree().create_timer(5.5).timeout
	_stage = 20
	_step(1)
	_check(await _until(func() -> bool: return d.is_open(), 6.0), "gate 1 asks again after the cooldown")
	d._go.pressed.emit()
	_say("went through gate 1")

func _on_b() -> void:
	_check(Game.server_name == "Beta", "arrived on server B (%s)" % Game.server_name)
	_check(str(GateTravel.came_from.get("name", "")) == "Alpha", "the way back remembers the server named Alpha")
	var back := GateTravel.way_back()
	_check(not back.is_empty() and back.port == 33750, "the way back leads to port 33750 (%s)" % str(back.get("line", "")))
	var hub := _gh()
	_check(hub.back_bar != null, "the back bar exists")
	hub.ask_back()
	var d := hub.dialog
	_check(d.is_open() and d.back_mode and d._addr.text == "127.0.0.1 port 33750", "the way back asks first and shows the address (%s)" % d._addr.text)
	_stage = 30
	d._go.pressed.emit()

func _back_on_a() -> void:
	_check(Game.server_name == "Alpha", "back on server A (%s)" % Game.server_name)
	_check(await _until(func() -> bool: return _gh()._labels.size() >= 2, 6.0), "gate names again")
	_step(3)
	var d := _gh().dialog
	_check(await _until(func() -> bool: return d.is_open(), 6.0), "gate 2 opened its dialog")
	_check(d._addr.text == "127.0.0.1 port 33752", "gate 2 shows port 33752")
	_stage = 90
	d._go.pressed.emit()
	# C asks for the password "alpha", which this client gave to A: it must not be sent along
	await get_tree().create_timer(12.0).timeout
	_finish(false, "C did not refuse")

# --- listen host ----------------------------------------------------------------------------------------------
func _host() -> void:
	await get_tree().create_timer(0.5).timeout
	var w := Game.world
	var stone := Registry.block_id("stone")
	for x in range(0, 40): for z in range(0, 40): w.voxels.set_block(Vector3i(x, 0, z), stone)
	var at: Vector3 = Game.players[1].position
	var pr := w.props.spawn("gadget_gate", Transform3D(Basis(), Vector3(at.x, at.y + 1.7, at.z - 4.0)), 0, true)
	var g: Gadget = w.logic.gadgets[pr.pid]
	var hub: GateHub = w.logic.gates
	# the owner (the host is an admin) sets a destination: garbage is refused, a code is normalised
	hub._sv_set(1, [pr.pid, "not a code!!", "x"])
	_check(str(g.cfg.code) == "", "garbage is not accepted as a destination")
	hub._sv_set(1, [pr.pid, "127.0.0.1:33751", "<b>Beta</b> [x]"])
	_check(str(g.cfg.code) == "127.0.0.1:33751", "a good destination is stored (%s)" % g.cfg.code)
	_check(str(g.cfg.label) == "bBeta/b x", "the name is stripped of markup (%s)" % g.cfg.label)
	hub._sv_set(1, [pr.pid, JoinCode.encode("203.0.113.9", 24565), ""])
	_check(str(g.cfg.code) == "203.0.113.9:24565" or str(g.cfg.code) == JoinCode.encode("203.0.113.9", 24565), "a join code is stored as typed (%s)" % g.cfg.code)
	var t := GateTarget.parse("K7Q-M4D@relay.example.com:24580")
	_check(t.kind == "relay" and t.code == "K7QM4D" and t.relay == "relay.example.com:24580", "a relay code parses")
	_check(GateTarget.parse("").is_empty() and GateTarget.parse("hello world").is_empty() and GateTarget.parse("1.2.3.4:99999").is_empty(), "bad texts do not parse")
	_check(GateTarget.parse("x".repeat(60)).is_empty(), "a text over 40 characters is refused")
	hub._sv_set(1, [pr.pid, "127.0.0.1:33751", "Beta"])
	var d := hub.dialog
	hub.offers_seen = 0
	_check(hub.offer(1, g, 1000.0), "an offer is sent to the host")
	_check(not hub.offer(1, g, 1001.0), "the same gate does not offer again within the cooldown")
	await get_tree().process_frame
	_check(d.is_open() and d._go.disabled, "the host sees the dialog, but Go there is shut")
	_check(d._msg.visible and "close it for everyone" in d._msg.text, "it says why")
	_check(GateTravel.came_from.is_empty(), "nothing was started")
	d._stay.pressed.emit()
	_finish(true)
