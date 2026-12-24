class_name VehicleSim
extends RefCounted
## Server side arcade car model for one vehicle prop: raycast suspension, grip, drive, brakes, handbrake,
## yaw assist, motorbike balance and flip recovery. Vehicles face +Z in body space (the model orientation);
## steer > 0 turns left. Call step() once per physics frame. No networking in here.
const UP := Vector3.UP
const LAT_GAIN := 0.7
const YAW_GAIN := 7.0
const YAW_MAX_ACCEL := 14.0   ## rad/s^2 cap of the yaw assist
const BRAKE_ACCEL := 14.0     ## m/s^2 when throttle opposes motion

var body: RigidBody3D
var def: Dictionary
var wheels: Array[Dictionary] = []
var driver := 0               ## peer id, 0 = parked
var throttle := 0.0
var steer := 0.0
var handbrake := false
var input_age := 0.0
var speed := 0.0              ## signed speed along the body's forward axis
var steer_angle := 0.0        ## radians, smoothed, for wheels and yaw assist
var skid := false
var grounded := 0
var flip_time := 0.0
var flip_cooldown := 0.0
var _mass := 1000.0
var _power := 12000.0
var _top := 25.0
var _max_steer := 0.5
var _balance := 0.0
var _wheelbase := 2.5
var _inertia_y := 1000.0
var _inertia_roll := 600.0
var _gravity := 9.8
var _mask := Layers.WORLD | Layers.PROPS

func _init(b: RigidBody3D, d: Dictionary) -> void:
	body = b; def = d
	_mass = float(d.get("mass", 1000.0))
	_power = float(d.get("power", 12000.0))
	_top = float(d.get("top_speed", 25.0))
	_max_steer = float(d.get("max_steer", 0.5))
	_balance = float(d.get("balance", 0.0))
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	var size := Vector3(d.size[0], d.size[1], d.size[2])
	_inertia_y = _mass * (size.x * size.x + size.z * size.z) / 12.0
	_inertia_roll = _mass * (size.x * size.x + size.y * size.y) / 12.0
	var zf := -INF; var zb := INF; var axle := 0.0
	for w: Dictionary in d.wheels:
		var pos := Vector3(w.pos[0], w.pos[1], w.pos[2])
		var r := float(w.radius)
		wheels.append({"pos": pos, "radius": r, "front": bool(w.front), "drive": bool(w.get("drive", true)),
			"top": r * 0.6, "len": r * 0.6 + r + r * 0.4, "contact": false})
		zf = maxf(zf, pos.z); zb = minf(zb, pos.z); axle += pos.y
	_wheelbase = maxf(0.5, zf - zb)
	axle /= maxi(1, wheels.size())
	body.mass = _mass
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = Vector3(0, axle + 0.1, 0)
	body.linear_damp = 0.03
	body.angular_damp = 0.6

func set_input(t: float, s: float, brake: bool) -> void:
	throttle = clampf(t, -1.0, 1.0); steer = clampf(s, -1.0, 1.0); handbrake = brake; input_age = 0.0

func upright() -> float: return body.global_transform.basis.y.dot(UP)

