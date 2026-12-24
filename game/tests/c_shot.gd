extends Node
## Screenshot scene: the host (local player) plus two bots (c_game.gd --scn=shot --role=stand|run) on a test floor.
## Run with ./gd shot 90 -- --host --no-ui --no-save --port=25310 --test=res://tests/c_shot.gd; PNGs land next to game/.
var _prefix := ""

func _ready() -> void:
	_prefix = Config.args.get("prefix", "shot_c")
	if Game.world: _setup()
	Game.session_started.connect(_setup)
	get_tree().create_timer(80.0).timeout.connect(func(): print("[test] FAIL shot timeout"); get_tree().quit(1))
	_run()

func _setup() -> void:
	var w := Game.world
	var floor_body := StaticBody3D.new(); floor_body.collision_layer = Layers.WORLD; floor_body.set_meta("kind", "decor")
	var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(100, 1, 100); cs.shape = bs
	floor_body.add_child(cs)
	var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(100, 1, 100)
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.42, 0.55, 0.38); bm.material = mat
	mi.mesh = bm; floor_body.add_child(mi)
	w.add_child(floor_body); floor_body.global_position = Vector3(64, 19.5, 64)
	for i in 6:  # one-metre cubes along a line as a scale reference
		var b := MeshInstance3D.new(); var m := BoxMesh.new(); m.size = Vector3.ONE
		var bmat := StandardMaterial3D.new(); bmat.albedo_color = Color.from_hsv(i / 6.0, 0.6, 0.9); m.material = bmat
		b.mesh = m; w.add_child(b); b.global_position = Vector3(58, 20.5 + (i % 2) * 1.0 * 0, 54.0 - i * 2.0)

func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://../%s_%s.png" % [_prefix, name])
	print("[shot] saved ", name, " ", img.get_size())

func _run() -> void:
	var w: World
	while true:
		await get_tree().create_timer(0.5).timeout
		w = Game.world
		var ready := Game.players.values().filter(func(p: PlayerInfo): return p.ready and p.alive)
		if w != null and w.players.local != null and ready.size() >= 3: break
	Game.hotbar[0] = "weapon:blaster"; Game.select(0)
	var c := w.players.local
	c.bot = {"yaw": 0.0, "pitch": -0.06}
	await get_tree().create_timer(6.5).timeout
	await _snap("fp")
	c.bot = {"yaw": 0.0, "pitch": 0.45}
	await get_tree().create_timer(0.4).timeout
	await _snap("fp_sky")
	c.bot = {"yaw": 0.0, "pitch": -0.06, "primary": true}
	await get_tree().physics_frame
	await get_tree().physics_frame
	c.bot = {"yaw": 0.0, "pitch": -0.06}
	await _snap("fp_fire")
	c.bot = {"yaw": 0.0, "pitch": -0.06}
	c.third = true
	await get_tree().create_timer(0.6).timeout
	await _snap("tp")
	var stand: Node3D
	for p: PlayerInfo in Game.players.values():
		if p.name == "Stand": stand = w.players.node_of(p.id)
	var fwd := Vector3(-sin(0.6), 0, -cos(0.6))
	var base := stand.global_position
	var pole := MeshInstance3D.new(); var pm := BoxMesh.new(); pm.size = Vector3(0.06, 1.8, 0.06)
	var pmat := StandardMaterial3D.new(); pmat.albedo_color = Color(1, 0.1, 0.1); pm.material = pmat; pole.mesh = pm
	w.add_child(pole); pole.global_position = base + fwd.cross(Vector3.UP) * 0.8 + Vector3(0, 0.9, 0)
	var me := Game.me()
	var spot := base + fwd * 3.4
	w.players.teleport(me, Transform3D(Basis.from_euler(Vector3(0, 0.6 + PI, 0)), spot))
	c.bot = {"yaw": 0.6 + PI, "pitch": -0.05}
	c.third = false
	await get_tree().create_timer(1.5).timeout
	await _snap("close")
	c.third = true
	await get_tree().create_timer(0.6).timeout
	await _snap("close_tp")
	print("[test] PASS shots taken")
	get_tree().quit(0)
