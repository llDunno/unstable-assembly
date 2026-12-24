extends Node
## Humans with the depth work: every held item in the hand, chairs, beds and passenger seats, swimming and names.
## ./gd shot 90 -- --host --map=void --port=33010 --no-save --no-ui --test=res://tests/h1_merge.gd   (writes shot_h1_*.png)
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
const G := PMsg.F_ALIVE | PMsg.F_GROUND
var w: World
var cam: Camera3D
var avs: Array[Avatar] = []
var bad := 0

func _ready() -> void:
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	var mi := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(80, 80)
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.45, 0.5, 0.42); pm.material = m; mi.mesh = pm; w.add_child(mi)
	T.player(1, Vector3(0, 0, 30))
	cam = Camera3D.new(); cam.fov = 45.0; w.add_child(cam); cam.current = true
	await _measure()
	await _hands()
	await _seats()
	await _cars()
	print("[h1] ", "PASS" if bad == 0 else "FAIL %d" % bad); get_tree().quit(bad)

func _check(ok: bool, t: String) -> void:
	print("[h1] ", "ok   " if ok else "FAIL ", t)
	if not ok: bad += 1

func _av(body: int, pos: Vector3, yaw: float, flags: int) -> Avatar:
	var a := Avatar.new(); a.show_tag = false; a.manual_clock = true; w.add_child(a)
	if body < 5: a.set_skin(body)
	else: a.set_view({"outfit": Outfit.default_for(body), "key": "h1_%d_%d" % [body, avs.size()], "team_color": Color(0, 0, 0, 0)}, 0)
	a.position = pos; a.set_meta("yaw", yaw); a.set_meta("flags", flags); avs.append(a)
	return a

func _tick(n: int) -> void:
	for i in n:
		for a in avs:
			if a.has_meta("prop"): a.position = w.vehicles.seat_transform(a.get_meta("prop"), a.get_meta("seat")).origin
			a.update_motion(1.0 / 60.0, a.get_meta("vel", Vector3.ZERO), a.get_meta("yaw"), 0.0, a.get_meta("flags"))
		await get_tree().process_frame

func _clear() -> void:
	for a in avs: a.queue_free()
	avs.clear()

func _snap(n: String, from: Vector3, at: Vector3) -> void:
	cam.look_at_from_position(from, at, Vector3.UP)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_h1_%s.png" % n)

## Hips height and distance behind the feet origin, sitting: the seat list is made for the classic characters.
func _hips(a: Avatar) -> Vector3:
	var sk := a._skel
	var i := sk.find_bone("pelvis"); if i < 0: i = sk.find_bone("hips")
	return a.global_transform.affine_inverse() * (sk.global_transform * sk.get_bone_global_pose(i)).origin

func _measure() -> void:
	for pose: Array in [["chair", PMsg.F_SEATED], ["floor", PMsg.F_SEATED | PMsg.F_SIT_FLOOR]]:
		for b in [0, 7, 8]: _av(b, Vector3(b, 0, 0), 0.0, G | pose[1])
		for a in avs: a.seat_drop = HumanMotion.CHAIR_DROP
		await _tick(90)
		var h: Array = avs.map(_hips)
		print("[h1] %s hips: classic %s man %s woman %s" % [pose[0], h[0], h[1], h[2]])
		for k in [1, 2]: _check(absf(h[k].y - h[0].y) < 0.08 and absf(h[k].z - h[0].z) < 0.08, "%s: the hips of body %d are where the seats expect them" % [pose[0], 6 + k])
		_clear()

func _hands() -> void:
	for k in range(1, Avatar.HELD_KEYS.size()):
		var a := _av(7 + k % 2, Vector3(((k - 1) % 7 - 3) * 1.3, 0, 0 if k <= 7 else 4), 0.0, G)
		await get_tree().process_frame
		a.set_held(k)
	await _tick(60)
	for k in range(1, Avatar.HELD_KEYS.size()):
		var a := avs[k - 1]
		_check(a._weapon != null and is_instance_valid(a._muzzle), "%s is in the hand" % Avatar.HELD_KEYS[k])
		if k < 8 or k > 11:
			var f := a.muzzle_global() - a._weapon.global_position
			_check(f.normalized().dot(Vector3.FORWARD) > 0.8, "%s points where the player looks (%.2f)" % [Avatar.HELD_KEYS[k], f.normalized().dot(Vector3.FORWARD)])
	await _snap("hands_a", Vector3(-4.0, 1.6, -7.5), Vector3(0, 1.1, 0))
	for i in 7: avs[i].visible = false
	await _snap("hands_b", Vector3(-4.0, 1.6, -3.5), Vector3(0, 1.1, 4))
	_clear()

func _seats() -> void:
	var x := -7.0; var n := 0
	for r: Array in [["furniture_chair_a", 1], ["dungeon_stool", 1], ["furniture_armchair", 1], ["furniture_couch", 3], ["furniture_bed_single_a", 1], ["furniture_rug_oval_a", 2], ["city_bench", 3]]:
		var size := Registry.prop_size(r[0])
		var p := U.prop(w, r[0], Vector3(x + size.x * 0.5, size.y * 0.5, 0), 0.0)
		for s: int in r[1]: _sit(p, s, 7 + n % 2); n += 1
		x += size.x + 0.5
	var sw := _av(7, Vector3(x + 0.8, 0, 0), 0.0, PMsg.F_ALIVE | PMsg.F_SWIM); sw.set_meta("vel", Vector3(0, 0, -2))
	await _tick(90)
	await _snap("seats_front", Vector3(0, 2.0, 11), Vector3(0, 0.5, 0))
	await _snap("seats_side", Vector3(-10.5, 1.4, 3.0), Vector3(-4, 0.5, 0))
	_clear()

func _sit(p: Prop, s: int, body: int) -> void:
	var xf := w.vehicles.seat_transform(p, s); var f := xf.basis * Vector3.FORWARD
	var fl := G | PMsg.F_SEATED
	if Seats.is_floor(p.def_id, s): fl |= PMsg.F_SIT_FLOOR
	if Seats.is_lie(p.def_id, s): fl |= PMsg.F_LIE
	var veh: bool = Registry.prop(p.def_id).get("vehicle", false)
	if veh and s == 0: fl |= PMsg.F_DRIVER
	var a := _av(body, xf.origin, atan2(-f.x, -f.z), fl)
	a.seat_drop = VehicleManager.seat_drop_for(Registry.prop(p.def_id)) if veh else HumanMotion.CHAIR_DROP
	a.set_meta("prop", p); a.set_meta("seat", s)

func _cars() -> void:
	var x := -9.0; var i := 0
	for id: String in (JSON.parse_string(FileAccess.get_file_as_string("res://data/use.json")).vehicle_seats as Dictionary):
		if i >= 6: break
		var size := Registry.prop_size(id)
		var p := U.prop(w, id, Vector3(x + size.x * 0.5, size.y * 0.5 + 0.1, -12), 0.0); p.freeze = true
		await get_tree().process_frame
		for s in Seats.count_of(id): _sit(p, s, 7 + s % 2)
		x += size.x + 0.8; i += 1
	await _tick(90)
	await _snap("cars", Vector3(-4, 4.0, -2.5), Vector3(-1.5, 0.8, -12))
