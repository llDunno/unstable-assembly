class_name Horizon
extends Node3D
## Hides the hard edge of the 128 m world: a ring of rolling distant terrain that continues the surface at each
## edge (MapDef.surface_y), plus a water plane in the low parts, or a floor of cloud for maps in the sky.
const CENTER := Vector2(64, 64)
const HALF := 64.0
const RAYS := 192
const RINGS := [0.0, 3.0, 8.0, 16.0, 30.0, 50.0, 80.0, 120.0, 170.0, 240.0, 330.0, 450.0, 600.0, 800.0, 1100.0, 1500.0, 2000.0, 2400.0]

var _map: MapDef
var _mood: Dictionary
var _noise := FastNoiseLite.new()
var _far := FastNoiseLite.new()

static func build(map: MapDef, mood: Dictionary) -> Horizon:
	var h := Horizon.new(); h.name = "Horizon"
	h._map = map; h._mood = mood
	h._make()
	return h

func _make() -> void:
	var style: String = _mood.get("style", "grass")
	_noise.seed = 31; _noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; _noise.frequency = 0.0045
	_noise.fractal_type = FastNoiseLite.FRACTAL_FBM; _noise.fractal_octaves = 4
	_far.seed = 77; _far.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; _far.frequency = 0.0016
	if style == "clouds":
		_cloud_floor()
		return
	_terrain()
	_scatter(str(_mood.get("scatter", "")))
	var sea: float = _mood.get("sea", -1000.0)
	if sea > -500.0: _water(sea)

func _height(x: float, z: float) -> float:
	var px := clampf(x, 0.0, 127.99); var pz := clampf(z, 0.0, 127.99)
	var d := Vector2(x - px, z - pz).length()
	var edge := _map.surface_y(px, pz)
	var far_y: float = _mood.get("far_y", edge)
	var amp: float = _mood.get("hills", 20.0)
	var h := lerpf(edge, far_y, smoothstep(0.0, 160.0, d))
	var n := _noise.get_noise_2d(x, z) * 0.5 + 0.5
	h += (n - 0.45) * amp * smoothstep(12.0, 260.0, d)
	h += maxf(_far.get_noise_2d(x, z), -0.1) * amp * 2.2 * smoothstep(280.0, 1000.0, d)
	h -= 0.06 * (1.0 - smoothstep(0.0, 3.0, d))
	return h

func _terrain() -> void:
	var rings := RINGS
	var verts := PackedVector3Array(); var cols := PackedColorArray(); var nrms := PackedVector3Array(); var idx := PackedInt32Array()
	var ca: Color = _mood.get("far_a", Color(0.33, 0.45, 0.22)); var cb: Color = _mood.get("far_b", Color(0.2, 0.3, 0.16))
	var sea: float = _mood.get("sea", -1000.0)
	var shore: Color = _mood.get("shore", Color(0.55, 0.5, 0.36))
	for ri in rings.size():
		for ai in RAYS:
			var a := TAU * ai / RAYS
			var dir := Vector2(cos(a), sin(a))
			var s := HALF / maxf(absf(dir.x), absf(dir.y))
			var base := CENTER + dir * s
			var p := base + dir * float(rings[ri])
			var y := _height(p.x, p.y)
			verts.append(Vector3(p.x, y, p.y))
			var e := 1.5
			var nn := Vector3(_height(p.x - e, p.y) - _height(p.x + e, p.y), e * 2.0, _height(p.x, p.y - e) - _height(p.x, p.y + e)).normalized()
			nrms.append(nn)
			var t := clampf(_noise.get_noise_2d(p.x * 2.3, p.y * 2.3) * 0.5 + 0.5, 0.0, 1.0)
			var fld := _far.get_noise_2d(p.x * 3.1 + 500.0, p.y * 3.1)
			var c := ca.lerp(cb, clampf(t * 1.2 + smoothstep(100.0, 900.0, float(rings[ri])) * 0.35, 0.0, 1.0))
			if fld > 0.12 and float(rings[ri]) > 40.0 and _mood.get("scatter", "") != "rocks": c = c.lerp(_mood.get("far_c", Color(0.3, 0.4, 0.16)), clampf((fld - 0.12) * 5.0, 0.0, 0.8))
			if y < sea + 1.2: c = c.lerp(shore, 0.5)
			cols.append(c)
	for ri in rings.size() - 1:
		for ai in RAYS:
			var a0 := ri * RAYS + ai; var a1 := ri * RAYS + (ai + 1) % RAYS
			var b0 := (ri + 1) * RAYS + ai; var b1 := (ri + 1) * RAYS + (ai + 1) % RAYS
			idx.append_array([a0, b0, b1, a0, b1, a1])
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts; arr[Mesh.ARRAY_COLOR] = cols; arr[Mesh.ARRAY_NORMAL] = nrms; arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new(); mat.shader = load("res://gfx/horizon.gdshader")
	m.surface_set_material(0, mat)
	var mi := MeshInstance3D.new(); mi.mesh = m; mi.name = "Ring"
	mi.custom_aabb = AABB(Vector3(-3000, -300, -3000) + Vector3(64, 0, 64), Vector3(6000, 900, 6000))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mi)

