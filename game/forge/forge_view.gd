class_name ForgeView
extends Node3D
## The model of one bench, floating above it at real scale. Everyone sees the mesh; the editing player also gets the grid,
## edge lines, face highlights, the gizmo, the sketch and other editors' cursors. Local space = model space (y up, origin on the bench).
const ANCHOR_UP := 0.468            ## model origin above the bench centre (top of the holo plate)
const GRID := 0.25
const GRID_HALF := 4.0
var mgr: ForgeManager
var model_id := 0
var editing := false
var mesh_node: MeshInstance3D
var wire_node: MeshInstance3D
var hl_face: MeshInstance3D
var hl_edge: MeshInstance3D
var sel_box: MeshInstance3D
var grid_node: MeshInstance3D
var sketch_node: MeshInstance3D
var gizmo := Node3D.new()
var section_h := 0.0                ## 0 = whole model, else everything above this height is cut away
var shown_solid: ForgeSolid
var shown_hash := ""
var patch_data := {}
var edge_data: Array = []
var cursors := {}
var _gz := {}                     ## gizmo state for picking
var _cursor_nodes := {}
var _mats := {}
var _last_result: ForgeResult
var bench: Prop

func setup(m: ForgeManager, id: int) -> void:
	mgr = m; model_id = id
	name = "ForgeView%d" % id
	mesh_node = MeshInstance3D.new(); mesh_node.name = "Mesh"; add_child(mesh_node)
	wire_node = _overlay("Wire"); hl_face = _overlay("HlFace"); hl_edge = _overlay("HlEdge"); sel_box = _overlay("SelBox"); grid_node = _overlay("Grid"); sketch_node = _overlay("Sketch")
	add_child(gizmo); gizmo.name = "Gizmo"; gizmo.visible = false
	_build_gizmo()
	_build_grid()

