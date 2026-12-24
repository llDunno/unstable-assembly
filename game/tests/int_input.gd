extends Node
## The path of a real person: main menu, Play, then keyboard and mouse events (no bot hook).
##   ./gd shot 60 -- --no-save --test=res://tests/int_input.gd      (needs a window, so not headless)
var ok := true

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): print("[int] FAIL timeout"); get_tree().quit(1))
	await _wait(2.5)
	var play := _button(get_tree().root, "Play")
	_check(play != null and play.is_visible_in_tree(), "menu shows a Play button")
	if play: play.pressed.emit()
	for i in 40:
		await _wait(0.25)
		if Game.world and Game.world.players.local: break
	await _wait(2.0)
	var l := Game.world.players.local if Game.world else null
	_check(l != null, "Play puts the player into a world: " + Game.map_id)
	if l == null: _done(); return
	_check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "mouse is captured while playing")
	var a: Vector3 = l.global_position
	_key(KEY_W, true); await _wait(1.0); _key(KEY_W, false)
	_check(Vector2(l.global_position.x - a.x, l.global_position.z - a.z).length() > 2.0, "W walks (%.1f m)" % a.distance_to(l.global_position))
	await _wait(0.4)
	var y: float = l.global_position.y; var top := y
	_key(KEY_SPACE, true)
	for i in 30: await get_tree().physics_frame; top = maxf(top, l.global_position.y)
	_key(KEY_SPACE, false)
	_check(top - y > 0.7, "Space jumps (%.2f m)" % (top - y))
	var look: Vector3 = Game.world.players.local_aim().dir
	var m := InputEventMouseMotion.new(); m.relative = Vector2(200, 0); m.screen_relative = m.relative; Input.parse_input_event(m); await _wait(0.2)
	_check(look.angle_to(Game.world.players.local_aim().dir) > 0.1, "mouse turns the view")
	m = InputEventMouseMotion.new(); m.relative = Vector2(0, 420); m.screen_relative = m.relative; Input.parse_input_event(m); await _wait(0.3)
	_tap(KEY_1); await _wait(0.3)
	var v := Game.world.voxels; var hit: Dictionary = Game.world.players.local_aim().hit
	_check(hit.get("kind", "") == "block", "looking at the ground")
	if hit.get("kind", "") == "block":
		var cell: Vector3i = hit.cell
		_mouse(MOUSE_BUTTON_LEFT, true); await _wait(0.08); _mouse(MOUSE_BUTTON_LEFT, false); await _wait(0.4)
		_check(v.get_block(cell) == 0, "left click breaks the block")
	_tap(KEY_5); await _wait(0.3); _check(Game.item() == Game.hotbar[4] and Game.selected == 4, "5 selects the physgun slot: " + Game.item())
	_wheel(MOUSE_BUTTON_WHEEL_DOWN); await _wait(0.2); _check(Game.selected == 5, "wheel changes the slot")
	_tap(KEY_Q); await _wait(0.6); _check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Q opens the spawn menu and frees the mouse"); await _snap("spawnmenu")
	_tap(KEY_Q); await _wait(0.5); _check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "Q closes it again")
	_tap(KEY_C); await _wait(0.6); _check(l.is_third(), "C switches to third person"); await _snap("third"); _tap(KEY_C)
	_tap(KEY_V); await _wait(0.4); _key(KEY_SPACE, true); y = l.global_position.y; await _wait(0.8); _key(KEY_SPACE, false)
	_check(l.global_position.y - y > 3.0, "V flies up with Space (%.1f m)" % (l.global_position.y - y)); _tap(KEY_V)
	_tap(KEY_T); await _wait(0.3); _check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "T opens chat"); _tap(KEY_ESCAPE); await _wait(0.4)
	_tap(KEY_ESCAPE); await _wait(0.4); _check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Esc opens the pause menu"); await _snap("pause")
	_tap(KEY_ESCAPE); await _wait(0.4); _check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "Esc resumes")
	Game.leave(); await _wait(1.0); play = _button(get_tree().root, "Play")
	_check(play != null and play.is_visible_in_tree() and Game.world == null, "leaving returns to the menu"); await _snap("menu")
	_done()

func _button(n: Node, text: String) -> Button:
	if n is Button and n.text.strip_edges().to_lower() == text.to_lower(): return n
	for c in n.get_children():
		var b := _button(c, text)
		if b: return b
	return null
func _key(k: Key, down: bool) -> void:
	var e := InputEventKey.new(); e.keycode = k; e.physical_keycode = k; e.pressed = down; Input.parse_input_event(e)
func _tap(k: Key) -> void: _key(k, true); await _wait(0.06); _key(k, false)
func _mouse(b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new(); e.button_index = b; e.pressed = down; e.position = get_viewport().get_visible_rect().size / 2; Input.parse_input_event(e)
func _wheel(b: MouseButton) -> void: _mouse(b, true); _mouse(b, false)
func _check(c: bool, n: String) -> void: print("[int] ", "ok   " if c else "FAIL ", n); ok = ok and c
func _done() -> void: print("[int] ", "PASS" if ok else "FAIL"); get_tree().quit(0 if ok else 1)
func _wait(s: float) -> void: await get_tree().create_timer(s).timeout
func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shots/input_%s.png" % n)
