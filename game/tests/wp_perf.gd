extends Node
## Weak-PC measurement (docs/plans/WEAK_PCS.md step 0): one fixed camera path, one setting switched at a time, everything read per variant.
##   ./gd shot 120 --rule-scale=0.2 -- --host --port=35041 --no-save --no-vsync --map=meadow --mode=sandbox --test=res://tests/wp_perf.gd [--q=2] [--variants=base,sky_time,...] [--frames=300] [--size=1280x720]
## Every variant is measured over the same number of frames (default 300) and the camera turns exactly one full circle in them, so every variant sees the same views at any frame rate.
## Draw calls, triangles and objects are the average over the window. Needs a renderer (./gd shot). Prints one line per variant:
##   [wp] map= q= variant= frames avg p50 p95 max (ms of wall time per frame) | gpu cpu (ms, the viewport's own render timers) | script physics (ms, Performance) | draws tris objs | vmem tmem (MB) | static mem (MB) nodes
## Variants (all start from the current level and are switched back afterwards):
##   base            as the game is
##   sky_time        the sky shader reads TIME again, as before A1 (the engine then rebuilds the sky lighting map every frame)
##   ssao_off        ssao_on     msaa_off      msaa_2x       fxaa_off     shadows_off    cascades2     glow_off
##   sdfgi_off       ssil_off    vol_off       res75         res50
## A change is real only if it is larger than the spread of three runs. Run with no other Godot process on the PC, or say the numbers are noisy.
const ALL := ["base", "sky_time", "ssao_off", "ssao_on", "msaa_off", "msaa_2x", "fxaa_off", "shadows_off", "cascades2", "glow_off", "sdfgi_off", "ssil_off", "vol_off", "res75", "res50", "base"]
var _times: Array[float] = []
var _gpu := 0.0
var _cpu := 0.0
var _n := 0
var _on := false
var _frame := 0
var _step := 0.0   ## yaw per frame: one full turn per measured window
var _draws := 0.0
var _tris := 0.0
var _objs := 0.0
var _yaw0 := 0.0
var _gfx: GfxEnv
var _orig_shader: Shader

func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var sz := str(Config.args.get("size", "1280x720")).split("x")
	if sz.size() == 2: DisplayServer.window_set_size(Vector2i(int(sz[0]), int(sz[1])))
	get_tree().create_timer(float(Config.args.get("limit", 200.0))).timeout.connect(func(): print("[wp] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _process(dt: float) -> void:
	_frame += 1
	var w := Game.world
	if w != null and w.players != null and w.players.local != null:
		w.players.local.yaw = _yaw0 + float(_frame) * _step    # the same path in every variant: fixed step per frame, _frame restarts at 0 in each window
	if _on:
		_times.append(dt)
		var vp := get_viewport().get_viewport_rid()
		_gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp); _cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp); _n += 1
		_draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME); _tris += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME); _objs += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)

func _apply(v: String, on: bool) -> void:
	var env := _gfx.env; var vp := get_viewport()
	match v:
		"sky_time":
			if on:
				_orig_shader = _gfx.sky_mat.shader
				var sh := Shader.new()
				sh.code = _orig_shader.code.replace("global uniform float cloud_time;", "").replace("cloud_time", "TIME")
				_gfx.sky_mat.shader = sh
			else: _gfx.sky_mat.shader = _orig_shader
		"ssao_off": env.ssao_enabled = not on and Quality.ssao()
		"ssao_on": env.ssao_enabled = on or Quality.ssao()
		"msaa_off": vp.msaa_3d = Viewport.MSAA_DISABLED if on else (Viewport.MSAA_2X if Quality.msaa() else Viewport.MSAA_DISABLED)
		"msaa_2x": vp.msaa_3d = Viewport.MSAA_2X if on else (Viewport.MSAA_2X if Quality.msaa() else Viewport.MSAA_DISABLED)
		"fxaa_off": vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if on or not Quality.fxaa() else Viewport.SCREEN_SPACE_AA_FXAA
		"shadows_off": _gfx.sun.shadow_enabled = not on and Quality.shadows()
		"cascades2": _gfx.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if on else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		"glow_off": env.glow_enabled = not on and Quality.glow()
		"sdfgi_off": env.sdfgi_enabled = not on and Quality.sdfgi()
		"ssil_off": env.ssil_enabled = not on and Quality.ssil()
		"vol_off": env.volumetric_fog_enabled = not on and Quality.volumetric()
		"res75": vp.scaling_3d_scale = 0.75 if on else 1.0
		"res50": vp.scaling_3d_scale = 0.5 if on else 1.0

