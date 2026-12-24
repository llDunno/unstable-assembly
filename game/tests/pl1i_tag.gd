extends Node
## Review fix: the name tag of a player standing close to the camera was a giant black-outlined ellipse over the middle of the screen. Its size on the screen
## is now capped (it shrinks with the distance inside 6 m) and it fades out inside 1.6 m.
##   APPDATA=<fresh folder> ./gd run -- --host --map=flatgrass --mode=sandbox --port=34439 --no-save --no-ui --test=res://tests/pl1i_tag.gd
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[pl1i_tag] ", "ok   " if ok else "FAIL ", what)

func _ready() -> void:
	get_tree().create_timer(40.0).timeout.connect(func(): print("[pl1i_tag] FAIL timeout"); get_tree().quit(1))
	while Game.world == null or Game.me() == null or not Game.me().ready: await get_tree().process_frame
	var cam := Camera3D.new(); Game.world.add_child(cam); cam.current = true; cam.global_position = Vector3(0, 40, 0)
	var av := Avatar.new(); Game.world.add_child(av); av.global_position = Vector3(0, 38, -3.0)   # the tag is 2 m above the feet
	await get_tree().process_frame
	av.set_label("Ada", Color.WHITE)
	var rows := []
	for dist: float in [20.0, 6.0, 3.0, 1.6, 1.2, 0.6]:
		cam.global_position = av.global_position + Vector3(0, 2.0, dist)
		var k := av._tag_near()
		var on_screen := av._tag.pixel_size * av._tag.scale.x / dist   # what the screen shows is this number times the focal length
		rows.append([dist, k, on_screen])
		print("[pl1i_tag] %.1f m: fade %.2f scale %.2f relative size on screen %.5f" % [dist, k, av._tag.scale.x, on_screen])
	var at6: float = rows[1][2]
	check(absf(float(rows[0][2]) - at6 * 6.0 / 20.0) < 1e-6, "far away it is the world size (shrinks with the distance as any text)")
	check(float(rows[2][2]) <= at6 * 1.001 and float(rows[3][2]) <= at6 * 1.001 and float(rows[4][2]) <= at6 * 1.001, "nearer than 6 m it never gets larger on the screen than at 6 m")
	check(float(rows[3][1]) > 0.99 and float(rows[4][1]) < 0.6 and float(rows[5][1]) == 0.0, "and it fades out between 1.6 m and 0.8 m (fade %.2f, %.2f, %.2f)" % [rows[3][1], rows[4][1], rows[5][1]])
	print("[pl1i_tag] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(0 if fails == 0 else 1)
