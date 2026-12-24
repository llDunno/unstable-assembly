extends Node
## Developer tool: builds the electric props (assets/models/electric/*.tscn) and data/electric.json: the Spark, Probe and
## Breaker gadgets and the cables. Run: ./gd run -- --no-ui --test=res://tests/p1_genmodels.gd
const OUT := "res://assets/models/electric/"
const COPPER := Color(0.78, 0.42, 0.2)
const DARK := Color(0.14, 0.15, 0.18)
const GREY := Color(0.5, 0.52, 0.58)
var _root: Node3D

func _mat(c: Color, emissive: bool, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c; m.metallic = metal; m.roughness = rough
	if emissive:
		m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = 1.6
	return m

func _add(mesh: Mesh, pos: Vector3, c: Color, rot := Vector3.ZERO, emissive := false, metal := 0.2, rough := 0.6) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh; mi.position = pos; mi.rotation_degrees = rot
	mi.material_override = _mat(c, emissive, metal, rough)
	_root.add_child(mi); mi.owner = _root

func box(size: Vector3, pos: Vector3, c: Color, rot := Vector3.ZERO, emissive := false, metal := 0.2) -> void:
	var b := BoxMesh.new(); b.size = size
	_add(b, pos, c, rot, emissive, metal)

func cyl(rt: float, rb: float, h: float, pos: Vector3, c: Color, rot := Vector3.ZERO, emissive := false, metal := 0.2) -> void:
	var m := CylinderMesh.new(); m.top_radius = rt; m.bottom_radius = rb; m.height = h; m.radial_segments = 20
	_add(m, pos, c, rot, emissive, metal)

func sph(r: float, pos: Vector3, c: Color, emissive := false) -> void:
	var m := SphereMesh.new(); m.radius = r; m.height = r * 2.0; m.radial_segments = 20; m.rings = 10
	_add(m, pos, c, Vector3.ZERO, emissive)

## A cable of `len` metres along Z: a copper core in a dark sleeve with a collar every metre.
func _cable(len: float) -> Vector3:
	var t := 0.12
	box(Vector3(t, t, len), Vector3(0, t / 2.0, 0), COPPER, Vector3.ZERO, false, 0.85)
	var n := maxi(1, int(round(len)))
	for i in n + 1:
		var z := -len / 2.0 + len * float(i) / float(n)
		box(Vector3(t + 0.03, t + 0.03, 0.08), Vector3(0, t / 2.0, clampf(z, -len / 2.0 + 0.04, len / 2.0 - 0.04)), DARK)
	return Vector3(t + 0.03, t + 0.03, len)

func _build(id: String) -> Array:
	_root = Node3D.new(); _root.name = id
	var size := Vector3.ONE
	var mass := 4.0
	match id:
		"spark":
			size = Vector3(0.5, 0.62, 0.5); mass = 6.0
			cyl(0.24, 0.26, 0.1, Vector3(0, 0.05, 0), DARK, Vector3.ZERO, false, 0.6)
			cyl(0.18, 0.2, 0.08, Vector3(0, 0.14, 0), COPPER, Vector3.ZERO, false, 0.8)
			for s in [-1.0, 1.0]:
				cyl(0.025, 0.025, 0.36, Vector3(s * 0.11, 0.36, 0), GREY, Vector3.ZERO, false, 0.9)
				sph(0.045, Vector3(s * 0.11, 0.56, 0), Color(0.85, 0.9, 1.0), true)
			sph(0.07, Vector3(0, 0.46, 0), Color(0.45, 0.8, 1.0), true)
		"probe":
			size = Vector3(0.44, 0.52, 0.3); mass = 2.0
			box(Vector3(0.44, 0.34, 0.2), Vector3(0, 0.27, 0), DARK)
			box(Vector3(0.36, 0.2, 0.02), Vector3(0, 0.32, -0.11), Color(0.05, 0.3, 0.2), Vector3.ZERO, true)
			for s in [-1.0, 1.0]:
				cyl(0.02, 0.02, 0.1, Vector3(s * 0.1, 0.05, 0), GREY, Vector3.ZERO, false, 0.9)
				box(Vector3(0.05, 0.05, 0.12), Vector3(s * 0.1, 0.43, 0), COPPER, Vector3.ZERO, false, 0.8)
			cyl(0.015, 0.015, 0.22, Vector3(0, 0.45, 0.1), GREY, Vector3(-30, 0, 0), false, 0.9)
		"breaker":
			size = Vector3(0.7, 0.44, 0.3); mass = 5.0
			box(Vector3(0.5, 0.2, 0.28), Vector3(0, 0.1, 0), DARK)
			box(Vector3(0.1, 0.05, 0.2), Vector3(0, 0.22, 0), GREY, Vector3.ZERO, false, 0.6)
			cyl(0.025, 0.025, 0.22, Vector3(0, 0.34, 0), Color(0.9, 0.2, 0.15), Vector3(0, 0, 28), false, 0.4)
			for s in [-1.0, 1.0]:
				box(Vector3(0.14, 0.1, 0.1), Vector3(s * 0.28, 0.1, 0), COPPER, Vector3.ZERO, false, 0.8)
				sph(0.04, Vector3(s * 0.2, 0.24, 0.1), Color(0.3, 1.0, 0.4), true)
		"cable_1": size = _cable(1.0); mass = 2.0
		"cable_2": size = _cable(2.0); mass = 4.0
		"cable_4": size = _cable(4.0); mass = 8.0
	return [size, mass]

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var data := {}
	var failed := 0
	for id in ["spark", "probe", "breaker", "cable_1", "cable_2", "cable_4"]:
		var r := _build(id)
		var size: Vector3 = r[0]
		var ps := PackedScene.new()
		if ps.pack(_root) != OK: failed += 1; continue
		var path: String = OUT + id + ".tscn"
		if ResourceSaver.save(ps, path) != OK: failed += 1; print("FAIL save ", path)
		_root.free()
		var gad: bool = id in ["spark", "probe", "breaker"]
		var key: String = ("gadget_" + id) if gad else id
		var nm: String = GadgetDefs.kind_name(id) if gad else "Cable %d m" % int(id.get_slice("_", 1))
		var d := {"name": nm, "cat": "Logic" if gad else "Electric", "path": path, "scale": 1.0,
			"center": [0.0, size.y / 2.0, 0.0], "size": [size.x, size.y, size.z], "mass": r[1]}
		if gad: d["gadget"] = id
		data[key] = d
	var f := FileAccess.open("res://data/electric.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t", true))
	f.close()
	print("[p1_genmodels] wrote %d props, %d failed" % [data.size(), failed])
	get_tree().quit(failed)
