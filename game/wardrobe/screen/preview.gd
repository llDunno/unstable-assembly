class_name WardrobePreview
extends SubViewportContainer
## The live character of the wardrobe: the real Avatar in a private 3D scene, idle, turned by dragging or by the turn buttons.
## It shows the draft, never what other players see until Wear. With `pick_points` on, a round button sits on every point an item can be
## worn on (the Forge's Wear panel uses it: tap the head, the back, a shoulder).
signal point_picked(point: String)
var avatar: Avatar
var yaw := PI + 0.4
var close_up := false
var close_y := 1.42          ## where the camera looks and how far away it is in the head view (a small preview comes closer)
var close_dist := 2.7
var _vp: SubViewport
var _cam: Camera3D
var _dragging := false
var _look: Dictionary = {}
var _focus_y := 0.95
var _dist := 5.6
var speed := 0.0      ## metres per second the character appears to move at (0 idle)
var pick_points := false: set = _set_pick
var picked := ""
var _markers := {}

func _init() -> void:
	stretch = true
	clip_contents = true
	custom_minimum_size = Vector2(520, 640)
	_vp = SubViewport.new()
	_vp.own_world_3d = true; _vp.transparent_bg = true; _vp.msaa_3d = Viewport.MSAA_4X
	add_child(_vp)
	var floor_mesh := MeshInstance3D.new()
	var disc := CylinderMesh.new(); disc.top_radius = 1.1; disc.bottom_radius = 1.15; disc.height = 0.06; disc.radial_segments = 40
	floor_mesh.mesh = disc; floor_mesh.position.y = -0.03
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color("20242b"); fm.roughness = 0.9
	floor_mesh.material_override = fm
	_vp.add_child(floor_mesh)
	avatar = Avatar.new(); avatar.show_tag = false
	_vp.add_child(avatar)
	_cam = Camera3D.new(); _cam.fov = 28.0
	_vp.add_child(_cam)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-38, 28, 0); sun.light_energy = 1.25; sun.shadow_enabled = true
	_vp.add_child(sun)
	var rim := DirectionalLight3D.new(); rim.rotation_degrees = Vector3(-20, 200, 0); rim.light_energy = 0.5
	_vp.add_child(rim)
	var env := Environment.new(); env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.75, 0.8, 0.95); env.ambient_light_energy = 0.75
	_cam.environment = env
	gui_input.connect(_input)
	WardrobeHub.bakes_changed.connect(func(): if not _look.is_empty(): show_look(_look.outfit, _look.team_color))
	ready.connect(func(): _frame(1.0))

func show_look(o: Outfit, team_color := Color(0, 0, 0, 0)) -> void:
	_look = {"outfit": o, "team_color": team_color, "key": "%s|%s" % [Marshalls.raw_to_base64(o.to_bytes()), WardrobeStore.rev]}
	avatar.set_view(_look, 0)

func set_close_up(on: bool) -> void: close_up = on

func _set_pick(on: bool) -> void:
	pick_points = on
	for pt: String in _markers: (_markers[pt] as Button).visible = on
	if on and _markers.is_empty(): _make_markers()

func _make_markers() -> void:
	for pt: String in Wardrobe.BOX.keys():
		var b := Button.new()
		b.text = ""; b.focus_mode = Control.FOCUS_NONE; b.toggle_mode = true
		b.custom_minimum_size = Vector2(30, 30); b.size = Vector2(30, 30)
		b.tooltip_text = Wardrobe.POINT_TITLES[pt]
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			var box := StyleBoxFlat.new()
			var on: bool = st in ["pressed", "hover_pressed"]
			box.bg_color = Color(1, 1, 1, 0.95) if on else Color(0.95, 0.64, 0.23, 0.85)
			box.set_corner_radius_all(16); box.set_border_width_all(3 if on else 2); box.border_color = Color(0.95, 0.64, 0.23) if on else Color(1, 1, 1, 0.9)
			b.add_theme_stylebox_override(st, box)
		b.pressed.connect(func(): picked = pt; point_picked.emit(pt))
		b.name = "mark_" + pt
		add_child(b)
		_markers[pt] = b

## Marks which point is chosen (the buttons are a group of one).
func select_point(point: String) -> void:
	picked = point
	for pt: String in _markers: (_markers[pt] as Button).set_pressed_no_signal(pt == point)

## Where a point is on screen, from the character's own point bone (-1, -1 when it is not drawn).
func point_screen(point: String) -> Vector2:
	var sk: Skeleton3D = avatar._skel
	if sk == null or not is_instance_valid(sk): return Vector2(-1, -1)
	var idx := sk.find_bone(BodyRig.point_bone_name(point))
	if idx < 0: return Vector2(-1, -1)
	var world := sk.global_transform * sk.get_bone_global_pose(idx).origin
	if _cam.is_position_behind(world): return Vector2(-1, -1)
	return _cam.unproject_position(world)

func turn(delta: float) -> void: yaw += delta

func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT: _dragging = e.pressed
	elif e is InputEventMouseMotion and _dragging: yaw += (e as InputEventMouseMotion).relative.x * 0.01
	elif e is InputEventScreenDrag: yaw += (e as InputEventScreenDrag).relative.x * 0.01

func _frame(dt: float) -> void:
	var want_y := close_y if close_up else 0.92
	var want_d := close_dist if close_up else 5.6
	_focus_y = lerpf(_focus_y, want_y, minf(dt * 6.0, 1.0)); _dist = lerpf(_dist, want_d, minf(dt * 6.0, 1.0))
	_cam.position = Vector3(0, _focus_y + 0.15, _dist)
	_cam.look_at(Vector3(0, _focus_y, 0), Vector3.UP)

func _process(dt: float) -> void:
	if not is_visible_in_tree(): return
	avatar.update_motion(dt, Basis(Vector3.UP, yaw) * Vector3(0, 0, -speed), yaw, 0.0, PMsg.F_ALIVE | PMsg.F_GROUND)
	_frame(dt)
	if pick_points:
		for pt: String in _markers:
			var b: Button = _markers[pt]
			var at := point_screen(pt)
			b.visible = Rect2(Vector2.ZERO, size).has_point(at)
			b.position = at - b.size * 0.5
