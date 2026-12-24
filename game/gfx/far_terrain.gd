class_name FarTerrain
extends Node3D
## Distant view of a streamed world: a polar mesh around the camera, heights and colours from MapDef.far_sample (the
## same function that made the blocks), growing coarser out to the horizon, plus a water plane at the map's sea level.
## The mesh sits a few blocks under the real terrain near the camera, so loaded blocks always win, and beyond the
## world edge the map continues as ocean floor, so the border is never visible. Rebuilt on a worker thread when the
## camera has moved. Rays and reach follow the quality level.
const RINGS := [40.0, 56.0, 72.0, 90.0, 110.0, 132.0, 156.0, 184.0, 216.0, 252.0, 292.0, 340.0, 400.0, 470.0, 560.0, 670.0, 800.0, 960.0,
	1150.0, 1400.0, 1700.0, 2100.0, 2600.0, 3200.0, 4000.0, 5000.0, 6500.0]
const MOVE := 48.0

var map: MapDef
var world: World
var _mi := MeshInstance3D.new()
var _sea := MeshInstance3D.new()
var _centre := Vector2(1e9, 1e9)
var _task := -1
var _result: Dictionary = {}
var _mutex := Mutex.new()
var _mat := ShaderMaterial.new()

static func build(m: MapDef, w: World) -> FarTerrain:
	var f := FarTerrain.new(); f.name = "FarTerrain"; f.map = m; f.world = w
	return f

func _ready() -> void:
	_mat.shader = load("res://gfx/far_terrain.gdshader")
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_mi.custom_aabb = AABB(Vector3(-9000, -600, -9000), Vector3(18000, 1800, 18000))
	add_child(_mi)
	var y := map.sea_level()
	if y > -500.0:
		var pm := PlaneMesh.new(); pm.size = Vector2(16000, 16000); pm.subdivide_width = 1; pm.subdivide_depth = 1
		var mat := ShaderMaterial.new(); mat.shader = load("res://gfx/water.gdshader")
		mat.set_shader_parameter("deep_color", Color(0.06, 0.24, 0.34)); mat.set_shader_parameter("shallow_color", Color(0.14, 0.42, 0.46))
		pm.material = mat
		_sea.mesh = pm; _sea.position.y = y
		_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _sea.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		_sea.custom_aabb = AABB(Vector3(-9000, -10, -9000), Vector3(18000, 20, 18000))
		add_child(_sea)

func _exit_tree() -> void:
	if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task)

func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	var p := Vector2(cam.global_position.x, cam.global_position.z)
	_sea.global_position = Vector3(snappedf(p.x, 64.0), _sea.position.y, snappedf(p.y, 64.0))
	_mutex.lock()
	var r := _result; _result = {}
	_mutex.unlock()
	if not r.is_empty():
		_apply(r)
		if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task); _task = -1
	if _task < 0 and p.distance_to(_centre) > MOVE * (1.0 + 1.5 * float(2 - Quality.level()) * 0.0 + (1.0 if Quality.level() == 0 else 0.0)):
		var view_r := 8.0 * 16.0
		if world != null and world.voxels != null and world.voxels.streamer != null: view_r = world.voxels.streamer.view_cols * 16.0
		_centre = p
		_task = WorkerThreadPool.add_task(_make.bind(p, view_r, Quality.level()), false, "far terrain")

func _make(c: Vector2, view_r: float, q: int) -> void:
	var rays: int = [64, 96, 128][q]
	var step: int = [2, 1, 1][q]   # low quality skips every second ring
	var verts := PackedVector3Array(); var cols := PackedColorArray(); var nrm := PackedVector3Array(); var idx := PackedInt32Array()
	var rings: Array = []
	for i in range(0, RINGS.size(), 1):
		if q == 0 and i % step == 1 and i < RINGS.size() - 1: continue
		rings.append(RINGS[i])
	for r: float in rings:
		for a in rays:
			var ang := TAU * a / rays
			var x := c.x + cos(ang) * r; var z := c.y + sin(ang) * r
			var s := map.far_sample(x, z)
			var h: float = s.h
			h -= 3.5 * (1.0 - smoothstep(view_r - 56.0, view_r - 8.0, r))
			verts.append(Vector3(x, h, z)); cols.append(s.color); nrm.append(Vector3.UP)
	for ri in rings.size() - 1:
		for a in rays:
			var a1 := (a + 1) % rays
			var i0 := ri * rays + a; var i1 := ri * rays + a1; var j0 := (ri + 1) * rays + a; var j1 := (ri + 1) * rays + a1
			idx.append_array([i0, j0, j1, i0, j1, i1])
	# normals from the triangles
	nrm.fill(Vector3.ZERO)
	for t in range(0, idx.size(), 3):
		var n := (verts[idx[t + 1]] - verts[idx[t]]).cross(verts[idx[t + 2]] - verts[idx[t]])
		for k in 3: nrm[idx[t + k]] += n
	for i in nrm.size(): nrm[i] = nrm[i].normalized() if nrm[i].length() > 0.0 else Vector3.UP
	_mutex.lock()
	_result = {"v": verts, "c": cols, "n": nrm, "i": idx}
	_mutex.unlock()

func _apply(r: Dictionary) -> void:
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = r.v; arr[Mesh.ARRAY_COLOR] = r.c; arr[Mesh.ARRAY_NORMAL] = r.n; arr[Mesh.ARRAY_INDEX] = r.i
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, _mat)
	_mi.mesh = m
