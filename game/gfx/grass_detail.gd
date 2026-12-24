class_name GrassDetail
extends Node3D
## Blades of grass on the tops of grass blocks within ~17 m of the camera (one MultiMesh, rebuilt in slices when
## the camera has moved). Off on low and medium quality.
const RADIUS := 13
const COLS_PER_FRAME := 90
const BLADES := 20
var world: World
var _mm := MultiMesh.new()
var _mmi := MultiMeshInstance3D.new()
var _grass := 0
var _centre := Vector3(1e9, 0, 0)
var _building := false
var _cols: Array[Vector2i] = []
var _cursor := 0
var _buf := PackedFloat32Array()
var _count := 0
var _cy := 0

func _ready() -> void:
	name = "Grass"
	_grass = Registry.block_id("grass")
	var mesh := ArrayMesh.new()
	var v := PackedVector3Array(); var uv := PackedVector2Array(); var idx := PackedInt32Array()
	for k in 3:   # three crossed blades per clump
		var a := k * PI / 3.0
		var dx := cos(a) * 0.017; var dz := sin(a) * 0.017
		var b := v.size()
		v.append_array([Vector3(-dx, 0, -dz), Vector3(dx, 0, dz), Vector3(dx * 0.1, 0.14, dz * 0.1)])
		uv.append_array([Vector2(0, 0), Vector2(1, 0), Vector2(0.5, 1)])
		idx.append_array([b, b + 1, b + 2])
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_TEX_UV] = uv; arr[Mesh.ARRAY_INDEX] = idx
	var nrm := PackedVector3Array(); nrm.resize(v.size()); nrm.fill(Vector3.UP); arr[Mesh.ARRAY_NORMAL] = nrm
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new(); mat.shader = load("res://gfx/grass.gdshader")
	mesh.surface_set_material(0, mat)
	_mm.transform_format = MultiMesh.TRANSFORM_3D; _mm.use_custom_data = true; _mm.mesh = mesh
	_mmi.multimesh = _mm; _mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_mmi.custom_aabb = AABB(Vector3(-1000, -1000, -1000), Vector3(2000, 2000, 2000))
	add_child(_mmi)
	Config.setting_changed.connect(func(k: String): if Quality.is_key(k): _apply())
	_apply()

func _apply() -> void:
	visible = Quality.grass_detail()
	set_process(visible)
	if not visible: _centre = Vector3(1e9, 0, 0)

func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or world == null or world.voxels == null: return
	var p := cam.global_position
	if not _building:
		if Vector2(p.x - _centre.x, p.z - _centre.z).length() > 3.0 or absf(p.y - _centre.y) > 6.0 or _centre.x > 1e8:
			_centre = p; _building = true; _cursor = 0; _count = 0; _cy = floori(p.y)
			_buf.resize(0)
			_cols.clear()
			for dz in range(-RADIUS, RADIUS + 1):
				for dx in range(-RADIUS, RADIUS + 1):
					if dx * dx + dz * dz <= RADIUS * RADIUS: _cols.append(Vector2i(floori(p.x) + dx, floori(p.z) + dz))
		return
	var end := mini(_cursor + COLS_PER_FRAME, _cols.size())
	var vox := world.voxels
	for i in range(_cursor, end):
		var c := _cols[i]
		if c.x < 0 or c.y < 0 or c.x >= vox.size.x or c.y >= vox.size.z: continue
		var y := mini(_cy + 8, vox.size.y - 1)
		while y > _cy - 14 and vox.get_block(Vector3i(c.x, y, c.y)) == 0: y -= 1
		if vox.get_block(Vector3i(c.x, y, c.y)) != _grass or vox.get_block(Vector3i(c.x, y + 1, c.y)) != 0: continue
		var h := hash(Vector2i(c.x * 7919, c.y * 104729))
		for b in BLADES:
			var r := (h >> (b * 4)) & 0xffff
			var fx := ((r * 2654435761) & 0xffff) / 65535.0
			var fz := ((r * 40503 + b * 977) & 0xffff) / 65535.0
			var yaw := ((r * 31337) & 0xffff) / 65535.0 * TAU
			var sc := 0.6 + (((r * 7) & 0xff) / 255.0) * 0.9
			var t := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), Vector3(c.x + fx, y + 1.0, c.y + fz))
			_buf.append_array([t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x, t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y, t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z])
			var tone := 0.85 + (((r * 13) & 0xff) / 255.0) * 0.4
			_buf.append_array([0.115 * tone, 0.26 * tone, 0.045 * tone, 0.0])
			_count += 1
	_cursor = end
	if _cursor >= _cols.size():
		_building = false
		_mm.instance_count = _count
		if _count > 0: _mm.buffer = _buf
