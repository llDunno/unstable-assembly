extends Node
## Frame time of 60 undead in view, new (NpcView) against the old KayKit view (NpcView, copy of the previous npc_view.gd).
## ./gd shot 100 -- --no-ui --no-save --test=res://tests/c2_perf.gd --mode=new|old --n=60
var cam: Camera3D
func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func(): print("[c2perf] timeout"); get_tree().quit(1))
	var mode := "new"; var n := int(Config.args.get("n", 60))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED); Engine.max_fps = 0; cam = Camera3D.new(); add_child(cam); cam.current = true; cam.position = Vector3(0, 1.7, 0); cam.fov = 75
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-48, 35, 0); sun.shadow_enabled = true; add_child(sun)
	var we := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.6, 0.7, 0.8)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.7, 0.7, 0.7); we.environment = e; add_child(we)
	var fl := MeshInstance3D.new(); var pl := PlaneMesh.new(); pl.size = Vector2(300, 300); fl.mesh = pl; add_child(fl)
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	var views := []
	var t0 := Time.get_ticks_usec()
	for i in n:
		var k: String = NpcKinds.IDS[i % 5]
		var ang := rng.randf_range(-0.7, 0.7); var dist := rng.randf_range(6.0, 70.0) if i >= 8 else rng.randf_range(5.0, 10.0)
		var pos := Vector3(sin(ang), 0, -cos(ang)) * dist
		var v: Node3D
		if mode == "new":
			v = NpcView.new(); add_child(v); (v as NpcView).setup(i, k, pos, rng.randf() * TAU)
			(v as NpcView).push(pos, rng.randf() * TAU, 1 if k != "runner" else 2)
		else:
			v = NpcView.new(); add_child(v); (v as NpcView).setup(i, k, pos, rng.randf() * TAU)
			(v as NpcView).push(pos, rng.randf() * TAU, 1)
		views.append(v)
	print("[c2perf] %s: %d views created in %.0f ms" % [mode, n, (Time.get_ticks_usec() - t0) / 1000.0])
	for f in 60: await get_tree().process_frame
	var frame := 0; var step_us := 0.0; var wall := Time.get_ticks_usec(); var frames := 300
	var worst := 0.0; var last := Time.get_ticks_usec()
	for f in frames:
		var s0 := Time.get_ticks_usec()
		frame += 1
		for v in views:
			var d2: float = (v as Node3D).position.distance_squared_to(cam.position)
			var lod := 0 if d2 < 144.0 else (2 if d2 < 900.0 else (4 if d2 < 3600.0 else 8))
			if mode == "new": (v as NpcView).step(1.0 / 60.0, frame, lod, d2)
			else: (v as NpcView).step(1.0 / 60.0, frame, lod)
		step_us += Time.get_ticks_usec() - s0
		await get_tree().process_frame
		var now := Time.get_ticks_usec(); worst = maxf(worst, now - last); last = now
	var total := (Time.get_ticks_usec() - wall) / 1000.0 / frames
	var rd := RenderingServer.get_rendering_info
	print("[c2perf] %s n=%d: step %.2f ms/frame, frame %.2f ms (worst %.1f), triangles drawn %d, draw calls %d, objects %d" % [mode, n, step_us / frames / 1000.0, total, worst / 1000.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)])
	print("[c2perf] static mem %.0f MB, video mem %.0f MB, texture mem %.0f MB" % [OS.get_static_memory_usage() / 1048576.0, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0])
	if Config.args.has("png"):      # --png=<prefix>: the crowd as the player sees it, and from above
		var pre := str(Config.args["png"])
		for _i in 3: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://../%s_view.png" % pre)
		cam.position = Vector3(0, 16, 12); cam.look_at(Vector3(0, 0, -28)); cam.fov = 60
		for _i in 3: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("res://../%s_above.png" % pre)
	get_tree().quit()
