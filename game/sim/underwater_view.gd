class_name UnderwaterView
extends CanvasLayer
## Tints and wobbles the screen while the camera is below a water surface. Looks at the voxel under the camera each
## frame (one array read), fades the effect in and out, and deepens it the farther down the camera is.
var world: World
var _rect: ColorRect
var _mat: ShaderMaterial
var _amount := 0.0

func _ready() -> void:
	layer = 0
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://sim/underwater.gdshader")
	_rect = ColorRect.new(); _rect.material = _mat
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT); _rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.visible = false
	add_child(_rect)

## How far below the surface the point is, in metres; -1 when it is not under water.
static func depth_at(v: VoxelWorld, p: Vector3) -> float:
	var c := Vector3i(p.floor())
	if not v.is_fluid(c): return -1.0
	var top := c
	while v.is_fluid(top + Vector3i.UP): top += Vector3i.UP
	var surface := float(top.y) + ChunkMesher.WATER_TOP
	return surface - p.y if p.y < surface else -1.0

func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var d := -1.0
	if cam != null and world != null and world.voxels != null: d = depth_at(world.voxels, cam.global_position)
	_amount = move_toward(_amount, 1.0 if d >= 0.0 else 0.0, dt * 8.0)
	_rect.visible = _amount > 0.01
	if _rect.visible:
		_mat.set_shader_parameter("amount", _amount)
		_mat.set_shader_parameter("depth", clampf(d / 6.0, 0.0, 1.0) if d >= 0.0 else 0.0)
		_mat.set_shader_parameter("motion", 0.0 if Comfort.reduced_motion() else 1.0)
