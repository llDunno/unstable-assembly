class_name ItemPreview
extends SubViewportContainer
## A small 3D view of one item, alone or on a mannequin at its attachment point. It turns slowly; dragging turns it by hand.
## Needs a renderer: on a headless run it only holds the node tree.
var _vp: SubViewport
var _pivot: Node3D
var _cam: Camera3D
var _note: Label
var _yaw := 0.4
var _drag := false
var _auto := true
var _item: Dictionary = {}
var _on_body := true

func _init(size := Vector2(360, 330)) -> void:
	custom_minimum_size = size
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_vp = SubViewport.new()
	_vp.own_world_3d = true; _vp.transparent_bg = true; _vp.msaa_3d = Viewport.MSAA_4X
	add_child(_vp)
	_pivot = Node3D.new(); _vp.add_child(_pivot)
	_cam = Camera3D.new(); _cam.fov = 30.0; _vp.add_child(_cam)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-38, 28, 0); sun.light_energy = 1.4; _vp.add_child(sun)
	var fill := DirectionalLight3D.new(); fill.rotation_degrees = Vector3(-10, -140, 0); fill.light_energy = 0.4; _vp.add_child(fill)
	var env := Environment.new(); env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.8, 0.85, 1.0); env.ambient_light_energy = 0.75
	_cam.environment = env
	_note = UIKit.muted("", 17)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_note.custom_minimum_size = Vector2(size.x - 40, 0)
	add_child(_note)

## `message` replaces the picture (loading, no preview, hidden).
func show_item(item: Dictionary, on_body := true, message := "") -> void:
	_item = item; _on_body = on_body
	for c in _pivot.get_children(): c.queue_free()
	_note.text = message
	if item.is_empty() or message != "": return
	if not ItemMesh.can_preview(item):
		_note.text = "This shape needs the Forge to draw. It still fits and can be worn."
		return
	if on_body:
		_pivot.add_child(ItemMesh.mannequin(item))
		var a := ItemMesh.anchor(item.point)
		var wide: bool = item.point in ["back", "waist_front", "waist_back", "chest", "shoulder_l", "shoulder_r"]
		var low: bool = item.point in ["back", "waist_front", "waist_back"]
		var dist := 2.6 if low else (2.1 if wide else 1.25)
		_cam.position = Vector3(0, a.y + 0.05, dist)
		_cam.look_at(Vector3(0, a.y - (0.3 if low else 0.1 if wide else 0.02), 0))
	else:
		_pivot.add_child(ItemMesh.build(item))
		var size: Vector3 = ItemCheck.BOX[item.point]
		_cam.position = Vector3(0, 0.1, maxf(size.x, size.y) * 2.1)
		_cam.look_at(Vector3.ZERO)

func _process(dt: float) -> void:
	if _auto and not _drag: _yaw += dt * 0.5
	_pivot.rotation.y = _yaw

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_drag = e.pressed
		if _drag: _auto = false
	elif e is InputEventMouseMotion and _drag: _yaw += e.relative.x * 0.012
	elif e is InputEventScreenDrag: _yaw += e.relative.x * 0.012
