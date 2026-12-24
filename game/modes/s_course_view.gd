class_name SCourseView
extends RefCounted
## OWNER S. Builds the nodes of a SCourse: one collision body per stage (so rays and props see the ramps), one merged mesh
## per stage with the ramp shader, start pads, gates, checkpoints and distant pillars. Dedicated servers get collision only.
const SURFACE := "res://assets/models/surf/surf_surface.gdshader"
const GLOW := "res://assets/models/surf/surf_glow.gdshader"
const UP_SKIRT := 0.0

static func surface_material(accent: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new(); mat.shader = load(SURFACE)
	mat.set_shader_parameter("accent", Vector3(accent.r, accent.g, accent.b))
	return mat

static func build(parent: Node3D, c: SCourse, scenery := true) -> Node3D:
	var root := Node3D.new(); root.name = "SurfCourse"
	parent.add_child(root)
	var visuals := not Net.is_dedicated()
	var mat: ShaderMaterial = null
	if visuals:
		mat = ShaderMaterial.new(); mat.shader = load(SURFACE)
		mat.set_shader_parameter("accent", Vector3(c.accent.r, c.accent.g, c.accent.b))
	for i in c.stage_count():
		var s := c.stages[i]
		var body := _collision(s)
		body.name = "Stage%d" % i
		root.add_child(body)
		_movers(root, c, i, visuals)
		if visuals:
			var mi := MeshInstance3D.new(); mi.name = "Mesh%d" % i
			mi.mesh = _stage_mesh(s)
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			root.add_child(mi)
			_markers(root, c, s)
	if visuals and scenery: _scenery(root, c)
	return root

# --- collision -----------------------------------------------------------------------
static func _collision(s: Dictionary, moving := false) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD; body.collision_mask = 0
	body.set_meta("kind", "decor")
	for pc: Dictionary in s.pieces:
		if pc.has("mv") != moving: continue
		if pc.t == "s":
			for poly in SCourse.strip_polys(pc):
				var n := Plane(poly[0], poly[1], poly[2]).normal
				if n.y < 0.0: n = -n
				var pts := PackedVector3Array(poly)
				for v in poly: pts.append(v - n * pc.th)
				var sh := ConvexPolygonShape3D.new(); sh.points = pts
				var cs := CollisionShape3D.new(); cs.shape = sh; body.add_child(cs)
		else:
			var sol := SCourse.piece_solid(pc)
			var sh := BoxShape3D.new(); sh.size = sol[2] * 2.0
			var cs := CollisionShape3D.new(); cs.shape = sh
			cs.transform = Transform3D(sol[1], sol[0]); body.add_child(cs)
	return body

# --- surface mesh ----------------------------------------------------------------------
static func _stage_mesh(s: Dictionary) -> ArrayMesh: return pieces_mesh(s.pieces.filter(func(pc: Dictionary) -> bool: return not pc.has("mv")))

## Kinetic Courses: every moving piece is a node of its own (mesh and collision body) that SKineticView carries along its motion.
static func _movers(root: Node3D, c: SCourse, stage: int, visuals: bool) -> void:
	var list := []
	for pc: Dictionary in c.stages[stage].pieces: if pc.has("mv"): list.append(pc)
	if list.is_empty(): return
	var holder := Node3D.new(); holder.name = "Movers%d" % stage
	root.add_child(holder)
	var mat: ShaderMaterial = null
	if visuals:
		mat = surface_material(Color(1.0, 0.66, 0.2))
	for k in list.size():
		var pc: Dictionary = list[k]
		var n := Node3D.new(); n.name = "Mover%d" % k; n.set_meta("mv", pc.mv)
		holder.add_child(n)
		n.add_child(_collision({"pieces": [pc]}, true))
		if visuals:
			var mi := MeshInstance3D.new(); mi.mesh = pieces_mesh([pc]); mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			n.add_child(mi)
	if visuals:
		var kv := SKineticView.new(); kv.name = "Kinetic%d" % stage
		holder.add_child(kv); kv.setup(holder, stage)

## One merged mesh for a list of pieces (also used by the editor's preview).
static func pieces_mesh(pieces: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for pc: Dictionary in pieces:
		if pc.t == "s": _strip(st, pc)
		else: _box(st, pc)
	return st.commit()

static func _vert(st: SurfaceTool, p: Vector3, n: Vector3, uv: Vector2, col: Color) -> void:
	st.set_normal(n); st.set_uv(uv); st.set_color(col); st.add_vertex(p)

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, col_a: Color, col_b: Color, col_c: Color, col_d: Color, na := Vector3.ZERO, nb := Vector3.ZERO, nc := Vector3.ZERO, nd := Vector3.ZERO) -> void:
	var n0 := na if na != Vector3.ZERO else n
	var n1 := nb if nb != Vector3.ZERO else n
	var n2 := nc if nc != Vector3.ZERO else n
	var n3 := nd if nd != Vector3.ZERO else n
	_vert(st, a, n0, ua, col_a); _vert(st, b, n1, ub, col_b); _vert(st, c, n2, uc, col_c)
	_vert(st, a, n0, ua, col_a); _vert(st, c, n2, uc, col_c); _vert(st, d, n3, ud, col_d)

static func _up(n: Vector3) -> Vector3:
	return n if n.y >= 0.0 else -n

static func _strip(st: SurfaceTool, pc: Dictionary) -> void:
	var pts: PackedVector3Array = pc.pts
	var ns := pts.size() / 2
	var vs := PackedFloat32Array(); vs.resize(ns)
	var nq := PackedVector3Array(); nq.resize(ns - 1)
	for k in ns - 1:
		var l0 := pts[k * 2]; var h0 := pts[k * 2 + 1]; var l1 := pts[k * 2 + 2]
		nq[k] = _up((h0 - l0).cross(l1 - l0).normalized())
		vs[k + 1] = vs[k] + l0.distance_to(l1)
	var vn := PackedVector3Array(); vn.resize(ns)
	for k in ns:
		var acc := Vector3.ZERO
		if k > 0: acc += nq[k - 1]
		if k < ns - 1: acc += nq[k]
		vn[k] = acc.normalized()
	var th: float = pc.th
	for k in ns - 1:
		var l0 := pts[k * 2]; var h0 := pts[k * 2 + 1]; var l1 := pts[k * 2 + 2]; var h1 := pts[k * 2 + 3]
		var w0 := l0.distance_to(h0); var w1 := l1.distance_to(h1)
		var c0 := Color(w0 / 64.0, 0.0, 0.0, 0.0); var c1 := Color(w1 / 64.0, 0.0, 0.0, 0.0)
		_quad(st, l0, l1, h1, h0, nq[k], Vector2(0, vs[k]), Vector2(0, vs[k + 1]), Vector2(1, vs[k + 1]), Vector2(1, vs[k]), c0, c1, c1, c0, vn[k], vn[k + 1], vn[k + 1], vn[k])
		# skirts along both long edges, dark
		var body := Color(0, 0, 0, 1.0)
		var side0 := (h0 - l0).normalized()
		_quad(st, l0, l1, l1 - vn[k + 1] * th, l0 - vn[k] * th, -side0, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, body, body, body, body)
		_quad(st, h0, h1, h1 - vn[k + 1] * th, h0 - vn[k] * th, side0, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, body, body, body, body)
	var cap := Color(0, 0, 0, 1.0)
	for k in [0, ns - 1]:
		var l := pts[k * 2]; var h := pts[k * 2 + 1]
		var fwd := (pts[mini(k + 1, ns - 1) * 2] - pts[maxi(k - 1, 0) * 2]).normalized()
		_quad(st, l, h, h - vn[k] * th, l - vn[k] * th, fwd if k > 0 else -fwd, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, cap, cap, cap, cap)
	# underside
	for k in ns - 1:
		var l0 := pts[k * 2] - vn[k] * th; var h0 := pts[k * 2 + 1] - vn[k] * th
		var l1 := pts[k * 2 + 2] - vn[k + 1] * th; var h1 := pts[k * 2 + 3] - vn[k + 1] * th
		_quad(st, l0, l1, h1, h0, -nq[k], Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, cap, cap, cap, cap)

static func _box(st: SurfaceTool, pc: Dictionary) -> void:
	var sol := SCourse.piece_solid(pc)
	var ctr: Vector3 = sol[0]; var bs: Basis = sol[1]; var half: Vector3 = sol[2]
	var axes: Array[Vector3] = [bs.x, bs.y, bs.z]
	for i in 3:
		for sgn in [1.0, -1.0]:
			var n: Vector3 = axes[i] * sgn
			var t1: Vector3 = axes[(i + 1) % 3]; var t2: Vector3 = axes[(i + 2) % 3]
			var h1: float = half[(i + 1) % 3]; var h2: float = half[(i + 2) % 3]
			var fc := ctr + n * half[i]
			var top: bool = i == 1 and sgn > 0.0
			var col := Color(0, 0, 0, 1.0)
			var ca := col; var cb := col; var cc := col; var cd := col
			var ua := Vector2.ZERO; var ub := ua; var uc := ua; var ud := ua
			if top:
				col = Color(half.x / 64.0, half.z / 64.0, 0.0, 0.5); ca = col; cb = col; cc = col; cd = col
				# t1 = z axis, t2 = x axis for i == 1
				ua = Vector2(-h2, -h1); ub = Vector2(h2, -h1); uc = Vector2(h2, h1); ud = Vector2(-h2, h1)
			_quad(st, fc - t1 * h1 - t2 * h2, fc - t1 * h1 + t2 * h2, fc + t1 * h1 + t2 * h2, fc + t1 * h1 - t2 * h2, n, ua, ub, uc, ud, ca, cb, cc, cd)

# --- markers -----------------------------------------------------------------------------
static func _glow_mat(c: Color, strength: float) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = load(GLOW)
	m.set_shader_parameter("tint", Vector3(c.r, c.g, c.b)); m.set_shader_parameter("strength", strength)
	return m

static func _flat_mat(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(c.r * energy, c.g * energy, c.b * energy, 1.0); m.no_depth_test = false
	return m

## Outline of a rectangle lying flat (centre p, size, yaw), as thin quads.
static func _outline(root: Node3D, p: Vector3, size: Vector2, yaw: float, c: Color, width := 0.16, energy := 1.6) -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := size.x * 0.5; var hz := size.y * 0.5
	var bars := [[Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz)], [Vector3(hx, 0, -hz), Vector3(hx, 0, hz)], [Vector3(hx, 0, hz), Vector3(-hx, 0, hz)], [Vector3(-hx, 0, hz), Vector3(-hx, 0, -hz)]]
	for b in bars:
		var a: Vector3 = b[0]; var e: Vector3 = b[1]
		var d := (e - a).normalized(); var side := Vector3(-d.z, 0, d.x) * width * 0.5
		for v in [a - side, a + side, e + side, a - side, e + side, e - side]: _vert(st, v, Vector3.UP, Vector2.ZERO, Color.WHITE)
	var mi := MeshInstance3D.new(); mi.mesh = st.commit(); mi.material_override = _flat_mat(c, energy)
	mi.transform = Transform3D(Basis(Vector3.UP, yaw), p + Vector3(0, 0.04, 0)); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)

