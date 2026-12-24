class_name SmokeView
extends Node3D
## Draws the SmokePool: one soft grey billboard per smoke cell, darker and more opaque where it is thick. A child of FireView; it
## feeds the pool with the burning cells nearest to the camera four times a second and redraws only then.
const STEP := 0.25
const RANGE := 60.0
const CAPACITY := SmokePool.MAX_CELLS
var pool := SmokePool.new()
var world: World
var fire: FireView
var _mm: MultiMesh
var _t := 0.0

func _ready() -> void:
	name = "Smoke"
	var q := QuadMesh.new(); q.size = Vector2.ONE
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true; m.albedo_texture = Fx.smoke_texture()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.proximity_fade_enabled = true; m.proximity_fade_distance = 0.8
	m.disable_receive_shadows = true; m.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = m
	_mm = MultiMesh.new(); _mm.transform_format = MultiMesh.TRANSFORM_3D; _mm.use_colors = true
	_mm.mesh = q; _mm.instance_count = CAPACITY; _mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new(); mmi.multimesh = _mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-100, -100, -100), Vector3(4300, 800, 4300))   # any world size, as FireView
	add_child(mmi)

func _process(dt: float) -> void:
	_t += dt
	if _t < STEP: return
	_t = 0.0
	if Quality.level() == 0 or (fire.count() == 0 and pool.cells.is_empty()):
		_mm.visible_instance_count = 0; pool.clear(); return
	var cam := get_viewport().get_camera_3d()
	var at := cam.global_position if cam != null else Vector3.ZERO
	var near: Array = []
	for c: Vector3i in fire._cells:
		if (Vector3(c) + Vector3.ONE * 0.5).distance_squared_to(at) < RANGE * RANGE: near.append(c)
	near.shuffle()
	pool.step(near, world.voxels)
	_draw()

func _draw() -> void:
	var i := 0
	for c: Vector3i in pool.cells:
		if i >= CAPACITY: break
		var d: float = pool.cells[c]
		var h := hash(c)
		var jit := Vector3(float(h & 255) / 255.0 - 0.5, float((h >> 8) & 255) / 255.0 - 0.5, float((h >> 16) & 255) / 255.0 - 0.5) * 0.5
		var size := 2.6 + 0.9 * d
		_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * size), Vector3(c) + Vector3.ONE * 0.5 + jit))
		_mm.set_instance_color(i, Color(0.09, 0.09, 0.09, clampf(d * 1.7, 0.12, 0.92)))
		i += 1
	_mm.visible_instance_count = i
