extends Node
## Visual check of the passenger seats: a sedan with four, a truck with two in the cab and two on the bed, a motorcycle with two.
## ./gd shot 60 -- --host --map=void --port=27311 --no-save --no-ui --test=res://tests/u_shot_vehicles.gd   (writes shot_u_veh*.png)
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
var w: World
var cam: Camera3D
var avatars: Array[Avatar] = []

func _ready() -> void:
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(80, 80)
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.45, 0.5, 0.42)
	pm.material = m; mi.mesh = pm
	w.add_child(mi)
	T.player(1, Vector3(0, 0, 30))
	cam = Camera3D.new(); cam.fov = 50.0; cam.current = true
	w.add_child(cam)
	await _scene()
	get_tree().quit(0)

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_u_veh_%s.png" % name_)

func seat_avatar(prop: Prop, seat: int, skin: int) -> void:
	var a := Avatar.new(); a.show_tag = false
	w.add_child(a); a.set_skin(skin)
	var xf := w.vehicles.seat_transform(prop, seat)
	a.global_position = xf.origin
	var f := xf.basis * Vector3.FORWARD
	a.set_meta("yaw", atan2(-f.x, -f.z))
	a.set_meta("flags", PMsg.F_ALIVE | PMsg.F_SEATED | PMsg.F_GROUND | (PMsg.F_SIT_FLOOR if Seats.is_floor(prop.def_id, seat) else 0))
	avatars.append(a)

func tick_avatars(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		for a in avatars: a.update_motion(0.016, Vector3.ZERO, a.get_meta("yaw"), 0.0, a.get_meta("flags"))
		await get_tree().process_frame
		t += 0.016

func _scene() -> void:
	var rows := [["vehicle_car_sedan", -6.0], ["vehicle_truck_red", 0.0], ["vehicle_motorcycle", 6.0], ["vehicle_car_hatchback", 10.5]]
	var n := 0
	for r in rows:
		var id: String = r[0]
		var size := Registry.prop_size(id)
		var p := U.prop(w, id, Vector3(float(r[1]), size.y * 0.5 + 0.3, 0.0), 0.0)
		for s in Seats.count_of(id):
			seat_avatar(p, s, n % 5); n += 1
	await wait(0.6)
	await tick_avatars(0.8)
	cam.global_position = Vector3(-2.0, 4.0, -13.0)
	cam.look_at(Vector3(1.0, 0.9, 0), Vector3.UP)
	await snap("rear34")
	cam.global_position = Vector3(-14.0, 3.4, 9.0)
	cam.look_at(Vector3(-1.0, 1.0, 0), Vector3.UP)
	await snap("front34")
	cam.global_position = Vector3(0.0, 2.6, -8.0)
	cam.look_at(Vector3(0.0, 1.2, 0), Vector3.UP)
	await snap("truck_rear")
	cam.global_position = Vector3(5.0, 2.0, 7.5)
	cam.look_at(Vector3(6.0, 1.0, 0), Vector3.UP)
	await snap("bike")