func _water(y: float) -> void:
	# four strips around the world rectangle, so water never shows inside the playable area
	var e := 1800.0
	var rects := [Rect2(-e, -e, e, 2 * e + 128.0), Rect2(128.0, -e, e, 2 * e + 128.0), Rect2(0, -e, 128.0, e), Rect2(0, 128.0, 128.0, e)]
	var verts := PackedVector3Array(); var idx := PackedInt32Array()
	for r: Rect2 in rects:
		var b := verts.size()
		verts.append_array([Vector3(r.position.x, y, r.position.y), Vector3(r.end.x, y, r.position.y), Vector3(r.end.x, y, r.end.y), Vector3(r.position.x, y, r.end.y)])
		idx.append_array([b, b + 1, b + 2, b, b + 2, b + 3])
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts; arr[Mesh.ARRAY_INDEX] = idx
	var normals := PackedVector3Array(); normals.resize(verts.size()); normals.fill(Vector3.UP)
	arr[Mesh.ARRAY_NORMAL] = normals
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new(); mat.shader = load("res://gfx/water.gdshader")
	mat.set_shader_parameter("deep_color", _mood.get("water_deep", Color(0.06, 0.22, 0.3)))
	mat.set_shader_parameter("shallow_color", _mood.get("water_shallow", Color(0.14, 0.38, 0.42)))
	m.surface_set_material(0, mat)
	var mi := MeshInstance3D.new(); mi.mesh = m; mi.name = "Sea"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mi)

func _cloud_floor() -> void:
	var pm := PlaneMesh.new(); pm.size = Vector2(5000, 5000)
	var mat := ShaderMaterial.new(); mat.shader = load("res://gfx/cloudsea.gdshader")
	mat.set_shader_parameter("light_color", _mood.get("cloud_light", Color(0.95, 0.96, 0.98)))
	mat.set_shader_parameter("shade_color", _mood.get("cloud_shade", Color(0.62, 0.68, 0.76)))
	pm.material = mat
	var mi := MeshInstance3D.new(); mi.mesh = pm; mi.name = "CloudSea"
	mi.position = Vector3(64, float(_mood.get("cloud_y", -24.0)), 64)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mi)

## Low-detail things on the distant terrain so the world does not end in an empty plain: trees, houses or rocks.
func _scatter(kind: String) -> void:
	if kind == "": return
	var rng := RandomNumberGenerator.new(); rng.seed = 4242
	var items: Array = []   # [pos, scale, colour, tall]
	var tries := 900 if kind == "town" else 700
	for i in tries:
		var a := rng.randf() * TAU
		var d := lerpf(70.0, 1000.0, pow(rng.randf(), 1.5))
		var dir := Vector2(cos(a), sin(a))
		var s2 := HALF / maxf(absf(dir.x), absf(dir.y))
		var p := CENTER + dir * (s2 + d)
		var y := _height(p.x, p.y)
		if y < float(_mood.get("sea", -1000.0)) + 1.0: continue
		var k := 0.8 + d / 500.0
		match kind:
			"trees":
				var h := rng.randf_range(5.0, 11.0) * k
				items.append([Vector3(p.x, y + h * 0.5, p.y), Vector3(h * 0.38, h, h * 0.38), Color(0.03, 0.08, 0.025).lerp(Color(0.07, 0.15, 0.04), rng.randf()), true])
			"town":
				if rng.randf() < 0.45:
					var h2 := rng.randf_range(4.0, 12.0) * k
					items.append([Vector3(p.x, y + h2 * 0.5, p.y), Vector3(h2 * 0.38, h2, h2 * 0.38), Color(0.04, 0.09, 0.03), true])
				else:
					var w2 := rng.randf_range(8.0, 22.0) * k; var h3 := rng.randf_range(6.0, 26.0) * k
					var pal := [Color(0.22, 0.16, 0.13), Color(0.27, 0.26, 0.24), Color(0.17, 0.2, 0.25), Color(0.24, 0.19, 0.13)]
					items.append([Vector3(p.x, y + h3 * 0.5, p.y), Vector3(w2, h3, w2 * rng.randf_range(0.7, 1.3)), pal[rng.randi() % 4], false])
			"rocks":
				var h4 := rng.randf_range(3.0, 11.0) * k
				var w4 := h4 * rng.randf_range(1.2, 2.4)
				items.append([Vector3(p.x, y + h4 * 0.4, p.y), Vector3(w4, h4, w4 * 0.8), Color(0.3, 0.16, 0.1).lerp(Color(0.42, 0.25, 0.14), rng.randf()), false])
	for tall in [true, false]:
		var sel := items.filter(func(it: Array) -> bool: return it[3] == tall)
		if sel.is_empty(): continue
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true
		if tall:
			var c := CylinderMesh.new(); c.top_radius = 0.0; c.bottom_radius = 1.0; c.height = 1.0; c.radial_segments = 6; c.rings = 1
			mm.mesh = c
		else:
			mm.mesh = BoxMesh.new()
		var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.roughness = 1.0
		mm.mesh.material = m
		mm.instance_count = sel.size()
		for i in sel.size():
			var it: Array = sel[i]
			var sc: Vector3 = it[1]
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(sc), it[0]))
			mm.set_instance_color(i, it[2])
		var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.name = "Scatter"
		mi.custom_aabb = AABB(Vector3(-3000, -300, -3000) + Vector3(64, 0, 64), Vector3(6000, 900, 6000))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(mi)
