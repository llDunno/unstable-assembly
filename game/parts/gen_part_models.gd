extends Node
## Developer tool (team V1): builds the models of the lever and the exhibit stand into assets/models/v1/ and writes data/gadgets_v1.json.
## Models have their origin at the middle of the bottom face, like arcade/gen_models.gd.
## Run: ./gd run -- --no-ui --no-save --test=res://parts/gen_part_models.gd
const OUT := "res://assets/models/v1/"
var _root: Node3D

func _mat(c: Color, emissive := false, metal := 0.2, rough := 0.55) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c; m.metallic = metal; m.roughness = rough
	if emissive:
		m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = 1.4
	return m

func _add(mesh: Mesh, pos: Vector3, c: Color, rot := Vector3.ZERO, emissive := false, metal := 0.2, rough := 0.55) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh; mi.position = pos; mi.rotation_degrees = rot
	mi.material_override = _mat(c, emissive, metal, rough)
	_root.add_child(mi); mi.owner = _root

func box(size: Vector3, pos: Vector3, c: Color, rot := Vector3.ZERO, emissive := false, metal := 0.2) -> void:
	var b := BoxMesh.new(); b.size = size
	_add(b, pos, c, rot, emissive, metal)

func cyl(r: float, h: float, pos: Vector3, c: Color, rot := Vector3.ZERO, metal := 0.2) -> void:
	var m := CylinderMesh.new(); m.top_radius = r; m.bottom_radius = r; m.height = h; m.radial_segments = 20
	_add(m, pos, c, rot, false, metal)

func sph(r: float, pos: Vector3, c: Color) -> void:
	var m := SphereMesh.new(); m.radius = r; m.height = r * 2.0; m.radial_segments = 20; m.rings = 10
	_add(m, pos, c)

func _build(kind: String) -> Dictionary:
	_root = Node3D.new(); _root.name = kind
	var steel := Color(0.52, 0.55, 0.6)
	var dark := Color(0.12, 0.13, 0.16)
	var amber := Color(1.0, 0.72, 0.18)
	var d := {"size": Vector3.ONE, "mass": 3.0, "extra": {}}
	match kind:
		"lever":
			d.size = Vector3(0.16, 0.9, 0.16); d.mass = 3.0
			cyl(0.035, 0.74, Vector3(0, 0.37, 0), steel, Vector3.ZERO, 0.8)
			sph(0.08, Vector3(0, 0.82, 0), amber)
			cyl(0.07, 0.1, Vector3(0, 0.05, 0), dark, Vector3(0, 0, 90), 0.5)
			d.extra = {"mount": {"pos": [0.0, -0.4, 0.0], "dir": [1.0, 0.0, 0.0]}, "limit": PartKinds.LEVER_LIMIT, "cat": "Logic"}
		"exhibit":
			d.size = Vector3(0.9, 1.1, 0.6); d.mass = 30.0
			box(Vector3(0.9, 0.7, 0.6), Vector3(0, 0.35, 0), dark, Vector3.ZERO, false, 0.4)
			box(Vector3(0.94, 0.06, 0.64), Vector3(0, 0.03, 0), steel, Vector3.ZERO, false, 0.7)
			box(Vector3(0.84, 0.05, 0.5), Vector3(0, 0.84, -0.02), Color(0.2, 0.22, 0.28), Vector3(-28, 0, 0), false, 0.3)
			box(Vector3(0.7, 0.01, 0.38), Vector3(0, 0.865, -0.03), Color(0.05, 0.07, 0.1), Vector3(-28, 0, 0), false, 0.0)
			box(Vector3(0.7, 0.02, 0.03), Vector3(0, 0.62, -0.31), amber, Vector3.ZERO, true)
			d.extra = {"cat": "Logic"}
	return d

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var data := {}
	var failed := 0
	for kind: String in PartKinds.KINDS:
		var r := _build(kind)
		var size: Vector3 = r.size
		var ps := PackedScene.new()
		if ps.pack(_root) != OK: failed += 1; continue
		var path: String = OUT + kind + ".tscn"
		if ResourceSaver.save(ps, path) != OK: failed += 1; print("FAIL save ", path)
		_root.free()
		var e := {"name": GadgetDefs.kind_name(kind), "cat": "Logic", "path": path, "scale": 1.0, "center": [0.0, size.y / 2.0, 0.0],
			"size": [size.x, size.y, size.z], "mass": r.mass, "gadget": kind}
		for k in r.extra: e[k] = r.extra[k]
		data["gadget_" + kind] = e
	var f := FileAccess.open("res://data/gadgets_v1.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t", true))
	f.close()
	print("[v1_gen_models] wrote %d parts, %d failed" % [data.size(), failed])
	get_tree().quit(failed)
