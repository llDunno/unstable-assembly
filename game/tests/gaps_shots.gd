extends Node
## Pictures of the gaps merge: the new human bodies on a ladder, pulling up a ledge, lying in a bed and cheering.
## ./gd shot 120 -- --host --map=void --port=33505 --no-save --no-ui --test=res://tests/gaps_shots.gd [--scene=ladder|mantle|bed|emotes]
## (writes shot_gaps_<name>.png into the work folder)
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
const G := PMsg.F_ALIVE | PMsg.F_GROUND
var w: World
var cam: Camera3D
var avs: Array[Avatar] = []

func _ready() -> void:
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	var mi := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(80, 80)
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.45, 0.5, 0.42); pm.material = m; mi.mesh = pm; mi.position = Vector3(40, 0.01, 40); w.add_child(mi)
	T.player(1, Vector3(5, 0, 5))
	cam = Camera3D.new(); cam.fov = 45.0; w.add_child(cam); cam.current = true
	var scene := str(Config.args.get("scene", "all"))
	if scene in ["all", "ladder"]: await _ladder()
	if scene in ["all", "mantle"]: await _mantle()
	if scene in ["all", "bed"]: await _bed()
	if scene in ["all", "emotes"]: await _emotes()
	get_tree().quit(0)

func _av(body: int, pos: Vector3, yaw := 0.0) -> Avatar:
	var a := Avatar.new(); a.show_tag = false; a.manual_clock = true; w.add_child(a)
	a.set_view({"outfit": Outfit.default_for(body), "key": "gs_%d_%d" % [body, avs.size()], "team_color": Color(0, 0, 0, 0)}, 0)
	a.position = pos; a.set_meta("yaw", yaw); avs.append(a)
	return a

func _clear() -> void:
	for a in avs: a.queue_free()
	avs.clear()

func _step(a: Avatar, vel: Vector3, flags: int, n := 1) -> void:
	for i in n:
		a.update_motion(1.0 / 60.0, vel, a.get_meta("yaw"), 0.0, flags)
		await get_tree().process_frame

func _snap(n: String, from: Vector3, at: Vector3) -> void:
	cam.look_at_from_position(from, at, Vector3.UP)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_gaps_%s.png" % n)

func _wall(x0: int, x1: int, y1: int, z: int, id := "brick") -> void:
	for x in range(x0, x1 + 1): for y in range(1, y1 + 1): w.voxels.set_block(Vector3i(x, y, z), Registry.block_id(id))

func _ladder() -> void:
	_wall(36, 46, 9, 38)
	for y in range(1, 9): w.voxels.set_block(Vector3i(41, y, 39), Registry.block_id("ladder"))
	var a := _av(8, Vector3(41.5, 1.0, 39.5))   # the woman faces -Z, the wall
	await _step(a, Vector3.ZERO, G, 20)
	var F := PMsg.F_ALIVE | PMsg.F_CLIMB
	for i in 100:   # 1.7 s at 3 m/s: from 1 m to 6 m
		a.position.y += 3.0 / 60.0
		await _step(a, Vector3(0, 3.0, 0), F)
		if i == 45: await _snap("ladder_a", Vector3(43.0, a.position.y + 1.3, 41.2), a.position + Vector3(0, 1.0, 0))
		if i == 52: await _snap("ladder_b", Vector3(43.0, a.position.y + 1.3, 41.2), a.position + Vector3(0, 1.0, 0))
	_clear()

func _mantle() -> void:
	_wall(96, 106, 1, 37)   # a ledge one block (1 m) above the ground: its top is at y 2
	var a := _av(8, Vector3(101.5, 1.0, 38.5))
	await _step(a, Vector3.ZERO, G, 10)
	var F := PMsg.F_ALIVE | PMsg.F_CLIMB | PMsg.F_MANTLE
	var y0 := 1.0
	for i in 30:   # half a second up and over
		var k := float(i) / 29.0
		a.position = Vector3(101.5, y0 + 1.02 * smoothstep(0.0, 0.6, k), 38.5 - 1.0 * smoothstep(0.6, 1.0, k))
		await _step(a, Vector3(0, 3.0, 0), F)
		if i == 6: await _snap("mantle_a", Vector3(98.6, 2.4, 40.0), a.position + Vector3(0, 0.9, 0))
		if i == 14: await _snap("mantle_b", Vector3(98.6, 2.4, 40.0), a.position + Vector3(0, 0.9, 0))
	_clear()

func _bed() -> void:
	var bed := w.props.spawn("furniture_bed_single_a", Transform3D(Basis(), Vector3(60, 0.375, 60)), 1, true)
	await get_tree().create_timer(0.3).timeout
	var man := _av(7, Vector3(60, 0.6, 60.9), 0.0)
	var xf := w.vehicles.seat_transform(bed, 0)
	var f := xf.basis * Vector3.FORWARD
	man.position = xf.origin; man.set_meta("yaw", atan2(-f.x, -f.z))
	man.show_tag = true
	man.set_label("Ben", Color.WHITE)
	await _step(man, Vector3.ZERO, G | PMsg.F_SEATED | PMsg.F_LIE, 90)
	await _snap("bed_side", Vector3(63.2, 1.0, 60.0), Vector3(60, 0.7, 60))
	await _snap("bed_man", Vector3(63.0, 2.6, 59.0), Vector3(60, 0.8, 60))
	await _snap("bed_top", Vector3(60.3, 4.0, 60.6), Vector3(60, 0.5, 60))
	_clear()

func _emotes() -> void:
	var ids := [Emotes.WAVE, 14, 7, 5, 6, Emotes.LIE]
	for i in ids.size():
		var a := _av(7 + i % 2, Vector3(20 + i * 1.6, 0, 60), PI)
		a.set_meta("em", ids[i])
	for k in 120:
		for a in avs: a.update_motion(1.0 / 60.0, Vector3.ZERO, PI, 0.0, G | (int(a.get_meta("em")) << PMsg.EMOTE_SHIFT))
		await get_tree().process_frame
	await _snap("emotes", Vector3(24.0, 1.6, 69.5), Vector3(24.0, 0.8, 60))
	_clear()
