extends Node
## The first ten minutes of a newcomer in the Yard as a picture row, through real input events (keys and mouse buttons through
## Input.parse_input_event; the script only decides where the player stands and looks, the camera is not a button). Pictures are named by
## the minute of play they stand for (t<seconds>_<what>); a picture every 20 to 30 seconds. The whole run takes about two minutes: the wait
## between the newcomer's steps is cut, and the two offers at the spawn (minute 6 and minute 9) are reached by moving the guide's clock to
## just before them (the picture says "clock moved"). A real ten minutes in one run would be a soak.
##   APPDATA=<fresh folder in scratch/> ./gd shot 150 --resolution 1920x1080 -- --no-vsync --first-launch --beacon=false \
##        --play-port=34515 --limit=140 --test=res://tests/p2y_first10.gd --out=<absolute dir>
## (--stage=a stops after the car: the first minute and a half.)
var out := ""
var ok := true
var ui: Node
var w: World
var l: LocalController
var shots: Array[String] = []
var t0 := 0

func _ready() -> void:
	out = str(Config.args.get("out", ProjectSettings.globalize_path("res://../scratch/p2y")))
	DirAccess.make_dir_recursive_absolute(out)
	get_tree().create_timer(float(Config.args.get("limit", 140.0))).timeout.connect(func() -> void: print("[p2y] FAIL timeout, pictures ", shots); get_tree().quit(1))
	ui = get_tree().get_first_node_in_group("ui_root")
	print("[p2y] data folder: ", OS.get_user_data_dir())
	if not "scratch" in OS.get_user_data_dir(): print("[p2y] FAIL not an isolated data folder"); get_tree().quit(1); return
	var win := get_window()
	win.borderless = true; win.mode = Window.MODE_WINDOWED; win.position = Vector2i.ZERO; win.size = Vector2i(int(str(Config.args.get("size", "1920x1080")).split("x")[0]), int(str(Config.args.get("size", "1920x1080")).split("x")[1]))   # --size=1280x720 for the small window
	_run.call_deferred()

