class_name HeadlightView
extends Node
## Client part of the headlights and brake lights (docs/DEPTH.md item 250). Every vehicle that has a driver or lights on gets small
## lamp meshes on its front and rear (glowing when on); the nearest lit vehicles get real spotlights from a pool (2 per vehicle,
## 1 / 2 / 4 vehicles by graphics quality), the rest only glow. A brake light shines red when the vehicle slows down under its
## driver or stands with one in it, dim red when the headlights are on. Nothing here is sent over the network.
const LOOK := 0.1
const RANGE := 26.0
const BRAKE_DECEL := 2.0
const SPOT_VEHICLES := [1, 2, 4]

var world: World
var lights: Headlights
var _rigs := {}           ## pid -> Rig
var _spots: Array[SpotLight3D] = []
var _t := 0.0
var _head_off: StandardMaterial3D
var _head_on: StandardMaterial3D

class Rig extends RefCounted:
	var node: Node3D
	var heads: Array[MeshInstance3D] = []
	var tails: Array[MeshInstance3D] = []
	var tail_mat: StandardMaterial3D
	var last_pos := Vector3.ZERO
	var fwd_speed := 0.0
	var braking := false
	var seen := false

func _ready() -> void:
	_head_off = _lamp_material(Color(0.85, 0.85, 0.8), Color(0, 0, 0), 0.0)
	_head_on = _lamp_material(Color(1.0, 0.97, 0.85), Color(1.0, 0.94, 0.7), 5.0)
	set_process(true)

static func _lamp_material(albedo: Color, glow: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.emission_enabled = energy > 0.0
	m.emission = glow; m.emission_energy_multiplier = energy
	m.roughness = 0.2
	return m

func is_braking(pid: int) -> bool:
	return _rigs.has(pid) and (_rigs[pid] as Rig).braking

func _process(dt: float) -> void:
	_t += dt
	if _t >= LOOK:
		_look(_t); _t = 0.0
	_spot_update()

## Every LOOK seconds: which vehicles need lamps, how each moves, whether it brakes.
func _look(dt: float) -> void:
	for pid: int in _rigs: (_rigs[pid] as Rig).seen = false
	for prop: Prop in world.props.props.values():
		if not is_instance_valid(prop) or not prop.def.get("vehicle", false) or not prop.is_inside_tree(): continue
		var driven := world.vehicles.driver_of(prop) != 0
		var lit := lights.is_on(prop.pid)
		var rig: Rig = _rigs.get(prop.pid)
		if rig == null:
			if not driven and not lit: continue
			rig = _make_rig(prop); _rigs[prop.pid] = rig
		rig.seen = true
		var along := prop.global_basis * Vector3.BACK   # +Z is the front of a vehicle
		var v := (prop.global_position - rig.last_pos) / maxf(dt, 0.001)
		rig.last_pos = prop.global_position
		var sp := v.dot(along)
		var decel := (rig.fwd_speed - sp) / maxf(dt, 0.001)
		rig.braking = driven and ((rig.fwd_speed > 1.0 and decel > BRAKE_DECEL) or absf(sp) < 0.4)
		rig.fwd_speed = sp
		var glow := 3.5 if rig.braking else (0.9 if lit else 0.0)
		rig.tail_mat.emission_enabled = glow > 0.0
		rig.tail_mat.emission_energy_multiplier = glow
		for h in rig.heads: h.material_override = _head_on if lit else _head_off
	for pid: int in _rigs.keys():
		var rig: Rig = _rigs[pid]
		if not rig.seen or not is_instance_valid(rig.node):
			if is_instance_valid(rig.node): rig.node.queue_free()
			_rigs.erase(pid)

func _make_rig(prop: Prop) -> Rig:
	var r := Rig.new()
	r.node = Node3D.new(); r.node.name = "Lamps"
	prop.shown_parent().add_child(r.node)   # on the drawn pose (listen host)
	var l := Headlights.lamps(prop.def_id)
	var sph := SphereMesh.new(); sph.radius = 0.1; sph.height = 0.14; sph.radial_segments = 10; sph.rings = 5
	r.tail_mat = _lamp_material(Color(0.45, 0.04, 0.04), Color(1.0, 0.08, 0.05), 0.0)
	for at: Vector3 in l.head:
		var m := MeshInstance3D.new(); m.mesh = sph; m.position = at; m.material_override = _head_off
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.node.add_child(m); r.heads.append(m)
	var bm := BoxMesh.new(); bm.size = Vector3(0.24, 0.1, 0.05)
	for at: Vector3 in l.tail:
		var m := MeshInstance3D.new(); m.mesh = bm; m.position = at; m.material_override = r.tail_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.node.add_child(m); r.tails.append(m)
	r.last_pos = prop.global_position
	return r

# --- spotlights ---------------------------------------------------------------------------------------------

func _spot_update() -> void:
	var cam := world.players.camera()
	var want: int = SPOT_VEHICLES[Quality.level()] * 2
	var lit: Array[Prop] = []
	for pid: int in lights.on:
		var p: Prop = world.props.get_prop(pid)
		if p != null and is_instance_valid(p) and p.is_inside_tree(): lit.append(p)
	if cam != null: lit.sort_custom(func(a: Prop, b: Prop) -> bool: return a.global_position.distance_squared_to(cam.global_position) < b.global_position.distance_squared_to(cam.global_position))
	var n := 0
	for p: Prop in lit:
		if n + 2 > want: break
		var l := Headlights.lamps(p.def_id)
		for at: Vector3 in l.head:
			var s := _spot(n); n += 1
			var from := p.to_global(at)
			var dir := (p.global_basis * Vector3(0.0, -0.09, 1.0)).normalized()
			s.visible = true
			s.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), from + dir * 0.1)
			if n >= want: break
	for i in range(n, _spots.size()): _spots[i].visible = false

func _spot(i: int) -> SpotLight3D:
	while _spots.size() <= i:
		var s := SpotLight3D.new()
		s.top_level = true
		s.spot_range = RANGE; s.spot_angle = 34.0; s.spot_attenuation = 0.9; s.spot_angle_attenuation = 1.3
		s.light_energy = 5.0; s.light_color = Color(1.0, 0.95, 0.82)
		s.shadow_enabled = false; s.visible = false
		add_child(s)
		_spots.append(s)
	return _spots[i]
