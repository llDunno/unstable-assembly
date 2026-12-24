extends Node
## Visual check of the avatar poses added for the use layer, side on: standing, swimming, treading water, sitting on a seat and on the floor.
## ./gd shot 40 -- --host --map=void --port=27310 --no-save --no-ui --test=res://tests/u_shot_pose.gd   (writes shot_u_pose.png)
const T := preload("res://tests/b_util.gd")
var w: World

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
	var states := [[0, 0.0], [PMsg.F_SWIM, 3.0], [PMsg.F_SWIM, 0.0], [PMsg.F_SEATED, 0.0], [PMsg.F_SEATED | PMsg.F_SIT_FLOOR, 0.0]]
	var avatars: Array[Avatar] = []
	for i in states.size():
		var a := Avatar.new(); a.show_tag = false; w.add_child(a); a.set_skin(i % 5)
		a.global_position = Vector3(-4.0 + i * 2.0, 0.0, 0.0)
		avatars.append(a)
	for k in 90:
		for i in states.size():
			var fl: int = PMsg.F_ALIVE | PMsg.F_GROUND | int(states[i][0])
			avatars[i].update_motion(0.016, Vector3(0, 0, -states[i][1]), -PI / 2.0, 0.0, fl)
		await get_tree().process_frame
	var cam := Camera3D.new(); cam.fov = 40.0; w.add_child(cam); cam.current = true
	cam.global_position = Vector3(0, 0.9, 11.0)
	cam.look_at(Vector3(0, 0.8, 0), Vector3.UP)
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_u_pose.png")
	get_tree().quit(0)
