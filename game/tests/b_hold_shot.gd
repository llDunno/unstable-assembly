extends Node
## Contact sheet of a held prop following a quick turn of the view, 24 consecutive frames at 60 fps (fixed time step):
##   ./gd shot 90 --fixed-fps 60 -- --host --map=meadow --port=P --no-save --test=res://tests/b_hold_shot.gd --sheet=<file.png> [--def=<prop>]
## Works on any build of the game (only public behaviour is used), so the same sheet can be made before and after a change.
const COLS := 6
const FRAMES := 24
var w: World
var l: LocalController

func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func(): print("[holdshot] FAIL timeout"); get_tree().quit(1))
	await get_tree().create_timer(5.0).timeout
	w = Game.world; l = w.players.local
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for i in 9: Game.set_slot(i, "")
	Game.set_slot(0, "tool:physgun"); Game.select(0)
	var pos := l.global_position + Vector3(0, 1.6, -4)
	var prop := w.props.spawn(str(Config.args.get("def", "proto_box_c")), Transform3D(Basis(), pos), 1, true)
	await get_tree().create_timer(1.0).timeout
	var d := (prop.global_position - l.eye_pos()).normalized()
	var yaw0 := atan2(-d.x, -d.z)
	l.yaw = yaw0; l.pitch = asin(d.y)
	await get_tree().create_timer(0.5).timeout
	_mouse(true)
	await get_tree().create_timer(1.5).timeout
	var frames: Array = []
	for i in FRAMES:
		var t := i / 60.0
		l.yaw = yaw0 + deg_to_rad(55.0) * smoothstep(0.0, 0.25, t - 0.1)
		await RenderingServer.frame_post_draw
		frames.append(_grab())
	_mouse(false)
	var rows := ceili(float(FRAMES) / COLS)
	var sheet := Image.create(320 * COLS, 200 * rows, false, Image.FORMAT_RGB8)
	for i in frames.size(): sheet.blit_rect(frames[i], Rect2i(0, 0, 320, 200), Vector2i((i % COLS) * 320, (i / COLS) * 200))
	var path := str(Config.args.get("sheet", "res://../shots/hold.png"))
	DirAccess.make_dir_recursive_absolute(path.get_base_dir() if not path.begins_with("res://") else ProjectSettings.globalize_path(path).get_base_dir())
	sheet.save_png(path)
	print("[holdshot] PASS ", path)
	get_tree().quit(0)

func _mouse(down: bool) -> void:
	var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = down; e.position = get_viewport().get_visible_rect().size / 2
	Input.parse_input_event(e)

func _grab() -> Image:
	var img := get_viewport().get_texture().get_image()
	var s := img.get_size()
	var c := img.get_region(Rect2i(int(s.x * 0.2), int(s.y * 0.2), int(s.x * 0.6), int(s.y * 0.5)))
	c.resize(320, 200, Image.INTERPOLATE_BILINEAR)
	return c
