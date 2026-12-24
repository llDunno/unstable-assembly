extends Node
## Team P2: top-down and low views of a race map. ./gd shot 60 -- --host --map=race_ring --mode=sandbox --port=32558 --no-save --no-ui --test=res://tests/p2_map_shot.gd --tag=ring
var cam: Camera3D

func _ready() -> void:
	await get_tree().create_timer(4.0).timeout
	var w := Game.world
	var tag := str(Config.args.get("tag", "map"))
	cam = Camera3D.new(); cam.far = 800.0; w.add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 150.0
	cam.global_position = Vector3(64, 120, 64); cam.rotation_degrees = Vector3(-90, 0, 0); cam.current = true
	await snap(tag + "_top")
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE; cam.fov = 70.0
	var pts: Array = w.map.points("gates")
	if not pts.is_empty():
		var g: Vector3 = pts[0]
		var g2: Vector3 = pts[1] if pts.size() > 1 else g + Vector3(10, 0, 0)
		var dirv := (g2 - g).normalized()
		cam.global_position = g - dirv * 22.0 + Vector3(0, 7, 0); cam.look_at(g + Vector3(0, 1, 0) + dirv * 10.0, Vector3.UP)
		await snap(tag + "_start")
		var k := mini(3, pts.size() - 1)
		var q: Vector3 = pts[k]
		cam.global_position = q + Vector3(20, 14, 20); cam.look_at(q, Vector3.UP)
		await snap(tag + "_gate")
	get_tree().quit(0)

func snap(n: String) -> void:
	await get_tree().create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_p2_%s.png" % n)