static func _markers(root: Node3D, c: SCourse, s: Dictionary) -> void:
	_outline(root, s.start.p, s.start.sz - Vector2(0.4, 0.4), s.start.yaw, c.accent)
	for z: Dictionary in s.cps:
		_outline(root, z.p, z.sz - Vector2(0.4, 0.4), z.yaw, Color(1.0, 0.82, 0.35), 0.14, 1.4)
		var beam := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(0.9, 4.5)
		beam.mesh = q; beam.material_override = _glow_mat(Color(1.0, 0.82, 0.35), 0.5)
		beam.transform = Transform3D(Basis(Vector3.UP, z.yaw), z.p + Vector3(0, 2.4, 0))
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(beam)
		_diamond(root, z.p + Vector3(0, 5.6, 0), 0.016)   # a checkpoint is a goal on the way: the Goal mark, shape as well as colour
	var g: Dictionary = s.gate
	var gp: Vector3 = g.p; var gs: Vector3 = g.sz
	var gb := Basis(Vector3.UP, g.yaw)
	var curtain := MeshInstance3D.new(); var q2 := QuadMesh.new(); q2.size = Vector2(gs.x, gs.y)
	curtain.mesh = q2; curtain.material_override = _glow_mat(Color(0.95, 0.97, 1.0).lerp(c.accent, 0.55), 0.5)
	curtain.transform = Transform3D(gb, gp); curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(curtain)
	var fmat := _flat_mat(c.accent, 2.2)
	for sx in [-1.0, 1.0]:
		var pil := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.28, gs.y, 0.28)
		pil.mesh = bm; pil.material_override = fmat
		pil.transform = Transform3D(gb, gp + gb * Vector3(sx * (gs.x * 0.5 + 0.14), 0, 0)); pil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(pil)
	var lin := MeshInstance3D.new(); var lb := BoxMesh.new(); lb.size = Vector3(gs.x + 0.56, 0.28, 0.28)
	lin.mesh = lb; lin.material_override = fmat
	lin.transform = Transform3D(gb, gp + Vector3(0, gs.y * 0.5 + 0.14, 0)); lin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(lin)

