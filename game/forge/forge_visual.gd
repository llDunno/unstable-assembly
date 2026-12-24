class_name ForgeVisual
extends Node3D
## Visual of a baked custom prop. Shows the real mesh once its bake is here and a ghost box of the same size until then.
static var _mats := {}
var def_id := ""

static func material_for(mat: int) -> StandardMaterial3D:
	if not _mats.has(mat):
		var d: Dictionary = ForgeSchema.MATERIALS[clampi(mat, 0, ForgeSchema.MATERIALS.size() - 1)]
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true; m.roughness = d.rough; m.metallic = d.metal
		if d.key == "glass": m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_color = Color(1, 1, 1, 0.55)
		_mats[mat] = m
	return _mats[mat]

## Visual for any definition: the bench is built from boxes, baked objects from their mesh.
static func build_for(id: String, d: Dictionary) -> Node3D:
	if str(d.get("forge", "")) == "bench": return bench_visual()
	if str(d.get("forge", "")).begins_with("v4_"): return V4Visuals.build(str(d.forge))
	return build(id)

static func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, rough := 0.7, metal := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = size; mi.mesh = bm; mi.position = pos
	var m := StandardMaterial3D.new(); m.albedo_color = color; m.roughness = rough; m.metallic = metal
	mi.material_override = m; parent.add_child(mi)
	return mi

## The Forge bench: a work table with a tool rail and an amber holo plate where the model floats. Origin is the centre of the bounds.
static func bench_visual() -> Node3D:
	var n := Node3D.new()
	var wood := Color("5a4636"); var dark := Color("23262b"); var steel := Color("8d9096")
	_box(n, Vector3(0, 0.41, 0), Vector3(1.6, 0.08, 0.8), wood, 0.8)
	_box(n, Vector3(0, 0.455, 0.0), Vector3(1.56, 0.01, 0.76), dark, 0.9)
	for x in [-0.72, 0.72]: for z in [-0.32, 0.32]: _box(n, Vector3(x, -0.02, z), Vector3(0.09, 0.86, 0.09), dark, 0.6, 0.4)
	_box(n, Vector3(0, -0.28, 0), Vector3(1.4, 0.05, 0.7), wood, 0.85)
	_box(n, Vector3(0, 0.0, -0.36), Vector3(1.5, 0.05, 0.05), dark, 0.6, 0.4)
	_box(n, Vector3(0.62, 0.5, 0.18), Vector3(0.22, 0.09, 0.16), steel, 0.35, 0.9)           # vise block
	_box(n, Vector3(0.62, 0.56, 0.18), Vector3(0.1, 0.04, 0.3), steel, 0.35, 0.9)
	_box(n, Vector3(-0.62, 0.52, -0.2), Vector3(0.08, 0.12, 0.08), Color("f2a33a"), 0.4)    # pencil holder
	var plate := _box(n, Vector3(0, 0.466, 0.0), Vector3(0.9, 0.006, 0.5), Color(0.95, 0.64, 0.23, 0.35), 0.2)
	var pm := plate.material_override as StandardMaterial3D
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; pm.emission_enabled = true; pm.emission = Color("f2a33a"); pm.emission_energy_multiplier = 0.6
	return n

static func build(id: String) -> ForgeVisual:
	var v := ForgeVisual.new(); v.def_id = id
	v.refresh()
	return v

## mesh node for baked arrays (also used by the editor view)
static func make_mesh(bytes: PackedByteArray, ids: PackedByteArray, mat: int) -> MeshInstance3D:
	var arr := ForgeSolid.unpack_mesh(bytes, ForgeEval.PATCH_DEG, ForgeResult.ids_to_colors(ids, mat))
	if arr.is_empty(): return null
	var am := ArrayMesh.new()
	var a := []; a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = arr.vertices; a[Mesh.ARRAY_NORMAL] = arr.normals; a[Mesh.ARRAY_COLOR] = arr.colors; a[Mesh.ARRAY_INDEX] = arr.indices
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	am.surface_set_material(0, material_for(mat))
	var mi := MeshInstance3D.new(); mi.mesh = am
	mi.set_meta("gfx_styled", true)   # the global prop grading pass (gfx/prop_style.gd) ignores vertex colours; ours are the paint job
	return mi

func refresh() -> void:
	if not ForgeStore.visuals.has(def_id): ForgeStore.visuals[def_id] = []
	if not ForgeStore.visuals[def_id].has(self): ForgeStore.visuals[def_id].append(self)
	for c in get_children(): c.queue_free()
	var b: Dictionary = ForgeStore.bakes.get(def_id, {})
	var mi: MeshInstance3D = null
	if not b.is_empty(): mi = make_mesh(b.mesh, b.ids, b.mat)
	if mi != null and not ForgeStore.hidden.has(def_id) and not bool(Config.setting("forge_plain", false)): add_child(mi); return
	var size := Registry.prop_size(def_id)
	var ghost := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = size.max(Vector3.ONE * 0.05); ghost.mesh = bm
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color(0.9, 0.7, 0.3, 0.35); gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost.material_override = gm
	add_child(ghost)
	if not ForgeStore.visuals.has(def_id): ForgeStore.visuals[def_id] = []
	if not ForgeStore.visuals[def_id].has(self): ForgeStore.visuals[def_id].append(self)
