extends Node
## Team P2 tool, wave 4: pictures of the tools in hand. Works on the build before the change too (only public behaviour is used), so the same picture is
## made before and after:
##   ./gd shot 150 --resolution 1920x1080 -- --no-vsync --no-save --seed=4242 --name=Player100 --host --map=yard --mode=sandbox --port=P \
##        --test=res://tests/pl2_tool_shots.gd --out=<absolute dir> --pl2-prefix=after --pl2=hold,third,others,strain,cool,nothing,ghost
## Scenes: hold (physgun and gravity gun holding a box, at three fields of view), third (own body in third person holding), others (a second player holds a box: the
## beam leaves his tool), strain (the held box is pressed against a wall), cool (just after a punt), nothing (a click at the sky), ghost (a prop ghost: placeable,
## out of reach, nothing to put it on), spawn (frames after a spawn click).
var w: World
var l: LocalController
var out := ""
var prefix := "after"
var ui: CanvasLayer
var saved: Array[String] = []
var _drive := {}

func _ready() -> void:
	Config.settings.set_value("user", "hints_done", true)
	out = str(Config.args.get("out", ProjectSettings.globalize_path("res://../shots/pl2_tool")))
	prefix = str(Config.args.get("pl2-prefix", "after"))
	DirAccess.make_dir_recursive_absolute(out)
	get_tree().create_timer(float(Config.args.get("pl2-limit", 170.0))).timeout.connect(func() -> void: print("[pl2s] FAIL timeout, saved ", saved); get_tree().quit(1))
	for c in get_parent().get_children(): if c is CanvasLayer: ui = c
	var win := get_window()
	win.borderless = true; win.mode = Window.MODE_WINDOWED
	var wh := str(Config.args.get("pl-size", "1920x1080")).split("x")
	win.position = Vector2i.ZERO; win.size = Vector2i(int(wh[0]), int(wh[1]))
	_run.call_deferred()

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout
func _frames(n: int) -> void: for i in n: await get_tree().process_frame

func _snap(name_: String, frames := 2) -> void:
	await _frames(frames)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := "%s/%s_%s.png" % [out, prefix, name_]
	img.save_png(path)
	saved.append(name_)
	print("[pl2s] saved %s %dx%d" % [name_, img.get_width(), img.get_height()])

func _mouse(button: int, down: bool) -> void:
	var e := InputEventMouseButton.new(); e.button_index = button; e.pressed = down; e.position = get_viewport().get_visible_rect().size / 2
	Input.parse_input_event(e)

## A click that the controller sees: the button stays down over a few frames (a press and release inside one frame is never polled).
func _click(button := MOUSE_BUTTON_LEFT, frames := 3) -> void:
	_mouse(button, true)
	await _frames(frames)
	_mouse(button, false)

func _stand(pos: Vector3, at: Vector3) -> void:
	w.players.teleport(Game.me(), Transform3D(Basis(), pos))
	var d := at - (pos + Vector3.UP * 1.62)
	l.yaw = atan2(-d.x, -d.z); l.pitch = atan2(d.y, Vector2(d.x, d.z).length())

func _physics_process(_dt: float) -> void:
	if w == null: return
	for id: int in _drive:
		var d: Dictionary = _drive[id]
		var p: PlayerInfo = Game.players.get(id)
		var sp := w.players.server_player(id)
		if p == null or sp == null: continue
		p.position = d.pos; p.yaw = d.yaw; p.pitch = d.pitch
		sp.vel = d.vel; sp.grounded = true; sp.held = d.held
		sp.record(p.position)

func _run() -> void:
	while Game.world == null or Game.me() == null or not Game.me().ready or Game.world.players.local == null or ui == null or ui.state != "game": await get_tree().process_frame
	w = Game.world; l = w.players.local
	await _wait(3.0)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for i in 9: Game.set_slot(i, "")
	var scenes := str(Config.args.get("pl2", "hold")).split(",")
	for s: String in scenes:
		if has_method("_s_" + s):
			print("[pl2s] scene ", s)
			await call("_s_" + s)
	print("[pl2s] PASS ", saved.size(), " pictures")
	get_tree().quit(0)

func _box(at: Vector3, def := "proto_box_c") -> Prop:
	return w.props.spawn(def, Transform3D(Basis(), at), Net.my_id(), false)

