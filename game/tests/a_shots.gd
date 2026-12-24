extends Node
## Screenshot test: hosts a listen game on --map=<id>, flies a free camera to a few viewpoints and saves PNGs
## to <work>/shots/<map>_<n>.png. A 0.6 x 1.8 x 0.6 m red box stands near the first spawn as a scale reference.
## Run: ./gd shot 60 -- --no-ui --host --no-save --port=25150 --map=meadow --test=res://tests/a_shots.gd
const VIEWS := {
	"meadow": [[Vector3(20, 40, 20), Vector3(64, 14, 64)], [Vector3(64, 24, 44), Vector3(64, 20, 70)], [Vector3(80, 21, 66), Vector3(94, 17, 90)], [Vector3(100, 30, 110), Vector3(94, 16, 90)], [Vector3(58, 21, 62), Vector3(70, 19, 66)]],
	"flatgrass": [[Vector3(30, 32, 30), Vector3(64, 16, 64)], [Vector3(64, 19, 46), Vector3(64, 16, 64)], [Vector3(40, 19, 80), Vector3(70, 17, 62)]],
	"town": [[Vector3(10, 45, 10), Vector3(64, 16, 64)], [Vector3(50, 19, 66), Vector3(30, 17, 100)], [Vector3(55, 18.3, 53), Vector3(44, 16.5, 46)], [Vector3(43.5, 18.5, 48), Vector3(54, 16.5, 52)], [Vector3(64, 18.5, 101), Vector3(64, 17, 115)], [Vector3(64, 21.5, 108), Vector3(64, 16.5, 119)], [Vector3(64, 19, 60), Vector3(33, 17, 20)], [Vector3(64, 30, 125), Vector3(64, 16, 60)], [Vector3(72, 18.5, 80), Vector3(84, 16.5, 78)]],
	"arena": [[Vector3(64, 50, 10), Vector3(64, 16, 64)], [Vector3(28, 20, 64), Vector3(10, 17, 64)], [Vector3(64, 18, 40), Vector3(100, 17, 64)], [Vector3(100, 22, 90), Vector3(14, 17, 63)]],
	"stackpads": [[Vector3(64, 40, -10), Vector3(64, 8, 64)], [Vector3(30, 12, 40), Vector3(44, 10, 54)], [Vector3(62, 6, 70), Vector3(62, 6, 20)], [Vector3(10, 18, 8), Vector3(64, 8, 70)]],
}
var _cam: Camera3D

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func() -> void: print("[a_shots] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	var map_id: String = Config.args.get("map", "meadow")
	while Game.world == null: await get_tree().process_frame
	var w := Game.world
	var t0 := Time.get_ticks_msec()
	while not w.voxels.is_idle() or Time.get_ticks_msec() - t0 < 1500: await get_tree().process_frame
	print("[a_shots] world meshed %d ms after start" % (Time.get_ticks_msec() - t0))
	_cam = Camera3D.new(); _cam.fov = 70; _cam.far = 400; w.add_child(_cam); _cam.current = true
	var ref := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.6, 1.8, 0.6)
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.9, 0.1, 0.1); bm.material = mat
	ref.mesh = bm
	var sp: Transform3D = w.map.spawns(0)[0]
	ref.position = sp.origin + Vector3(0, 0.9, 0)
	w.add_child(ref)
	for p: Dictionary in w.map.initial_props():  # loose props are spawned by B's manager; show them here as plain visuals
		var vis := Registry.prop_visual(p.id); vis.transform = p.xf; w.add_child(vis)
	var dir := ProjectSettings.globalize_path("res://../shots")
	DirAccess.make_dir_recursive_absolute(dir)
	var views: Array = VIEWS.get(map_id, VIEWS.meadow).duplicate()
	views.append([sp.origin + Vector3(3, 1.7, 3), sp.origin + Vector3(0, 1, 0)])  # reference box close up
	var n := 0
	for v: Array in views:
		_cam.position = v[0]; _cam.look_at(v[1])
		for i in 8: await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/%s_%d.png" % [dir, map_id, n]); n += 1
	print("[a_shots] PASS saved %d shots" % n)
	get_tree().quit(0)
