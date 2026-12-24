class_name V4Visuals
extends RefCounted
## Code-built models of the survival variants (data/v4_props.json, "forge": "v4_*"): the base turret of Turncoat's console and the fortress truck of
## Barricade's Rolling Fortress. Dark neutral metal with amber accents, like the rest of the interface. Origin is the centre of the bounds.
const DARK := Color(0.13, 0.14, 0.16)
const PLATE := Color(0.2, 0.21, 0.24)
const STEEL := Color(0.45, 0.47, 0.5)
const AMBER := Color(0.95, 0.64, 0.23)
const GLASS := Color(0.07, 0.1, 0.13)

static func build(kind: String) -> Node3D:
	match kind:
		"v4_turret": return turret()
		"v4_truck": return truck()
	return Node3D.new()

static func _mat(color: Color, rough := 0.65, metal := 0.0, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = color; m.roughness = rough; m.metallic = metal
	if glow > 0.0: m.emission_enabled = true; m.emission = color; m.emission_energy_multiplier = glow
	return m

static func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, rough := 0.65, metal := 0.0, glow := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = size; mi.mesh = bm; mi.position = pos
	mi.material_override = _mat(color, rough, metal, glow); parent.add_child(mi)
	return mi

static func _cyl(parent: Node3D, pos: Vector3, radius: float, height: float, color: Color, rot := Vector3.ZERO, rough := 0.7, metal := 0.0, glow := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = radius; cm.bottom_radius = radius; cm.height = height; cm.radial_segments = 20
	mi.mesh = cm; mi.position = pos; mi.rotation = rot; mi.material_override = _mat(color, rough, metal, glow); parent.add_child(mi)
	return mi

## A sentry on a base plate: a pivot with two barrels and a red sensor that glows while the turret is armed (the node `Armed`).
static func turret() -> Node3D:
	var n := Node3D.new()
	_box(n, Vector3(0, -0.45, 0), Vector3(0.8, 0.4, 0.8), PLATE, 0.6, 0.5)
	_box(n, Vector3(0, -0.2, 0), Vector3(0.78, 0.04, 0.78), AMBER, 0.5)
	_cyl(n, Vector3(0, 0.0, 0), 0.2, 0.5, DARK, Vector3.ZERO, 0.5, 0.6)
	var head := Node3D.new(); head.name = "Head"; head.position = Vector3(0, 0.38, 0); n.add_child(head)
	_box(head, Vector3(0, 0, 0), Vector3(0.52, 0.34, 0.5), DARK, 0.5, 0.6)
	for x in [-0.12, 0.12]: _cyl(head, Vector3(x, 0.0, -0.5), 0.045, 0.8, STEEL, Vector3(PI * 0.5, 0, 0), 0.35, 0.9)
	var eye := _box(head, Vector3(0, 0.12, -0.26), Vector3(0.2, 0.07, 0.04), Color(0.5, 0.08, 0.06), 0.4, 0.0, 0.0)
	eye.name = "Armed"
	return n

## A flatbed hauler: cab at the front (+Z), an open deck behind it, six wheels, an amber light bar. The deck top is 0.95 m above the ground
## (zombies step up onto it, props stand on it); the Beacon stands at BEACON_AT.
static func truck() -> Node3D:
	var n := Node3D.new()
	var ground := -1.5
	_box(n, Vector3(0, ground + 0.75, -1.25), Vector3(4.0, 0.4, 6.5), PLATE, 0.8, 0.3)               # deck
	_box(n, Vector3(0, ground + 0.96, -1.25), Vector3(3.9, 0.03, 6.4), Color(0.17, 0.18, 0.2), 0.95)   # grip plate
	for x in [-1.98, 1.98]: _box(n, Vector3(x, ground + 0.98, -1.25), Vector3(0.06, 0.03, 6.5), AMBER, 0.5, 0.0, 0.4)
	_box(n, Vector3(0, ground + 0.5, -1.25), Vector3(3.2, 0.3, 6.0), DARK, 0.8, 0.4)                    # chassis below
	_box(n, Vector3(0, ground + 1.4, 3.3), Vector3(3.6, 1.1, 2.4), PLATE, 0.6, 0.4)                     # cab body
	_box(n, Vector3(0, ground + 2.35, 2.9), Vector3(3.4, 0.9, 1.6), PLATE, 0.6, 0.4)                    # upper cab
	_box(n, Vector3(0, ground + 2.4, 3.72), Vector3(3.1, 0.62, 0.06), GLASS, 0.15, 0.3)                 # windscreen
	_box(n, Vector3(0, ground + 2.85, 2.9), Vector3(1.8, 0.14, 0.36), AMBER, 0.4, 0.0, 1.6)             # light bar
	_box(n, Vector3(0, ground + 0.98, 4.55), Vector3(3.7, 0.4, 0.12), DARK, 0.6, 0.6)                   # bumper
	for x in [-1.25, 1.25]: _box(n, Vector3(x, ground + 1.22, 4.52), Vector3(0.5, 0.2, 0.06), Color(1.0, 0.92, 0.7), 0.3, 0.0, 1.4)
	for z in [3.4, -1.1, -3.5]:
		for x in [-2.15, 2.15]:
			_cyl(n, Vector3(x, ground + 0.55, z), 0.55, 0.45, Color(0.06, 0.06, 0.07), Vector3(0, 0, PI * 0.5), 0.9)
			_cyl(n, Vector3(x * 1.03, ground + 0.55, z), 0.26, 0.47, STEEL, Vector3(0, 0, PI * 0.5), 0.35, 0.8)
	_cyl(n, BEACON_AT + Vector3(0, -0.04, 0), 1.0, 0.08, AMBER, Vector3.ZERO, 0.5, 0.0, 0.6)           # the mount of the Beacon
	return n

const BEACON_AT := Vector3(0, -0.55, 1.0)   ## on the deck, relative to the truck centre (V4Truck.BEACON_AT)
