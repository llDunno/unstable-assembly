extends Node
## Visual check of the seats: every kind of seat with a seated avatar, from the side and from the front.
## ./gd shot 60 --host --map=void --port=27302 --no-save --no-ui --test=res://tests/u_shot_seats.gd   (writes shot_u_seats*.png)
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
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.45, 0.5, 0.42); m.roughness = 0.95
	pm.material = m; mi.mesh = pm
	w.add_child(mi)
	T.player(1, Vector3(0, 0, 30))
	cam = Camera3D.new(); cam.fov = 55.0; cam.current = true
	w.add_child(cam)
	await _scene()
	get_tree().quit(0)

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_%s.png" % name_)

func look(from: Vector3, at: Vector3) -> void:
	cam.global_position = from
	cam.look_at(at, Vector3.UP)

func seat_avatar(prop: Prop, seat: int, skin: int) -> void:
	var a := Avatar.new()
	a.show_tag = false
	w.add_child(a)
	a.set_skin(skin)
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
	var ids := ["furniture_chair_a", "furniture_chair_b", "furniture_chair_c", "dungeon_chair", "kitchen_chair_a", "furniture_chair_stool", "dungeon_stool", "kitchen_chair_stool", "furniture_armchair"]
	var x := -8.0
	for i in ids.size():
		var p := U.prop(w, ids[i], Vector3(x, 0.0, 0.0), 0.0)
		p.global_position.y = Registry.prop_size(ids[i]).y * 0.5
		seat_avatar(p, 0, i % 5)
		x += 1.9
	await wait(0.4)
	await tick_avatars(0.8)
	look(Vector3(-0.0, 1.3, 7.5), Vector3(0, 0.6, 0))
	await snap("u_seats_front")
	look(Vector3(-13.0, 1.0, 0.0), Vector3(-3, 0.6, 0.0))
	await snap("u_seats_side")
	# couch, bench, beds, rugs
	for a in avatars: a.queue_free()
	avatars.clear()
	var row := [["furniture_couch", 3], ["city_bench", 3], ["halloween_bench", 2], ["furniture_bed_single_a", 1], ["furniture_bed_double_a", 2], ["furniture_rug_oval_a", 2], ["dungeon_bed_frame", 1]]
	x = -9.0
	var n := 0
	for r in row:
		var id: String = r[0]
		var p := U.prop(w, id, Vector3(x + Registry.prop_size(id).x * 0.5, Registry.prop_size(id).y * 0.5, 6.0), 0.0)
		for s in r[1]:
			seat_avatar(p, s, n % 5); n += 1
		x += Registry.prop_size(id).x + 0.6
	await wait(0.4)
	await tick_avatars(0.8)
	look(Vector3(0, 2.4, 14.0), Vector3(0, 0.5, 6.0))
	await snap("u_seats_row2")
	look(Vector3(-14.0, 1.2, 6.5), Vector3(-6, 0.5, 6.0))
	await snap("u_seats_row2_side")
