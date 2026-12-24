class_name FactoryModels
extends RefCounted
## Procedural art of the factory: item meshes (lumps, piles, plates, logs, panes, bricks), belt tiles (straight, ramps, corners), machine and
## crate models. Materials use the CC0 textures in assets/factory/tex (ambientCG, see assets/factory/LICENSE.txt). The dev tool
## tools_dev/gen_factory.gd bakes the prop models into assets/factory/models/*.tscn; items and belts are built at run time.
const TEX := "res://assets/factory/tex/"
const SURF := BeltSim.SURF
const RAIL_H := 0.33
const HALF_W := 0.38         ## half width of the running surface

static var _mats := {}
static var _item_meshes := {}
static var _belt_meshes := {}

# --- materials -----------------------------------------------------------------------------------------------------

static func _tex(name_: String) -> Texture2D:
	var p := TEX + name_ + ".jpg"
	return load(p) if ResourceLoader.exists(p) else null

## A triplanar PBR material from the texture set `set_` (metal, brick, steel, concrete), tinted.
static func pbr(set_: String, tint := Color.WHITE, scale := 1.4, metallic := 0.0, rough := 1.0) -> StandardMaterial3D:
	var key := "%s%s%s%s%s" % [set_, tint.to_html(), scale, metallic, rough]
	if _mats.has(key): return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = _tex(set_ + "_color")
	var n := _tex(set_ + "_normal")
	if n != null: m.normal_enabled = true; m.normal_texture = n; m.normal_scale = 0.8
	var r := _tex(set_ + "_rough")
	if r != null: m.roughness_texture = r
	m.roughness = rough
	var mt := _tex(set_ + "_metal")
	if mt != null: m.metallic_texture = mt
	m.metallic = metallic
	m.uv1_triplanar = true; m.uv1_scale = Vector3.ONE * scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats[key] = m
	return m

## Painted metal that does not reflect the scenery: the set's colour and normal map, but not its rough and metal maps (a dark rough map made "0.92" glossy
## again), and a small specular. For the sides of the belts, which stood in the sky's reflection like a picture.
static func matte(set_: String, tint := Color.WHITE, scale := 1.4) -> StandardMaterial3D:
	var key := "matte%s%s%s" % [set_, tint.to_html(), scale]
	if _mats.has(key): return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = _tex(set_ + "_color")
	var n := _tex(set_ + "_normal")
	if n != null: m.normal_enabled = true; m.normal_texture = n; m.normal_scale = 0.5
	m.roughness = 0.95; m.metallic = 0.0; m.metallic_specular = 0.2
	m.uv1_triplanar = true; m.uv1_scale = Vector3.ONE * scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats[key] = m
	return m

static func plain(color: Color, metallic := 0.0, rough := 0.6, emission := 0.0) -> StandardMaterial3D:
	var key := "plain%s%s%s%s" % [color.to_html(true), metallic, rough, emission]
	if _mats.has(key): return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color; m.metallic = metallic; m.roughness = rough
	if emission > 0.0: m.emission_enabled = true; m.emission = color; m.emission_energy_multiplier = emission
	if color.a < 1.0: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mats[key] = m
	return m

static func steel(tint := Color(0.62, 0.66, 0.72)) -> StandardMaterial3D: return pbr("metal", tint, 1.3, 0.55, 0.65)
static func paint(tint: Color) -> StandardMaterial3D: return pbr("metal", tint, 1.3, 0.15, 0.8)
static func brick(tint := Color(0.85, 0.62, 0.52)) -> StandardMaterial3D: return pbr("brick", tint, 1.0, 0.0, 1.0)
static func galvanised() -> StandardMaterial3D: return pbr("steel", Color(0.78, 0.82, 0.86), 1.2, 0.5, 0.75)
static func concrete() -> StandardMaterial3D: return pbr("concrete", Color(0.8, 0.8, 0.78), 1.0, 0.0, 1.0)