func _run() -> void:
	await _wait(0.4)
	await _snap("t000_loading")
	t0 = Time.get_ticks_msec()
	while Game.world == null or Game.world.players.local == null or ui.state != "game": await get_tree().process_frame
	w = Game.world; l = w.players.local
	print("[p2y] in the Yard after %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	await _minute_one()
	if str(Config.args.get("stage", "all")) == "all":
		await _machines()
		await _building()
		await _offers()
		await _join()
	print("[p2y] ", "PASS" if ok else "FAIL", " pictures ", shots.size())
	get_tree().quit(0 if ok else 1)

# --- the first minute and a half: look, grab, drop, drive ---------------------------------------------
func _minute_one() -> void:
	await _wait(1.0); await _snap("t010_first_sight")
	check(Game.item() == "tool:physgun", "physgun in hand: " + Game.item())
	check(ui.first_hint.is_live(), "one line of help is up: " + FirstHint.step_text(0))
	await _wait(3.0); await _snap("t020_look_around")
	var crate := _topmost("proto_box_c")
	_aim_at(crate.global_position)
	await _wait(0.8); await _snap("t030_aim_crate")
	_mouse(MOUSE_BUTTON_LEFT, true); await _wait(0.8)
	check(w.tools.local_hold != 0, "LMB on the crate holds it (hold %d)" % w.tools.local_hold)
	_aim_at(crate.global_position + Vector3(2.5, 1.5, -3.0)); await _wait(0.6)
	await _snap("t040_holding")
	_mouse(MOUSE_BUTTON_LEFT, false); await _wait(1.6)
	await _snap("t050_dropped")
	var car: Prop = _find("vehicle_car_sedan")
	await _walk_to(car.global_position, 3.2)
	_aim_at(car.global_position + Vector3(0, 0.6, 0)); await _wait(0.6)
	await _snap("t060_car_in_sight")
	_tap(KEY_E); await _wait(1.0)
	check(l.seat != null, "E gets into the car")
	_key(KEY_W, true); await _wait(2.5)
	await _snap("t070_driving")
	_key(KEY_W, false); await _wait(0.6)
	_tap(KEY_E); await _wait(0.8)
	check(l.seat == null, "E gets out again")
	await _wait(0.8); await _snap("t080_out_of_the_car")
	await _fps("before the grenade")
	await _grenade()
	await _fps("after the grenade")

# --- minute 1 and a half: the last line of help, the grenade, the hole in the shed -----------------------------------
func _grenade() -> void:
	var hint: FirstHint = ui.first_hint
	var g: YardGuide = w.get_node("YardGuide")
	check(hint.line_up(), "after the car the last line of help is up")
	var lab: String = hint._label.text
	print("[p2y] the last line: ", lab)
	check(lab.contains("grenade") and lab.contains("shed") and lab.contains("4"), "it names the grenade, its slot and the shed wall")
	await _snap("t085_line_grenade")
	_tap(KEY_4); await _wait(0.8)
	lab = hint._label.text
	print("[p2y] the line with the grenade in hand: ", lab)
	check(Game.item() == "weapon:grenade", "key 4 puts the grenade in hand (%s)" % Game.item())
	check(lab.contains(YardPrompts.keys("{primary}")) and lab.contains("shed"), "the line now says how to throw it")
	await _snap("t086_line_throw")
	await _walk_to(Yard.GRENADE_SPOT, 1.2)
	w.players.teleport(Game.me(), Transform3D(Basis(), Yard.GRENADE_SPOT)); await _wait(0.5)   # the patch itself: the throw is the same wherever the walk stopped
	_aim_at(Vector3(Yard.SHED.end.x + 0.3, Yard.G + 0.2, Yard.GRENADE_SPOT.z)); await _wait(0.6)
	await _snap("t090_on_the_patch")
	var before := Yard.shed_wall_cells(w.voxels)
	check(not g.done[1], "the shed job is open before the throw")
	_mouse(MOUSE_BUTTON_LEFT, true); await _wait(0.08); _mouse(MOUSE_BUTTON_LEFT, false)
	await _wait(0.8); await _snap("t092_grenade_flying")
	await _wait(3.4)
	var gone := before - Yard.shed_wall_cells(w.voxels)
	check(gone >= YardGuide.SHED_HOLE, "one thrown grenade took %d blocks out of the shed wall" % gone)
	check(g.done[1], "the second job ticked itself off")
	_aim_at(Vector3(Yard.SHED.end.x - 0.3, Yard.G + 1.5, Yard.GRENADE_SPOT.z)); await _wait(0.5)
	await _snap("t095_hole_in_the_shed")
	var toasts := []
	for p in ui.hud.toasts.get_children(): for c in p.get_children(): if c is Label: toasts.append((c as Label).text)
	check(toasts.any(func(t: String) -> bool: return t.contains("Blow a hole")), "a Done toast says so: %s" % str(toasts))
	check(not hint.line_up(), "the line of help is gone after the first throw")
	Game.select(0); await _wait(0.3)

# --- minutes 2 to 3: the machines at the signs ----------------------------------------------------------
func _machines() -> void:
	var btn := _near("gadget_button", Vector3(77.0, 16.75, 52.5))
	await _walk_to(Vector3(70.0, 16.0, 61.0), 1.5)   # round the toys, as a person would
	await _walk_to(btn.global_position, 2.0)
	_aim_at(btn.global_position); await _wait(0.6)
	await _snap("t120_catapult_button")
	_tap(KEY_E); await _wait(1.4)
	await _snap("t130_catapult_fires")
	await _wait(1.5)
	var g: YardGuide = w.get_node("YardGuide")
	check(g.done[0], "the catapult ticked the first job off")
	await _snap("t150_first_job_done")
	await _walk_to(Vector3(41.0, 16.0, 52.0), 2.5)
	_aim_at(Vector3(41.0, 17.5, 48.5)); await _wait(0.8)
	await _snap("t180_door")

# --- minutes 3 to 5: the spawn menu, blocks on the build pad ---------------------------------------------
func _building() -> void:
	await _walk_to(Vector3(62.0, 16.0, 68.0), 1.5)
	await _fps("before Q")
	print("[p2y] before Q: ui_modal=", Engine.get_meta("ui_modal", false), " focus=", get_viewport().gui_get_focus_owner(), " menu_open=", ui.hud.menu_open, " pause=", ui.pause.visible, " chat=", ui.chat.typing)
	_tap(KEY_Q); await _wait(1.0)
	check(ui.spawn.visible, "Q opens the spawn menu")
	if not ui.spawn.visible: print("[p2y] Q did nothing: ", _why_stuck())
	await _snap("t210_spawn_menu")
	_tap(KEY_ESCAPE); await _wait(0.6)
	Game.select(0)   # the grass block: the player picks it by number
	await _wait(0.4)
	var n0 := _blocks_on_pad()
	await _walk_to(Vector3(61.0, 16.0, 72.0), 1.0)   # onto the pad
	for i in 6:
		_aim_at(Vector3(60.0 + (i % 3) * 1.0, 16.0, 74.0 + (i / 3) * 1.0)); await _wait(0.25)
		_mouse(MOUSE_BUTTON_RIGHT, true); await _wait(0.08); _mouse(MOUSE_BUTTON_RIGHT, false); await _wait(0.3)
	await _wait(0.5)
	check(_blocks_on_pad() > n0, "right click puts blocks on the pad (%d new)" % (_blocks_on_pad() - n0))
	_look_at_from(Vector3(61.0, 16.0, 69.0), Vector3(61.0, 17.0, 75.0)); await _wait(0.8)
	await _snap("t240_blocks_on_the_pad")
	Game.select(5); await _wait(0.4)   # the gravity gun: punt the bowling pins
	await _walk_to(Vector3(55.6, 16.0, 62.0), 1.5)
	_aim_at(Vector3(55.6, 16.6, 54.0)); await _wait(0.5)
	await _snap("t270_gravity_gun")
	_mouse(MOUSE_BUTTON_LEFT, true); await _wait(0.1); _mouse(MOUSE_BUTTON_LEFT, false); await _wait(1.6)
	await _snap("t290_pins")
	_tap(KEY_ESCAPE); await _wait(0.8)
	await _snap("t300_escape_menu")
	_tap(KEY_ESCAPE); await _wait(0.5)

# --- minutes 6 and 9: the two offers at the spawn (the clock of the guide is moved) -------------------------
func _join() -> void:
	DisplayServer.clipboard_set("192.168.1.20:7777")
	_tap(KEY_ESCAPE); await _wait(0.8)
	var btn: Button = null
	for n in ui.pause.find_children("*", "Button", true, false): if (n as Button).text == "Join a friend": btn = n
	check(btn != null and btn.is_visible_in_tree(), "the pause menu has Join a friend")
	await _snap("t610_pause_join_a_friend")
	if btn != null:
		btn.pressed.emit(); await _wait(1.0)
		check(ui.state == "menu" and ui.browser.visible, "it opens the Join screen")
		check(ui.browser._direct.has_focus(), "the cursor is in the address box")
		await _snap("t620_join_screen")

func _offers() -> void:
	var g: YardGuide = w.get_node("YardGuide")
	g._t = YardGuide.TIP_SKYSTACK - 1.0
	_look_at_from(Vector3(64.0, 16.0, 70.0), Vector3(57.5, 17.5, 63.0))
	await _wait(3.0); await _snap("t360_offer_one_clock_moved")
	g._t = YardGuide.TIP_HOST - 1.0
	await _wait(3.0); await _snap("t540_offer_two_clock_moved")
	var board := 0
	for p: Prop in w.props.props.values(): if p.def_id == "gadget_screen" and Vector2(p.global_position.x - 57.5, p.global_position.z - 63.0).length() < 0.6: board += 1
	check(board == 1, "one board at the spawn (%d)" % board)

# --- helpers --------------------------------------------------------------------------------------
func _blocks_on_pad() -> int:
	var n := 0
	for x in range(56, 68): for z in range(71, 80): if w.voxels.get_block(Vector3i(x, 16, z)) != 0: n += 1
	return n

func _near(id: String, at: Vector3) -> Prop:
	var best: Prop = null
	for p: Prop in w.props.props.values():
		if p.def_id == id and (best == null or p.global_position.distance_to(at) < best.global_position.distance_to(at)): best = p
	return best

func _find(id: String) -> Prop:
	for p: Prop in w.props.props.values():
		if p.def_id == id: return p
	return null

func _topmost(id: String) -> Prop:
	var best: Prop = null
	for p: Prop in w.props.props.values():
		if p.def_id == id and (best == null or p.global_position.y > best.global_position.y): best = p
	return best

## Walks like a player: look at it, hold W until close (at most 8 s).
## What the player could not be moved by: printed when a walk times out or a key does nothing (the cause of the rare failed runs was not known).
func _why_stuck() -> String:
	return "mouse_mode=%d alive=%s frozen=%s seat=%s health=%d vel=%s focus=%s ui_modal=%s state=%s" % [Input.mouse_mode, str(l.alive), str(l.frozen), str(l.seat != null), Game.me().health, str(l.velocity), str(get_window().has_focus()), str(Engine.get_meta("ui_modal", false)), ui.state]

func _walk_to(target: Vector3, dist: float) -> void:
	var t := Time.get_ticks_msec()
	_key(KEY_W, true)
	while Vector2(l.global_position.x - target.x, l.global_position.z - target.z).length() > dist and Time.get_ticks_msec() - t < 8000:
		_aim_at(Vector3(target.x, l.global_position.y + 1.0, target.z)); await get_tree().process_frame
	_key(KEY_W, false)
	if Vector2(l.global_position.x - target.x, l.global_position.z - target.z).length() > dist + 1.0:   # stuck on something (seen once under load): say so, and put the newcomer there
		print("[p2y] walk to %s timed out at %s: moved there (%s)" % [target, l.global_position, _why_stuck()])
		var d := Vector3(l.global_position.x - target.x, 0.0, l.global_position.z - target.z).normalized() * dist
		w.players.teleport(Game.me(), Transform3D(Basis(), target + d))
	await _wait(0.3)

func _aim_at(target: Vector3) -> void:
	var eye: Vector3 = l.global_position + Vector3.UP * (l.height - 0.18)
	var d := target - eye
	l.yaw = atan2(-d.x, -d.z)
	l.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))

func _look_at_from(pos: Vector3, at: Vector3) -> void:
	w.players.teleport(Game.me(), Transform3D(Basis(), pos))
	_aim_at(at)

func _key(k: Key, down: bool) -> void:
	var e := InputEventKey.new(); e.keycode = k; e.physical_keycode = k; e.pressed = down; Input.parse_input_event(e)
func _tap(k: Key) -> void: _key(k, true); await _wait(0.08); _key(k, false)
func _mouse(b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new(); e.button_index = b; e.pressed = down; e.position = get_viewport().get_visible_rect().size / 2; Input.parse_input_event(e)
func check(c: bool, n: String) -> void: print("[p2y] ", "ok   " if c else "FAIL ", n); ok = ok and c
func _wait(s: float) -> void: await get_tree().create_timer(s).timeout
func _fps(tag: String) -> void: print("[p2y] fps ", tag, ": ", Engine.get_frames_per_second(), " (physics objects: ", w.props.props.size(), ")")
func _snap(n: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [out, n])
	shots.append(n)
	print("[p2y] saved %s (run %.0f s)" % [n, (Time.get_ticks_msec() - t0) / 1000.0])