func _overlay(nm: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.name = nm; mi.visible = false
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

const WIRE_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform float bias = 0.0004;
void vertex() { POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)); POSITION.z += bias * POSITION.w; }
void fragment() { ALBEDO = COLOR.rgb; ALPHA = COLOR.a; }"""
static var _wire_mat: ShaderMaterial

static func wire_material() -> ShaderMaterial:
	if _wire_mat == null:
		var sh := Shader.new(); sh.code = WIRE_SHADER
		_wire_mat = ShaderMaterial.new(); _wire_mat.shader = sh
	return _wire_mat

func _mat(key: String, color: Color, unshaded := true, on_top := false) -> StandardMaterial3D:
	var id := "%s%s" % [key, str(on_top)]
	if _mats.has(id): return _mats[id]
	var m := StandardMaterial3D.new()
	m.albedo_color = color; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if unshaded else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	if color.a < 1.0: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if on_top: m.no_depth_test = true; m.render_priority = 10
	m.vertex_color_use_as_albedo = true; m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[id] = m
	return m

# ---- placement and lifecycle ------------------------------------------------------------------------------------
func _process(_dt: float) -> void:
	var cm: Dictionary = mgr.cmodels.get(model_id, {})
	if cm.is_empty(): return
	if _guide_wait > 0:
		_guide_wait -= 1
		if _guide_wait == 0: _place_guide()
	elif guide_node != null and _guide_mat != null:
		_guide_mat.set_shader_parameter("keep_from", guide_node.global_transform * Vector3(0, -float(GUIDE_KEEP[guide_point]), 0))
	if bench == null or not is_instance_valid(bench) or bench.pid != cm.bench: bench = mgr.world.props.get_prop(cm.bench)
	if bench != null:
		var b := bench.global_transform.basis
		var yaw := b.get_euler().y
		global_transform = Transform3D(Basis(Vector3.UP, yaw), bench.global_position + Vector3.UP * ANCHOR_UP)
		visible = true
	else: visible = false
	if cm.result != null and cm.result != _last_result: _show_result(cm.result)
	elif editing and not edge_data.is_empty():
		var cam := get_viewport().get_camera_3d()
		if cam and to_local(cam.global_position).distance_to(_wire_cam) > 0.04 * maxf(_wire_cam.length(), 1.0): _rebuild_wire()
	_update_cursors(cm)

func set_section(h: float) -> void:
	section_h = h
	if _last_result != null: _show_result(_last_result)

func _show_result(res: ForgeResult) -> void:
	_last_result = res
	if not res.ok():
		shown_solid = null; mesh_node.mesh = null; wire_node.mesh = null; patch_data = {}; edge_data = []
		return
	shown_solid = res.solid
	if section_h != 0.0:
		var cut := res.solid.trim_by_plane(Vector3.DOWN, -section_h)
		if cut.is_valid() and not cut.is_empty(): shown_solid = cut
	patch_data = res.solid.patches(ForgeEval.PATCH_DEG)
	var ids := res.patch_ids(patch_data)
	patch_data = shown_solid.patches(ForgeEval.PATCH_DEG) if shown_solid != res.solid else patch_data
	var arr := shown_solid.mesh_arrays(ForgeEval.PATCH_DEG, ForgeResult.ids_to_colors(ids, res.mat) if shown_solid == res.solid else PackedColorArray())
	if arr.is_empty(): return
	var am := ArrayMesh.new()
	var a := []; a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = arr.vertices; a[Mesh.ARRAY_NORMAL] = arr.normals; a[Mesh.ARRAY_COLOR] = arr.colors; a[Mesh.ARRAY_INDEX] = arr.indices
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	am.surface_set_material(0, ForgeVisual.material_for(res.mat))
	mesh_node.mesh = am
	_tri_group = arr.tri_group
	edge_data = shown_solid.patch_edges(ForgeEval.PATCH_DEG)
	_rebuild_wire()

var _tri_group: PackedInt32Array = PackedInt32Array()

var _wire_cam := Vector3(1e9, 0, 0)

## Edge outlines as thin camera-facing ribbons; redone when the camera has moved.
func _rebuild_wire() -> void:
	var cam := get_viewport().get_camera_3d()
	var cam_pos := to_local(cam.global_position) if cam else Vector3(0, 2, 3)
	_wire_cam = cam_pos
	var tris := PackedVector3Array(); var cols := PackedColorArray()
	var w := 0.0032 * maxf(cam_pos.length(), 0.3) / 2.4
	var c := Color(0.03, 0.04, 0.06, 0.9)
	for e: Dictionary in edge_data: _ribbon(tris, cols, e.points, c, w, cam_pos)
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = tris; arr[Mesh.ARRAY_COLOR] = cols
	var am := ArrayMesh.new()
	if tris.size() > 0: am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	wire_node.mesh = am
	wire_node.material_override = wire_material()
	wire_node.visible = editing

func set_editing(on: bool) -> void:
	editing = on
	if guide_node != null: guide_node.visible = on
	wire_node.visible = on and wire_node.mesh != null
	if on and not edge_data.is_empty(): _rebuild_wire()
	grid_node.visible = on
	gizmo.visible = false
	if not on:
		hl_face.visible = false; hl_edge.visible = false; sel_box.visible = false; sketch_node.visible = false

# ---- wearing guide --------------------------------------------------------------------------------------------------------
## What is kept of the guide character, in metres below the chosen point (the rest is cut away so the part you model stays in view).
const GUIDE_KEEP := {"head_top": 0.5, "hair": 0.5, "face": 0.45, "neck": 0.55, "chest": 0.7, "back": 0.8, "shoulder_l": 0.55, "shoulder_r": 0.55, "waist_front": 0.55, "waist_back": 0.55}
const GUIDE_SHADER := """shader_type spatial;
render_mode cull_back, depth_draw_always;
uniform vec3 keep_from;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	if (wpos.y < keep_from.y) discard;
	float k = 0.5 + 0.5 * dot(normalize(NORMAL), vec3(0.0, 0.3, 1.0));
	ALBEDO = mix(vec3(0.10, 0.22, 0.52), vec3(0.34, 0.55, 0.95), k);
	ALPHA = 0.7; ROUGHNESS = 0.9;
}"""
var guide_node: Node3D
var guide_point := ""
var _guide_char: Node3D
var _guide_mat: ShaderMaterial
var _guide_wait := 0

## Shows the player's own character as a guide with the item's size box around the point `point` (empty = off). Model space has the point
## at its origin and the character's front toward +z, so what is modelled sits on the character exactly as it will be worn.
func set_guide(point: String) -> void:
	if guide_node != null: guide_node.queue_free(); guide_node = null; _guide_char = null
	guide_point = point
	if point == "" or not Wardrobe.BOX.has(point): guide_point = ""; return
	guide_node = Node3D.new(); guide_node.name = "Guide"; guide_node.visible = editing
	add_child(guide_node)
	var look := WardrobeSource.to_x1(WardrobeHub.mine())
	look["acc"] = []
	_guide_char = CharBuilder.build(look, 0, false)
	if int(look.body) >= BodyRig.CLASSIC_FIRST:   # the classic characters are drawn at Avatar.SCALE in the game
		var sl: Dictionary = look.sliders
		_guide_char.scale = Vector3(Avatar.SCALE * float(sl.width), Avatar.SCALE * float(sl.height), Avatar.SCALE * float(sl.width))
	guide_node.add_child(_guide_char)
	var sh := Shader.new(); sh.code = GUIDE_SHADER
	_guide_mat = ShaderMaterial.new(); _guide_mat.shader = sh
	for mi in _guide_char.find_children("*", "MeshInstance3D", true, false): (mi as MeshInstance3D).material_override = _guide_mat
	guide_node.add_child(_size_box(Wardrobe.BOX[point]))
	_guide_char.visible = false
	_guide_wait = 2

static func _size_box(size: Vector3) -> MeshInstance3D:
	var h := size * 0.5
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	var c: Array[Vector3] = []
	for x in [-1, 1]: for y in [-1, 1]: for z in [-1, 1]: c.append(Vector3(h.x * x, h.y * y, h.z * z))
	for i in 8:
		for j in range(i + 1, 8):
			if (i ^ j) in [1, 2, 4]: im.surface_add_vertex(c[i]); im.surface_add_vertex(c[j])
	im.surface_end()
	var mi := MeshInstance3D.new(); mi.mesh = im; mi.name = "SizeBox"
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = Color(1.0, 0.72, 0.2); m.no_depth_test = true
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## The guide character is placed once its skeleton has settled (a frame or two after it enters the tree): the point bone goes to the origin.
func _place_guide() -> void:
	if _guide_char == null or not is_instance_valid(_guide_char): return
	var sk: Skeleton3D = _guide_char.find_children("*", "Skeleton3D", true, false)[0]
	var idx := sk.find_bone(BodyRig.point_bone_name(guide_point))
	if idx < 0: return
	var at := guide_node.to_local(sk.global_transform * sk.get_bone_global_pose(idx).origin)
	_guide_char.position -= at
	_guide_char.visible = true
	_guide_mat.set_shader_parameter("keep_from", guide_node.global_transform * Vector3(0, -float(GUIDE_KEEP[guide_point]), 0))

# ---- grid ---------------------------------------------------------------------------------------------------------------
func _build_grid() -> void:
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	var n := int(GRID_HALF / GRID)
	for i in range(-n, n + 1):
		var major := i % 4 == 0
		var c := Color(0.95, 0.64, 0.23, 0.30 if major else 0.10) if i != 0 else Color(0.95, 0.64, 0.23, 0.55)
		var t := i * GRID
		im.surface_set_color(c); im.surface_add_vertex(Vector3(t, 0.002, -GRID_HALF)); im.surface_set_color(c); im.surface_add_vertex(Vector3(t, 0.002, GRID_HALF))
		im.surface_set_color(c); im.surface_add_vertex(Vector3(-GRID_HALF, 0.002, t)); im.surface_set_color(c); im.surface_add_vertex(Vector3(GRID_HALF, 0.002, t))
	im.surface_end()
	grid_node.mesh = im
	grid_node.material_override = _mat("grid", Color(1, 1, 1, 1), true, false)

# ---- picking --------------------------------------------------------------------------------------------------------------
## Ray in model space from a camera and a screen position.
func local_ray(cam: Camera3D, screen: Vector2) -> Dictionary:
	var o := cam.project_ray_origin(screen); var d := cam.project_ray_normal(screen)
	var inv := global_transform.affine_inverse()
	return {"o": inv * o, "d": (inv.basis * d).normalized()}

## Nearest hit on the model along a model-space ray: {hit, point, normal, patch, t}
func pick_face(ray: Dictionary) -> Dictionary:
	if shown_solid == null: return {"hit": false}
	var r := shown_solid.raycast(ray.o, ray.d)
	if not r.hit: return r
	r["patch"] = _tri_group[r.tri] if r.tri < _tri_group.size() else -1
	return r

## Nearest feature edge (chain) to a ray, within `radius` metres. Returns the index in edge_data or -1.
func pick_edge(ray: Dictionary, radius: float) -> int:
	var best := -1; var best_d := radius
	for i in edge_data.size():
		var pts: PackedVector3Array = edge_data[i].points
		for k in pts.size() - 1:
			var d := ray_segment_distance(ray.o, ray.d, pts[k], pts[k + 1])
			if d < best_d: best_d = d; best = i
	return best

static func ray_segment_distance(o: Vector3, d: Vector3, a: Vector3, b: Vector3) -> float:
	var u := d; var v := b - a; var w0 := o - a
	var aa := u.dot(u); var bb := u.dot(v); var cc := v.dot(v); var dd := u.dot(w0); var ee := v.dot(w0)
	var den := aa * cc - bb * bb
	var s := 0.0; var t := 0.0
	if den > 1e-9:
		s = (bb * ee - cc * dd) / den; t = (aa * ee - bb * dd) / den
	t = clampf(t, 0.0, 1.0)
	s = maxf(0.0, (bb * t - dd) / aa) if aa > 0 else 0.0
	return (o + u * s).distance_to(a + v * t)

func highlight_patch(patch: int, selected: bool) -> void:
	var node := hl_face
	if patch < 0 or shown_solid == null or _tri_group.is_empty(): node.visible = false; return
	var raw := shown_solid.raw_mesh()
	var idx: PackedInt32Array = raw.indices; var vs: PackedVector3Array = raw.vertices
	var pts := PackedVector3Array(); var nrm: Vector3 = patch_data.normals[patch] if patch < patch_data.normals.size() else Vector3.UP
	for t in _tri_group.size():
		if _tri_group[t] != patch: continue
		for k in 3: pts.append(vs[idx[t * 3 + k]] + nrm * 0.0015)
	var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = pts
	var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	node.mesh = am
	node.material_override = _mat("hlf_sel" if selected else "hlf", Color(0.95, 0.64, 0.23, 0.55 if selected else 0.28), true, false)
	node.visible = true

func highlight_edge(edge: int, selected: bool) -> void:
	if edge < 0 or edge >= edge_data.size(): hl_edge.visible = false; return
	var pts: PackedVector3Array = edge_data[edge].points
	var cam := get_viewport().get_camera_3d()
	var cam_pos := to_local(cam.global_position) if cam else Vector3.ZERO
	var tris := PackedVector3Array(); var cols := PackedColorArray()
	_ribbon(tris, cols, pts, Color(1.0, 0.8, 0.3, 1.0) if selected else Color(0.95, 0.64, 0.23, 0.9), 0.012 * maxf(cam_pos.length(), 0.2) / 2.4, cam_pos)
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = tris; arr[Mesh.ARRAY_COLOR] = cols
	var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	hl_edge.mesh = am
	hl_edge.material_override = _mat("hle", Color(1, 1, 1, 1), true, true)
	hl_edge.visible = true

## Wire box around a feature's bounds (oriented): xf, size
func show_box(xf: Transform3D, size: Vector3) -> void:
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	var h := size * 0.5
	var c: Array[Vector3] = []
	for x in [-1, 1]: for y in [-1, 1]: for z in [-1, 1]: c.append(xf * Vector3(h.x * x, h.y * y, h.z * z))
	for i in 8:
		for j in [1, 2, 4]:
			if i & j == 0: im.surface_add_vertex(c[i]); im.surface_add_vertex(c[i | j])
	im.surface_end()
	sel_box.mesh = im
	sel_box.material_override = _mat("selbox", Color(0.95, 0.64, 0.23, 0.95), true, true)
	sel_box.visible = true

func hide_box() -> void: sel_box.visible = false

# ---- gizmo ------------------------------------------------------------------------------------------------------------------
var _move_nodes: Array[Node3D] = []
var _scale_nodes: Array[MeshInstance3D] = []
var _rot_nodes: Array[MeshInstance3D] = []
const AXIS_COLORS := [Color("e5534b"), Color("7bc96f"), Color("4c8dff")]

func _gmat(c: Color, hot := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c.lightened(0.45) if hot else c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.no_depth_test = true; m.render_priority = 20
	return m

func _build_gizmo() -> void:
	for i in 3:
		var root := Node3D.new(); gizmo.add_child(root); _move_nodes.append(root)
		var shaft := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.012; cm.bottom_radius = 0.012; cm.height = 1.0; cm.radial_segments = 8
		shaft.mesh = cm; shaft.position = Vector3(0, 0.5, 0); shaft.material_override = _gmat(AXIS_COLORS[i]); root.add_child(shaft)
		var tip := MeshInstance3D.new(); var cone := CylinderMesh.new(); cone.top_radius = 0.0; cone.bottom_radius = 0.045; cone.height = 0.14; cone.radial_segments = 12
		tip.mesh = cone; tip.position = Vector3(0, 1.07, 0); tip.material_override = _gmat(AXIS_COLORS[i]); root.add_child(tip)
		root.basis = [Basis(Vector3.BACK, -PI / 2.0), Basis.IDENTITY, Basis(Vector3.RIGHT, PI / 2.0)][i]
	for i in 6:
		var h := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3.ONE * 0.075; h.mesh = bm
		h.material_override = _gmat(AXIS_COLORS[i / 2]); gizmo.add_child(h); _scale_nodes.append(h)
	for i in 3:
		var r := MeshInstance3D.new(); var tm := TorusMesh.new(); tm.inner_radius = 0.985; tm.outer_radius = 1.0; tm.rings = 48; tm.ring_segments = 6
		r.mesh = tm; r.material_override = _gmat(AXIS_COLORS[i]); gizmo.add_child(r); _rot_nodes.append(r)

## Shows the gizmo for `tool` ("move", "scale", "rotate") at xf with the object's size. `s` converts handle sizes to metres.
func place_gizmo(tool: String, xf: Transform3D, size: Vector3, s: float, hot := "") -> void:
	gizmo.visible = editing
	_gz = {"tool": tool, "xf": xf, "size": size, "s": s}
	gizmo.transform = Transform3D(Basis(), xf.origin)
	for i in 3:
		_move_nodes[i].visible = tool == "move"
		_move_nodes[i].scale = Vector3.ONE * s * 0.38
		_rot_nodes[i].visible = tool == "rotate"
		var rr := s * 0.34
		_rot_nodes[i].scale = Vector3(rr, rr, rr)
		_rot_nodes[i].basis = [Basis(Vector3.BACK, PI / 2.0), Basis.IDENTITY, Basis(Vector3.RIGHT, PI / 2.0)][i].scaled(Vector3(rr, rr, rr))
		_move_nodes[i].get_child(0).material_override = _gmat(AXIS_COLORS[i], hot == "move:%d" % i)
		_move_nodes[i].get_child(1).material_override = _gmat(AXIS_COLORS[i], hot == "move:%d" % i)
		_rot_nodes[i].material_override = _gmat(AXIS_COLORS[i], hot == "rotate:%d" % i)
	for k in 6:
		_scale_nodes[k].visible = tool == "scale"
		var ax: Vector3 = xf.basis[k / 2].normalized() * (1.0 if k % 2 == 0 else -1.0)
		_scale_nodes[k].position = ax * (size[k / 2] * 0.5 + 0.0) + Vector3.ZERO
		_scale_nodes[k].scale = Vector3.ONE * s * 1.1
		_scale_nodes[k].material_override = _gmat(AXIS_COLORS[k / 2], hot == "scale:%d" % k)

func hide_gizmo() -> void: gizmo.visible = false; _gz = {}

## Which handle is under the (model-space) ray: "move:i", "scale:k", "rotate:i" or "".
func gizmo_pick(ray: Dictionary) -> String:
	if _gz.is_empty() or not gizmo.visible: return ""
	var c: Vector3 = _gz.xf.origin; var s: float = _gz.s; var best := ""; var best_d := 1e9
	match _gz.tool:
		"move":
			for i in 3:
				var dirv: Vector3 = [Vector3.RIGHT, Vector3.UP, Vector3.BACK][i]
				var d := ray_segment_distance(ray.o, ray.d, c, c + dirv * s * 0.5)
				if d < s * 0.07 and d < best_d: best_d = d; best = "move:%d" % i
		"scale":
			for k in 6:
				var ax: Vector3 = _gz.xf.basis[k / 2].normalized() * (1.0 if k % 2 == 0 else -1.0)
				var p := c + ax * (float(_gz.size[k / 2]) * 0.5)
				var d2 := ray_segment_distance(ray.o, ray.d, p, p)
				if d2 < s * 0.1 and d2 < best_d: best_d = d2; best = "scale:%d" % k
		"rotate":
			var rr := s * 0.34
			for i in 3:
				var n: Vector3 = [Vector3.RIGHT, Vector3.UP, Vector3.BACK][i]
				var den: float = ray.d.dot(n)
				if absf(den) < 1e-4: continue
				var t: float = (c - ray.o).dot(n) / den
				if t < 0: continue
				var hit: Vector3 = ray.o + ray.d * t
				var ring := absf((hit - c).length() - rr)
				if ring < s * 0.06 and ring < best_d: best_d = ring; best = "rotate:%d" % i
	return best

# ---- sketch drawing -----------------------------------------------------------------------------------------------------
## Flat ribbons that face the camera, so lines stay readable at any zoom. width in metres.
func _ribbon(tris: PackedVector3Array, cols: PackedColorArray, pts: PackedVector3Array, color: Color, width: float, cam_pos: Vector3) -> void:
	for i in pts.size() - 1:
		var a := pts[i]; var b := pts[i + 1]
		var d := b - a
		if d.length() < 1e-6: continue
		var side := d.cross(cam_pos - (a + b) * 0.5).normalized() * width * 0.5
		var q: Array[Vector3] = [a - side, a + side, b + side, b - side]
		for k in [0, 1, 2, 0, 2, 3]: tris.append(q[k]); cols.append(color)

func _quad(tris: PackedVector3Array, cols: PackedColorArray, center: Vector3, color: Color, r: float, cam_pos: Vector3) -> void:
	var f := (cam_pos - center).normalized()
	var u := f.cross(Vector3.UP).normalized() if absf(f.y) < 0.95 else Vector3.RIGHT
	var v := f.cross(u).normalized()
	var q: Array[Vector3] = [center - u * r, center + v * r, center + u * r, center - v * r]
	for k in [0, 1, 2, 0, 2, 3]: tris.append(q[k]); cols.append(color)

## lines: Array of [PackedVector3Array, Color]; points: Array of [Vector3, Color, scale]
func show_sketch(lines: Array, points: Array, plane_xf: Transform3D, plane_size: float) -> void:
	var cam_pos := Vector3.ZERO
	var cam := get_viewport().get_camera_3d()
	if cam: cam_pos = to_local(cam.global_position)
	var scale_px := maxf(cam_pos.distance_to(plane_xf.origin), 0.2) / 2.4
	var tris := PackedVector3Array(); var cols := PackedColorArray()
	for l in lines: _ribbon(tris, cols, l[0], Color(0.02, 0.03, 0.05, 0.55), 0.0125 * scale_px, cam_pos)
	for l in lines: _ribbon(tris, cols, l[0], l[1], 0.0070 * scale_px, cam_pos)
	var h := plane_size
	var q: Array[Vector3] = [plane_xf * Vector3(-h, -h, 0), plane_xf * Vector3(h, -h, 0), plane_xf * Vector3(h, h, 0), plane_xf * Vector3(-h, h, 0)]
	for i in 4: _ribbon(tris, cols, PackedVector3Array([q[i], q[(i + 1) % 4]]), Color(0.95, 0.64, 0.23, 0.55), 0.0035 * scale_px, cam_pos)
	for p in points: _quad(tris, cols, p[0], p[1], 0.0095 * scale_px * (p[2] if p.size() > 2 else 1.0), cam_pos)
	var arr := []; arr.resize(Mesh.ARRAY_MAX); arr[Mesh.ARRAY_VERTEX] = tris; arr[Mesh.ARRAY_COLOR] = cols
	var am := ArrayMesh.new()
	if tris.size() > 0: am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	sketch_node.mesh = am
	sketch_node.material_override = _mat("sketch", Color(1, 1, 1, 1), true, true)
	sketch_node.visible = true

func hide_sketch() -> void:
	sketch_node.visible = false

# ---- other editors ------------------------------------------------------------------------------------------------------------
func _update_cursors(cm: Dictionary) -> void:
	var now := Time.get_ticks_msec()
	for peer: int in cm.cursors.keys():
		var c: Dictionary = cm.cursors[peer]
		if now - c.t > 3000 or peer == Net.my_id():
			if _cursor_nodes.has(peer): _cursor_nodes[peer].queue_free(); _cursor_nodes.erase(peer)
			continue
		if not _cursor_nodes.has(peer):
			var mi := MeshInstance3D.new(); var sm := SphereMesh.new(); sm.radius = 0.025; sm.height = 0.05; mi.mesh = sm
			var pi: PlayerInfo = Game.players.get(peer)
			var col: Color = Palette.team(pi.team) if pi and pi.team > 0 else Color.from_hsv(fmod(peer * 0.618, 1.0), 0.65, 1.0)
			mi.material_override = _gmat(col)
			var lab := Label3D.new(); lab.text = pi.name if pi else "?"; lab.pixel_size = 0.0015; lab.position = Vector3(0, 0.07, 0); lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lab.no_depth_test = true; lab.modulate = col; lab.outline_size = 6
			mi.add_child(lab); add_child(mi); _cursor_nodes[peer] = mi
		_cursor_nodes[peer].position = _cursor_nodes[peer].position.lerp(c.pos, 0.5)
