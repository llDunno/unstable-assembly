extends Node
## Team V5 test client for the real-network suites (tests/v5_net.sh). Joins a server, plays a little of the mode it finds and prints "[v5c] OK ..." once what
## --expect says has been seen (comma list): ghosts:N (Time Loop recordings received), tlstate, note:build, note:name, reveal, stage (blocks visible on the Telephone stage),
## heist:build, heist:attack, end (the round is over). --act=skip|clear votes in Time Loop once; --play=tele builds three blocks and answers the names;
## --stay keeps the process running after OK. Quits 1 after --limit seconds.
var _expect: Array = []
var _done := false
var _acted := false
var _t := 0.0
var _built_step := -1
var _named_step := -1
var _seen_reveal := false
var _stage_blocks := false
var _saw_end := false
var _play_since := -1.0

func _ready() -> void:
	_expect = str(Config.args.get("expect", "")).split(",", false)
	get_tree().create_timer(float(Config.args.get("limit", 60))).timeout.connect(func(): _finish(false, "timeout, saw " + str(_seen())))

func _mode() -> GameMode: return Game.world.mode if Game.world != null else null

func _seen() -> Dictionary:
	var m := _mode()
	var d := {"mode": Game.mode_id, "phase": Game.mode_state.get("phase", -1), "team": Game.me().team if Game.me() != null else -1}
	if m is TimeLoopMode: d.merge({"ghosts": (m as TimeLoopMode).client_rows.size(), "loop": (m as TimeLoopMode).cs.get("loop", 0), "room": (m as TimeLoopMode).cs.get("room", -1)})
	if m is TelephoneMode: d.merge({"note": (m as TelephoneMode).note.get("kind", ""), "stage": (m as TelephoneMode).cs.get("stage", ""), "blocks": _stage_blocks})
	if m is HeistMode: d.merge({"stage": (m as HeistMode).cs.get("stage", ""), "attackers": (m as HeistMode).cs.get("attackers", 0)})
	return d

func _finish(ok: bool, what: String) -> void:
	if _done: return
	_done = true
	print("[v5c] ", "OK " if ok else "FAIL ", what)
	if ok and Config.args.has("stay"): return
	get_tree().quit(0 if ok else 1)

func _check(token: String) -> bool:
	var m := _mode()
	var kind := token.get_slice(":", 0)
	var arg := token.get_slice(":", 1)
	match kind:
		"ghosts": return m is TimeLoopMode and (m as TimeLoopMode).client_rows.size() >= int(arg)
		"tlstate": return m is TimeLoopMode and not (m as TimeLoopMode).cs.is_empty()
		"note": return m is TelephoneMode and str((m as TelephoneMode).note.get("kind", "")) == arg
		"reveal": return _seen_reveal
		"stage": return _stage_blocks
		"heist": return m is HeistMode and str((m as HeistMode).cs.get("stage", "")) == arg
		"end": return _saw_end
	return false

func _physics_process(dt: float) -> void:
	_t += dt
	if Game.world == null or Game.me() == null or _done: return
	var m := _mode()
	var phase := int(Game.mode_state.get("phase", 0))
	if phase == GameMode.Phase.END: _saw_end = true
	if phase == GameMode.Phase.PLAY and _play_since < 0.0: _play_since = _t
	if m is TimeLoopMode and Config.args.has("act") and not _acted and not (m as TimeLoopMode).cs.is_empty() and phase == GameMode.Phase.PLAY and _t - _play_since > 2.5:
		_acted = true
		(m as TimeLoopMode).ask(str(Config.args.act))
	if m is TelephoneMode: _tele(m as TelephoneMode)
	var all := true
	for tok: String in _expect:
		if not _check(tok): all = false
	if all and not _expect.is_empty(): _finish(true, "saw " + str(_seen()))
	elif int(_t * 10) % 100 == 0: print("[v5c] t=", int(_t), " ", _seen())

func _tele(m: TelephoneMode) -> void:
	var s := m.cs
	if s.is_empty(): return
	if str(s.get("stage", "")) == "reveal":
		_seen_reveal = true
		var o := TeleLayout.stage_min()
		for z in range(o.z, o.z + 16):
			for x in range(o.x, o.x + 16):
				if Game.world.voxels.get_block(Vector3i(x, 5, z)) != 0: _stage_blocks = true
		return
	if not Config.args.has("play"): return
	var kind := str(m.note.get("kind", ""))
	var step := int(m.note.get("step", -1))
	if kind == "build" and _built_step != step and str(s.stage) == "build":
		_built_step = step
		var plot := (s.order as Array).find(Game.me().id)
		if plot < 0: return
		var c := TeleLayout.plot_center(plot)
		for k in 3: Game.world.voxels.request_block(Vector3i(int(c.x) - 1 + k, 5, int(c.z)), Registry.block_id("planks"))
		get_tree().create_timer(1.2).timeout.connect(func(): m.client_done())
	elif kind == "name" and _named_step != step and not bool(m.note.get("done", false)):
		_named_step = step
		get_tree().create_timer(0.4).timeout.connect(func(): m.client_submit("a sail boat %d" % Game.me().id, -1))
