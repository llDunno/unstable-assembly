extends Node
## Pictures of the Frontier map near and far (see docs/LARGE_WORLDS.md). Run through ./gd shot, from the work folder:
##   ./gd shot 120 -- --host --port=26650 --no-save --map=frontier --world-size=huge --world-dir=<dir> --seed=4242 --test=res://tests/w_shots.gd --out=hi [--q=0]
## Saves shots/w_<out>_<scene>.png next to game/.
var out := "hi"

func _ready() -> void:
	out = str(Config.args.get("out", "hi"))
	if Config.args.has("q"): Config.set_setting("quality", int(Config.args.q))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://").path_join("../shots"))
	get_tree().create_timer(170.0).timeout.connect(func(): print("[w] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shots/w_%s_%s.png" % [out, n])

func _go(pos: Vector3, yaw: float, pitch: float) -> void:
	var w := Game.world
	w.players.teleport(Game.me(), Transform3D(Basis.from_euler(Vector3(0, yaw, 0)), pos))
	await _wait(0.5)
	w.players.local.yaw = yaw; w.players.local.pitch = pitch
	for i in 40:
		await _wait(0.5)
		if w.voxels.streamer.collision_ready(pos) and i > 6: break
	await _wait(2.0)

func _run() -> void:
	await _wait(6.0)
	var w := Game.world
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false): (n as CanvasLayer).visible = false
	var m := w.map
	var sea := m.sea_level()
	var peak := Vector2.ZERO; var best := -1e9
	var lake := Vector2.ZERO; var lake_d := 1e9
	var c := Vector2(w.voxels.size.x, w.voxels.size.z) * 0.5
	for gz in range(64, w.voxels.size.z - 64, 32):
		for gx in range(64, w.voxels.size.x - 64, 32):
			var h: float = m.far_sample(gx, gz).h
			if h > best: best = h; peak = Vector2(gx, gz)
			if h > sea + 1.0 and h < sea + 3.0:
				var wet := false
				for o: Vector2 in [Vector2(12, 0), Vector2(-12, 0), Vector2(0, 12), Vector2(0, -12)]:
					if m.far_sample(gx + o.x, gz + o.y).h < sea - 2.0: wet = true
				if wet and Vector2(gx, gz).distance_to(c) < lake_d: lake_d = Vector2(gx, gz).distance_to(c); lake = Vector2(gx, gz)
	print("[w] peak ", peak, " h=", best, " lake shore ", lake, " sea ", sea)
	var sp: Vector3 = m.spawns(0)[0].origin
	await _go(sp + Vector3(0, 1, 0), 0.6, -0.08); await _snap("near")
	await _go(sp + Vector3(0, 1, 0), 2.6, 0.02); await _snap("near2")
	var dir := (c - peak).normalized() if c.distance_to(peak) > 1.0 else Vector2.RIGHT
	var vp := peak + dir * 28.0
	await _go(Vector3(vp.x, m.far_sample(vp.x, vp.y).h + 2.0, vp.y), atan2(-dir.x, -dir.y), -0.1); await _snap("mountain")
	await _go(Vector3(lake.x, m.far_sample(lake.x, lake.y).h + 2.0, lake.y), 0.0, -0.1); await _snap("lake")
	var ex := 70.0
	var ez := c.y
	await _go(Vector3(ex, m.far_sample(ex, ez).h + 2.0, ez), PI / 2.0, -0.05); await _snap("edge")
	print("[w] shots PASS")
	get_tree().quit(0)
