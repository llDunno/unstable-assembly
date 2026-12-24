extends Node
## Developer tool (OWNER P3): builds the models of the arcade gadgets and the robot parts into assets/models/p3/ and writes
## data/gadgets_p3.json. Models have their origin at the middle of the bottom face, like the gadget models of tests/f_genmodels.gd.
## Run: ./gd run -- --no-ui --test=res://arcade/gen_models.gd
const OUT := "res://assets/models/p3/"
var _root: Node3D

func _mat(c: Color, emissive := false, metal := 0.2, rough := 0.55) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c; m.metallic = metal; m.roughness = rough
	if emissive:
		m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = 1.6
	return m

func _add(mesh: Mesh, pos: Vector3, c: Color, rot := Vector3.ZERO, emissive := false, metal := 0.2, rough := 0.55) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh; mi.position = pos; mi.rotation_degrees = rot
	mi.material_override = _mat(c, emissive, metal, rough)
	_root.add_child(mi); mi.owner = _root

func box(size: Vector3, pos: Vector3, c: Color, rot := Vector3.ZERO, emissive := false, metal := 0.2) -> void:
	var b := BoxMesh.new(); b.size = size
	_add(b, pos, c, rot, emissive, metal)

func cyl(r: float, h: float, pos: Vector3, c: Color, rot := Vector3.ZERO, emissive := false, metal := 0.2, rough := 0.55, r2 := -1.0) -> void:
	var m := CylinderMesh.new(); m.top_radius = r; m.bottom_radius = r if r2 < 0.0 else r2; m.height = h; m.radial_segments = 24
	_add(m, pos, c, rot, emissive, metal, rough)

func sph(r: float, pos: Vector3, c: Color, emissive := false) -> void:
	var m := SphereMesh.new(); m.radius = r; m.height = r * 2.0; m.radial_segments = 20; m.rings = 10
	_add(m, pos, c, Vector3.ZERO, emissive)

func _screen(w: float, h: float, d: float, glass_w: float, glass_h: float, cy: float, body: Color) -> void:
	var dark := Color(0.09, 0.1, 0.13)
	box(Vector3(minf(w * 0.6, 0.8), 0.08, d), Vector3(0, 0.04, 0), dark)
	box(Vector3(0.22, cy - h * 0.5 - 0.08, 0.14), Vector3(0, 0.08 + (cy - h * 0.5 - 0.08) * 0.5, 0.0), Color(0.3, 0.32, 0.38))
	box(Vector3(w, h, d - 0.08), Vector3(0, cy, 0.04), body)
	box(Vector3(w * 0.8, h * 0.8, 0.12), Vector3(0, cy, d * 0.5 - 0.06), body.darkened(0.2))
	box(Vector3(glass_w + 0.08, glass_h + 0.08, 0.02), Vector3(0, cy, -(d - 0.08) * 0.5 + 0.04 - 0.012), dark)
	box(Vector3(glass_w, glass_h, 0.01), Vector3(0, cy, -(d - 0.08) * 0.5 + 0.04 - 0.02), Color(0.02, 0.03, 0.05), Vector3.ZERO, false, 0.0)
	box(Vector3(0.1, 0.03, 0.02), Vector3(w * 0.5 - 0.15, cy - h * 0.5 + 0.045, -(d - 0.08) * 0.5 + 0.03), Color(0.3, 1.0, 0.45), Vector3.ZERO, true)

## Model z of the front of the glass of _screen with depth d.
func _glass_z(d: float) -> float: return -(d - 0.08) * 0.5 + 0.015

func _ball_hull(r: float) -> Array:
	var pts: Array = []
	for i in 42:
		var y := 1.0 - 2.0 * (i + 0.5) / 42.0
		var rr := sqrt(1.0 - y * y)
		var a := i * 2.399963
		pts.append_array([snappedf(r * rr * cos(a), 0.0001), snappedf(r * y, 0.0001), snappedf(r * rr * sin(a), 0.0001)])
	return pts

func _wheel_hull(r: float, half_w: float) -> Array:
	var pts: Array = []
	for i in 16:
		var a := TAU * i / 16.0
		for sx in [-1.0, 1.0]:
			pts.append_array([snappedf(half_w * sx, 0.0001), snappedf(r * cos(a), 0.0001), snappedf(r * sin(a), 0.0001)])
	return pts

