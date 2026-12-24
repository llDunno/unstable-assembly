extends Node
func _ready() -> void: _run()
func _run() -> void:
	await get_tree().create_timer(0.5).timeout
	var w: World = Game.world
	var b := Vector3(64, 18, 64)
	for from in [Vector3(51.3, 14, 54.4), Vector3(77.9, 13, 75.4), Vector3(78.1, 9, 49.8), Vector3(49.8, 19, 49.8), Vector3(55, 18, 64)]:
		print("[test] path_exists ", from, " -> ", w.npcs.path_exists(from, b), " ground y at col ", w.voxels.height_at(int(from.x), int(from.z)))
	for z in range(50, 66, 2):
		var row := ""
		for x in range(46, 66, 1): row += "%2d " % w.voxels.height_at(x, z)
		print("[test] z=%d: %s" % [z, row])
	get_tree().quit(0)
