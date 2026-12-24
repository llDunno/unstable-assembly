extends Node
## Tool feedback with real input events: every click of every tool must be answered within the frame of the click.
## Windowed (invisible desktop), listen server, contact sheets of the 12 frames after each click at 60 fps:
##   ./gd shot 150 --fixed-fps 60 -- --host --map=meadow --port=P --no-save --test=res://tests/b_feel.gd --out=<folder>
## Add --lag=60 to also measure, with the server answering 60 ms late, that the client answered first (needs --host off,
## see b_feel.sh). Prints one line per case: outcome, frames until the first reaction, parts that moved.
const COLS := 4
const FRAMES := 12
var out := ""
var ok := true
var w: World
var l: LocalController
var _tool_frames: Array = []

func _ready() -> void:
	out = str(Config.args.get("out", ProjectSettings.globalize_path("res://").path_join("../deliver/feel")))
	DirAccess.make_dir_recursive_absolute(out)
	get_tree().create_timer(140.0).timeout.connect(func(): print("[feel] FAIL timeout"); get_tree().quit(1))
	await _wait(5.0)
	w = Game.world; l = w.players.local
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for i in 9: Game.set_slot(i, "")
	for i in Registry.TOOLS.keys().size(): Game.set_slot(i, "tool:" + str(Registry.TOOLS.keys()[i]))
	await _cases()
	print("[feel] ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _slot(tool: String) -> void:
	Game.select(Game.hotbar.find("tool:" + tool)); await _wait(0.5)

func _clear() -> void:
	for p: Prop in w.props.props.values(): w.props.remove(p.pid)
	w.constraints.clear_all() if w.constraints.has_method("clear_all") else null

func _aim_at(pt: Vector3) -> void:
	var d := (pt - l.eye_pos()).normalized()
	l.yaw = atan2(-d.x, -d.z); l.pitch = asin(d.y)

func _front(dist: float, side := 0.0, up := 0.0) -> Vector3:
	var f := Vector3(0, 0, -1)
	return l.global_position + Vector3(side, 1.0 + up, -dist)

func _spawn(def: String, pos: Vector3, owner := 1) -> Prop:
	var p := w.props.spawn(def, Transform3D(Basis(), pos), owner)
	return p

func _mouse(b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new(); e.button_index = b; e.pressed = down; e.position = get_viewport().get_visible_rect().size / 2
	Input.parse_input_event(e)

func _key(k: Key, down: bool) -> void:
	var e := InputEventKey.new(); e.keycode = k; e.physical_keycode = k; e.pressed = down; Input.parse_input_event(e)

## The gun's moving parts, as a number that changes when the gun reacts.
func _gun_state() -> float:
	var v := w.tools.current_view()
	if Game.item() == "tool:wire" and is_instance_valid(w.tools.feedback._wire_view): v = w.tools.feedback._wire_view
	if v == null or v.gun == null or v.gun.tool_anim == null: return 0.0
	var a: ToolGunAnim = v.gun.tool_anim
	return a._trig + a._claw + a.glow + a._screen + v.gun._kick

func _grab() -> Image:
	var img := get_viewport().get_texture().get_image()
	var s := img.get_size()
	var r := Rect2i(int(s.x * 0.28), int(s.y * 0.25), int(s.x * 0.72), int(s.y * 0.75))
	var c := img.get_region(r)
	c.resize(480, 360, Image.INTERPOLATE_BILINEAR)
	return c

func _sheet(name: String, frames: Array) -> void:
	var rows := ceili(float(frames.size()) / COLS)
	var sheet := Image.create(480 * COLS, 360 * rows, false, Image.FORMAT_RGB8)
	for i in frames.size():
		sheet.blit_rect(frames[i], Rect2i(0, 0, 480, 360), Vector2i((i % COLS) * 480, (i / COLS) * 360))
	sheet.save_png(out.path_join(name + ".png"))

## Click (press, hold `hold` frames, release) and capture FRAMES frames; frame 0 is before the click.
func _case(name: String, button: int, key := KEY_NONE, hold := 4) -> Dictionary:
	var frames: Array = []
	await RenderingServer.frame_post_draw
	frames.append(_grab())
	var s0 := _gun_state()
	var f0 := Engine.get_process_frames()
	if key != KEY_NONE: _key(key, true)
	else: _mouse(button, true)
	var moved_frame := -1
	var f_in := Engine.get_process_frames()
	if absf(_gun_state() - s0) > 0.01: moved_frame = 0
	for i in range(1, FRAMES):
		await RenderingServer.frame_post_draw
		frames.append(_grab())
		if i == hold:
			if key != KEY_NONE: _key(key, false)
			else: _mouse(button, false)
		if moved_frame < 0 and absf(_gun_state() - s0) > 0.01: moved_frame = i
	var o: int = w.tools.feedback.clicked
	_sheet(name, frames)
	var answered := (w.tools.handler.input_frame if not name.begins_with("wire") else w.tools.feedback.wire_frame) - f0   # 0 = in the frame of the click, 1 = in the first frame after it
	print("[feel] %-22s outcome %-8s answered from the input event in frame +%d, gun first moved in frame +%d" % [name, ToolFeedback.Outcome.keys()[o] if o >= 0 else "none", answered, moved_frame])
	if answered < 0 or answered > 1 or moved_frame < 0 or moved_frame > 1:
		print("[feel] FAIL ", name, ": no answer within a frame"); ok = false
	return {"outcome": o, "frames": moved_frame}

func _expect(name: String, r: Dictionary, outcome: int) -> void:
	if r.outcome != outcome:
		print("[feel] FAIL ", name, ": expected ", ToolFeedback.Outcome.keys()[outcome], " got ", r.outcome); ok = false

func _cases() -> void:
	var O := ToolFeedback.Outcome
	var me := Game.me()
	me.admin = false
	# --- physgun
	await _slot("physgun")
	_clear()
	var box := _spawn("proto_box_a", _front(4.0))
	await _wait(1.0)
	_aim_at(box.global_position); await _wait(0.4)
	_expect("physgun_hit", await _case("physgun_hit", MOUSE_BUTTON_LEFT, KEY_NONE, 8), O.HIT)
	await _wait(0.5)
	_aim_at(l.global_position + Vector3(0, 40, -3)); await _wait(0.4)
	_expect("physgun_none", await _case("physgun_none", MOUSE_BUTTON_LEFT, KEY_NONE, 8), O.NONE)
	_expect("physgun_rmb_none", await _case("physgun_rmb_none", MOUSE_BUTTON_RIGHT), O.NONE)
	_expect("physgun_reload_none", await _case("physgun_reload_none", 0, KEY_R), O.NONE)
	_clear()
	var other := _spawn("proto_box_a", _front(4.0), 77)
	await _wait(1.0)
	_aim_at(other.global_position); await _wait(0.4)
	_expect("physgun_denied", await _case("physgun_denied", MOUSE_BUTTON_LEFT), O.DENIED)
	# --- gravity gun
	await _slot("gravgun")
	_clear()
	var far := w.props.spawn("proto_box_a", Transform3D(Basis(), _front(22.0)), 1, true)
	await _wait(1.0)
	_aim_at(far.global_position); await _wait(0.4)
	_expect("gravgun_far", await _case("gravgun_far", MOUSE_BUTTON_RIGHT), O.FAR)
	_clear()
	var near := _spawn("proto_barrel_a", _front(4.0))
	await _wait(1.0)
	_aim_at(near.global_position); await _wait(0.4)
	_expect("gravgun_pickup", await _case("gravgun_pickup", MOUSE_BUTTON_RIGHT), O.HIT)
	await _wait(1.5)
	_expect("gravgun_punt", await _case("gravgun_punt", MOUSE_BUTTON_LEFT), O.HIT)
	await _wait(0.8)
	# --- the link tools: first click waits, second works
	for t in ["weld", "rope", "axis"]:
		await _slot(t)
		_clear()
		var a := _spawn("proto_box_a", _front(5.0, -1.5))
		var b := _spawn("proto_box_a", _front(5.0, 1.5))
		await _wait(1.0)
		_aim_at(a.global_position); await _wait(0.3)
		_expect(t + "_first", await _case(t + "_first", MOUSE_BUTTON_LEFT), O.WAIT)
		_aim_at(b.global_position.lerp(a.global_position, 0.0) + Vector3(0.5, 0.6, 0)); await _wait(0.3)
		_aim_at(b.global_position); await _wait(0.3)
		_expect(t + "_second", await _case(t + "_second", MOUSE_BUTTON_LEFT), O.HIT)
		_aim_at(l.global_position + Vector3(0, 40, -3)); await _wait(0.3)
		_expect(t + "_none", await _case(t + "_none", MOUSE_BUTTON_LEFT), O.NONE)
	# --- the rest
	for t in ["thruster", "remover", "paint"]:
		await _slot(t)
		_clear()
		var p := _spawn("proto_box_a", _front(4.0))
		await _wait(1.0)
		_aim_at(p.global_position); await _wait(0.4)
		_expect(t + "_hit", await _case(t + "_hit", MOUSE_BUTTON_LEFT), O.HIT)
		_aim_at(l.global_position + Vector3(0, 40, -3)); await _wait(0.4)
		_expect(t + "_none", await _case(t + "_none", MOUSE_BUTTON_LEFT), O.NONE)
	# --- wire: a gadget gives the first port pick, a second gadget the second
	await _slot("wire")
	_clear()
	var g1 := _spawn("gadget_button", _front(4.0, -1.0))
	var g2 := _spawn("gadget_lamp", _front(4.0, 1.0))
	await _wait(1.0)
	_aim_at(l.global_position + Vector3(0, 40, -3)); await _wait(0.4)
	_expect("wire_none", await _case("wire_none", MOUSE_BUTTON_LEFT), O.NONE)
	_aim_at(g1.global_position); await _wait(0.4)
	_expect("wire_first", await _case("wire_first", MOUSE_BUTTON_LEFT), O.WAIT)
	_aim_at(g2.global_position); await _wait(0.4)
	_expect("wire_second", await _case("wire_second", MOUSE_BUTTON_LEFT), O.HIT)
