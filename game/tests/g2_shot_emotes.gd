extends Node
## Screenshots of the six emotes (wave, point, cheer, sit, shrug, lie down) facing the camera at 0.5 s and 1.1 s, and from the side.
## ./gd shot 90 -- --host --map=void --port=32931 --no-save --no-ui --test=res://tests/g2_shot_emotes.gd
## (writes shot_g2_emotes_a.png, shot_g2_emotes_b.png, shot_g2_emotes_side.png)
const T := preload("res://tests/b_util.gd")
var w: World
var avatars: Array[Avatar] = []
var cam: Camera3D

func _ready() -> void:
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(60, 60)
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.45, 0.5, 0.42)
	pm.material = m; mi.mesh = pm
	w.add_child(mi)
	T.player(1, Vector3(0, 0, 30))
	for i in EmoteAnims.count():
		var a := Avatar.new(); a.show_tag = false; w.add_child(a); a.set_skin(i % 5)
		a.global_position = Vector3(-5.0 + i * 2.0, 0.0, 0.0)
		avatars.append(a)
	cam = Camera3D.new(); cam.fov = 45.0; w.add_child(cam); cam.current = true
	await _run(0.6, PI)
	for i in avatars.size(): avatars[i].play_emote(i)
	await _run(0.6, PI)
	await _snap("a", Vector3(-3.0, 1.0, 5.5), Vector3(-3.0, 0.9, 0))
	await _snap("b", Vector3(3.0, 1.0, 5.5), Vector3(3.0, 0.9, 0))
	await _run(0.5, PI)
	await _snap("c", Vector3(-3.0, 1.0, 5.5), Vector3(-3.0, 0.9, 0))
	for a in avatars: a.global_position = Vector3(0, 0, -2.5 + avatars.find(a) * 1.0)
	await _run(0.4, 0.0)
	await _snap("side", Vector3(9.0, 1.0, 0), Vector3(0, 0.6, 0))
	get_tree().quit(0)

## Runs the avatars for `secs` of real time (frames are slow when rendering on an invisible desktop).
func _run(secs: float, yaw: float) -> void:
	var end := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < end:
		for a in avatars: a.update_motion(get_process_delta_time(), Vector3.ZERO, yaw, 0.0, PMsg.F_ALIVE | PMsg.F_GROUND)
		await get_tree().process_frame

func _snap(tag: String, at: Vector3, look := Vector3(0, 0.9, 0)) -> void:
	cam.global_position = at
	cam.look_at(look, Vector3.UP)
	await get_tree().create_timer(0.05).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_g2_emotes_%s.png" % tag)
