extends Node
## Developer tool: builds assets/models/gadgets/*.tscn and data/gadgets.json.
## Run: ./gd run -- --no-ui --test=res://tests/f_genmodels.gd
const OUT := "res://assets/models/gadgets/"
var _root: Node3D

func _mat(c: Color, emissive := false, metal := 0.15, rough := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c; m.metallic = metal; m.roughness = rough
	if emissive:
		m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = 1.5
	return m

func _add(mesh: Mesh, pos: Vector3, c: Color, rot := Vector3.ZERO, emissive := false, metal := 0.15) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh; mi.position = pos; mi.rotation_degrees = rot
	mi.material_override = _mat(c, emissive, metal)
	_root.add_child(mi); mi.owner = _root

func box(size: Vector3, pos: Vector3, c: Color, rot := Vector3.ZERO, emissive := false) -> void:
	var b := BoxMesh.new(); b.size = size
	_add(b, pos, c, rot, emissive)

func cyl(rt: float, rb: float, h: float, pos: Vector3, c: Color, rot := Vector3.ZERO, emissive := false, metal := 0.15) -> void:
	var m := CylinderMesh.new(); m.top_radius = rt; m.bottom_radius = rb; m.height = h; m.radial_segments = 20
	_add(m, pos, c, rot, emissive, metal)

func sph(r: float, pos: Vector3, c: Color, emissive := false) -> void:
	var m := SphereMesh.new(); m.radius = r; m.height = r * 2.0; m.radial_segments = 20; m.rings = 10
	_add(m, pos, c, Vector3.ZERO, emissive)

func _build(kind: String) -> Array:
	_root = Node3D.new(); _root.name = kind
	var size := Vector3.ONE
	var mass := 4.0
	var dark := Color(0.16, 0.17, 0.2)
	var grey := Color(0.45, 0.47, 0.52)
	match kind:
		"chip":
			size = Vector3(0.6, 0.14, 0.6); mass = 1.0
			box(Vector3(0.6, 0.05, 0.6), Vector3(0, 0.025, 0), Color(0.04, 0.32, 0.16))
			box(Vector3(0.3, 0.07, 0.3), Vector3(0, 0.085, 0), Color(0.05, 0.05, 0.06))
			box(Vector3(0.12, 0.075, 0.03), Vector3(0, 0.087, -0.12), Color(0.9, 0.8, 0.3), Vector3.ZERO, true)
			for i in 5:
				var t := -0.2 + i * 0.1
				for side in [-1.0, 1.0]:
					box(Vector3(0.08, 0.03, 0.04), Vector3(side * 0.2, 0.06, t), Color(0.85, 0.75, 0.3), Vector3.ZERO, false)
					box(Vector3(0.04, 0.03, 0.08), Vector3(t, 0.06, side * 0.2), Color(0.85, 0.75, 0.3))
		"button":
			size = Vector3(0.5, 0.24, 0.5); mass = 3.0
			box(Vector3(0.5, 0.12, 0.5), Vector3(0, 0.06, 0), dark)
			cyl(0.2, 0.2, 0.03, Vector3(0, 0.135, 0), grey, Vector3.ZERO, false, 0.6)
			cyl(0.15, 0.17, 0.08, Vector3(0, 0.18, 0), Color(0.9, 0.12, 0.1), Vector3.ZERO, true)
		"toggle":
			size = Vector3(0.4, 0.42, 0.5); mass = 3.0
			box(Vector3(0.4, 0.1, 0.5), Vector3(0, 0.05, 0), dark)
			box(Vector3(0.12, 0.04, 0.2), Vector3(0, 0.12, 0), grey)
			cyl(0.035, 0.035, 0.3, Vector3(0, 0.26, -0.04), Color(0.85, 0.85, 0.9), Vector3(-25, 0, 0), false, 0.8)
			sph(0.07, Vector3(0, 0.4, -0.1), Color(0.95, 0.6, 0.1))
		"keypad":
			size = Vector3(0.5, 0.7, 0.14); mass = 3.0
			box(Vector3(0.5, 0.7, 0.1), Vector3(0, 0.35, 0), dark)
			box(Vector3(0.38, 0.1, 0.02), Vector3(0, 0.6, -0.06), Color(0.15, 0.7, 0.3), Vector3.ZERO, true)
			for r in 4:
				for c in 3:
					box(Vector3(0.1, 0.08, 0.03), Vector3(-0.13 + c * 0.13, 0.46 - r * 0.11, -0.065), Color(0.8, 0.82, 0.86))
			box(Vector3(0.5, 0.04, 0.14), Vector3(0, 0.02, 0), grey)
		"lamp":
			size = Vector3(0.4, 0.58, 0.4); mass = 2.0
			cyl(0.18, 0.2, 0.1, Vector3(0, 0.05, 0), grey, Vector3.ZERO, false, 0.6)
			cyl(0.05, 0.05, 0.14, Vector3(0, 0.17, 0), grey)
			sph(0.2, Vector3(0, 0.37, 0), Color(0.95, 0.93, 0.8))
		"screen":
			size = Vector3(1.2, 0.95, 0.2); mass = 8.0
			box(Vector3(0.5, 0.05, 0.2), Vector3(0, 0.025, 0), dark)
			box(Vector3(0.12, 0.2, 0.08), Vector3(0, 0.15, 0), grey)
			box(Vector3(1.2, 0.7, 0.1), Vector3(0, 0.6, 0), dark)
			box(Vector3(1.08, 0.58, 0.02), Vector3(0, 0.6, -0.055), Color(0.02, 0.05, 0.04))
			box(Vector3(1.08, 0.58, 0.02), Vector3(0, 0.6, 0.055), Color(0.02, 0.05, 0.04))
		"speaker":
			size = Vector3(0.45, 0.7, 0.35); mass = 5.0
			box(Vector3(0.45, 0.7, 0.35), Vector3(0, 0.35, 0), Color(0.3, 0.2, 0.14))
			cyl(0.15, 0.15, 0.03, Vector3(0, 0.26, -0.18), Color(0.12, 0.12, 0.13), Vector3(90, 0, 0))
			cyl(0.05, 0.05, 0.04, Vector3(0, 0.26, -0.195), grey, Vector3(90, 0, 0), false, 0.7)
			cyl(0.08, 0.08, 0.03, Vector3(0, 0.55, -0.18), Color(0.12, 0.12, 0.13), Vector3(90, 0, 0))
		"thruster":
			size = Vector3(0.5, 0.7, 0.5); mass = 5.0
			cyl(0.2, 0.2, 0.4, Vector3(0, 0.5, 0), Color(0.35, 0.37, 0.42), Vector3.ZERO, false, 0.7)
			cyl(0.2, 0.12, 0.2, Vector3(0, 0.2, 0), Color(0.8, 0.45, 0.15), Vector3.ZERO, false, 0.5)
			cyl(0.12, 0.2, 0.06, Vector3(0, 0.07, 0), Color(0.2, 0.2, 0.22), Vector3.ZERO, true)
			for a in 3:
				box(Vector3(0.04, 0.3, 0.2), Vector3(0, 0.45, 0), Color(0.5, 0.5, 0.55), Vector3(0, a * 60, 0))
		"motor":
			size = Vector3(0.5, 0.66, 0.5); mass = 8.0
			box(Vector3(0.5, 0.3, 0.5), Vector3(0, 0.15, 0), Color(0.3, 0.33, 0.4))
			cyl(0.07, 0.07, 0.2, Vector3(0, 0.4, 0), Color(0.8, 0.8, 0.85), Vector3.ZERO, false, 0.8)
			cyl(0.25, 0.25, 0.06, Vector3(0, 0.55, 0), Color(0.2, 0.45, 0.9))
			box(Vector3(0.4, 0.04, 0.06), Vector3(0, 0.6, 0), Color(0.95, 0.95, 0.95))
		"timer":
			size = Vector3(0.5, 0.5, 0.2); mass = 2.0
			box(Vector3(0.5, 0.5, 0.15), Vector3(0, 0.25, 0), Color(0.55, 0.15, 0.15))
			cyl(0.19, 0.19, 0.03, Vector3(0, 0.25, -0.085), Color(0.97, 0.97, 0.9), Vector3(90, 0, 0))
			box(Vector3(0.025, 0.14, 0.02), Vector3(0, 0.31, -0.11), Color(0.05, 0.05, 0.05))
			box(Vector3(0.1, 0.025, 0.02), Vector3(0.04, 0.25, -0.11), Color(0.05, 0.05, 0.05))
		"ranger":
			size = Vector3(0.4, 0.4, 0.55); mass = 2.0
			box(Vector3(0.4, 0.4, 0.4), Vector3(0, 0.2, 0.05), Color(0.2, 0.28, 0.45))
			cyl(0.11, 0.11, 0.12, Vector3(0, 0.2, -0.2), Color(0.1, 0.1, 0.12), Vector3(90, 0, 0))
			cyl(0.07, 0.07, 0.02, Vector3(0, 0.2, -0.265), Color(1, 0.15, 0.1), Vector3(90, 0, 0), true)
		"proximity":
			size = Vector3(0.6, 0.4, 0.6); mass = 2.0
			cyl(0.3, 0.3, 0.08, Vector3(0, 0.04, 0), dark)
			sph(0.25, Vector3(0, 0.1, 0), Color(0.3, 0.75, 0.95, 1.0), true)
		"plate":
			size = Vector3(1.4, 0.1, 1.4); mass = 25.0
			box(Vector3(1.4, 0.06, 1.4), Vector3(0, 0.03, 0), dark)
			box(Vector3(1.2, 0.05, 1.2), Vector3(0, 0.075, 0), Color(0.95, 0.75, 0.12))
			box(Vector3(0.8, 0.052, 0.8), Vector3(0, 0.078, 0), Color(0.18, 0.18, 0.2))
		"door":
			size = Vector3(1.6, 2.4, 0.2); mass = 40.0
			box(Vector3(1.6, 2.4, 0.16), Vector3(0, 1.2, 0), Color(0.5, 0.33, 0.2))
			box(Vector3(1.3, 2.1, 0.19), Vector3(0, 1.2, 0), Color(0.6, 0.4, 0.25))
			sph(0.07, Vector3(0.55, 1.15, -0.12), Color(0.9, 0.78, 0.3))
			sph(0.07, Vector3(0.55, 1.15, 0.12), Color(0.9, 0.78, 0.3))
		"piston":
			size = Vector3(0.6, 1.2, 0.6); mass = 20.0
			cyl(0.3, 0.3, 0.5, Vector3(0, 0.25, 0), Color(0.4, 0.43, 0.5), Vector3.ZERO, false, 0.6)
			cyl(0.12, 0.12, 0.5, Vector3(0, 0.75, 0), Color(0.85, 0.85, 0.9), Vector3.ZERO, false, 0.9)
			cyl(0.3, 0.3, 0.12, Vector3(0, 1.14, 0), Color(0.9, 0.5, 0.15))
		"blockreader":
			size = Vector3(0.5, 0.5, 0.5); mass = 3.0
			box(Vector3(0.5, 0.5, 0.5), Vector3(0, 0.25, 0), Color(0.3, 0.33, 0.4))
			sph(0.14, Vector3(0, 0.27, -0.2), Color(0.95, 0.95, 0.95))
			sph(0.07, Vector3(0, 0.27, -0.31), Color(0.15, 0.4, 0.95), true)
		"blockwriter":
			size = Vector3(0.5, 0.5, 0.5); mass = 3.0
			box(Vector3(0.5, 0.5, 0.5), Vector3(0, 0.25, 0), Color(0.4, 0.3, 0.22))
			box(Vector3(0.26, 0.07, 0.03), Vector3(0, 0.27, -0.26), Color(0.95, 0.6, 0.1), Vector3.ZERO, true)
			box(Vector3(0.07, 0.26, 0.03), Vector3(0, 0.27, -0.26), Color(0.95, 0.6, 0.1), Vector3.ZERO, true)
	return [size, mass]

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var data := {}
	var failed := 0
	for kind in GadgetDefs.KINDS:
		var r := _build(kind)
		var size: Vector3 = r[0]
		var ps := PackedScene.new()
		if ps.pack(_root) != OK: failed += 1; continue
		var path: String = OUT + str(kind) + ".tscn"
		if ResourceSaver.save(ps, path) != OK: failed += 1; print("FAIL save ", path)
		_root.free()
		data["gadget_" + kind] = {"name": GadgetDefs.kind_name(kind), "cat": "Logic", "path": path, "scale": 1.0,
			"center": [0.0, size.y / 2.0, 0.0], "size": [size.x, size.y, size.z], "mass": r[1], "gadget": kind}
	var f := FileAccess.open("res://data/gadgets.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t", true))
	f.close()
	print("[f_genmodels] wrote %d gadgets, %d failed" % [data.size(), failed])
	get_tree().quit(failed)
