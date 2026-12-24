extends TrailerShot
## B4 (14.5-17.5 s): WIRE IT. DRIVE IT. The Machine Zoo's sofa car (wheels, control seat and the wires between them) drives across the plaza with a
## player in the control seat and a second one on the sofa. Real seat input (W), real wheels. Front three-quarter, low: the camera runs ahead of the car
## and then lets it go by close to the lens, left to right. The machine is turned so that it drives east; it runs for a few seconds before the camera rolls.
const G1 = preload("res://trailer/takes/g1_common.gd")
const LANE_Z := 60.0
const START_X := 38.0
var driver: TrailerPuppet
var rider: TrailerPuppet
var body: Prop
var seat: Prop
var _cam_p := Vector3.ZERO
var _look_p := Vector3.ZERO
var _log_t := -9.0
var _drive := false

func setup() -> void:
	print("[b4] signs hidden ", G1.hide_signs(rig))
	rig.park_local(Vector3(108, 16, 112))
	rig.sun(38.0, -52.0)
	# the Machine Zoo's sofa car, built the same way but with the seat turned to face the way the sofa faces and the wheels set to "reverse"
	# (a setting every wheel has), so that W drives the sofa forward, cushions first
	var b := ZooBuilder.new()
	b.add("body", "furniture_couch", Vector3(0, 0.75, 0), {})
	for sp: Array in [[-1.1, -0.4, "w1"], [1.1, -0.4, "w2"], [-1.1, 0.4, "w3"], [1.1, 0.4, "w4"]]:
		b.add(sp[2], "gadget_wheel", Vector3(sp[0], 0.3, sp[1]), {"cfg": {"reverse": 1.0}})
		b.hinge(sp[2], "body", Vector3(sp[0], 0.3, sp[1]), Vector3.RIGHT)
	b.top_prop("seat", "gadget_controlseat", "body", 0.0, 0.2, {"yaw": 0.0})
	b.weld("seat", "body")
	for w in ["w1", "w2", "w3", "w4"]:
		b.wire("seat", "Y", w, "Drive"); b.wire("seat", "X", w, "Steer"); b.wire("seat", "Brake", w, "Brake")
	var bp := b.build("Sofa car")
	var res := Blueprint.paste(rig.w, bp, 0, Vector3(START_X, 16.02, LANE_Z), PI / 2.0, false)
	for pid: int in res.chips: rig.w.logic.approve_chips(pid)
	body = rig.w.props.get_prop(res.pids[b.tags["body"]])
	seat = rig.w.props.get_prop(res.pids[b.tags["seat"]])
	await rig.wait(1.0)
	driver = rig.puppet(1, seat.global_position, 0.0, 5)
	rider = rig.puppet(2, body.global_position, 0.0, 3)
	print("[b4] driver sits ", G1.seat_puppet(driver, seat, 0), " rider sits ", G1.seat_puppet(rider, body, 2), " car ", body.global_position)
	await rig.wait(0.5)
	_drive = true
	# the car drives for a while before the camera starts: the shot opens with it at speed
	for i in roundi(TrailerRig.FPS * 3.2):
		_pump()
		await rig.get_tree().process_frame
		if i % 30 == 0: print("[b4] sim ", i, " car ", body.global_position, " v ", body.linear_velocity.length())
	_cam_p = Vector3(body.global_position.x + 6.5, 16.9, LANE_Z + 2.4)

func camera() -> void:
	cam = rig.path().pos_fn(func(_u: float, _t: float) -> Vector3: return _cam_p).look_at(func() -> Vector3: return _look_p).lens(46.0, 46.0)
	rig.dof(30.0, 20.0, 0.05)

func _pump() -> void:
	G1.seated_follow(driver, 0)
	G1.seated_follow(rider, 2)
	if _drive: rig.w.logic.arcade._sv_seat_in(driver.info.id, [0.0, 1.0, 0, 0.0, 0.0])

var _x0 := 0.0
var _v := 4.9

func frame(t: float, dt: float) -> void:
	if body == null: return
	_pump()
	var cp := body.global_position
	if not rig.recording:
		_cam_p = Vector3(cp.x + 6.2, 16.9, LANE_Z + 2.5)
		_x0 = cp.x; _v = maxf(body.linear_velocity.length(), 4.0)
	else:
		# the camera runs ahead of the car at the car's speed, then brakes smoothly: the car closes the gap and goes by close to the lens
		var u := clampf((t - 0.3) / 2.0, 0.0, 1.0)
		var xc := _x0 + 6.2 + _v * ((t + 0.5) - 2.0 * (u * u * u - u * u * u * u * 0.5))
		_cam_p = Vector3(xc, 16.9, LANE_Z + lerpf(2.5, 3.0, u))
	_look_p = G1.smooth(_look_p, Vector3(cp.x - 0.3, 17.4, LANE_Z - 0.2), dt, 10.0)
	if rig.recording and t - _log_t >= 0.5:
		_log_t = t; print("[b4] t=%.2f car %s v=%.1f cam %s" % [t, cp, body.linear_velocity.length(), _cam_p])