static func belt_material() -> ShaderMaterial:
	if _mats.has("belt"): return _mats["belt"]
	var sh := Shader.new()
	sh.code = """shader_type spatial;
uniform sampler2D rubber : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D rubber_n : hint_normal, repeat_enable, filter_linear_mipmap;
uniform float speed = 2.0;
void fragment() {
	float v = UV.y - TIME * speed;
	vec3 base = texture(rubber, vec2(UV.x, v * 1.3)).rgb * 0.34;
	float side = abs(UV.x - 0.5) * 2.0;
	float band = fract(v * 2.0 + side * 0.55);
	float chev = smoothstep(0.0, 0.05, band) * (1.0 - smoothstep(0.30, 0.36, band));
	chev *= 1.0 - smoothstep(0.86, 0.98, side);
	vec3 stripe = vec3(0.82, 0.6, 0.12);
	ALBEDO = mix(base, stripe * (0.75 + base.r), chev * 0.9);
	ROUGHNESS = mix(0.92, 0.55, chev);
	NORMAL_MAP = texture(rubber_n, vec2(UV.x, v * 1.3)).rgb;
	NORMAL_MAP_DEPTH = 0.6;
	ALBEDO *= 1.0 - smoothstep(0.78, 1.0, side) * 0.45;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("rubber", _tex("rubber_color")); m.set_shader_parameter("rubber_n", _tex("rubber_normal"))
	m.set_shader_parameter("speed", BeltSim.BASE_SPEED)
	_mats["belt"] = m
	return m

# --- mesh helpers --------------------------------------------------------------------------------------------------

static func _box(size: Vector3, pos: Vector3, mat: Material, parent: Node3D, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = size
	mi.mesh = bm; mi.position = pos; mi.rotation_degrees = rot; mi.material_override = mat
	parent.add_child(mi)
	return mi

static func _cyl(r_top: float, r_bot: float, h: float, pos: Vector3, mat: Material, parent: Node3D, seg := 20, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = r_top; cm.bottom_radius = r_bot; cm.height = h; cm.radial_segments = seg; cm.rings = 1
	mi.mesh = cm; mi.position = pos; mi.rotation_degrees = rot; mi.material_override = mat
	parent.add_child(mi)
	return mi

## Flat shaded copy of a mesh surface with the vertices moved by `f(Vector3) -> Vector3` and a colour from `col(Vector3) -> Color`.
static func _shaded(src: Mesh, f: Callable, col: Callable) -> ArrayMesh:
	var arrays := src.surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, idx.size(), 3):
		var a: Vector3 = f.call(v[idx[i]]); var b: Vector3 = f.call(v[idx[i + 1]]); var c: Vector3 = f.call(v[idx[i + 2]])
		var n := (b - a).cross(c - a).normalized()
		var tint: Color = col.call((a + b + c) / 3.0)
		for p: Vector3 in [a, b, c]:
			st.set_color(tint); st.set_normal(n); st.add_vertex(p)
	return st.commit()

static func _noise(p: Vector3, salt: float) -> float:
	var h := sin(p.dot(Vector3(12.9898, 78.233, 37.719)) * 43758.5453 + salt * 17.13)
	return h - floorf(h)   # 0..1

## One irregular chunk of rock, ore or coal around the origin.
static func _lump(radius: float, salt: float, squash: float, tint: Color) -> ArrayMesh:
	var sm := SphereMesh.new(); sm.radius = 1.0; sm.height = 2.0; sm.radial_segments = 7; sm.rings = 4
	return _shaded(sm, func(p: Vector3) -> Vector3:
		var j := 0.72 + 0.5 * _noise((p * 3.1).snapped(Vector3.ONE * 0.01), salt)
		return Vector3(p.x * j, p.y * j * squash, p.z * j) * radius,
		func(c: Vector3) -> Color:
			var s := 0.78 + 0.34 * _noise(c * 5.0, salt + 3.0)
			return Color(tint.r * s, tint.g * s, tint.b * s, tint.a))

static func _merge(parts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for e: Array in parts:
		var m: Mesh = e[0]
		var xf: Transform3D = e[1]
		var arrays := m.surface_get_arrays(0)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var order := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null: order = arrays[Mesh.ARRAY_INDEX]
		else:
			order.resize(v.size())
			for i in v.size(): order[i] = i
		for i in order:
			st.set_color(cols[i] if not cols.is_empty() else Color.WHITE)
			st.set_normal((xf.basis * nrm[i]).normalized()); st.add_vertex(xf * v[i])
	return st.commit()

static func _cylmesh(radius: float, height: float, col: Color) -> ArrayMesh:
	var cm := CylinderMesh.new(); cm.top_radius = radius; cm.bottom_radius = radius; cm.height = height; cm.radial_segments = 12; cm.rings = 1
	return _shaded(cm, func(p: Vector3) -> Vector3: return p, func(_c: Vector3) -> Color: return col)

static func _boxmesh(size: Vector3, col: Color) -> ArrayMesh:
	var bm := BoxMesh.new(); bm.size = size
	return _shaded(bm, func(p: Vector3) -> Vector3: return p, func(_c: Vector3) -> Color: return col)

# --- items ---------------------------------------------------------------------------------------------------------

## The mesh of one item (about 0.2 m), vertex coloured; its origin is the middle of its underside.
static func item_mesh(item: String) -> ArrayMesh:
	if _item_meshes.has(item): return _item_meshes[item]
	var col := FactoryItems.color_of(item)
	var m: ArrayMesh
	match FactoryItems.shape_of(item):
		"pile":
			var parts: Array = []
			for i in 5:
				var a := float(i) * 1.37
				var pos := Vector3(cos(a) * 0.05, 0.03, sin(a) * 0.05) if i < 4 else Vector3(0, 0.07, 0)
				parts.append([_lump(0.055 + 0.01 * (i % 2), float(i) * 2.3 + 1.0, 0.7, col), Transform3D(Basis(), pos)])
			m = _merge(parts)
		"plate":
			var base := _boxmesh(Vector3(0.24, 0.035, 0.17), col.darkened(0.12))
			var top := _boxmesh(Vector3(0.2, 0.012, 0.13), col.lightened(0.14))
			m = _merge([[base, Transform3D(Basis(), Vector3(0, 0.0175, 0))], [top, Transform3D(Basis(), Vector3(0, 0.041, 0))]])
		"pane":
			m = _merge([[_boxmesh(Vector3(0.22, 0.026, 0.22), Color(col.r, col.g, col.b, 0.55)), Transform3D(Basis(), Vector3(0, 0.013, 0))]])
		"brick":
			var b := _boxmesh(Vector3(0.21, 0.085, 0.1), col)
			var groove := _boxmesh(Vector3(0.17, 0.02, 0.07), col.lightened(0.1))
			m = _merge([[b, Transform3D(Basis(), Vector3(0, 0.0425, 0))], [groove, Transform3D(Basis(), Vector3(0, 0.088, 0))]])
		"log":
			var cm := CylinderMesh.new(); cm.top_radius = 0.065; cm.bottom_radius = 0.065; cm.height = 0.26; cm.radial_segments = 9; cm.rings = 1
			var bark := _shaded(cm, func(p: Vector3) -> Vector3: return p, func(c: Vector3) -> Color:
				var s := 0.82 + 0.3 * _noise(c * 9.0, 4.0)
				return Color(col.r * s, col.g * s, col.b * s) if absf(c.y) < 0.12 else col.lightened(0.45))
			m = _merge([[bark, Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(0, 0.065, 0))]])
		"gear":
			var parts: Array = []
			for i in 4: parts.append([_boxmesh(Vector3(0.2, 0.035, 0.07), col), Transform3D(Basis(Vector3.UP, float(i) * PI * 0.25), Vector3(0, 0.0175, 0))])
			parts.append([_boxmesh(Vector3(0.085, 0.05, 0.085), col.darkened(0.4)), Transform3D(Basis(), Vector3(0, 0.03, 0))])
			m = _merge(parts)
		"spool":
			m = _merge([[_cylmesh(0.092, 0.016, col.darkened(0.45)), Transform3D(Basis(), Vector3(0, 0.008, 0))],
				[_cylmesh(0.058, 0.09, col), Transform3D(Basis(), Vector3(0, 0.06, 0))],
				[_cylmesh(0.092, 0.016, col.darkened(0.45)), Transform3D(Basis(), Vector3(0, 0.112, 0))]])
		"board":
			m = _merge([[_boxmesh(Vector3(0.23, 0.018, 0.17), col), Transform3D(Basis(), Vector3(0, 0.009, 0))],
				[_boxmesh(Vector3(0.07, 0.02, 0.07), Color(0.1, 0.1, 0.12)), Transform3D(Basis(), Vector3(-0.04, 0.028, 0.0))],
				[_boxmesh(Vector3(0.04, 0.016, 0.03), Color(0.1, 0.1, 0.12)), Transform3D(Basis(), Vector3(0.055, 0.026, -0.04))],
				[_boxmesh(Vector3(0.1, 0.006, 0.014), Color(0.9, 0.75, 0.3)), Transform3D(Basis(), Vector3(0.0, 0.021, 0.065))]])
		"motor":
			m = _merge([[_cylmesh(0.07, 0.15, col), Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(0, 0.07, 0))],
				[_cylmesh(0.075, 0.025, col.darkened(0.5)), Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(0.085, 0.07, 0))],
				[_cylmesh(0.02, 0.08, Color(0.75, 0.78, 0.82)), Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(-0.11, 0.07, 0))],
				[_boxmesh(Vector3(0.12, 0.02, 0.1), col.darkened(0.55)), Transform3D(Basis(), Vector3(0, 0.01, 0))]])
		_:
			var lump := _lump(0.085, float(FactoryItems.idx(item)) * 1.7 + 0.5, 0.78, col)
			m = _merge([[lump, Transform3D(Basis(), Vector3(0, 0.06, 0))]])
	_item_meshes[item] = m
	return m

static func item_material(item: String) -> StandardMaterial3D:
	var key := "item_" + item
	if _mats.has(key): return _mats[key]
	var shape := FactoryItems.shape_of(item)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.45 if shape in ["plate", "pane"] else 0.85
	m.metallic = 0.75 if shape == "plate" else (0.6 if shape in ["gear", "motor"] else 0.0)
	if shape == "pane":
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.roughness = 0.08
	if FactoryItems.color_of(item).get_luminance() < 0.2 and shape == "lump": m.roughness = 0.5   # coal glints
	_mats[key] = m
	return m

# --- belt tiles ----------------------------------------------------------------------------------------------------

## Cell-local position, forward and right at parameter t of a belt tile. kind: "flat", "up", "down", "corner_r", "corner_l". The tile
## faces -Z (direction 0) and lies in the cell [-0.5, 0.5]^2; y = 0 is the cell floor.
static func tile_path(kind: String, t: float) -> Array:
	if kind == "flat" or kind == "up" or kind == "down":
		var s := 0.0 if kind == "flat" else (1.0 if kind == "up" else -1.0)
		var f := Vector3(0, s, -1).normalized()
		return [Vector3(0, SURF + s * t, 0.5 - t), f, Vector3(1, 0, 0)]
	var sgn := 1.0 if kind == "corner_r" else -1.0
	var th := t * PI * 0.5
	var pivot := Vector3(0.5 * sgn, 0, -0.5)
	var pos := pivot + Vector3(-sin(th) * sgn, 0, cos(th)) * 0.5
	pos.y = SURF
	var f2 := Vector3(-cos(th) * sgn, 0, -sin(th))
	return [pos, f2, f2.cross(Vector3.UP).normalized()]

## One belt tile mesh: surface 0 the running surface (belt shader), surface 1 the frame.
static func belt_tile(kind: String) -> ArrayMesh:
	if _belt_meshes.has(kind): return _belt_meshes[kind]
	var curved := kind.begins_with("corner")
	var n := 10 if curved else 1
	var deck := SurfaceTool.new(); deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	var frame := SurfaceTool.new(); frame.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var t0 := float(i) / n
		var t1 := float(i + 1) / n
		var a := tile_path(kind, t0)
		var b := tile_path(kind, t1)
		var pa: Vector3 = a[0]; var pb: Vector3 = b[0]
		var ra: Vector3 = a[2]; var rb: Vector3 = b[2]
		_quad(deck, pa - ra * HALF_W, pa + ra * HALF_W, pb + rb * HALF_W, pb - rb * HALF_W, Vector2(0, t0), Vector2(1, t0), Vector2(1, t1), Vector2(0, t1))
		for side in [-1.0, 1.0]:
			var x0 := HALF_W if side > 0 else -0.5
			var x1 := 0.5 if side > 0 else -HALF_W
			var A0 := pa + ra * x0; var A1 := pa + ra * x1; var B0 := pb + rb * x0; var B1 := pb + rb * x1
			var bot_a := 0.0
			var bot_b := 0.0
			if kind == "down": bot_a = pa.y - SURF; bot_b = pb.y - SURF
			var h := RAIL_H - SURF
			var at0 := A0 + Vector3.UP * h; var at1 := A1 + Vector3.UP * h; var bt0 := B0 + Vector3.UP * h; var bt1 := B1 + Vector3.UP * h
			var ab0 := Vector3(A0.x, bot_a, A0.z); var ab1 := Vector3(A1.x, bot_a, A1.z); var bb0 := Vector3(B0.x, bot_b, B0.z); var bb1 := Vector3(B1.x, bot_b, B1.z)
			var u0 := Vector2(0, 0); var u1 := Vector2(1, 0); var u2 := Vector2(1, 1); var u3 := Vector2(0, 1)
			_quad(frame, at0, at1, bt1, bt0, u0, u1, u2, u3)
			_quad(frame, ab0, at0, bt0, bb0, u0, u1, u2, u3)
			_quad(frame, at1, ab1, bb1, bt1, u0, u1, u2, u3)
			if i == 0: _quad(frame, ab1, ab0, at0, at1, u0, u1, u2, u3)
			if i == n - 1: _quad(frame, bb0, bb1, bt1, bt0, u0, u1, u2, u3)
	deck.generate_normals(); frame.generate_normals()
	deck.generate_tangents()
	var mesh := deck.commit()
	frame.commit(mesh)
	mesh.surface_set_material(0, belt_material())
	mesh.surface_set_material(1, matte("metal", Color(0.34, 0.37, 0.42), 1.2))   # painted steel, matt: the sides mirrored the scenery like a picture
	_belt_meshes[kind] = mesh
	return mesh

## A quad of two triangles; the winding is fixed per call site, faces are tested in the pictures.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	for p: Array in [[a, ua], [c, uc], [b, ub], [a, ua], [d, ud], [c, uc]]:
		st.set_uv(p[1]); st.add_vertex(p[0])

# --- props -----------------------------------------------------------------------------------------------------------

static func root(name_: String) -> Node3D:
	var n := Node3D.new(); n.name = name_
	return n

static func crate_model(item: String) -> Node3D:
	var r := root("crate")
	var col := FactoryItems.color_of(item)
	_box(Vector3(0.56, 0.26, 0.56), Vector3(0, -0.07, 0), galvanised(), r)
	_box(Vector3(0.6, 0.05, 0.6), Vector3(0, -0.175, 0), steel(Color(0.35, 0.38, 0.42)), r)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]: _box(Vector3(0.06, 0.3, 0.06), Vector3(sx * 0.27, -0.05, sz * 0.27), steel(Color(0.45, 0.48, 0.54)), r)
	_box(Vector3(0.58, 0.05, 0.58), Vector3(0, 0.07, 0), paint(col.darkened(0.15)), r)
	var parts: Array = []
	for i in 7:
		var a := float(i) * 2.1
		var rad := 0.0 if i == 0 else 0.13
		parts.append([item_mesh(item), Transform3D(Basis(Vector3.UP, a * 1.7).scaled(Vector3.ONE * (1.35 if i == 0 else 1.1)), Vector3(cos(a) * rad, 0.095 + (0.045 if i == 0 else 0.0), sin(a) * rad))])
	var heap := MeshInstance3D.new()
	heap.mesh = _merge(parts); heap.material_override = item_material(item)
	r.add_child(heap)
	return r

static func heap_model(item: String) -> Node3D:
	var r := root("heap")
	var parts: Array = []
	var rng := RandomNumberGenerator.new(); rng.seed = 11
	for i in 26:
		var ring := 0.0 if i == 0 else (0.18 if i < 7 else 0.36)
		var a := rng.randf() * TAU
		var h := 0.46 if i == 0 else (0.28 if i < 7 else 0.07)
		var s := 2.2 if i < 7 else 1.8
		var pos := Vector3(cos(a) * ring * rng.randf_range(0.6, 1.1), -0.35 + h * 0.5 - 0.12, sin(a) * ring * rng.randf_range(0.6, 1.1))
		parts.append([item_mesh(item), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s * rng.randf_range(0.85, 1.2)), pos)])
	var mi := MeshInstance3D.new(); mi.mesh = _merge(parts); mi.material_override = item_material(item)
	r.add_child(mi)
	return r

static func machine_model(kind: String) -> Node3D:
	match kind:
		"drill": return _drill()
		"smelter": return _smelter()
		"hopper": return _hopper()
		"sorter": return _sorter()
		"bin": return _bin()
		"assembler": return _assembler()
		"generator": return _generator()
		"waterwheel": return _waterwheel()
		"pylon": return _pylon()
		"splitter": return _router(true)
		"merger": return _router(false)
		"tunnel_in": return _tunnel(true)
		"tunnel_out": return _tunnel(false)
		"silo": return _silo()
		"loader": return _loader(true)
		"unloader": return _loader(false)
		"board": return _board()
		"monitor": return _monitor()
	var own := MlModels.model(kind)
	return own if own != null else _generic(kind)

## A machine without a model of its own: a painted housing on feet with a hazard band and a top plate.
static func _generic(kind: String) -> Node3D:
	var r := root(kind)
	var dark := steel(Color(0.28, 0.3, 0.34))
	_box(Vector3(0.94, 0.12, 0.94), Vector3(0, -0.44, 0), dark, r)
	_box(Vector3(0.84, 0.6, 0.84), Vector3(0, -0.08, 0), paint(Color(0.3, 0.55, 0.75)), r)
	_box(Vector3(0.9, 0.06, 0.9), Vector3(0, 0.25, 0), dark, r)
	_box(Vector3(0.86, 0.08, 0.86), Vector3(0, -0.2, 0), paint(Color(0.95, 0.7, 0.1)), r)
	_cyl(0.14, 0.14, 0.14, Vector3(0, 0.35, 0), steel(Color(0.7, 0.72, 0.76)), r, 14)
	return r

static func _drill() -> Node3D:
	var r := root("drill")
	var orange := paint(Color(0.95, 0.55, 0.1))
	var dark := steel(Color(0.3, 0.32, 0.36))
	_box(Vector3(0.94, 0.16, 0.94), Vector3(0, -0.42, 0), dark, r)
	_cyl(0.3, 0.3, 0.42, Vector3(0, -0.13, 0), orange, r, 24)
	_cyl(0.34, 0.34, 0.06, Vector3(0, 0.1, 0), dark, r, 24)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]: _box(Vector3(0.06, 0.78, 0.06), Vector3(sx * 0.4, -0.01, sz * 0.4), steel(Color(0.85, 0.5, 0.1)), r)
	for y in [-0.2, 0.15]:
		_box(Vector3(0.86, 0.04, 0.04), Vector3(0, y, 0.4), dark, r); _box(Vector3(0.86, 0.04, 0.04), Vector3(0, y, -0.4), dark, r)
		_box(Vector3(0.04, 0.04, 0.86), Vector3(0.4, y, 0), dark, r); _box(Vector3(0.04, 0.04, 0.86), Vector3(-0.4, y, 0), dark, r)
	_box(Vector3(0.94, 0.07, 0.94), Vector3(0, 0.385, 0), dark, r)
	_cyl(0.1, 0.1, 0.22, Vector3(0, 0.26, 0), steel(Color(0.7, 0.72, 0.76)), r, 16)
	_cyl(0.05, 0.05, 0.18, Vector3(0, -0.5, 0), steel(Color(0.8, 0.8, 0.84)), r, 12)
	_cyl(0.07, 0.07, 0.12, Vector3(0.36, 0.0, 0.0), dark, r, 12, Vector3(0, 0, 90))
	return r

static func _smelter() -> Node3D:
	var r := root("smelter")
	var dark := steel(Color(0.22, 0.24, 0.28))
	var frame := steel(Color(0.4, 0.42, 0.46))
	_box(Vector3(0.94, 0.62, 0.94), Vector3(0, -0.19, 0), brick(), r)
	_box(Vector3(0.98, 0.08, 0.98), Vector3(0, 0.16, 0), dark, r)
	_box(Vector3(0.98, 0.1, 0.98), Vector3(0, -0.45, 0), concrete(), r)
	_cyl(0.15, 0.17, 0.34, Vector3(0.24, 0.37, 0.22), brick(Color(0.7, 0.55, 0.5)), r, 14)
	_cyl(0.19, 0.19, 0.05, Vector3(0.24, 0.5, 0.22), dark, r, 14)
	_box(Vector3(0.5, 0.34, 0.05), Vector3(0, -0.22, -0.47), plain(Color(0.03, 0.03, 0.035)), r)
	for s in [-1.0, 1.0]: _box(Vector3(0.07, 0.4, 0.07), Vector3(s * 0.285, -0.2, -0.49), frame, r)
	_box(Vector3(0.64, 0.07, 0.07), Vector3(0, -0.01, -0.49), frame, r)
	_box(Vector3(0.64, 0.05, 0.07), Vector3(0, -0.42, -0.49), frame, r)
	_box(Vector3(0.3, 0.1, 0.3), Vector3(-0.22, 0.25, 0.1), dark, r)
	_box(Vector3(0.24, 0.12, 0.04), Vector3(0.0, -0.02, 0.47), paint(Color(0.9, 0.55, 0.12)), r)
	return r

static func _hopper() -> Node3D:
	var r := root("hopper")
	var gal := galvanised()
	var amber := paint(Color(0.95, 0.7, 0.1))
	var fun := _cyl(0.72, 0.2, 0.7, Vector3(0, 0.05, 0), gal, r, 4, Vector3(0, 45, 0))
	fun.material_override = _double(gal)
	_cyl(0.19, 0.19, 0.3, Vector3(0, -0.35, 0), steel(Color(0.55, 0.58, 0.62)), r, 4, Vector3(0, 45, 0))
	for s in [-1.0, 1.0]:
		_box(Vector3(1.0, 0.07, 0.07), Vector3(0, 0.46, s * 0.465), amber, r)
		_box(Vector3(0.07, 0.07, 1.0), Vector3(s * 0.465, 0.46, 0), amber, r)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]: _box(Vector3(0.07, 0.5, 0.07), Vector3(sx * 0.465, 0.22, sz * 0.465), steel(Color(0.35, 0.38, 0.42)), r)
	_box(Vector3(0.36, 0.06, 0.36), Vector3(0, -0.47, 0), steel(Color(0.3, 0.32, 0.36)), r)
	return r

static func _double(m: StandardMaterial3D) -> StandardMaterial3D:
	var d := m.duplicate() as StandardMaterial3D
	d.cull_mode = BaseMaterial3D.CULL_DISABLED
	return d

static func _sorter() -> Node3D:
	var r := root("sorter")
	var dark := steel(Color(0.28, 0.3, 0.34))
	_box(Vector3(0.94, 0.14, 0.94), Vector3(0, -0.43, 0), dark, r)
	_box(Vector3(0.66, 0.42, 0.66), Vector3(0, -0.15, 0), paint(Color(0.2, 0.5, 0.85)), r)
	_box(Vector3(0.7, 0.05, 0.7), Vector3(0, 0.08, 0), dark, r)
	var white := plain(Color(0.95, 0.95, 0.9), 0.0, 0.5)
	var flap := Node3D.new(); flap.name = "flap"; flap.position = Vector3(0, 0.12, 0.06); r.add_child(flap)   # the pointer: MachineView sweeps it side to side while the machine sorts
	_box(Vector3(0.1, 0.03, 0.3), Vector3.ZERO, white, flap)
	var head := MeshInstance3D.new()
	var pm := PrismMesh.new(); pm.size = Vector3(0.3, 0.2, 0.03); pm.left_to_right = 0.5
	head.mesh = pm; head.material_override = white; head.rotation_degrees = Vector3(-90, 0, 0); head.position = Vector3(0, 0.005, -0.25)
	flap.add_child(head)
	for sx in [-1.0, 1.0]: _cyl(0.07, 0.07, 0.1, Vector3(sx * 0.37, -0.15, 0), plain(Color(0.9, 0.6, 0.1), 0.2, 0.5), r, 12, Vector3(0, 0, 90))
	_cyl(0.08, 0.08, 0.1, Vector3(0, -0.15, -0.37), plain(Color(0.3, 0.85, 0.4), 0.2, 0.5), r, 12, Vector3(90, 0, 0))
	return r

static func _bin() -> Node3D:
	var r := root("bin")
	var gal := galvanised()
	var amber := paint(Color(0.95, 0.7, 0.1))
	_box(Vector3(0.96, 0.08, 0.96), Vector3(0, -0.46, 0), steel(Color(0.3, 0.32, 0.36)), r)
	for s in [-1.0, 1.0]:
		_box(Vector3(0.96, 0.82, 0.05), Vector3(0, -0.01, s * 0.455), gal, r)
		_box(Vector3(0.05, 0.82, 0.86), Vector3(s * 0.455, -0.01, 0), gal, r)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]: _box(Vector3(0.09, 0.9, 0.09), Vector3(sx * 0.45, 0.0, sz * 0.45), steel(Color(0.34, 0.37, 0.42)), r)
	for s in [-1.0, 1.0]:
		_box(Vector3(1.0, 0.06, 0.08), Vector3(0, 0.46, s * 0.46), amber, r)
		_box(Vector3(0.08, 0.06, 0.84), Vector3(s * 0.46, 0.46, 0), amber, r)
	_box(Vector3(0.86, 0.04, 0.86), Vector3(0, -0.4, 0), plain(Color(0.07, 0.07, 0.08)), r)
	return r

# --- wave 2 machines (docs/FACTORY.md section 4); every model faces -Z --------------------------------------------------------------

## An arrow on a machine's top, pointing -Z (the way things go).
static func _arrow(r: Node3D, y: float, color: Color, z := 0.0, scale_ := 1.0) -> void:
	var white := plain(color, 0.0, 0.5)
	_box(Vector3(0.1, 0.03, 0.26) * Vector3(scale_, 1, scale_), Vector3(0, y, z + 0.07 * scale_), white, r)
	var head := MeshInstance3D.new()
	var pm := PrismMesh.new(); pm.size = Vector3(0.3 * scale_, 0.2 * scale_, 0.03); pm.left_to_right = 0.5
	head.mesh = pm; head.material_override = white; head.rotation_degrees = Vector3(-90, 0, 0); head.position = Vector3(0, y, z - 0.12 * scale_)
	r.add_child(head)

static func _assembler() -> Node3D:
	var r := root("assembler")
	var dark := steel(Color(0.25, 0.27, 0.31))
	var teal := paint(Color(0.15, 0.6, 0.62))
	_box(Vector3(0.96, 0.12, 0.96), Vector3(0, -0.44, 0), dark, r)
	_box(Vector3(0.86, 0.62, 0.86), Vector3(0, -0.07, 0), teal, r)
	_box(Vector3(0.9, 0.05, 0.9), Vector3(0, 0.26, 0), dark, r)
	# a window onto the work area with a lit panel behind
	_box(Vector3(0.5, 0.3, 0.03), Vector3(0, -0.02, -0.44), plain(Color(0.05, 0.08, 0.1)), r)
	_box(Vector3(0.44, 0.24, 0.02), Vector3(0, -0.02, -0.455), plain(Color(0.55, 0.85, 0.95), 0.0, 0.2, 0.5), r)
	# robot arm
	_cyl(0.09, 0.11, 0.1, Vector3(0.0, 0.34, 0.05), dark, r, 14)
	var arm := Node3D.new(); arm.name = "arm"; arm.position = Vector3(0.0, 0.39, 0.05); r.add_child(arm)   # MachineView swings it round the base while the machine works
	_box(Vector3(0.07, 0.3, 0.07), Vector3(0.0, 0.11, 0.0), paint(Color(0.95, 0.6, 0.1)), arm, Vector3(0, 0, 20))
	_box(Vector3(0.07, 0.22, 0.07), Vector3(0.1, 0.27, -0.05), paint(Color(0.95, 0.6, 0.1)), arm, Vector3(0, 0, -50))
	_cyl(0.035, 0.035, 0.1, Vector3(0.17, 0.35, -0.07), steel(Color(0.75, 0.78, 0.82)), arm, 10, Vector3(0, 0, 90))
	for s in [-1.0, 1.0]: _box(Vector3(0.06, 0.1, 0.03), Vector3(s * 0.36, -0.28, -0.44), plain(Color(0.9, 0.6, 0.1), 0.2, 0.5), r)
	return r

static func _generator() -> Node3D:
	var r := root("generator")
	var dark := steel(Color(0.22, 0.24, 0.28))
	var red := paint(Color(0.8, 0.22, 0.16))
	_box(Vector3(0.96, 0.1, 0.96), Vector3(0, -0.45, 0), dark, r)
	_box(Vector3(0.84, 0.52, 0.84), Vector3(0, -0.14, 0), red, r)
	for i in 5: _box(Vector3(0.86, 0.025, 0.04), Vector3(0, -0.34 + float(i) * 0.1, -0.43), dark, r)
	_box(Vector3(0.9, 0.05, 0.9), Vector3(0, 0.14, 0), dark, r)
	# coil rings on the top and an exhaust stack
	for i in 3: _cyl(0.21, 0.21, 0.05, Vector3(-0.12, 0.2 + float(i) * 0.06, -0.1), plain(Color(0.85, 0.5, 0.25), 0.7, 0.4), r, 16)
	_cyl(0.07, 0.09, 0.4, Vector3(0.28, 0.36, 0.25), dark, r, 12)
	_cyl(0.1, 0.1, 0.04, Vector3(0.28, 0.58, 0.25), steel(Color(0.5, 0.52, 0.56)), r, 12)
	_box(Vector3(0.3, 0.14, 0.04), Vector3(0.12, -0.2, 0.43), paint(Color(0.95, 0.8, 0.15)), r)
	_box(Vector3(0.18, 0.2, 0.06), Vector3(0.0, -0.16, -0.45), plain(Color(0.06, 0.06, 0.07)), r)
	# a cooling fan on the front: the node "fan" is turned by MachineView while the machine runs (the housing behind it stands still)
	_cyl(0.14, 0.14, 0.03, Vector3(-0.26, -0.14, -0.433), plain(Color(0.06, 0.06, 0.07)), r, 18, Vector3(90, 0, 0))
	var fan := Node3D.new(); fan.name = "fan"; fan.position = Vector3(-0.26, -0.14, -0.455); r.add_child(fan)
	for i in 4: _box(Vector3(0.24, 0.045, 0.015), Vector3.ZERO, steel(Color(0.7, 0.72, 0.76)), fan, Vector3(0, 0, 45.0 * i))
	_cyl(0.035, 0.035, 0.04, Vector3(0, 0, -0.005), dark, fan, 10, Vector3(90, 0, 0))
	return r

## A wooden wheel on two posts: the node "wheel" is turned by MachineView while water runs past it.
static func _waterwheel() -> Node3D:
	var r := root("waterwheel")
	var wood := plain(Color(0.56, 0.38, 0.2), 0.0, 0.85)
	var dark := steel(Color(0.22, 0.24, 0.28))
	_box(Vector3(0.96, 0.1, 0.96), Vector3(0, -0.45, 0), concrete(), r)
	for sx in [-1.0, 1.0]: _box(Vector3(0.1, 0.78, 0.16), Vector3(sx * 0.4, -0.04, 0), dark, r)
	var w := Node3D.new(); w.name = "wheel"; w.position = Vector3(0, -0.02, 0); r.add_child(w)
	_cyl(0.07, 0.07, 0.84, Vector3.ZERO, dark, w, 10, Vector3(0, 0, 90))
	for side in [-1.0, 1.0]:
		_cyl(0.43, 0.43, 0.04, Vector3(side * 0.24, 0, 0), wood, w, 24, Vector3(0, 0, 90))
	for i in 8:
		var a := TAU * float(i) / 8.0
		_box(Vector3(0.5, 0.2, 0.05), Vector3(0, sin(a) * 0.36, cos(a) * 0.36), wood, w, Vector3(rad_to_deg(-a), 0, 0))
	return r

static func _pylon() -> Node3D:
	var r := root("pylon")
	var gal := steel(Color(0.55, 0.58, 0.64))
	_box(Vector3(0.5, 0.08, 0.5), Vector3(0, -0.46, 0), concrete(), r)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]: _box(Vector3(0.05, 1.0, 0.05), Vector3(sx * 0.1, 0.04, sz * 0.1) * Vector3(1, 1, 1), gal, r, Vector3(sz * 3.0, 0, -sx * 3.0))
	for y in [-0.3, -0.1, 0.1, 0.3]: _box(Vector3(0.24, 0.025, 0.025), Vector3(0, y, 0.1), gal, r); _box(Vector3(0.24, 0.025, 0.025), Vector3(0, y, -0.1), gal, r)
	for y in [0.32, 0.12]:
		_box(Vector3(0.9, 0.04, 0.05), Vector3(0, y + 0.1, 0), gal, r)
		for sx in [-1.0, 1.0]: _cyl(0.03, 0.03, 0.12, Vector3(sx * 0.42, y + 0.03, 0), plain(Color(0.85, 0.8, 0.7), 0.0, 0.3), r, 8)
	_cyl(0.025, 0.025, 0.12, Vector3(0, 0.55, 0), gal, r, 8)
	return r

## Splitter (true): one belt in at the back, three ways out; merger (false): three ways in, one belt out at the front.
static func _router(split: bool) -> Node3D:
	var r := root("splitter" if split else "merger")
	var dark := steel(Color(0.28, 0.3, 0.34))
	var col := paint(Color(0.9, 0.5, 0.12) if split else Color(0.55, 0.35, 0.8))
	_box(Vector3(0.96, 0.12, 0.96), Vector3(0, -0.44, 0), dark, r)
	_box(Vector3(0.7, 0.4, 0.7), Vector3(0, -0.18, 0), col, r)
	_box(Vector3(0.9, 0.05, 0.9), Vector3(0, 0.06, 0), dark, r)
	var white := plain(Color(0.95, 0.95, 0.9), 0.0, 0.5)
	# the arrows: the stem on the single side, branches towards the three sides
	if split:
		_box(Vector3(0.08, 0.025, 0.36), Vector3(0, 0.1, 0.2), white, r)
		_box(Vector3(0.08, 0.025, 0.3), Vector3(0, 0.1, -0.2), white, r)
		_box(Vector3(0.62, 0.025, 0.08), Vector3(0, 0.1, 0.02), white, r)
	else:
		_box(Vector3(0.08, 0.025, 0.36), Vector3(0, 0.1, -0.2), white, r)
		_box(Vector3(0.08, 0.025, 0.3), Vector3(0, 0.1, 0.2), white, r)
		_box(Vector3(0.62, 0.025, 0.08), Vector3(0, 0.1, -0.02), white, r)
	var head := MeshInstance3D.new()
	var pm := PrismMesh.new(); pm.size = Vector3(0.24, 0.18, 0.025); pm.left_to_right = 0.5
	head.mesh = pm; head.material_override = white; head.rotation_degrees = Vector3(-90, 0, 0); head.position = Vector3(0, 0.1, -0.36)
	r.add_child(head)
	# ports: green where things leave, amber where they enter
	var out_m := plain(Color(0.3, 0.85, 0.4), 0.2, 0.5)
	var in_m := plain(Color(0.9, 0.6, 0.1), 0.2, 0.5)
	for s in [-1.0, 1.0]: _cyl(0.08, 0.08, 0.1, Vector3(s * 0.38, -0.18, 0), out_m if split else in_m, r, 12, Vector3(0, 0, 90))
	_cyl(0.08, 0.08, 0.1, Vector3(0, -0.18, -0.38), out_m if split else out_m, r, 12, Vector3(90, 0, 0))
	_cyl(0.08, 0.08, 0.1, Vector3(0, -0.18, 0.38), in_m if split else in_m, r, 12, Vector3(90, 0, 0))
	return r

static func _tunnel(entrance: bool) -> Node3D:
	var r := root("tunnel_in" if entrance else "tunnel_out")
	var dark := steel(Color(0.2, 0.22, 0.26))
	_box(Vector3(0.98, 0.9, 0.98), Vector3(0, -0.04, 0), concrete(), r)
	_box(Vector3(1.0, 0.06, 1.0), Vector3(0, 0.44, 0), dark, r)
	# the portal on the face where items go in (the back) or come out (the front)
	var z := 0.495 if entrance else -0.495
	_box(Vector3(0.62, 0.52, 0.03), Vector3(0, -0.2, z), plain(Color(0.02, 0.02, 0.03)), r)
	_box(Vector3(0.7, 0.07, 0.05), Vector3(0, 0.1, z), paint(Color(0.95, 0.7, 0.1)), r)
	for s in [-1.0, 1.0]: _box(Vector3(0.07, 0.6, 0.05), Vector3(s * 0.34, -0.19, z), paint(Color(0.95, 0.7, 0.1)), r)
	_arrow(r, 0.49, Color(0.3, 0.9, 0.5) if not entrance else Color(0.95, 0.65, 0.15), 0.0, 0.9)
	return r

static func _silo() -> Node3D:
	var r := root("silo")
	var gal := galvanised()
	_box(Vector3(0.98, 0.08, 0.98), Vector3(0, -0.46, 0), steel(Color(0.3, 0.32, 0.36)), r)
	_cyl(0.43, 0.43, 0.62, Vector3(0, -0.11, 0), gal, r, 24)
	for y in [-0.3, -0.1, 0.1]: _cyl(0.445, 0.445, 0.035, Vector3(0, y, 0), steel(Color(0.35, 0.38, 0.42)), r, 24)
	_cyl(0.12, 0.43, 0.2, Vector3(0, 0.3, 0), gal, r, 24)
	_cyl(0.1, 0.1, 0.08, Vector3(0, 0.44, 0), paint(Color(0.95, 0.7, 0.1)), r, 12)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]: _box(Vector3(0.07, 0.4, 0.07), Vector3(sx * 0.4, -0.28, sz * 0.4), steel(Color(0.34, 0.37, 0.42)), r)
	_cyl(0.07, 0.07, 0.1, Vector3(0, -0.5, -0.4), plain(Color(0.3, 0.85, 0.4), 0.2, 0.5), r, 12, Vector3(90, 0, 0))
	_box(Vector3(0.08, 0.5, 0.02), Vector3(0.0, -0.05, -0.43), plain(Color(0.9, 0.9, 0.85), 0.0, 0.6), r)
	return r

static func _loader(loading: bool) -> Node3D:
	var r := root("loader" if loading else "unloader")
	var dark := steel(Color(0.26, 0.28, 0.32))
	var yellow := paint(Color(0.95, 0.72, 0.1) if loading else Color(0.3, 0.7, 0.35))
	_box(Vector3(0.96, 0.12, 0.96), Vector3(0, -0.44, 0), dark, r)
	_box(Vector3(0.7, 0.34, 0.7), Vector3(0, -0.2, 0), yellow, r)
	# a chute towards the vehicle (the front, -Z) leaning down for the loader, up for the unloader
	var chute := _box(Vector3(0.36, 0.05, 0.62), Vector3(0, 0.0 if loading else 0.02, -0.4), steel(Color(0.6, 0.63, 0.68)), r, Vector3(-28 if loading else 28, 0, 0))
	chute.name = "Chute"
	for s in [-1.0, 1.0]: _box(Vector3(0.03, 0.1, 0.6), Vector3(s * 0.19, 0.03, -0.4), dark, r, Vector3(-28 if loading else 28, 0, 0))
	# a hopper on the side the belts come from
	var fun := _cyl(0.3, 0.12, 0.26, Vector3(0, 0.12, 0.2), steel(Color(0.5, 0.53, 0.58)), r, 4, Vector3(0, 45, 0))
	fun.material_override = _double(steel(Color(0.5, 0.53, 0.58)))
	_arrow(r, 0.04, Color(0.95, 0.95, 0.9), 0.02, 0.5)
	return r

static func _board() -> Node3D:
	var r := root("board")
	var wood := plain(Color(0.62, 0.44, 0.27), 0.0, 0.9)
	var dark := steel(Color(0.3, 0.32, 0.36))
	for s in [-1.0, 1.0]: _box(Vector3(0.08, 0.95, 0.08), Vector3(s * 0.4, -0.02, 0.0), wood, r)
	_box(Vector3(0.92, 0.62, 0.05), Vector3(0, 0.12, 0), wood, r)
	_box(Vector3(0.96, 0.05, 0.1), Vector3(0, 0.46, 0), dark, r)
	_box(Vector3(0.98, 0.08, 0.5), Vector3(0, -0.46, 0), dark, r)
	var cols := [Color(0.95, 0.9, 0.7), Color(0.85, 0.95, 0.8), Color(0.95, 0.8, 0.8), Color(0.8, 0.88, 0.98), Color(0.95, 0.9, 0.7), Color(0.9, 0.85, 0.95)]
	for i in 6:
		var x := -0.28 + float(i % 3) * 0.28
		var y := 0.25 - float(i / 3) * 0.3
		_box(Vector3(0.22, 0.24, 0.012), Vector3(x, y, -0.03), plain(cols[i], 0.0, 0.9), r, Vector3(0, 0, float(i * 7 % 9) - 4.0))
		_cyl(0.015, 0.015, 0.02, Vector3(x, y + 0.1, -0.045), plain(Color(0.85, 0.2, 0.15), 0.0, 0.4), r, 8, Vector3(90, 0, 0))
	_box(Vector3(0.5, 0.1, 0.1), Vector3(0, -0.36, -0.12), wood, r)
	return r

static func _monitor() -> Node3D:
	var r := root("monitor")
	var dark := steel(Color(0.2, 0.22, 0.26))
	_box(Vector3(0.96, 0.1, 0.96), Vector3(0, -0.45, 0), dark, r)
	_box(Vector3(0.14, 0.34, 0.14), Vector3(0, -0.23, 0.1), dark, r)
	_box(Vector3(0.9, 0.62, 0.1), Vector3(0, 0.12, 0.0), dark, r)
	_box(Vector3(0.8, 0.52, 0.03), Vector3(0, 0.12, -0.04), plain(Color(0.03, 0.07, 0.06), 0.0, 0.2, 0.2), r)
	_box(Vector3(0.8, 0.07, 0.04), Vector3(0, -0.15, -0.045), plain(Color(0.2, 0.9, 0.5), 0.0, 0.4, 0.8), r)
	return r