func _measure(label: String, frames: int) -> void:
	await get_tree().create_timer(1.5).timeout
	_step = TAU / float(frames)
	_times.clear(); _gpu = 0.0; _cpu = 0.0; _n = 0; _draws = 0.0; _tris = 0.0; _objs = 0.0; _frame = 0; _on = true
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	while _n < frames: await get_tree().process_frame
	_on = false
	var s := _times.duplicate(); s.sort()
	var sum := 0.0
	for t in s: sum += t
	var avg := sum / maxf(1.0, s.size())
	var m := func(k: Performance.Monitor) -> float: return Performance.get_monitor(k)
	print("[wp] map=%s q=%d variant=%s frames=%d avg=%.2f p50=%.2f p95=%.2f max=%.2f | gpu=%.2f cpu=%.2f | script=%.2f physics=%.2f | draws=%d tris=%d objs=%d | vmem=%.0f tmem=%.0f | mem=%.0f nodes=%d" % [
		Config.args.get("map", "?"), Quality.level(), label, s.size(), avg * 1000.0, s[int(s.size() * 0.5)] * 1000.0, s[int(s.size() * 0.95)] * 1000.0, s[s.size() - 1] * 1000.0,
		_gpu / maxf(1.0, _n), _cpu / maxf(1.0, _n), m.call(Performance.TIME_PROCESS) * 1000.0, m.call(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		int(_draws / maxf(1.0, _n)), int(_tris / maxf(1.0, _n)), int(_objs / maxf(1.0, _n)),
		m.call(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, m.call(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		m.call(Performance.MEMORY_STATIC) / 1048576.0, int(m.call(Performance.OBJECT_NODE_COUNT))])

func _run() -> void:
	while Game.world == null or Game.me() == null or not Game.me().ready or Game.world.players.local == null: await get_tree().process_frame
	_gfx = Game.world.get_node_or_null("Gfx") as GfxEnv
	if _gfx == null: print("[wp] FAIL no Gfx (needs a renderer: ./gd shot)"); get_tree().quit(1); return
	_yaw0 = Game.world.players.local.yaw
	await get_tree().create_timer(8.0).timeout   # the first-run check of the menu may still pick a level by itself in the first seconds
	Config.set_setting("quality", int(Config.args.get("q", 2)))
	await get_tree().create_timer(2.0).timeout
	if Config.args.has("dungeon"):   # A4: load N different dungeon pieces: time, graphics memory and texture memory they cost
		var files: Array = []
		for f in DirAccess.get_files_at("res://assets/models/dungeon/"): if f.ends_with(".gltf.glb"): files.append(f)
		files.sort()
		var n := mini(int(Config.args.dungeon), files.size())
		var t0 := Time.get_ticks_usec()
		var m0 := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED); var v0 := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)
		var s0 := Performance.get_monitor(Performance.MEMORY_STATIC)
		var base_pos: Vector3 = Game.world.players.local.global_position
		for i in n:
			var inst := (load("res://assets/models/dungeon/" + files[i * files.size() / n]) as PackedScene).instantiate() as Node3D
			Game.world.add_child(inst); inst.global_position = base_pos + Vector3(float(i % 20) * 2.0, 0.0, -10.0 - float(i / 20) * 2.0)
		var t1 := Time.get_ticks_usec()
		await get_tree().create_timer(2.0).timeout
		print("[wp] dungeon pieces=%d load+instance=%.0f ms  tex mem +%.1f MB  video mem +%.1f MB  static mem +%.1f MB" % [n, (t1 - t0) / 1000.0, (Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) - m0) / 1048576.0,
			(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) - v0) / 1048576.0, (Performance.get_monitor(Performance.MEMORY_STATIC) - s0) / 1048576.0])
	var frames := maxi(30, int(Config.args.get("frames", 300)))
	var list: Array = str(Config.args.variants).split(",") if Config.args.has("variants") else ALL
	for v: String in list:
		_apply(v, true)
		await _measure(v, frames)
		_apply(v, false)
	print("[wp] PASS")
	get_tree().quit(0)
