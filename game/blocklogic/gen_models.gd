extends Node
## Developer tool (team V2): builds the model of the Block port gadget into assets/models/v2/ and writes data/gadgets_v2.json. Origin at the middle of the bottom face.
## Run: ./gd run -- --no-ui --test=res://blocklogic/gen_models.gd
const OUT := "res://assets/models/v2/"
var _root: Node3D

func _mat(c: Color, emissive := false, metal := 0.2, rough := 0.55) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c; m.metallic = metal; m.roughness = rough
	if emissive:
		m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = 1.6
	return m

func _add(mesh: Mesh, pos: Vector3, c: Color, emissive := false, metal := 0.2) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh; mi.position = pos; mi.material_override = _mat(c, emissive, metal)
	_root.add_child(mi); mi.owner = _root

func box(size: Vector3, pos: Vector3, c: Color, emissive := false, metal := 0.2) -> void:
	var b := BoxMesh.new(); b.size = size
	_add(b, pos, c, emissive, metal)

func cyl(r: float, h: float, pos: Vector3, c: Color, emissive := false, metal := 0.2) -> void:
	var m := CylinderMesh.new(); m.top_radius = r; m.bottom_radius = r; m.height = h; m.radial_segments = 24
	_add(m, pos, c, emissive, metal)

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var amber := Color(1.0, 0.7, 0.22)
	var body := Color(0.16, 0.17, 0.2)
	_root = Node3D.new(); _root.name = "blockport"
	box(Vector3(0.56, 0.1, 0.56), Vector3(0, 0.05, 0), body, false, 0.4)
	box(Vector3(0.5, 0.02, 0.5), Vector3(0, 0.11, 0), Color(0.22, 0.23, 0.27), false, 0.5)
	cyl(0.17, 0.03, Vector3(0, 0.135, 0), amber, true)
	cyl(0.1, 0.035, Vector3(0, 0.14, 0), body, false, 0.5)
	for sx in [-1.0, 1.0]:
		box(Vector3(0.1, 0.05, 0.05), Vector3(0.22 * sx, 0.125, 0), amber, true)
		box(Vector3(0.05, 0.05, 0.1), Vector3(0, 0.125, 0.22 * sx), amber, true)
	var ps := PackedScene.new()
	var failed := 0
	if ps.pack(_root) != OK: failed += 1
	var path := OUT + "blockport.tscn"
	if ResourceSaver.save(ps, path) != OK: failed += 1; print("FAIL save ", path)
	_root.free()
	var data := {"gadget_blockport": {"name": "Block port", "cat": "Logic", "path": path, "scale": 1.0, "center": [0.0, 0.07, 0.0], "size": [0.56, 0.15, 0.56], "mass": 1.0, "gadget": "blockport"}}
	var f := FileAccess.open("res://data/gadgets_v2.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t", true)); f.close()
	print("[v2_gen_models] wrote %d parts, %d failed" % [data.size(), failed])
	get_tree().quit(failed)
