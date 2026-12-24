extends TrailerShot
## A2 (2-4 s): reverse angle of A1. The red car, thrown from the beam, arcs left to right across the plaza and crashes into a staged pile of
## crates, barrels and pumpkins; a second player runs clear. Wide, 70 degree lens at car height, tracking sideways. The car is held and released
## by the real physgun calls exactly as in A1; the throw velocity is staged. Release happens during the settle frames so the car is already in flight.
const G1 = preload("res://trailer/takes/g1_common.gd")
const FEET := Vector3(31, 16, 70)
const HOLD_AT := Vector3(31.8, 21.0, 64.0)
const PILE_AT := Vector3(60.0, 16.0, 66.2)
const LEAD := 0.2                 ## seconds of flight before the first recorded frame
var player: TrailerPuppet
var runner: TrailerPuppet
var car: Prop
var pile: Array[Prop] = []
var _n := 0
var _let_go := false
var _cam_p := Vector3(30, 21.2, 88)
var _look_p := Vector3(46, 19, 63)
var _log_t := -9.0
var _ran := false

func setup() -> void:
	print("[a2] signs hidden ", G1.hide_signs(rig))
	rig.park_local(Vector3(108, 16, 112))
	rig.sun(44.0, -28.0)
	player = rig.puppet(1, FEET, 0.0, 5)
	var eye := player.eye()
	var dir0 := (HOLD_AT - eye).normalized(); var dist := eye.distance_to(HOLD_AT)
	car = rig.prop_near("vehicle_car_hatchback", Vector3(76.5, 19.0, 75.5))
	car.global_transform = Transform3D(Basis(Vector3.UP, 0.6), HOLD_AT + Vector3(2.0, -1.0, 2.0))
	car.linear_velocity = Vector3.ZERO; car.angular_velocity = Vector3.ZERO
	player.grab(car, dir0, dist)
	pile = G1.pile(rig, PILE_AT)
	G1.lighten(pile, 0.5)
	runner = rig.puppet(2, Vector3(53.0, 16.0, 76.0), 0.0, 3)
	runner.face(Vector3(53.0, 16.0, 76.0) + Vector3(10.0, 0.0, 0.0))
	await rig.wait(3.0)
	print("[a2] held ", player.is_holding(), " car ", car.global_position)

func camera() -> void:
	cam = rig.path().pos_fn(func(_u: float, _t: float) -> Vector3: return _cam_p).look_at(func() -> Vector3: return _look_p).lens(62.0, 52.0)
	rig.dof(40.0, 40.0, 0.06)

func frame(t: float, dt: float) -> void:
	if car == null: return
	if not rig.recording:
		_n += 1
		if _n == 90 - roundi(LEAD * 60.0) and not _let_go:
			_let_go = true
			player.release(Vector3(12.5, 10.5, -1.0))
	if not _let_go:
		car.angular_velocity = Vector3(0.0, 0.55, 0.0)
		player.aim_hold((HOLD_AT - player.eye()).normalized().slerp(Vector3(0.93, 0.3, -0.2).normalized(), 0.8), 6.0)
	var cp := car.global_position
	_cam_p = G1.smooth(_cam_p, Vector3(minf(cp.x + 2.0, 52.0), 21.2, 88.0), dt, 4.0)
	_look_p = G1.smooth(_look_p, Vector3(cp.x + 2.0, maxf(cp.y, 18.0), cp.z), dt, 7.0)
	if rig.recording and t - _log_t >= 0.25:
		_log_t = t; print("[a2] t=%.2f car %s v=%s" % [t, car.global_position, car.linear_velocity])
	if rig.recording and t > 0.55 and not _ran:
		_ran = true
		runner.walk([Vector3(72.0, 16.0, 76.0)], 5.6)
