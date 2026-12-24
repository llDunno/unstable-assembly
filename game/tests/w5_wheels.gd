extends Node
## Wave 5, item 1 and item 62: the wheels of every vehicle turn with the speed and the front wheels steer, for a driver, for somebody else's
## vehicle seen from far away at Low quality; the driver's camera follows a bend smoothly.
## ./gd run -- --host --map=void --port=34264 --no-ui --no-save --test=res://tests/w5_wheels.gd
## Pictures (a bend seen from outside, a contact sheet): ./gd shot 90 --resolution 1280x720 -- --no-vsync --host --map=void --port=34264 --no-save --no-ui --test=res://tests/w5_wheels.gd --shots=<abs dir> [--only=vehicle_car_sedan]
const T := preload("res://tests/b_util.gd")
var w: World
var me: PlayerInfo
var other: PlayerInfo
var shots := ""
var cam: Camera3D

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready() -> void:
	get_tree().create_timer(170.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "w5_wheels"))
	await get_tree().process_frame
	w = Game.world
	shots = str(Config.args.get("shots", ""))
	T.add_floor(w)
	if shots != "": _ground()
	me = Game.players[1]
	other = PlayerInfo.new(); other.id = 3001; other.name = "Rider"; other.ready = true; other.alive = true
	Game.players[other.id] = other
	var ids: Array = []
	for id: String in Registry.props: if Registry.props[id].get("vehicle", false): ids.append(id)
	ids.sort()
	if Config.args.has("only"): ids = [str(Config.args.only)]
	for id: String in ids: await _one(id)
	if shots == "":
		await _far_and_low()
		await _camera()
	T.finish(get_tree(), "w5_wheels")

func _ground() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(400, 400)
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.42, 0.5, 0.38); m.roughness = 1.0
	pm.material = m; mi.mesh = pm
	w.add_child(mi)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, 35, 0); sun.shadow_enabled = true; w.add_child(sun)
	var we := WorldEnvironment.new(); var e := Environment.new()
	e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.62, 0.78, 0.95)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.8, 0.85, 0.95); e.ambient_light_energy = 0.7
	we.environment = e; w.add_child(we)
	cam = Camera3D.new(); cam.fov = 55.0; w.add_child(cam); cam.current = true

## Yaw of the wheel node's axle against its rest pose, spin that does not change it.
func _yaw_of(n: Node3D, rest: Transform3D) -> float:
	var a := rest.basis * Vector3.RIGHT; var b := n.transform.basis * Vector3.RIGHT
	return -Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z))   # about +Y: positive turns +Z towards +X, which is left

func _spawn(id: String, at: Vector3) -> Prop:
	var d := Registry.prop(id)
	var car := w.props.spawn(id, Transform3D(Basis(), at + Vector3(0, float(d.wheels[0].radius) - float(d.wheels[0].pos[1]) + 0.1, 0)), 1)
	await wait(0.7)
	return car

func _drive(car: Prop, who: PlayerInfo, t: float, s: float, secs: float, per_frame := Callable()) -> void:
	var left := secs
	while left > 0.0:
		w.vehicles._sv_input(who.id, [t, s, 0])
		await get_tree().process_frame
		left -= get_process_delta_time()
		if per_frame.is_valid(): per_frame.call()

func _one(id: String) -> void:
	var at := Vector3(0, 0, 0)
	var car := await _spawn(id, at)
	T.player(1, car.global_position + Vector3(3, 0.1, 0))
	T.ok(w.vehicles.enter(me, car) and me.vehicle == car.pid, "%s: the driver gets in" % id)
	await wait(0.3)
	var view: Dictionary = {}
	await _drive(car, me, 1.0, 0.0, 1.6)
	view = w.vehicles._views.get(car.pid, {})
	var rig: WheelRig = view.get("rig")
	T.ok(rig != null and rig.ready(), "%s: the wheels are found in the model" % id)
	if rig == null or not rig.ready(): w.vehicles.exit(me); w.props.remove(car.pid); return
	var d := Registry.prop(id)
	var n_front := 0
	for wd: Dictionary in d.wheels: if wd.front: n_front += 1
	var acc := [0.0, rig.spin]
	await _drive(car, me, 1.0, 0.0, 0.5, func() -> void:
		acc[0] += wrapf(rig.spin - acc[1], -PI, PI); acc[1] = rig.spin)
	var turned: float = absf(acc[0])
	T.ok(w.vehicles.sim_of(car).speed > 3.0 and turned > 0.4, "%s: the wheels turn with the speed (%.1f m/s, %.2f rad in half a second)" % [id, w.vehicles.sim_of(car).speed, turned])
	var front_ok := true; var rear_ok := true; var left_yaw := 0.0
	await _drive(car, me, 0.6, 1.0, 1.0)
	for wh: Dictionary in rig._wheels:
		var yw := _yaw_of(wh.node, wh.rest)
		if wh.front: left_yaw = yw; front_ok = front_ok and yw > 0.08
		else: rear_ok = rear_ok and absf(yw) < 0.01
	T.ok(front_ok and n_front > 0, "%s: the front wheels steer left (%.2f rad drawn, %d front wheels)" % [id, left_yaw, n_front])
	T.ok(rear_ok, "%s: the rear wheels stay straight" % id)
	await _drive(car, me, 0.6, -1.0, 1.4)
	var right_ok := true; var right_yaw := 0.0
	for wh: Dictionary in rig._wheels:
		if wh.front: right_yaw = _yaw_of(wh.node, wh.rest); right_ok = right_ok and right_yaw < -0.08
	T.ok(right_ok, "%s: and right (%.2f rad)" % [id, right_yaw])
	w.vehicles.exit(me)
	await wait(0.3)
	w.props.remove(car.pid)

