class_name WheelRig
extends RefCounted
## Client side wheel animation of one vehicle: finds the wheel nodes in the prop's model by the names in the
## vehicle def, then spins them with the speed and steers the front ones.
var prop: Node3D
var def: Dictionary
var spin := 0.0
var _wheels: Array[Dictionary] = []
var _retry := 0.0
var _speed_s := 0.0
var _steer_s := 0.0
const EASE := 14.0          ## per second
const VISUAL_STEER := 1.3   ## the sim's lock shrinks with speed (0.3 of it at the top): drawn a little stronger the wheels still read as turning
const MAX_VISUAL := 0.62

func _init(p: Node3D, d: Dictionary) -> void:
	prop = p; def = d

var _dust_t := 0.0

func _wheel_dust(speed: float) -> void:
	for w: Dictionary in _wheels:
		if w.front: continue
		var n: Node3D = w.node
		var p := n.global_position - Vector3(0, float(w.r), 0)
		var id := Game.world.voxels.get_block(Vector3i(p.floor()) + Vector3i(0, -1, 0))
		if BlockTable.solid[id] == 0: continue
		Fx.dust(Game.world, p, Color(Registry.block(id).color), 2, 0.5, 1.0 + speed * 0.05, 0.3)

func ready() -> bool: return not _wheels.is_empty()

## speed in m/s (signed), steer in radians (positive = left). `far`: nobody looks closely, so no dust (the wheels still turn and steer: a car that
## drives past at a distance with stiff wheels looks like a toy on a string). The state arrives 15 times a second: the rig eases to it, so the
## front wheels glide into a bend instead of jumping and the spin does not stutter with every packet.
func update(speed: float, steer: float, dt: float, far := false) -> void:
	if _wheels.is_empty():
		_retry -= dt
		if _retry > 0.0: return
		_retry = 1.0
		for w: Dictionary in def.get("wheels", []):
			var n := prop.find_child(w.node, true, false) as Node3D
			if n == null and def.get("wheel_mesh", false): n = _make_wheel(w)
			if n: _wheels.append({"node": n, "rest": n.transform, "front": bool(w.front), "r": float(w.radius)})
		if _wheels.is_empty(): return
		_speed_s = speed; _steer_s = steer * VISUAL_STEER
	var k := minf(1.0, dt * EASE)
	_speed_s += (speed - _speed_s) * k
	_steer_s += (clampf(steer * VISUAL_STEER, -MAX_VISUAL, MAX_VISUAL) - _steer_s) * k
	var r: float = _wheels[0].r
	_dust_t -= dt
	if not far and absf(_speed_s) > 5.0 and _dust_t <= 0.0 and Game.world != null: _dust_t = 0.1; _wheel_dust(absf(_speed_s))
	spin = fmod(spin + _speed_s * dt / maxf(0.05, r), TAU)
	for w: Dictionary in _wheels:
		var n: Node3D = w.node
		if not is_instance_valid(n): _wheels.clear(); return
		var rest: Transform3D = w.rest
		var bs := rest.basis
		if w.front: bs = Basis(Vector3.UP, _steer_s) * bs
		n.transform = Transform3D(bs * Basis(Vector3.RIGHT, spin), rest.origin)

## Steering angle of the front wheels as drawn (radians, positive = left), for tests and pictures.
func drawn_steer() -> float: return _steer_s

## Vehicles made of a plain model (def "wheel_mesh": true) get round wheels of their own: a tyre and a hub, spun by update().
func _make_wheel(w: Dictionary) -> Node3D:
	var n := Node3D.new(); n.name = str(w.node)
	var pos: Array = w.pos
	n.position = Vector3(pos[0], pos[1], pos[2])
	var r := float(w.radius)
	var tyre := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = r; cm.bottom_radius = r; cm.height = r * 0.62; cm.radial_segments = 20
	tyre.mesh = cm; tyre.rotation.z = PI * 0.5
	var tm := StandardMaterial3D.new(); tm.albedo_color = Color(0.08, 0.08, 0.09); tm.roughness = 0.9; tyre.material_override = tm
	var hub := MeshInstance3D.new(); var hm := CylinderMesh.new(); hm.top_radius = r * 0.55; hm.bottom_radius = r * 0.55; hm.height = r * 0.66; hm.radial_segments = 12
	hub.mesh = hm; hub.rotation.z = PI * 0.5
	var mm := StandardMaterial3D.new(); mm.albedo_color = Color(0.85, 0.72, 0.25); mm.metallic = 0.6; mm.roughness = 0.4; hub.material_override = mm
	var spoke := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(r * 0.5, r * 1.7, r * 0.18); spoke.mesh = bm; spoke.material_override = tm
	n.add_child(tyre); n.add_child(hub); n.add_child(spoke)
	prop.shown_parent().add_child(n)   # follows the drawn pose of a body the host shows interpolated
	return n
