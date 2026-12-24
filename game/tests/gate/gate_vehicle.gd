class_name GateVehicle
extends RefCounted
## Gate measurement for item 62 (the driver's camera follows the car's yaw smoothly) and the wheels: a sedan driven through a bend with the mouse still, in the
## player's own world (called by gate_probe.gd). Writes the keys vehicle.* into `values`.
##   vehicle.cam.turned_rad     how far the car turned in the bend
##   vehicle.cam.gap_end_rad    how far the view is behind the car's heading when the bend is over
##   vehicle.cam.max_omega      fastest turn of VehicleCam by itself (rad/s), over a made-up bend at 30, 60 and 144 frames a second
##   vehicle.cam.max_alpha      the largest change of that turn (rad/s^2)
##   vehicle.wheels.front_rad / rear_rad   drawn steering of the front and of the rear wheels in a left bend (rig_found: 1 when the wheels were found in the model)
static func run(w: World, values: Dictionary, notes: PackedStringArray, home: Vector3) -> void:
	var tree := w.get_tree()
	# the made-up bend (deterministic, no physics)
	var om_max := 0.0; var al_max := 0.0
	for fps: int in [30, 60, 144]:
		var cam := VehicleCam.new()
		var dt := 1.0 / fps
		var yaw := 0.0; var car := 0.0; var om_prev := 0.0
		for i in int(9.0 * fps):
			var t := i * dt
			car = wrapf(car + (0.9 if t > 1.5 and t < 4.5 else 0.0) * dt, -PI, PI)
			var ny := cam.step(yaw, car, 14.0, dt)
			var om := wrapf(ny - yaw, -PI, PI) / dt
			om_max = maxf(om_max, absf(om)); al_max = maxf(al_max, absf(om - om_prev) / dt)
			om_prev = om; yaw = ny
	values["vehicle.cam.max_omega"] = snappedf(om_max, 0.01)
	values["vehicle.cam.max_alpha"] = snappedf(al_max, 0.01)
	# the real thing: the player's own camera in a real car
	var l: LocalController = w.players.local
	var me := Game.me()
	var id := "vehicle_car_sedan"
	var d := Registry.prop(id)
	w.players.teleport(me, Transform3D(Basis(), home))   # open ground: where the probes began
	await tree.create_timer(0.6).timeout
	var car_pos := home + Vector3(0, float(d.wheels[0].radius) - float(d.wheels[0].pos[1]) + 0.3, -6.0)
	var car: Prop = w.props.spawn(id, Transform3D(Basis(), car_pos), me.id)
	await tree.create_timer(0.8).timeout
	if car == null or not w.vehicles.enter(me, car):
		notes.append("Vehicle probe: the player could not get into the car.")
		if car != null: w.props.remove(car.pid)
		return
	await tree.create_timer(0.5).timeout
	l.bot = {}
	var yaw0 := l._seat_yaw
	var drive := func(t: float, s: float, secs: float) -> void:
		var until := Time.get_ticks_msec() + int(secs * 1000.0)
		while Time.get_ticks_msec() < until:
			w.vehicles._sv_input(me.id, [t, s, 0])
			await tree.process_frame
	await drive.call(1.0, 0.0, 1.8)
	var rig: WheelRig = w.vehicles._views.get(car.pid, {}).get("rig")
	var bend_until := Time.get_ticks_msec() + 6000   # steer left until the car has turned a good way (it turns less on a slow machine or a rough spot), at most six seconds
	while Time.get_ticks_msec() < bend_until and absf(wrapf(l._seat_yaw - yaw0, -PI, PI)) < 1.2:
		await drive.call(0.6, 1.0, 0.25)
	var front := 0.0; var rear := 0.0
	if rig != null:
		for wh: Dictionary in rig._wheels:
			var a: Vector3 = (wh.rest as Transform3D).basis * Vector3.RIGHT; var b: Vector3 = (wh.node as Node3D).transform.basis * Vector3.RIGHT
			var yw := -Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z))
			if wh.front: front = maxf(front, yw)
			else: rear = maxf(rear, absf(yw))
	await drive.call(0.5, 0.0, 2.5)
	values["vehicle.cam.turned_rad"] = snappedf(absf(wrapf(l._seat_yaw - yaw0, -PI, PI)), 0.01)
	values["vehicle.cam.gap_end_rad"] = snappedf(absf(wrapf(l._seat_yaw - l.yaw, -PI, PI)), 0.01)
	values["vehicle.wheels.front_rad"] = snappedf(front, 0.01)
	values["vehicle.wheels.rear_rad"] = snappedf(rear, 0.01)
	values["vehicle.wheels.rig_found"] = 1.0 if rig != null and rig.ready() else 0.0
	notes.append("Vehicle probe: a sedan through a left bend, mouse still: the car turned %.2f rad and the view ended %.2f rad behind it; the view turns at most %.2f rad/s and changes by at most %.1f rad/s^2 in the made-up bend; front wheels drawn %.2f rad, rear %.2f rad." % [values["vehicle.cam.turned_rad"], values["vehicle.cam.gap_end_rad"], om_max, al_max, front, rear])
	w.vehicles.exit(me)
	await tree.create_timer(0.3).timeout
	w.props.remove(car.pid)
	w.players.teleport(me, Transform3D(Basis(), home))
