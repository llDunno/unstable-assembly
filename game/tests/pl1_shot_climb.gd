extends Node
## Wave 7: a body on a ladder and pulling up onto a ledge, seen from the side and the front, with the hands and feet measured against the ladder and the ledge.
## ./gd shot 60 -- --no-vsync --host --map=void --port=34322 --no-save --no-ui --test=res://tests/pl1_shot_climb.gd --prefix=shot_pl1_climb [--body=7]
## The measurements are printed as [pl1] lines (run it with ./gd run instead of shot for those only).
var w: World
var cam: Camera3D
var av: Avatar
const DT := 1.0 / 60.0

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): print("[pl1] timeout"); get_tree().quit(1))
	await get_tree().process_frame
	w = Game.world
	var stone := Registry.block_id("stone"); var ladder := Registry.block_id("ladder")
	for x in range(20, 44): for z in range(20, 44): w.voxels.set_block(Vector3i(x, 0, z), stone)
	for x in range(30, 34): for z in range(30, 34): for y in range(1, 6): w.voxels.set_block(Vector3i(x, y, z), stone)   # a platform with its top at y = 6
	for y in range(1, 6): w.voxels.set_block(Vector3i(29, y, 31), ladder)
	for x in range(40, 44): for z in range(30, 34): for y in range(1, 3): w.voxels.set_block(Vector3i(x, y, z), stone)    # a ledge 2 m high, to pull up onto
	for i in 200:
		if w.voxels.is_idle(): break
		await get_tree().process_frame
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, 130, 0); w.add_child(sun)
	cam = Camera3D.new(); cam.fov = 34.0; cam.current = true; w.add_child(cam)
	av = Avatar.new(); av.show_tag = false; av.manual_clock = true; w.add_child(av)
	av.set_view({"outfit": Outfit.default_for(int(Config.args.get("body", 7))), "key": "cl", "team_color": Color(0, 0, 0, 0)}, 0)
	await get_tree().create_timer(0.5).timeout
	var pre := str(Config.args.get("prefix", "shot_pl1_climb"))
	var F := PMsg.F_ALIVE | PMsg.F_CLIMB
	# ladder: the body is in the ladder cell, facing +X (the ladder is on the platform's wall); it goes up at 3 m/s
	var yaw := -PI * 0.5
	var y := 1.0
	var n := 0
	for f in 150:
		y += 3.0 * DT
		av.global_position = Vector3(29.5, y, 31.5)
		av.update_motion(DT, Vector3(0, 3.0, 0), yaw, 0.0, F)
		await get_tree().process_frame
		if f > 50 and f % 7 == 0 and n < 6:
			_measure(y, "ladder")
			cam.global_position = Vector3(29.5, y + 0.9, 31.5 - 3.5); cam.look_at(Vector3(29.9, y + 0.9, 31.5))
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://../%s_ladder_side_%d.png" % [pre, n])
			cam.global_position = Vector3(26.0, y + 1.0, 31.5); cam.look_at(Vector3(29.5, y + 0.9, 31.5))
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://../%s_ladder_front_%d.png" % [pre, n])
			n += 1
	# a ledge pull-up: 2 m up, the capsule rises in 0.5 s while the body is against the wall of the ledge (x = 40), facing +X
	n = 0
	var hold_err := 0.0
	var base := 1.0
	for f in 90:
		var k := clampf((f - 20) * DT / 0.5, 0.0, 1.0)
		var flags := F | PMsg.F_MANTLE if f >= 20 and k < 1.0 else PMsg.F_ALIVE | PMsg.F_GROUND
		var py := base + 2.0 * k
		var px := 39.6 if k < 0.7 else 39.6 + (k - 0.7) / 0.3 * 0.9
		av.global_position = Vector3(px, py, 31.5)
		av.update_motion(DT, Vector3(0, 4.0 if k > 0.0 and k < 1.0 else 0.0, 0), yaw, 0.0, flags)
		await get_tree().process_frame
		if f >= 20 and f < 60 and f % 4 == 0:   # the hands against the edge of the ledge (x = 40, top at y = 3): where they are while the body rises past
			var hr := _b("hand_r"); var hl := _b("hand_l")
			var tgt_r := Vector3(40.1, 3.04, 31.5 + 0.22); var tgt_l := Vector3(40.1, 3.04, 31.5 - 0.22)   # (yaw faces +X: the character's right is +Z)
			var e := minf(hr.distance_to(tgt_r), hl.distance_to(tgt_l)) if false else maxf(hr.distance_to(tgt_r), hl.distance_to(tgt_l))
			print("[pl1] ledge pull-up t=%.2f s: hands %.2f m / %.2f m from the edge, body %.2f m below the top" % [(f - 20) * DT, hr.distance_to(tgt_r), hl.distance_to(tgt_l), 3.0 - py])
			if k > 0.1 and k < 0.55: hold_err = maxf(hold_err, e)
		if f >= 20 and f % 5 == 0 and n < 8:
			cam.global_position = Vector3(40.0, py + 0.8, 31.5 - 3.5); cam.look_at(Vector3(40.0, py + 0.8, 31.5))
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://../%s_ledge_%d.png" % [pre, n])
			n += 1
	print("[pl1] ledge: the hands are at most %.0f cm from the edge while the body rises past it" % (hold_err * 100.0))
	print("[pl1] climb pictures done")
	get_tree().quit(0)

func _b(bone: String) -> Vector3:
	var sk: Skeleton3D = av._skel
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin

## Where the hands and feet are against the ladder cell (x from 29 to 30, rungs on the wall at x = 30): distance to the wall plane, and height above the feet.
func _measure(y: float, what: String) -> void:
	var s := ""
	for b: String in ["hand_l", "hand_r", "foot_l", "foot_r", "Head"]:
		var p := _b(b)
		s += " %s: %.2f m from the wall, %.2f m above the feet;" % [b, 30.0 - p.x, p.y - y]
	print("[pl1] ", what, " at y %.2f:" % y, s)
