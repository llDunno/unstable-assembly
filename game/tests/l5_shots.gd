extends Node
## Screenshots of one map from the viewpoints a map lists in tests/l5_views.json: ./gd shot 60 -- --no-ui --host --no-save --port=31401 --map=harbour --test=res://tests/l5_shots.gd
var _cam: Camera3D

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func() -> void: print("[l5_shots] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	var map_id: String = Config.args.get("map", "harbour")
	while Game.world == null: await get_tree().process_frame
	var w := Game.world
	var t0 := Time.get_ticks_msec()
	while not w.voxels.is_idle() or Time.get_ticks_msec() - t0 < 2500: await get_tree().process_frame
	_cam = Camera3D.new(); _cam.fov = 72; _cam.far = 600; w.add_child(_cam); _cam.current = true
	var views: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/l5_views.json")).get(map_id, [])
	var dir := ProjectSettings.globalize_path("res://../shots")
	DirAccess.make_dir_recursive_absolute(dir)
	var n := 0
	for v: Array in views:
		_cam.position = Vector3(v[0], v[1], v[2]); _cam.look_at(Vector3(v[3], v[4], v[5]))
		for i in 6: await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/%s_%d.png" % [dir, map_id, n]); n += 1
	print("[l5_shots] PASS saved %d shots" % n)
	get_tree().quit(0)
