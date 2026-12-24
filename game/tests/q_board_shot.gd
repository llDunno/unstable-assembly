extends Node
## One picture from the spawn, which faces the record board: ./gd shot 40 -- --host --port=26070 --no-save --map=arena --mode=sandbox --nohud --test=res://tests/q_board_shot.gd
## Saves shots/board_<map>.png
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://").path_join("../shots"))
	while Game.me() == null or not Game.me().ready or Game.world == null: await get_tree().process_frame
	await get_tree().create_timer(3.0).timeout
	if Config.args.has("nohud"):
		for h in get_tree().root.find_children("*", "CanvasLayer", true, false): (h as CanvasLayer).visible = false
	var w := Game.world
	var board: Node3D = w.decor.get_node("RecordBoard")
	var from := Game.me().position
	var d := board.global_position + Vector3(0, 2.2, 0) - (from + Vector3.UP * 1.62)
	w.players.local.yaw = atan2(-d.x, -d.z); w.players.local.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	print("[q] board at ", board.global_position, " player at ", from, " distance ", from.distance_to(board.global_position))
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shots/board_%s.png" % Game.map_id)
	get_tree().quit(0)
