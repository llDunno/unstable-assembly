extends Node
## Developer tool (team V6): builds the models of the server gate and the replay table into assets/models/v6/ and writes
## data/gadgets_v6.json (collision hulls included: the gate's opening stays free). Models have their origin at the middle of the
## bottom face. Run: ./gd run -- --no-ui --test=res://gate/gen_assets.gd   then   ./gd shot 60 -- --no-ui --test=res://gate/gen_thumbs.gd
const OUT := "res://assets/models/v6/"
var _root: Node3D

func _mat(c: Color, emissive := false, metal := 0.3, rough := 0.5, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c.r, c.g, c.b, alpha); m.metallic = metal; m.roughness = rough
	if emissive:
		m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = 1.8
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _box(size: Vector3, pos: Vector3, c: Color, emissive := false, metal := 0.3, alpha := 1.0) -> void:
	var mi := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = size; mi.mesh = b; mi.position = pos
	mi.material_override = _mat(c, emissive, metal, 0.5, alpha)
	if alpha < 1.0: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(mi); mi.owner = _root

func _cyl(r: float, h: float, pos: Vector3, c: Color, emissive := false, r2 := -1.0) -> void:
	var mi := MeshInstance3D.new(); var m := CylinderMesh.new(); m.top_radius = r; m.bottom_radius = r if r2 < 0.0 else r2; m.height = h; m.radial_segments = 32
	mi.mesh = m; mi.position = pos; mi.material_override = _mat(c, emissive); _root.add_child(mi); mi.owner = _root

func _hull(lo: Vector3, hi: Vector3, centre: Vector3) -> Array:
	var pts: Array = []
	for x in [lo.x, hi.x]:
		for y in [lo.y, hi.y]:
			for z in [lo.z, hi.z]: pts.append_array([snappedf(x - centre.x, 0.0001), snappedf(y - centre.y, 0.0001), snappedf(z - centre.z, 0.0001)])
	return pts

func _build_gate() -> Dictionary:
	var dark := Color(0.13, 0.14, 0.16); var steel := Color(0.34, 0.36, 0.4); var amber := BYTheme.AMBER
	for sx in [-1.0, 1.0]:
		_box(Vector3(0.45, 3.0, 0.6), Vector3(sx * 1.475, 1.5, 0), dark)
		_box(Vector3(0.12, 2.9, 0.08), Vector3(sx * 1.2, 1.5, 0.0), amber, true)          # light strip on the inside of each post
		_box(Vector3(0.6, 0.18, 0.8), Vector3(sx * 1.475, 0.09, 0), steel)                 # foot
	_box(Vector3(3.4, 0.4, 0.6), Vector3(0, 3.2, 0), dark)
	_box(Vector3(2.5, 0.1, 0.1), Vector3(0, 3.0, 0.0), amber, true)
	_box(Vector3(2.5, 3.0, 0.03), Vector3(0, 1.5, 0), amber, true, 0.0, 0.14)              # the pane: not solid
	var c := Vector3(0, 1.7, 0)
	var hulls := [_hull(Vector3(-1.7, 0, -0.3), Vector3(-1.25, 3.0, 0.3), c), _hull(Vector3(1.25, 0, -0.3), Vector3(1.7, 3.0, 0.3), c),
		_hull(Vector3(-1.7, 3.0, -0.3), Vector3(1.7, 3.4, 0.3), c)]
	return {"size": Vector3(3.4, 3.4, 0.8), "mass": 700.0, "center": c, "hulls": hulls}

func _build_table() -> Dictionary:
	var dark := Color(0.13, 0.14, 0.16); var steel := Color(0.34, 0.36, 0.4); var amber := BYTheme.AMBER
	_cyl(0.9, 0.1, Vector3(0, 0.05, 0), steel)
	_cyl(0.42, 0.78, Vector3(0, 0.45, 0), dark, false, 0.55)
	_box(Vector3(2.4, 0.14, 2.4), Vector3(0, 0.91, 0), dark)
	_box(Vector3(2.4, 0.03, 0.05), Vector3(0, 0.99, 1.175), amber, true); _box(Vector3(2.4, 0.03, 0.05), Vector3(0, 0.99, -1.175), amber, true)
	_box(Vector3(0.05, 0.03, 2.3), Vector3(1.175, 0.99, 0), amber, true); _box(Vector3(0.05, 0.03, 2.3), Vector3(-1.175, 0.99, 0), amber, true)
	_cyl(0.14, 0.02, Vector3(0, 0.995, 0), amber, true)
	var c := Vector3(0, 0.5, 0)
	return {"size": Vector3(2.4, 1.0, 2.4), "mass": 500.0, "center": c,
		"hulls": [_hull(Vector3(-1.2, 0.84, -1.2), Vector3(1.2, 0.98, 1.2), c), _hull(Vector3(-0.45, 0.0, -0.45), Vector3(0.45, 0.84, 0.45), c)]}

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var data := {}
	var failed := 0
	for kind: String in GateKinds.KINDS:
		_root = Node3D.new(); _root.name = kind
		var r: Dictionary = _build_gate() if kind == GateKinds.GATE else _build_table()
		var ps := PackedScene.new()
		if ps.pack(_root) != OK: failed += 1; continue
		var path := OUT + kind + ".tscn"
		if ResourceSaver.save(ps, path) != OK: failed += 1; print("FAIL save ", path)
		_root.free()
		var size: Vector3 = r.size; var c: Vector3 = r.center
		data["gadget_" + kind] = {"name": GadgetDefs.kind_name(kind), "cat": "Logic", "path": path, "scale": 1.0, "center": [c.x, c.y, c.z],
			"size": [size.x, size.y, size.z], "mass": r.mass, "gadget": kind, "hulls": r.hulls}
	var f := FileAccess.open("res://data/gadgets_v6.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t", true)); f.close()
	print("[v6_gen_assets] wrote %d models, %d failed" % [data.size(), failed])
	get_tree().quit(failed)