## Returns {size, mass, extra} and fills _root.
func _build(kind: String) -> Dictionary:
	_root = Node3D.new(); _root.name = kind
	var d := {"size": Vector3.ONE, "mass": 4.0, "extra": {}}
	var dark := Color(0.12, 0.13, 0.16)
	var steel := Color(0.52, 0.55, 0.6)
	match kind:
		"pixelscreen":
			d.size = Vector3(1.5, 1.5, 0.4); d.mass = 6.0
			_screen(1.5, 1.4, 0.4, 1.24, 1.24, 0.8, Color(0.2, 0.22, 0.3))
			d.extra = {"face": [0.8, 1.24, 1.24, _glass_z(0.4)]}
		"pixelscreen_big":
			d.size = Vector3(2.5, 2.0, 0.45); d.mass = 10.0
			_screen(2.5, 1.9, 0.45, 2.16, 1.62, 1.05, Color(0.2, 0.22, 0.3))
			d.extra = {"face": [1.05, 2.16, 1.62, _glass_z(0.45)]}
		"controlseat":
			d.size = Vector3(0.62, 0.95, 0.62); d.mass = 12.0
			cyl(0.2, 0.32, Vector3(0, 0.16, 0), dark, Vector3.ZERO, false, 0.5)
			cyl(0.3, 0.06, Vector3(0, 0.03, 0), steel, Vector3.ZERO, false, 0.6)
			box(Vector3(0.5, 0.1, 0.46), Vector3(0, 0.43, 0.0), Color(0.75, 0.15, 0.18))
			box(Vector3(0.5, 0.55, 0.1), Vector3(0, 0.7, -0.24), Color(0.75, 0.15, 0.18), Vector3(-8, 0, 0))
			box(Vector3(0.06, 0.1, 0.4), Vector3(-0.28, 0.55, 0.0), dark)
			box(Vector3(0.12, 0.05, 0.3), Vector3(0.29, 0.56, 0.02), dark)
			cyl(0.012, 0.12, Vector3(0.29, 0.64, 0.0), steel, Vector3.ZERO, false, 0.8)
			sph(0.035, Vector3(0.29, 0.71, 0.0), Color(0.95, 0.85, 0.2))
			sph(0.025, Vector3(0.27, 0.59, 0.14), Color(0.9, 0.2, 0.2), true)
			sph(0.025, Vector3(0.32, 0.59, 0.14), Color(0.2, 0.7, 0.95), true)
			d.extra = {"seats": [[0.0, -0.215, 0.29, 0.0]], "seat_pose": ["chair"]}
		"wheel":
			d.size = Vector3(0.2, 0.6, 0.6); d.mass = 4.0
			cyl(0.3, 0.2, Vector3(0, 0.3, 0), Color(0.08, 0.08, 0.09), Vector3(0, 0, 90), false, 0.0, 0.9)
			cyl(0.19, 0.205, Vector3(0, 0.3, 0), Color(0.82, 0.62, 0.15), Vector3(0, 0, 90), false, 0.7, 0.4)
			cyl(0.07, 0.24, Vector3(0, 0.3, 0), steel, Vector3(0, 0, 90), false, 0.8, 0.3)
			for i in 5:
				box(Vector3(0.215, 0.05, 0.3), Vector3(0, 0.3, 0), Color(0.1, 0.1, 0.12), Vector3(i * 36.0, 0, 0))
			d.extra = {"hulls": [_wheel_hull(0.3, 0.1)]}
		"gyro":
			d.size = Vector3(0.36, 0.26, 0.36); d.mass = 1.0
			box(Vector3(0.36, 0.14, 0.36), Vector3(0, 0.07, 0), Color(0.16, 0.38, 0.3))
			sph(0.11, Vector3(0, 0.17, 0), Color(0.85, 0.9, 0.95))
			box(Vector3(0.05, 0.03, 0.14), Vector3(0, 0.285 - 0.03, -0.12), Color(1.0, 0.7, 0.1), Vector3.ZERO, true)
			box(Vector3(0.36, 0.015, 0.02), Vector3(0, 0.145, 0), Color(0.9, 0.9, 0.5), Vector3.ZERO, true)
		"radar":
			d.size = Vector3(0.4, 0.4, 0.5); d.mass = 1.5
			box(Vector3(0.4, 0.2, 0.3), Vector3(0, 0.1, 0.08), Color(0.2, 0.3, 0.5))
			cyl(0.19, 0.06, Vector3(0, 0.26, -0.12), Color(0.85, 0.87, 0.9), Vector3(90, 0, 0), false, 0.6, 0.35)
			cyl(0.03, 0.2, Vector3(0, 0.26, -0.03), steel, Vector3(90, 0, 0), false, 0.8)
			sph(0.045, Vector3(0, 0.26, -0.17), Color(1.0, 0.25, 0.2), true)
			box(Vector3(0.04, 0.2, 0.04), Vector3(0.14, 0.3, 0.1), steel)
		"robot_plate_s":
			d.size = Vector3(0.9, 0.12, 0.9); d.mass = 10.0
			box(Vector3(0.9, 0.12, 0.9), Vector3(0, 0.06, 0), Color(0.42, 0.45, 0.5), Vector3.ZERO, false, 0.6)
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]: cyl(0.035, 0.02, Vector3(0.38 * sx, 0.125, 0.38 * sz), Color(0.8, 0.8, 0.85), Vector3.ZERO, false, 0.9)
			d.extra = {"cat": "Robots"}
		"robot_plate_l":
			d.size = Vector3(1.5, 0.14, 1.1); d.mass = 24.0
			box(Vector3(1.5, 0.14, 1.1), Vector3(0, 0.07, 0), Color(0.35, 0.38, 0.45), Vector3.ZERO, false, 0.6)
			box(Vector3(1.5, 0.02, 0.1), Vector3(0, 0.15, -0.5), Color(0.95, 0.75, 0.1))
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]: cyl(0.04, 0.02, Vector3(0.68 * sx, 0.145, 0.48 * sz), Color(0.8, 0.8, 0.85), Vector3.ZERO, false, 0.9)
			d.extra = {"cat": "Robots"}
		"robot_wedge":
			d.size = Vector3(0.9, 0.36, 0.8); d.mass = 12.0
			var pm := PrismMesh.new(); pm.size = Vector3(0.8, 0.36, 0.9); pm.left_to_right = 1.0
			_add(pm, Vector3(0, 0.18, 0), Color(0.78, 0.2, 0.18), Vector3(0, -90, 0), false, 0.5)
			box(Vector3(0.9, 0.02, 0.05), Vector3(0, 0.02, -0.4), Color(0.95, 0.85, 0.3), Vector3.ZERO, true)
			var h: Array = []
			for sx in [-0.45, 0.45]:
				h.append_array([sx, -0.18, -0.4, sx, -0.18, 0.4, sx, 0.18, 0.4])
			d.extra = {"cat": "Robots", "hulls": [h]}
		"robot_caster":
			d.size = Vector3(0.3, 0.3, 0.3); d.mass = 2.0
			sph(0.15, Vector3(0, 0.15, 0), Color(0.62, 0.64, 0.7))
			cyl(0.05, 0.02, Vector3(0, 0.15, 0), Color(0.15, 0.15, 0.18), Vector3(90, 0, 0))
			d.extra = {"cat": "Robots", "hulls": [_ball_hull(0.15)]}
		"robot_blade":
			d.size = Vector3(1.5, 0.08, 0.2); d.mass = 5.0
			box(Vector3(1.5, 0.08, 0.2), Vector3(0, 0.04, 0), Color(0.85, 0.87, 0.9), Vector3.ZERO, false, 0.9)
			box(Vector3(1.5, 0.082, 0.04), Vector3(0, 0.04, 0.0), Color(0.95, 0.35, 0.2))
			cyl(0.07, 0.1, Vector3(0, 0.05, 0), steel, Vector3.ZERO, false, 0.8)
			d.extra = {"cat": "Robots"}
	return d

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var data := {}
	var failed := 0
	var gadget_kinds: Array = []
	gadget_kinds.append_array(ArcadeKinds.KINDS.keys()); gadget_kinds.append_array(RobotKinds.KINDS.keys())
	for kind: String in gadget_kinds + ["robot_plate_s", "robot_plate_l", "robot_wedge", "robot_blade", "robot_caster"]:
		var r := _build(kind)
		var size: Vector3 = r.size
		var ps := PackedScene.new()
		if ps.pack(_root) != OK: failed += 1; continue
		var path: String = OUT + kind + ".tscn"
		if ResourceSaver.save(ps, path) != OK: failed += 1; print("FAIL save ", path)
		_root.free()
		var is_gadget := kind in gadget_kinds
		var id := ("gadget_" + kind) if is_gadget else kind
		var e := {"name": GadgetDefs.kind_name(kind) if is_gadget else kind.trim_prefix("robot_").replace("_", " ").capitalize(), "cat": "Robots" if (kind in RobotKinds.KINDS or not is_gadget) else "Logic",
			"path": path, "scale": 1.0, "center": [0.0, size.y / 2.0, 0.0], "size": [size.x, size.y, size.z], "mass": r.mass}
		if is_gadget: e["gadget"] = kind
		for k in r.extra: e[k] = r.extra[k]
		data[id] = e
	data["robot_plate_s"]["name"] = "Hull plate"; data["robot_plate_l"]["name"] = "Hull plate, large"
	data["robot_caster"]["name"] = "Caster ball"; data["robot_wedge"]["name"] = "Wedge"; data["robot_blade"]["name"] = "Spinner blade"
	var f := FileAccess.open("res://data/gadgets_p3.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t", true))
	f.close()
	print("[p3_gen_models] wrote %d parts, %d failed" % [data.size(), failed])
	get_tree().quit(failed)
