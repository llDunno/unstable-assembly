extends Node3D
## Screenshots: a lineup of all vehicles and a driving moment (real VehicleSim + WheelRig).
## ./gd shot 90 -- --no-ui --test=res://tests/e_vehicle_shots.gd   -> shot_vehicle_lineup.png, shot_vehicle_drive.png
var _cam: Camera3D
var _car: Prop
var _sim: VehicleSim
var _rig: WheelRig
var _t := 0.0
var _phase := 0
var _def := {}

func _ready() -> void:
	_cam = Camera3D.new(); add_child(_cam); _cam.current = true
	var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.55, 0.75, 0.95)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.8, 0.85, 0.95); e.ambient_light_energy = 0.8
	var we := WorldEnvironment.new(); we.environment = e; add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-45, 35, 0); sun.shadow_enabled = true; add_child(sun)
	var fl := StaticBody3D.new(); fl.collision_layer = Layers.WORLD
	var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(400, 2, 400); cs.shape = bx; cs.position.y = -1; fl.add_child(cs)
	var mi := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(400, 400); mi.mesh = pm
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.35, 0.6, 0.3); pm.material = mat; fl.add_child(mi)
	add_child(fl)
	var ids: Array = []
	for id: String in Registry.props: if Registry.props[id].get("vehicle", false): ids.append(id)
	ids.sort()
	for i in ids.size():
		var v := Registry.prop_visual(ids[i]); add_child(v)
		var sz := Registry.prop_size(ids[i])
		v.position = Vector3((i % 6) * 6.0 - 15.0, sz.y * 0.5 - Registry.prop(ids[i]).wheels[0].pos[1] - Registry.prop(ids[i]).wheels[0].radius + Registry.prop(ids[i]).wheels[0].pos[1] + (sz.y * 0.5 - sz.y * 0.5), (i / 6) * 8.0)
		v.position.y = -float(Registry.prop(ids[i]).wheels[0].pos[1]) + float(Registry.prop(ids[i]).wheels[0].radius)
		v.rotation.y = 0.5
	_cam.position = Vector3(-4, 7, 22); _cam.look_at(Vector3(0, 0.8, 4))
	# the person for scale
	var cap := MeshInstance3D.new(); var cm := CapsuleMesh.new(); cm.height = 1.8; cm.radius = 0.35; cap.mesh = cm; cap.position = Vector3(-20, 0.9, 4); add_child(cap)
	_def = Registry.prop("vehicle_truck_red")
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png("res://../shot_vehicle_lineup.png")
	_start_drive(ids, cap)

func _start_drive(_ids: Array, cap: Node) -> void:
	for c in get_children(): if c is Node3D and c != _cam and c is not StaticBody3D and c is not DirectionalLight3D: c.queue_free()
	cap.queue_free()
	var id := "vehicle_car_police"
	_def = Registry.prop(id)
	_car = Prop.new(); _car.def_id = id; _car.def = _def; _car.pid = 1
	_car.collision_layer = Layers.PROPS; _car.collision_mask = Layers.WORLD | Layers.PROPS
	for s in Registry.prop_shapes(id):
		var c := CollisionShape3D.new(); c.shape = s; _car.add_child(c)
	_car.add_child(Registry.prop_visual(id))
	_car.position = Vector3(0, float(_def.wheels[0].radius) - float(_def.wheels[0].pos[1]) + 0.05, 0)
	add_child(_car)
	_sim = VehicleSim.new(_car, _def); _sim.driver = 1
	_rig = WheelRig.new(_car, _def)
	_phase = 1; _t = 0.0

func _physics_process(dt: float) -> void:
	if _phase != 1: return
	_t += dt
	_sim.set_input(1.0, 0.0 if _t < 2.0 else 1.0, _t > 3.2 and _t < 3.6)
	_sim.step(dt, get_world_3d().direct_space_state)
	_rig.update(_sim.speed, _sim.steer_angle, dt)
	var p := _car.global_position
	var fwd := Vector3(_car.global_transform.basis.z.x, 0, _car.global_transform.basis.z.z).normalized()
	var side := Vector3(-fwd.z, 0, fwd.x)
	var eye := p + fwd * 7.0 + side * -4.0 + Vector3.UP * 2.2
	_cam.look_at_from_position(eye, p + Vector3.UP * 0.6, Vector3.UP)
	if _t > 3.9:
		_phase = 2
		get_viewport().get_texture().get_image().save_png("res://../shot_vehicle_drive.png")
		print("[shot] speed %.1f steer %.2f skid %s" % [_sim.speed, _sim.steer_angle, _sim.skid])
		get_tree().quit()
