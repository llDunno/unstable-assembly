extends Node
## Frame time with sixteen differently dressed players (needs rendering):
##   ./gd shot 100 -- --no-ui --no-save --wardrobe-dir=user://x0_perf --test=res://tests/x0_perf.gd
## Each character walks in place with its own animation; it prints build time, average and worst frame, draw calls and triangles.
const U := preload("res://tests/x0_util.gd")
const C := preload("res://tests/x2_util.gd")

func _ready() -> void:
	get_tree().create_timer(95.0).timeout.connect(func(): print("[perf] timeout"); get_tree().quit(1))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var world := Node3D.new(); add_child(world)
	var cam := Camera3D.new(); world.add_child(cam)
	cam.position = Vector3(0, 3.0, 11); cam.look_at(Vector3(0, 1.0, 0)); cam.current = true
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-45, 30, 0); sun.shadow_enabled = true; world.add_child(sun)
	var floor_mesh := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(60, 60); floor_mesh.mesh = pm; world.add_child(floor_mesh)
	for _i in 5: await get_tree().process_frame
	var avatars: Array[Avatar] = []
	var looks: Array[Outfit] = []
	for i in 16:
		var a := Avatar.new(); a.show_tag = false; world.add_child(a)
		a.position = Vector3(-7.0 + (i % 8) * 2.0, 0, -2.5 * (i / 8))
		avatars.append(a)
		looks.append(U.look(i))
	await get_tree().process_frame
	for a in avatars: a.set_skin(0)      ## what a player has before its look arrives
	for _i in 3: await get_tree().process_frame
	var worst_build := 0.0
	var frames := 0
	var t0 := Time.get_ticks_usec()
	var last := t0
	while frames < 60 and avatars.any(func(a: Avatar): return not a.look_key.begins_with("p")):
		for i in 16: avatars[i].set_view({"outfit": looks[i], "team_color": Color(0, 0, 0, 0), "key": "p%d" % i}, 0)
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst_build = maxf(worst_build, (now - last) / 1000.0); last = now
		frames += 1
	var build_ms := (Time.get_ticks_usec() - t0) / 1000.0
	var tris := 0
	for a in avatars: tris += int(a._model.get_meta("tris"))
	print("[perf] 16 different looks arriving together: built over %d frames, %.0f ms in all, worst frame %.0f ms; %d triangles of clothes and items in all" % [frames, build_ms, worst_build, tris])
	for _i in 30: await get_tree().process_frame
	var r_near := await _measure("16 different looks, walking", avatars, 0.0)
	for a in avatars: a.update_motion(0.016, Vector3(0, 0, -2.0), 0.0, 0.0, PMsg.F_ALIVE | PMsg.F_GROUND)
	for _k in 12:
		for i in 16: avatars[i].set_view({"outfit": looks[i], "team_color": Color(0, 0, 0, 0), "key": "p%d" % i}, 2)
		for a in avatars: a._lod_since -= 5000
		await get_tree().process_frame
	var r_far := await _measure("the same, far detail", avatars, 2.0)
	var bare := 0
	for _k in 12:
		for i in 16: avatars[i].set_view({"outfit": Outfit.default_for(i % 7), "team_color": Color(0, 0, 0, 0), "key": "b%d" % i}, 0)
		for a in avatars: a._lod_since -= 5000
		await get_tree().process_frame
	var r_bare := await _measure("16 plain characters for comparison", avatars, 0.0)
	var ok: bool = r_near.avg_ms < 33.0 and r_near.worst_ms < 120.0 and worst_build < 120.0
	print("[perf] %s: 16 looks average frame %.1f ms (plain characters %.1f ms), worst %.1f ms" % ["PASS" if ok else "FAIL", r_near.avg_ms, r_bare.avg_ms, r_near.worst_ms])
	get_tree().quit(0 if ok else 1)

func _measure(label: String, avatars: Array[Avatar], _x: float) -> Dictionary:
	for _i in 20: await get_tree().process_frame
	var times: Array[float] = []
	var last := Time.get_ticks_usec()
	for f in 120:
		for a in avatars: a.update_motion(0.016, Vector3(0, 0, -2.0), 0.0, 0.0, PMsg.F_ALIVE | PMsg.F_GROUND)
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0); last = now
	var sum := 0.0
	var worst := 0.0
	for t in times: sum += t; worst = maxf(worst, t)
	var calls := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var prims := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	var avg := sum / times.size()
	print("[perf] %s: average frame %.1f ms, worst %.1f ms, %d draw calls, %d triangles on screen" % [label, avg, worst, calls, prims])
	return {"avg_ms": avg, "worst_ms": worst}
