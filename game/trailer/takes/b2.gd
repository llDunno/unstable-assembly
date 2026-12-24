extends TrailerShot
## B2 (10.5-12.5 s): "wheels anywhere". A sofa on the plaza with three wheels already on it. One player lowers the fourth wheel onto the corner in the
## physgun beam and welds it (the weld tool, two clicks, the wheel hinges on its axle by itself); a second player drops the control seat onto the
## cushions and welds that too. Low close-up at wheel height, a slow push in. The sofa car is the Machine Zoo's, pasted whole and then taken apart again
## by one wheel and the seat; its wires are not needed for this shot.
const G1 = preload("res://trailer/takes/g1_common.gd")
const O := Vector3(60.0, 16.02, 72.0)
var gunner: TrailerPuppet
var helper: TrailerPuppet
var sofa: Prop
var wheel: Prop
var seat: Prop
var placed := {}
var _w_target := Vector3.ZERO
var _s_target := Vector3.ZERO
var _w_state := 0
var _s_state := 0
var _wheel_xf: Vector3
var _log_t := -9.0

func setup() -> void:
	print("[b2] signs hidden ", G1.hide_signs(rig))
	rig.park_local(Vector3(108, 16, 112))
	rig.sun(36.0, -52.0)
	placed = ZooCheck.place(rig.w, "sofa_car", O)
	await rig.wait(1.0)
	sofa = rig.w.props.get_prop(placed.pids.body)
	var w4: Prop = rig.w.props.get_prop(placed.pids.w4)
	_wheel_xf = w4.global_position
	rig.w.props.remove(placed.pids.w4)
	var seat_old: Prop = rig.w.props.get_prop(placed.pids.seat)
	var seat_pos := seat_old.global_position
	rig.w.props.remove(placed.pids.seat)
	gunner = rig.puppet(1, O + Vector3(3.6, 0.0, -2.4), PI * 0.75, 5)
	helper = rig.puppet(2, O + Vector3(-3.9, 0.0, 1.5), -1.3, 3)
	wheel = rig.w.props.spawn("gadget_wheel", Transform3D(Basis(), _wheel_xf + Vector3(0.0, 1.25, 0.0)), 0, false)
	seat = rig.w.props.spawn("gadget_controlseat", Transform3D(Basis(Vector3.UP, PI), seat_pos + Vector3(0.0, 1.2, 0.0)), 0, false)
	wheel.gravity_scale = 0.0; seat.gravity_scale = 0.0
	_w_target = wheel.global_position; _s_target = seat.global_position
	var e := gunner.eye()
	gunner.grab(wheel, (_w_target - e).normalized(), e.distance_to(_w_target))
	e = helper.eye()
	helper.grab(seat, (_s_target - e).normalized(), e.distance_to(_s_target))
	await rig.wait(1.0)
	print("[b2] sofa ", sofa.global_position, " wheel at ", wheel.global_position, " held ", gunner.is_holding(), " seat ", seat.global_position, " held ", helper.is_holding())

func camera() -> void:
	cam = rig.path().dolly(Vector3(O.x + 2.6, 16.7, O.z + 4.4), Vector3(O.x + 2.1, 16.7, O.z + 3.4)).look_path(Vector3(O.x + 0.7, 17.2, O.z + 0.1), Vector3(O.x + 0.5, 17.3, O.z + 0.0)).lens(60.0, 52.0)
	rig.dof(7.0, 8.0, 0.08)

func frame(t: float, _dt: float) -> void:
	if not rig.recording or wheel == null: return
	# the wheel comes down onto its corner between t = -0.5 and 0.6, is welded at 0.8 (two clicks), the beam lets go at 1.0
	if _w_state < 2:
		var k := CamPath.shape((t + 0.5) / 1.1, CamPath.SMOOTH)
		G1.hold_to(gunner, _wheel_xf + Vector3(0.0, lerpf(1.25, 0.04, k), 0.0))
		wheel.angular_velocity = Vector3.ZERO
	if _w_state == 0 and t >= 0.62:
		_w_state = 1
		gunner.release()
		wheel.gravity_scale = 1.0
	if _w_state == 1 and t >= 0.85:
		_w_state = 2
		var ok := G1.weld(rig, gunner, wheel, wheel.global_position, sofa, _wheel_xf + Vector3(-0.15, 0.2, 0.0))
		print("[b2] weld wheel ", ok, " at ", wheel.global_position)
	# the seat is let go over the cushions at 0.9 and welded at 1.65
	if _s_state == 0:
		G1.hold_to(helper, _s_target)
		seat.angular_velocity = Vector3.ZERO
		if t >= 0.95:
			_s_state = 1
			helper.release()
			seat.gravity_scale = 1.0
	if _s_state == 1 and t >= 1.65:
		_s_state = 2
		var ok2 := G1.weld(rig, helper, seat, seat.global_position, sofa, sofa.global_position + Vector3(0.0, 0.3, 0.0))
		print("[b2] weld seat ", ok2, " at ", seat.global_position)
	if t - _log_t >= 0.25:
		_log_t = t; print("[b2] t=%.2f wheel %s seat %s" % [t, wheel.global_position, seat.global_position])
