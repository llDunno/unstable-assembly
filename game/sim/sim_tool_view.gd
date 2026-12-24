class_name SimToolView
extends Node3D
## First-person model of the bucket and the fire starter, a child of the camera. The bucket tips forward while it
## pours; the fire starter holds a small flame with a warm light.
const REST := Vector3(0.26, -0.27, -0.5)
var pouring := false
var _root := Node3D.new()
var _tilt := 0.0
var _kick := 0.0
var _t := 0.0
var _flame: Node3D
var _light: OmniLight3D

func build(tool: String) -> void:
	name = "SimToolView"
	position = REST
	add_child(_root)
	if tool == "bucket": _bucket()
	else: _starter()

func use() -> void: _kick = 1.0

func _mat(color: Color, metal := 0.0, rough := 0.6, emit := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color; m.metallic = metal; m.roughness = rough
	m.no_depth_test = false
	if emit > 0.0: m.emission_enabled = true; m.emission = color; m.emission_energy_multiplier = emit
	return m

func _part(mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh; mi.material_override = mat; mi.position = pos; mi.rotation_degrees = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(mi)
	return mi

func _bucket() -> void:
	var wood := _mat(Color(0.52, 0.34, 0.18), 0.0, 0.8)
	var band := _mat(Color(0.55, 0.58, 0.62), 0.9, 0.35)
	var body := CylinderMesh.new(); body.top_radius = 0.105; body.bottom_radius = 0.082; body.height = 0.2; body.radial_segments = 20
	_part(body, wood)
	for y in [-0.07, 0.07]:
		var ring := CylinderMesh.new(); ring.top_radius = 0.1075 if y > 0.0 else 0.0945; ring.bottom_radius = ring.top_radius; ring.height = 0.022; ring.radial_segments = 20
		_part(ring, band, Vector3(0, y, 0))
	var water := CylinderMesh.new(); water.top_radius = 0.098; water.bottom_radius = 0.098; water.height = 0.012; water.radial_segments = 20
	_part(water, _mat(Color(0.25, 0.62, 0.95), 0.0, 0.1, 0.45), Vector3(0, 0.082, 0))
	var handle := TorusMesh.new(); handle.inner_radius = 0.1; handle.outer_radius = 0.108; handle.rings = 20; handle.ring_segments = 6
	_part(handle, band, Vector3(0, 0.1, 0), Vector3(90, 0, 90))
	_root.rotation_degrees = Vector3(8, -18, 0)

func _starter() -> void:
	var steel := _mat(Color(0.7, 0.72, 0.76), 0.9, 0.3)
	var dark := _mat(Color(0.12, 0.12, 0.14), 0.6, 0.5)
	var body := BoxMesh.new(); body.size = Vector3(0.05, 0.13, 0.026)
	_part(body, steel)
	var cap := BoxMesh.new(); cap.size = Vector3(0.052, 0.035, 0.028)
	_part(cap, dark, Vector3(0, 0.08, 0))
	_flame = Node3D.new(); _flame.position = Vector3(0, 0.125, 0); _root.add_child(_flame)
	var core := SphereMesh.new(); core.radius = 0.016; core.height = 0.065; core.radial_segments = 10; core.rings = 6
	var fm := _mat(Color(1.0, 0.7, 0.2), 0.0, 0.5, 4.0)
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mi := MeshInstance3D.new(); mi.mesh = core; mi.material_override = fm; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flame.add_child(mi)
	_light = OmniLight3D.new(); _light.light_color = Color(1.0, 0.6, 0.25); _light.omni_range = 3.5; _light.light_energy = 0.9; _light.shadow_enabled = false
	_flame.add_child(_light)
	_root.rotation_degrees = Vector3(12, -20, 8)

func _process(dt: float) -> void:
	_t += dt
	_kick = move_toward(_kick, 0.0, dt * 4.0)
	_tilt = move_toward(_tilt, 1.0 if pouring else 0.0, dt * 5.0)
	position = REST + Vector3(0, sin(_t * 1.7) * 0.004 * Comfort.bob(), 0) + Vector3(0, 0, _kick * 0.03)
	rotation_degrees.x = -_tilt * 48.0 - _kick * 6.0
	rotation_degrees.z = -_tilt * 8.0
	if is_instance_valid(_flame):
		_flame.scale = Vector3(1.0 + sin(_t * 31.0) * 0.1, 1.0 + sin(_t * 23.0 + 1.0) * 0.22 + _kick * 0.3, 1.0)
		_light.light_energy = (0.8 + sin(_t * 19.0) * 0.15) if Quality.level() >= 1 else 0.0   # Low: no light