func step(dt: float, space: PhysicsDirectSpaceState3D) -> void:
	if body.freeze: return
	var xf := body.global_transform
	var up := xf.basis.y
	var fwd := xf.basis.z
	var left := xf.basis.x
	var lv := body.linear_velocity
	var av := body.angular_velocity
	var com := xf * body.center_of_mass
	speed = lv.dot(fwd)
	flip_cooldown = maxf(0.0, flip_cooldown - dt)
	var n_w := maxf(1.0, float(wheels.size()))
	var m_w := _mass / n_w
	var r0: float = wheels[0].radius
	var k: float = m_w * _gravity / (r0 * 0.4)
	var c: float = 2.0 * 0.45 * sqrt(k * m_w)
	var n_drive := 0.0
	for w: Dictionary in wheels: if w.drive: n_drive += 1.0
	var steer_eff := _max_steer * lerpf(1.0, 0.3, clampf(absf(speed) / _top, 0.0, 1.0))
	steer_angle += (steer * steer_eff - steer_angle) * minf(1.0, dt * 9.0)
	grounded = 0; skid = false
	var excl: Array[RID] = [body.get_rid()]
	for w: Dictionary in wheels:
		w.contact = false
		var origin: Vector3 = xf * (w.pos + Vector3(0, w.top, 0))
		var q := PhysicsRayQueryParameters3D.create(origin, origin - up * w.len, _mask, excl)
		var hit := space.intersect_ray(q)
		if hit.is_empty(): continue
		w.contact = true; grounded += 1
		var hp: Vector3 = hit.position
		var n: Vector3 = hit.normal
		var v_pt := lv + av.cross(hp - com)
		var x: float = w.len - origin.distance_to(hp)
		var f_s := clampf(k * x - c * v_pt.dot(up), 0.0, _mass * _gravity * 2.5)
		body.apply_force(up * f_s, hp - body.global_position)
		# traction forces, applied slightly above the contact point so they do not pitch the body much
		var fw := (fwd - n * fwd.dot(n)).normalized()
		var lat := (left - n * left.dot(n)).normalized()
		var v_lat := v_pt.dot(lat)
		var v_long := v_pt.dot(fw)
		var rear_locked: bool = handbrake and not w.front
		var grip := 1.25 if w.front else 1.15
		if rear_locked: grip = 0.4
		var f_lat := clampf(-v_lat * m_w * LAT_GAIN / dt, -grip * f_s, grip * f_s)
		if absf(v_lat) > 3.0 or (rear_locked and absf(speed) > 4.0): skid = true
		var f_long := -v_long * m_w * 0.5     # rolling and engine drag
		if rear_locked:
			f_long = -v_long * m_w * 0.8 / dt
		elif driver != 0 and absf(throttle) > 0.01:
			var sgn := signf(throttle)
			if speed * sgn < -1.0:
				f_long = -signf(speed) * BRAKE_ACCEL * m_w * absf(throttle)
			elif w.drive:
				var limit := _top if sgn > 0.0 else _top * 0.4
				var fade := clampf(1.0 - speed * sgn / limit, 0.0, 1.0)
				f_long += sgn * absf(throttle) * _power / maxf(1.0, n_drive) * fade
		elif driver == 0:
			f_long = -v_long * m_w * 0.5 / dt
		f_long = clampf(f_long, -1.3 * f_s, 1.3 * f_s)
		body.apply_force(fw * f_long + lat * f_lat, hp + up * w.radius - body.global_position)
	if grounded > 0:
		var need := 2 if wheels.size() > 2 else 1
		if grounded >= need:
			var target := speed * tan(steer_angle) / _wheelbase * (1.35 if handbrake else 1.0)
			var tq := clampf((target - av.dot(up)) * YAW_GAIN * _inertia_y, -YAW_MAX_ACCEL * _inertia_y, YAW_MAX_ACCEL * _inertia_y)
			body.apply_torque(up * tq)
		if _balance > 0.0:
			var tq := (-left.y * 45.0 - av.dot(fwd) * 9.0) * _inertia_roll * _balance
			body.apply_torque(fwd * tq)
		body.apply_central_force(-up * absf(speed) * _mass * 0.03)
	if lv.length() > _top * 1.6: body.linear_velocity = lv.normalized() * _top * 1.6
	if upright() < 0.35 and grounded == 0: flip_time += dt
	else: flip_time = 0.0
	if flip_time > 2.5: recover()

## Put the vehicle back on its wheels where it is, keeping its heading.
func recover() -> void:
	var xf := body.global_transform
	var f := Vector3(xf.basis.z.x, 0, xf.basis.z.z)
	if f.length() < 0.2: f = Vector3(xf.basis.x.x, 0, xf.basis.x.z).rotated(UP, -PI / 2.0)
	var yaw := atan2(f.x, f.z)
	body.linear_velocity = Vector3.ZERO; body.angular_velocity = Vector3.ZERO
	body.global_transform = Transform3D(Basis(UP, yaw), xf.origin + UP * 0.9)
	flip_time = 0.0; flip_cooldown = 1.0
