extends Node
## Pictures from fixed cameras, to compare two builds (docs/plans/WEAK_PCS.md: "High looks the same"). Run with ./gd shot, one map per run:
##   ./gd shot 90 -- --host --port=35043 --no-save --no-vsync --seed=4242 --map=meadow --mode=sandbox --test=res://tests/wp_shots.gd --out=<absolute dir> [--q=2] [--size=1280x720] [--tag=new]
## Writes <out>/<map>_<tag>_<n>.png: the same six views (four ways round at eye height, one high, one low) from the spawn point, HUD hidden.
## The clouds are frozen at one time when the build has CloudClock (a build before A1 reads TIME and cannot be frozen: the clouds differ by a few pixels there).
var _cam: Camera3D

func _init() -> void:
	seed(4242)   # before anything picks a spawn point: the same spawn every run (pass --seed=4242 too, as tests/pl0_shots.gd does)

func _ready() -> void:
	var sz := str(Config.args.get("size", "1280x720")).split("x")
	if sz.size() == 2: DisplayServer.window_set_size(Vector2i(int(sz[0]), int(sz[1])))
	get_tree().create_timer(80.0).timeout.connect(func(): print("[wp_shots] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	while Game.world == null or Game.me() == null or not Game.me().ready or Game.world.players.local == null: await get_tree().process_frame
	await get_tree().create_timer(8.0).timeout
	Config.set_setting("quality", int(Config.args.get("q", 2)))
	if ResourceLoader.exists("res://gfx/cloud_clock.gd"): (load("res://gfx/cloud_clock.gd") as GDScript).set("fixed", 25.0)
	for c in get_parent().get_children(): if c is CanvasLayer: c.visible = false
	var w: Node3D = Game.world
	var me: Node3D = w.players.local
	me.visible = false
	var base: Vector3 = me.global_position
	_cam = Camera3D.new(); _cam.far = 1500.0; w.add_child(_cam); _cam.current = true
	if Config.args.has("dungeon"):   # a row of dungeon pieces (they share one texture since A4) in front of the first view
		var names := ["banner_blue", "barrel_large", "wall", "column", "floor_tile_large", "chest", "torch_lit", "table_long", "stairs"]
		var x := -4.0
		for nme in names:
			var path := "res://assets/models/dungeon/%s.gltf.glb" % nme
			if not ResourceLoader.exists(path): print("[wp_shots] no piece ", nme); continue
			var inst := (load(path) as PackedScene).instantiate() as Node3D
			w.add_child(inst); inst.global_position = base + Vector3(x, 0.0, -7.0); x += 1.6
	var views := []
	for i in (1 if Config.args.has("dungeon") else 4): views.append([base + Vector3(0, 1.7, 0), deg_to_rad(i * 90.0), -0.05])
	views.append([base + Vector3(0, 14, 0), 0.7, -0.55])
	views.append([base + Vector3(0, 0.6, 0), 2.4, 0.1])
	await get_tree().create_timer(3.0).timeout
	var n := 0
	for v in views:
		_cam.global_position = v[0]; _cam.rotation = Vector3(v[2], v[1], 0.0)
		for _i in 40: await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		var path := "%s/%s_%s_%d.png" % [str(Config.args.get("out", "scratch/shots")), str(Config.args.get("map", "map")), str(Config.args.get("tag", "x")), n]
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		img.save_png(path); n += 1
		print("[wp_shots] ", path, " ", img.get_size())
	print("[wp_shots] PASS")
	get_tree().quit(0)
