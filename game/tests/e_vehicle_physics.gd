extends Node3D
## Vehicle physics test on a flat StaticBody floor: settles without jitter, accelerates, turns, brakes to a stop,
## recovers from a flip. Run: ./gd run -- --no-ui --test=res://tests/e_vehicle_physics.gd
const IDS := ["vehicle_truck_red", "vehicle_motorcycle", "vehicle_car_sedan", "vehicle_spacetruck_large"]
var _cars := []
var _t := 0.0
var _fail := false

func _ready() -> void:
	Engine.time_scale = 3.0
	var floor_body := StaticBody3D.new(); floor_body.collision_layer = Layers.WORLD
	var cs := CollisionShape3D.new(); var box := BoxShape3D.new(); box.size = Vector3(600, 2, 600); cs.shape = box
	cs.position.y = -1.0; floor_body.add_child(cs); add_child(floor_body)
	var i := 0
	for id: String in IDS:
		var d := Registry.prop(id)
		var prop := Prop.new(); prop.def_id = id; prop.def = d; prop.pid = i + 1
		prop.collision_layer = Layers.PROPS; prop.collision_mask = Layers.WORLD | Layers.PROPS
		for s in Registry.prop_shapes(id):
			var c := CollisionShape3D.new(); c.shape = s; prop.add_child(c)
		prop.position = Vector3(i * 40.0 - 60.0, d.wheels[0].radius - d.wheels[0].pos[1] + 0.05, 0)
		add_child(prop)
		var sim := VehicleSim.new(prop, d)
		sim.driver = 1
		_cars.append({"id": id, "prop": prop, "sim": sim, "ys": [], "log": {}})
		i += 1
	get_tree().create_timer(60.0).timeout.connect(func(): _finish("timeout"))

func _physics_process(dt: float) -> void:
	_t += dt
	var space := get_world_3d().direct_space_state
	for c: Dictionary in _cars:
		var sim: VehicleSim = c.sim; var prop: Prop = c.prop
		var t := _t
		if t < 2.0: sim.set_input(0, 0, false)
		elif t < 6.0: sim.set_input(1, 0, false)
		elif t < 8.5: sim.set_input(1, 1, false)
		elif t < 12.0: sim.set_input(-1, 0, false)
		elif t < 15.0: sim.set_input(0, 0, true)
		else: sim.set_input(0, 0, false)
		sim.step(dt, space)
		if prop.global_position.y > 6.0 or not prop.global_position.is_finite() or prop.global_position.length() > 500.0:
			c.log["exploded"] = true
		if t > 1.0 and t < 2.0: c.ys.append(prop.global_position.y)
		if absf(t - 6.0) < dt: c.log["speed_6"] = sim.speed
		if absf(t - 6.0) < dt: c.log["yaw_6"] = _heading(prop)
		if absf(t - 7.0) < dt: c.log["yaw_85"] = _heading(prop); c.log["speed_85"] = sim.speed
		if absf(t - 14.0) < dt: c.log["speed_14"] = sim.speed
		if absf(t - 15.0) < dt: c.log["stop_speed"] = prop.linear_velocity.length()
		if absf(t - 16.0) < dt:
			# flip it over onto its roof
			prop.global_transform = Transform3D(Basis(Vector3.BACK, PI), prop.global_position + Vector3.UP * 2.0)
			prop.linear_velocity = Vector3.ZERO; prop.angular_velocity = Vector3.ZERO
		if t > 22.0 and not c.log.has("up"): c.log["up"] = sim.upright()
	if _t > 24.0: _finish("")

func _heading(p: Prop) -> float: return atan2(p.global_transform.basis.z.x, p.global_transform.basis.z.z)

func _finish(why: String) -> void:
	set_physics_process(false)
	var ok := why == ""
	for c: Dictionary in _cars:
		var l: Dictionary = c.log
		var mn: float = c.ys.min() if not c.ys.is_empty() else 0.0
		var mx: float = c.ys.max() if not c.ys.is_empty() else 1.0
		var yaw_change := wrapf(float(l.get("yaw_85", 0.0)) - float(l.get("yaw_6", 0.0)), -PI, PI)
		var checks := {
			"no explosion": not l.has("exploded"),
			"settled (jitter %.4f)" % (mx - mn): mx - mn < 0.03,
			"accelerates (%.1f m/s)" % float(l.get("speed_6", 0.0)): float(l.get("speed_6", 0.0)) > 9.0,
			"turns left (%.2f rad)" % yaw_change: yaw_change > 0.5,
			"stops (%.2f m/s)" % float(l.get("stop_speed", 99.0)): float(l.get("stop_speed", 99.0)) < 0.6,
			"recovers from flip (up %.2f)" % float(l.get("up", -1.0)): float(l.get("up", -1.0)) > 0.9,
		}
		for k: String in checks:
			print("[test] ", c.id, " ", "ok  " if checks[k] else "FAIL", k)
			if not checks[k]: ok = false
	print("[test] ", "PASS" if ok else "FAIL", " vehicle physics ", why)
	get_tree().quit(0 if ok else 1)
