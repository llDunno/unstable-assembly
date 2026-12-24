class_name WeaponModels
## OWNER N. One place that builds weapon models. view(id) returns the first-person model (forward is -Z, units are metres
## relative to the viewmodel origin) and prefers res://assets/weapons/view/<id>.glb when that file exists, so an artist can
## drop real models in without code changes. Until then the stand-ins are the Kenney blaster models recoloured plus simple
## attachments, and the KayKit dagger and axe.
const VIEW_DIR := "res://assets/weapons/view/%s.glb"
const BLASTER := "res://assets/weapons/blaster.glb"
const REPEATER := "res://assets/weapons/blaster-repeater.glb"
const DAGGER := "res://assets/weapons/dagger.gltf"
const AXE := "res://assets/weapons/axe_1handed.gltf"
const DARK := Color(0.16, 0.17, 0.2)
const STEEL := Color(0.55, 0.58, 0.62)
const WOOD := Color(0.5, 0.33, 0.18)
const OLIVE := Color(0.32, 0.38, 0.22)
static var _mats := {}

static func has_custom(id: String) -> bool: return ResourceLoader.exists(VIEW_DIR % id)

static func view(id: String) -> Node3D:
	var h := Node3D.new()
	if has_custom(id):
		h.add_child((load(VIEW_DIR % id) as PackedScene).instantiate())
		return h
	match id:
		"blaster": _glb(h, BLASTER, 0.1, Color.WHITE)
		"repeater": _glb(h, REPEATER, 0.1, Color.WHITE)
		"smg":
			_glb(h, REPEATER, 0.075, Color(1.0, 0.82, 0.35))
			_box(h, Vector3(0.03, 0.07, 0.04), Vector3(0, -0.08, -0.02), DARK)
		"rifle":
			_glb(h, REPEATER, 0.1, Color(0.62, 0.78, 0.5)); _stretch(h, 1.25)
			_box(h, Vector3(0.035, 0.05, 0.09), Vector3(0, -0.01, 0.1), OLIVE)
		"shotgun":
			_glb(h, BLASTER, 0.1, Color(0.9, 0.55, 0.3)); _stretch(h, 1.2)
			_box(h, Vector3(0.04, 0.04, 0.14), Vector3(0, -0.045, -0.12), WOOD)
			_box(h, Vector3(0.045, 0.06, 0.1), Vector3(0, -0.01, 0.11), WOOD)
		"marksman":
			_glb(h, BLASTER, 0.1, Color(0.55, 0.62, 0.95)); _stretch(h, 1.55)
			_box(h, Vector3(0.03, 0.03, 0.14), Vector3(0, 0.07, -0.02), DARK)
			_box(h, Vector3(0.045, 0.045, 0.02), Vector3(0, 0.07, -0.1), Color(0.3, 0.7, 1.0))
		"launcher":
			_tube(h, 0.032, 0.38, Vector3(0, 0.0, -0.1), OLIVE)
			_tube(h, 0.042, 0.05, Vector3(0, 0.0, -0.29), DARK)
			_box(h, Vector3(0.03, 0.07, 0.04), Vector3(0, -0.06, -0.04), DARK)
		"grenade":
			var s := MeshInstance3D.new(); var m := SphereMesh.new(); m.radius = 0.045; m.height = 0.09
			s.mesh = m; s.material_override = _mat(OLIVE); s.position = Vector3(0, 0, -0.05); h.add_child(s)
			_box(h, Vector3(0.012, 0.03, 0.05), Vector3(0.0, 0.05, -0.05), STEEL)
		"knife":
			var d := _gltf(DAGGER, 0.38); d.rotation_degrees = Vector3(-90, 0, 0); d.position = Vector3(0, 0, -0.1); h.add_child(d)
		"axe":
			var a := _gltf(AXE, 0.34); a.rotation_degrees = Vector3(-90, 0, 0); a.position = Vector3(0, -0.02, -0.12); h.add_child(a)
		"bat":
			var b := MeshInstance3D.new(); var c := CylinderMesh.new()
			c.top_radius = 0.032; c.bottom_radius = 0.016; c.height = 0.55; b.mesh = c; b.material_override = _mat(WOOD)
			b.rotation_degrees = Vector3(-90, 0, 0); b.position = Vector3(0, 0, -0.2); h.add_child(b)
		_: _box(h, Vector3(0.05, 0.08, 0.3), Vector3.ZERO, STEEL)
	return h

static func _mat(c: Color) -> StandardMaterial3D:
	NSfx.install_exit_hook()
	var k := c.to_html()
	if _mats.has(k): return _mats[k]
	var m := StandardMaterial3D.new(); m.albedo_color = c; m.roughness = 0.7
	_mats[k] = m
	return m

static func _box(parent: Node3D, size: Vector3, pos: Vector3, c: Color) -> void:
	var mi := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = size
	mi.mesh = b; mi.material_override = _mat(c); mi.position = pos; parent.add_child(mi)

static func _tube(parent: Node3D, r: float, len_m: float, pos: Vector3, c: Color) -> void:
	var mi := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = r; cy.bottom_radius = r; cy.height = len_m
	mi.mesh = cy; mi.material_override = _mat(c); mi.rotation_degrees = Vector3(90, 0, 0); mi.position = pos; parent.add_child(mi)

static func _gltf(path: String, scale: float) -> Node3D:
	var n := Node3D.new()
	if ResourceLoader.exists(path):
		var m: Node3D = (load(path) as PackedScene).instantiate(); m.scale = Vector3.ONE * scale; n.add_child(m)
	return n

## The Kenney blasters point along +Z in the file; the viewmodel looks along -Z.
static func _glb(parent: Node3D, path: String, scale: float, tint: Color) -> void:
	var g := Node3D.new(); g.name = "Body"
	var m: Node3D = (load(path) as PackedScene).instantiate()
	m.scale = Vector3.ONE * scale; m.rotation_degrees = Vector3(0, 180, 0); m.position = Vector3(0, -0.05, -0.05)
	g.add_child(m)
	if tint != Color.WHITE:
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = _mat(tint)
	parent.add_child(g)

static func _stretch(parent: Node3D, k: float) -> void:
	(parent.get_node("Body") as Node3D).scale.z = k
