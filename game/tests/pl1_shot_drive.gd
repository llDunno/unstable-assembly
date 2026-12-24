extends Node
## Wave 7 pictures of a driver: hands on the wheel (or through it), seen from the side, the front and above, in a sedan, a truck and a motorcycle.
## ./gd shot 60 -- --no-vsync --host --map=void --port=34321 --no-save --no-ui --test=res://tests/pl1_shot_drive.gd --prefix=shot_pl1_drive [--body=7] [--turn=0.8]
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
var w: World
var cam: Camera3D
var avatars: Array[Avatar] = []

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): print("[pl1] timeout"); get_tree().quit(1))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(80, 80)
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.45, 0.5, 0.42)
	pm.material = m; mi.mesh = pm
	w.add_child(mi)
	T.player(1, Vector3(0, 0, 30))
	cam = Camera3D.new(); cam.fov = 40.0; cam.current = true
	w.add_child(cam)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, 30, 0); w.add_child(sun)
	var body := int(Config.args.get("body", 7))
	var rows := [["vehicle_car_sedan", -6.0], ["vehicle_truck_red", 0.0], ["vehicle_motorcycle", 6.0]]
	var props := []
	for r in rows:
		var id: String = r[0]
		var size := Registry.prop_size(id)
		var p := U.prop(w, id, Vector3(float(r[1]), size.y * 0.5 + 0.3, 0.0), 0.0)
		props.append(p)
		for mi2 in p.find_children("*", "MeshInstance3D", true, false): (mi2 as MeshInstance3D).transparency = 0.85   # see into the cabin
		var a := Avatar.new(); a.show_tag = false; w.add_child(a); a.manual_clock = true
		a.set_view({"outfit": Outfit.default_for(body), "key": "d%d" % body, "team_color": Color(0, 0, 0, 0)}, 0)
		var xf := w.vehicles.seat_transform(p, 0)
		a.global_position = xf.origin
		a.seat_drop = VehicleManager.seat_drop_for(Registry.prop(id))
		var f := xf.basis * Vector3.FORWARD
		a.set_meta("yaw", atan2(-f.x, -f.z))
		a.set_meta("flags", PMsg.F_ALIVE | PMsg.F_SEATED | PMsg.F_GROUND | PMsg.F_DRIVER)
		avatars.append(a)
	await get_tree().create_timer(0.6).timeout
	await tick(0.8)
	var pre := str(Config.args.get("prefix", "shot_pl1_drive"))
	for v: Array in [["sedan_side", Vector3(-1.5, 1.3, 0.3), Vector3(-6.0, 1.0, 0.3)], ["sedan_front", Vector3(-6.0, 1.5, -5.5), Vector3(-6.0, 1.0, 0.3)], ["sedan_top", Vector3(-6.0, 5.0, 0.5), Vector3(-6.0, 0.9, 0.3)],
			["truck_side", Vector3(4.5, 1.9, 0.3), Vector3(0.0, 1.4, 0.3)], ["truck_top", Vector3(0.0, 6.0, 0.5), Vector3(0.0, 1.3, 0.3)], ["bike_side", Vector3(9.0, 1.1, 0.0), Vector3(6.0, 0.9, 0.0)]]:
		cam.global_position = v[1]; cam.look_at(v[2], Vector3.UP)
		await tick(0.1)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://../%s_%s.png" % [pre, v[0]])
	print("[pl1] drive pictures done")
	get_tree().quit(0)

func tick(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		for a in avatars:
			a.steer_input = float(Config.args.get("turn", 0.0))
			a.update_motion(0.016, Vector3.ZERO, a.get_meta("yaw"), 0.0, a.get_meta("flags"))
		await get_tree().process_frame
		t += 0.016