func _hold(tool: String, dist := 4.2, at := Vector3(64, 17.6, 80)) -> Prop:
	Game.set_slot(0, "tool:" + tool); Game.select(0)
	_stand(Vector3(64, 16, 88), at)
	await _wait(1.0)
	var box := _box(l.eye_pos() + l.look_dir() * dist)
	await _wait(1.0)
	var d := (box.global_position - l.eye_pos()).normalized()
	l.yaw = atan2(-d.x, -d.z); l.pitch = asin(d.y)
	await _wait(0.5)
	_mouse(MOUSE_BUTTON_LEFT, true) if tool == "physgun" else _mouse(MOUSE_BUTTON_RIGHT, true)
	await _wait(1.6)
	return box

func _release(tool: String) -> void:
	if tool == "physgun": _mouse(MOUSE_BUTTON_LEFT, false)
	else: _mouse(MOUSE_BUTTON_RIGHT, true); _mouse(MOUSE_BUTTON_RIGHT, false)
	await _wait(0.6)

func _s_hold() -> void:
	for tool: String in ["physgun", "gravgun"]:
		var box := await _hold(tool)
		for fov: int in ([60, 80, 110] if tool == "physgun" else [80]):
			l._fov = float(fov); l.cam.fov = float(fov)
			await _wait(0.6)
			await _snap("hold_%s_fov%d" % [tool, fov])
		l._fov = 80.0
		await _release(tool)
		if is_instance_valid(box): w.props.remove(box.pid)
		await _wait(0.5)

func _s_third() -> void:
	l.third = true
	var box := await _hold("physgun", 2.4, Vector3(64, 15.2, 85.0))   # the box low in front of the body: the beam is not hidden behind the head
	await _wait(1.0)
	await _snap("third_hold")
	l.yaw += 0.9   # turned: the beam from the hand to the box seen from the side
	await _wait(0.8)
	await _snap("third_turned")
	await _release("physgun")
	l.third = false
	if is_instance_valid(box): w.props.remove(box.pid)

func _fake(id: int, body: int, at: Vector3, yaw: float) -> void:
	var p := PlayerInfo.new()
	p.id = id; p.name = "Ada"; p.uid = "pl2s%d" % id; p.alias = "pl2salias%d" % id; p.ping = 20
	Game.players[id] = p
	WardrobeHub.looks[id] = {"outfit": Outfit.default_for(body)}
	Game._enter(p)
	p.position = at
	_drive[id] = {"pos": at, "yaw": yaw, "pitch": 0.1, "vel": Vector3.ZERO, "held": 12}

func _s_others() -> void:
	Game.set_slot(0, "tool:physgun"); Game.select(0)
	_stand(Vector3(64, 16, 89), Vector3(64, 17.0, 80))
	l.third = false
	_fake(3001, 7, Vector3(60.5, 16, 81), -PI * 0.5)
	_fake(3002, 8, Vector3(67.5, 16, 80), PI * 0.5)
	await _wait(1.5)
	var boxes := []
	for id: int in [3001, 3002]:
		var d: Dictionary = _drive[id]
		var dir := Basis.from_euler(Vector3(d.pitch, d.yaw, 0.0)) * Vector3.FORWARD
		var eye: Vector3 = d.pos + Vector3.UP * 1.62
		var pr := w.props.spawn("proto_box_c", Transform3D(Basis(), eye + dir * 2.6), id, false)
		w.tools._sv_aim(id, [dir, 2.6])
		w.tools._sv_req(id, ["physgun", "primary", pr.pid, pr.global_position, Vector3.UP, 0.0])
		boxes.append(pr)
	await _wait(1.5)
	await _snap("others_stand")
	# walking: the first one walks sideways in front of the camera
	_drive[3001].vel = Vector3(3.0, 0, 0)
	for f in 45:
		_drive[3001].pos = (_drive[3001].pos as Vector3) + Vector3(3.0 / 60.0, 0, 0)
		await get_tree().process_frame
	await _snap("others_walk")
	for id: int in [3001, 3002]: w.tools.release(id)
	for b in boxes: if is_instance_valid(b): w.props.remove(b.pid)
	_drive.clear()
	for id: int in [3001, 3002]: Game.players.erase(id)
	await _wait(0.4)

