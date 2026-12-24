extends Node
## NX_play: pictures of the 8 x 8 pads of Stack Pads and Topout: the whole pad with its stair and the player on it.
## ./gd shot 60 -- --host --map=stackpads --mode=skystack --port=P --no-save --test=res://tests/np_pads_shot.gd --out=<dir>
var OUT := ProjectSettings.globalize_path("res://").path_join("../scratch/np_pads").simplify_path()

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	preload("res://tests/b_util.gd").shot_window(get_window())
	get_tree().create_timer(50.0).timeout.connect(func(): print("[np_pads] timeout"); get_tree().quit(1))
	await get_tree().create_timer(5.0).timeout
	var w := Game.world; var l := w.players.local
	var map := Game.map_id
	l.set_noclip(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	l.bot = {"move": Vector2.ZERO}
	var pads: Array = w.map.points("pads")
	var me := Game.me()
	var pad: Vector3 = pads[w.mode.pad_of(me)]
	var c := pad + Vector3(4, 0, 4)
	await _view(l, c + Vector3(-9, 9, -12), c, map + "_pad_overview")
	await _view(l, c + Vector3(0, 4, -7), c + Vector3(0, 0.5, 0), map + "_pad_front")
	await _view(l, pad + Vector3(4, 12, 4), pad + Vector3(4, 0, 4.2), map + "_pad_top")
	await _view(l, pads[0] + Vector3(-18, 14, -24), (pads[1] as Vector3) + Vector3(4, 0, 4), map + "_two_pads")
	# a player standing on the pad, seen from outside (the own body is not drawn in the first-person views above)
	var av := Avatar.new(); av.show_tag = false; w.add_child(av)
	av.set_view({"outfit": WardrobeHub.default_look(5), "team_color": Color(0, 0, 0, 0), "key": "np_pad"}, 0)
	av.global_position = pad + Vector3(4.0, 0.0, 4.0); av.rotation.y = PI
	av.update_motion(0.016, Vector3.ZERO, av.rotation.y, 0.0, PMsg.F_ALIVE | PMsg.F_GROUND)
	await _view(l, pad + Vector3(4.0, 3.2, -3.5), pad + Vector3(4.0, 1.0, 4.0), map + "_player_on_pad")
	await _view(l, pad + Vector3(-5.0, 7.0, -5.0), pad + Vector3(4.0, 0.0, 4.0), map + "_player_on_pad_far")
	print("[np_pads] done ", map)
	get_tree().quit(0)

func _view(l: LocalController, from: Vector3, at: Vector3, name_: String) -> void:
	l.global_position = from
	var d := (at - from).normalized()
	l.yaw = atan2(-d.x, -d.z); l.pitch = asin(d.y)
	l.velocity = Vector3.ZERO
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OUT, name_])
