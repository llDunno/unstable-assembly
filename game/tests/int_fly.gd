extends Node
## Leaving fly mode in the air must feel natural: no hovering, no pull-backs. Windowed, real key events:
##   ./gd shot 45 -- --host --map=meadow --no-save --port=P --test=res://tests/int_fly.gd
var ok := true
func _ready() -> void:
	get_tree().create_timer(40.0).timeout.connect(func(): print("[fly] FAIL timeout"); get_tree().quit(1))
	await _wait(5.0)
	var l := Game.world.players.local
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for case in ["still", "moving"]:
		_tap(KEY_V); await _wait(0.3)
		_key(KEY_SPACE, true); await _wait(1.6); _key(KEY_SPACE, false)
		if case == "moving": _key(KEY_W, true); await _wait(0.6)
		else: await _wait(0.8)
		var top: float = l.global_position.y; var v0: Vector3 = l.velocity
		_tap(KEY_V); var log := []; var x0: Vector3 = l.global_position
		if case == "moving": _key(KEY_W, false)
		for i in 12:
			await _wait(0.1); log.append(snappedf(l.global_position.y - top, 0.01))
		print("[fly] %s: start speed %.1f, noclip now %s, height change every 0.1 s: %s, drifted %.1f m" % [case, v0.length(), l.noclip, log, Vector2(l.global_position.x - x0.x, l.global_position.z - x0.z).length()])
		var stuck := false
		for i in range(3, log.size()): if log[i] > -20.0 and absf(log[i] - log[i - 1]) < 0.02 and not l.is_on_floor(): stuck = true
		if stuck or log[5] > -1.0: ok = false; print("[fly] FAIL %s: hangs in the air" % case)
		await _wait(3.0)
	print("[fly] ", "PASS" if ok else "FAIL"); get_tree().quit(0 if ok else 1)
func _key(k: Key, d: bool) -> void:
	var e := InputEventKey.new(); e.keycode = k; e.physical_keycode = k; e.pressed = d; Input.parse_input_event(e)
func _tap(k: Key) -> void: _key(k, true); await _wait(0.06); _key(k, false)
func _wait(s: float) -> void: await get_tree().create_timer(s).timeout