func _s_strain() -> void:
	# a low wall of blocks ahead; the box is held in front of it and the wheel sends the goal far behind it: the box is pressed against the wall, the tool strains
	_stand(Vector3(64, 16, 88), Vector3(64, 17.0, 83.0))
	var pos := l.global_position
	var cell := Vector3i(floori(pos.x), floori(pos.y), floori(pos.z - 4.0))
	for dx in range(-3, 4): for dy in range(0, 2): w.voxels.request_block(cell + Vector3i(dx, dy, 0), Registry.block_id("planks"))
	await _wait(1.0)
	var box := await _hold("physgun", 2.4, Vector3(64, 17.2, 84.0))
	var h := w.handler_for("tool:physgun") as ToolHandler
	h.dist = 10.0
	await _wait(2.0)
	await _snap("strain_a")
	await _wait(0.5)
	await _snap("strain_b")
	await _release("physgun")
	for dx in range(-3, 4): for dy in range(0, 2): w.voxels.request_block(cell + Vector3i(dx, dy, 0), 0)
	if is_instance_valid(box): w.props.remove(box.pid)
	await _wait(0.6)

func _s_cool() -> void:
	Game.set_slot(0, "tool:gravgun"); Game.select(0)
	_stand(Vector3(64, 16, 88), Vector3(64, 17.2, 80))
	await _wait(1.0)
	var box := _box(l.eye_pos() + l.look_dir() * 3.0, "proto_box_a")
	await _wait(1.0)
	var d := (box.global_position - l.eye_pos()).normalized()
	l.yaw = atan2(-d.x, -d.z); l.pitch = asin(d.y)
	await _wait(0.4)
	await _click()
	await _wait(0.06)
	await _snap("cool_punt_a", 1)
	await _wait(0.12)
	await _click(MOUSE_BUTTON_LEFT, 2)
	await _snap("cool_punt_b", 0)

func _s_nothing() -> void:
	Game.set_slot(0, "tool:physgun"); Game.select(0)
	_stand(Vector3(64, 16, 88), Vector3(64, 40, 60))
	await _wait(1.2)
	_mouse(MOUSE_BUTTON_LEFT, true)
	await _frames(2)
	await _snap("nothing_a", 0)
	await _frames(1)
	await _snap("nothing_b", 0)
	_mouse(MOUSE_BUTTON_LEFT, false)
	await _wait(0.5)
	Game.set_slot(0, "tool:weld"); Game.select(0)
	await _wait(1.0)
	_mouse(MOUSE_BUTTON_LEFT, true)
	await _frames(2)
	await _snap("nothing_weld", 0)
	_mouse(MOUSE_BUTTON_LEFT, false)

func _s_ghost() -> void:
	Game.set_slot(0, "prop:proto_box_c"); Game.select(0)
	_stand(Vector3(64, 16, 88), Vector3(64, 16.2, 82))
	await _wait(1.2)
	await _snap("ghost_ok")
	_stand(Vector3(64, 16, 88), Vector3(64, 16.0, 74.5))   # 13.5 m: in sight but out of reach
	await _wait(0.6)
	await _snap("ghost_far")
	_stand(Vector3(64, 16, 88), Vector3(64, 40.0, 60))   # the sky: nothing to put it on
	await _wait(0.6)
	await _snap("ghost_none")

func _s_spawn() -> void:
	Game.set_slot(0, "prop:proto_box_c"); Game.select(0)
	_stand(Vector3(64, 16, 88), Vector3(64, 16.2, 82))
	await _wait(1.2)
	var n0 := w.props.props.size()
	_mouse(MOUSE_BUTTON_LEFT, true)
	for i in 4:
		await _snap("spawn_%d" % i, 0)   # one picture per drawn frame after the click
	_mouse(MOUSE_BUTTON_LEFT, false)
	await _wait(0.8)
	print("[pl2s] props before ", n0, " after ", w.props.props.size())

## The tools of other systems get the same first answer: a tool-gun in the hand of belt and seeds, a glow for the bucket and the fire starter.
func _s_foreign() -> void:
	for tool: String in ["belt", "seeds", "bucket", "flint"]:
		Game.set_slot(0, "tool:" + tool); Game.select(0)
		_stand(Vector3(64, 16, 88), Vector3(64, 16.0, 82))
		await _wait(1.2)
		await _snap("foreign_%s_idle" % tool)
		_mouse(MOUSE_BUTTON_LEFT, true)
		await _frames(2)
		await _snap("foreign_%s_click" % tool, 0)
		_mouse(MOUSE_BUTTON_LEFT, false)
		await _wait(0.4)
		_stand(Vector3(64, 16, 88), Vector3(64, 40.0, 60))
		await _wait(0.5)
		_mouse(MOUSE_BUTTON_LEFT, true)
		await _frames(2)
		await _snap("foreign_%s_nothing" % tool, 0)
		_mouse(MOUSE_BUTTON_LEFT, false)
		await _wait(0.4)
