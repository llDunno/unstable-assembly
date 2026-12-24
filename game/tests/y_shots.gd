extends Node
## Screenshots of the wasteland (and later the modes' HUD): hosts a listen game on --map, flies a camera through views and
## saves PNGs to <work>/shots/y_<tag>_<n>.png. Args: --tag=name, --set=ground|air|poi.
## Run: ./gd shot 70 -- --no-ui --host --no-save --port=26401 --map=wasteland --test=res://tests/y_shots.gd --tag=day
const SETS := {
	"air": [[Vector3(64, 46, -10), Vector3(64, 16, 70)], [Vector3(-8, 40, 64), Vector3(90, 16, 64)], [Vector3(136, 44, 136), Vector3(40, 16, 40)]],
	"ground": [[Vector3(44, 21, 70), Vector3(60, 19, 64)], [Vector3(78, 21, 63), Vector3(100, 20, 64)], [Vector3(56, 24, 62), Vector3(24, 24, 56)],
		[Vector3(36, 22, 12), Vector3(32, 21, 22)], [Vector3(90, 22, 100), Vector3(98, 20, 106)], [Vector3(84, 21, 36), Vector3(102, 17, 24)]],
	"poi": [[Vector3(20, 24, 70), Vector3(26, 20, 100)], [Vector3(66, 24, 40), Vector3(26, 38, 58)], [Vector3(60, 26, 100), Vector3(62, 12, 100)], [Vector3(70, 20, 52), Vector3(62, 12, 66)]],
}
var _cam: Camera3D

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void: print("[y_shots] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	while Game.world == null: await get_tree().process_frame
	var w := Game.world
	var t0 := Time.get_ticks_msec()
	while not w.voxels.is_idle() or Time.get_ticks_msec() - t0 < 2500: await get_tree().process_frame
	_cam = Camera3D.new(); _cam.fov = 75; _cam.far = 500; w.add_child(_cam); _cam.current = true
	var tag: String = Config.args.get("tag", "day")
	if tag.begins_with("night"): _night(w)
	for p: Dictionary in w.map.initial_props():
		var vis := Registry.prop_visual(p.id); vis.transform = p.xf; w.add_child(vis)
	var dir := ProjectSettings.globalize_path("res://../shots")
	DirAccess.make_dir_recursive_absolute(dir)
	var n := 0
	for set_name: String in str(Config.args.get("set", "air,ground,poi")).split(","):
		for v: Array in SETS[set_name]:
			_cam.position = v[0]; _cam.look_at(v[1])
			for i in 10: await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png("%s/y_%s_%d.png" % [dir, tag, n]); n += 1
	print("[y_shots] PASS saved %d shots" % n)
	get_tree().quit(0)

func _night(w: World) -> void:
	var dn := YDayNight.new(); add_child(dn)
	if dn.attach(w): dn.set_time(float(Config.args.get("time", 800.0)))