## Somebody else drives a car 150 m away and the graphics are Low: the wheels still turn and steer.
func _far_and_low() -> void:
	var id := "vehicle_car_hatchback"
	Config.set_setting("quality", 0)
	var car := await _spawn(id, Vector3(0, 0, 0))
	T.player(other.id, car.global_position + Vector3(3, 0.1, 0))
	T.ok(w.vehicles.enter(other, car) and other.vehicle == car.pid, "far: another player gets in")
	T.player(1, Vector3(150, 1, 0)); w.players.teleport(me, Transform3D(Basis(), Vector3(150, 1, 0)))
	await wait(0.4)
	await _drive(car, other, 1.0, 0.0, 1.4)
	var rig: WheelRig = w.vehicles._views.get(car.pid, {}).get("rig")
	T.ok(rig != null and rig.ready() and Quality.level() == 0, "far: a rig exists at Low quality")
	var acc := [0.0, rig.spin]
	await _drive(car, other, 0.7, 1.0, 1.0, func() -> void:
		acc[0] += wrapf(rig.spin - acc[1], -PI, PI); acc[1] = rig.spin)
	var dist := car.global_position.distance_to(w.players.camera().global_position) if w.players.camera() != null else -1.0
	var moved: float = absf(acc[0])
	var steer := 0.0
	for wh: Dictionary in rig._wheels: if wh.front: steer = _yaw_of(wh.node, wh.rest)
	T.ok(dist > FAR() and (moved > 0.1 or w.vehicles.sim_of(car).speed > 3.0) and steer > 0.08, "far: %.0f m away the wheels still turn and steer (steer %.2f rad, speed %.1f)" % [dist, steer, w.vehicles.sim_of(car).speed])
	w.vehicles.exit(other)
	await wait(0.3)
	w.props.remove(car.pid)
	Config.set_setting("quality", 2)

func FAR() -> float: return VehicleManager.FAR_WHEELS

## The driver's camera: through an S bend with the mouse still, the view follows the car, never jumps, and a mouse movement is obeyed.
func _camera() -> void:
	var id := "vehicle_car_sedan"
	var car := await _spawn(id, Vector3(0, 0, 0))
	var lc: LocalController = w.players.local
	T.player(1, car.global_position + Vector3(3, 0.1, 0))
	w.players.teleport(me, Transform3D(Basis(), car.global_position + Vector3(3, 0.1, 0)))
	await wait(0.3)
	T.ok(w.vehicles.enter(me, car), "camera: the driver gets in")
	await wait(0.5)
	lc.bot = {}
	var gap_max := [0.0]   # (a lambda gets its own copy of a plain number)
	var rec := func() -> void: gap_max[0] = maxf(gap_max[0], absf(wrapf(lc._seat_yaw - lc.yaw, -PI, PI)))
	var yaw0 := lc._seat_yaw
	await _drive(car, me, 1.0, 0.0, 2.0, rec)
	await _drive(car, me, 0.5, 1.0, 3.0, rec)
	await _drive(car, me, 0.5, 0.0, 2.5, rec)
	var turned := absf(wrapf(lc._seat_yaw - yaw0, -PI, PI))
	var gap := absf(wrapf(lc._seat_yaw - lc.yaw, -PI, PI))
	T.ok(turned > 0.8, "camera: the car turned %.2f rad in the bend" % turned)
	T.ok(gap < 0.35, "camera: the view follows it round (%.2f rad behind at the end, %.2f at the worst)" % [gap, gap_max[0]])
	_cam_unit()
	# the mouse wins: look 90 degrees to the side while driving straight, and the view stays there for the hold time
	lc.yaw = wrapf(lc._seat_yaw + PI * 0.5, -PI, PI)
	var turned_to := lc.yaw
	await _drive(car, me, 0.6, 0.0, 0.5)
	T.ok(absf(wrapf(lc.yaw - turned_to, -PI, PI)) < 0.01, "camera: a driver who looks to the side is left alone (%.3f rad drift)" % absf(wrapf(lc.yaw - turned_to, -PI, PI)))
	await _drive(car, me, 0.6, 0.0, 2.5)
	T.ok(absf(wrapf(lc._seat_yaw - lc.yaw, -PI, PI)) < 0.35, "camera: and when the mouse is still again the view comes back behind the car (%.2f rad off)" % absf(wrapf(lc._seat_yaw - lc.yaw, -PI, PI)))
	w.vehicles.exit(me)
	await wait(0.3)
	w.props.remove(car.pid)

## VehicleCam on its own with a made-up car that bends (yaw rate 0.9 rad/s for 3 s, then straight), at 30, 60 and 144 frames a second:
## the view's turn rate and its change stay small, so there is no jump and no jerk at any frame rate.
func _cam_unit() -> void:
	for fps: int in [30, 60, 144]:
		var cam := VehicleCam.new()
		var dt := 1.0 / fps
		var yaw := 0.0; var car := 0.0; var om_prev := 0.0
		var om_max := 0.0; var al_max := 0.0
		for i in int(9.0 * fps):
			var t := i * dt
			car = wrapf(car + (0.9 if t > 1.5 and t < 4.5 else 0.0) * dt, -PI, PI)
			var ny := cam.step(yaw, car, 14.0, dt)
			var om := wrapf(ny - yaw, -PI, PI) / dt
			om_max = maxf(om_max, absf(om)); al_max = maxf(al_max, absf(om - om_prev) / dt)
			om_prev = om; yaw = ny
		T.ok(om_max < 2.3 and al_max < 4.5 and absf(wrapf(car - yaw, -PI, PI)) < 0.05, "camera at %d fps: at most %.2f rad/s, %.1f rad/s^2, %.3f rad behind at the end" % [fps, om_max, al_max, absf(wrapf(car - yaw, -PI, PI))])
