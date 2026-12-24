extends Node
## Picture: lying in beds. ./gd shot 40 -- --host --map=void --port=32905 --no-save --no-ui --test=res://tests/g1_shot_lie.gd
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
var w: World

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func _ready() -> void:
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(60, 60)
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.45, 0.5, 0.42)
	pm.material = m; mi.mesh = pm
	w.add_child(mi)
	var me := T.player(1, Vector3(0, 0.05, 6))
	var bed := w.props.spawn("furniture_bed_single_a", Transform3D(Basis(), Vector3(0, 0.375, 0)), 1, true)
	var bed2 := w.props.spawn("dungeon_bed_decorated", Transform3D(Basis(), Vector3(4, 0.4, 0)), 1, true)
	await wait(0.4)
	U.aim_at(w, me, Vector3(1.5, 0.05, 0), bed.global_position)
	U.press_e(w, me)
	print("[shot] seated ", me.vehicle == bed.pid, " lie ", Seats.is_lie(bed.def_id, 0))
	var p2 := U.fake(w, 3050, Vector3(5.5, 0.05, 0))
	U.aim_at(w, p2, Vector3(5.5, 0.05, 0), bed2.global_position)
	U.press_e(w, p2)
	await wait(1.5)
	var cam := Camera3D.new(); cam.fov = 40.0; w.add_child(cam); cam.current = true
	cam.global_position = Vector3(2.0, 5.5, 3.0)
	cam.look_at(Vector3(2.0, 0.3, 0.0), Vector3.UP)
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_g1_lie_top.png")
	cam.global_position = Vector3(2.0, 1.6, 5.0)
	cam.look_at(Vector3(2.0, 0.4, 0.0), Vector3.UP)
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_g1_lie_side.png")
	get_tree().quit(0)