## The Goal mark (ui/marks.gd) as a billboard in the world.
static func _diamond(root: Node3D, at: Vector3, px: float) -> void:
	var sp := Sprite3D.new(); sp.texture = Marks.texture(Marks.Kind.GOAL, 64)
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED; sp.shaded = false; sp.double_sided = true; sp.pixel_size = px
	sp.position = at; sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(sp)

## Tall dark pillars standing in the cloud sea around the course, so there is something to judge speed against.
static func _scenery(root: Node3D, c: SCourse) -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = hash(c.name)
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 26:
		var a := rng.randf() * TAU
		var r := rng.randf_range(86.0, 210.0)
		var pos := Vector3(64.0 + cos(a) * r, -30.0, 64.0 + sin(a) * r)
		var h := rng.randf_range(40.0, 120.0)
		var w := rng.randf_range(3.0, 9.0)
		var pc := SCourse.box(pos + Vector3(0, h * 0.5, 0), Vector3(w, h, w * rng.randf_range(0.7, 1.4)), rng.randf() * TAU)
		_box(st, pc)
	var mi := MeshInstance3D.new(); mi.mesh = st.commit(); mi.name = "Pillars"
	var mat := ShaderMaterial.new(); mat.shader = load(SURFACE)
	mat.set_shader_parameter("accent", Vector3(c.accent.r, c.accent.g, c.accent.b) * 0.6)
	mat.set_shader_parameter("base_lo", Vector3(0.05, 0.06, 0.09)); mat.set_shader_parameter("base_hi", Vector3(0.09, 0.11, 0.15))
	mi.material_override = mat; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
