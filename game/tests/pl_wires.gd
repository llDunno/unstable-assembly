extends Node
## Wires (docs/POLISH.md, the review of wave A): a dashed or dotted wire costs about what a solid one costs, and its gaps are cut
## by the shader. Headless: the cost of building 100 ribbons of each kind. With --shot=<png> (./gd shot, a window) it also draws
## the three kinds and saves a picture to look at.
##   ./gd run -- --no-ui --no-save --test=res://tests/pl_wires.gd
##   ./gd shot 40 -- --no-ui --no-save --no-vsync --test=res://tests/pl_wires.gd --shot=<absolute png>
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[pl-wires] ", "ok   " if ok else "FAIL ", what)

func _ready() -> void:
	var wv := WireView.new(); add_child(wv)
	wv.set_process(false)   # the view clears its mesh every frame; this test draws by hand
	wv.build_material()
	var cam_pos := Vector3(0, 1, 8)
	var best := {}
	for kind: String in ["number", "string", "vector"]:
		for len_m: float in [5.0, 12.0]:
			var t_best := 1.0e18
			for rep in 5:
				wv._mesh.clear_surfaces(); wv._drawn = 0
				wv._mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
				var t0 := Time.get_ticks_usec()
				for i in 100: wv.draw_one(Vector3(i * 0.01, 0, 0), Vector3(len_m + i * 0.01, 0.5, 0), kind, cam_pos)
				t_best = minf(t_best, float(Time.get_ticks_usec() - t0))
				wv._mesh.surface_end()
			best["%s_%d" % [kind, int(len_m)]] = t_best / 100.0
			print("[pl-wires] %s wire %d m: %.1f us each, %d segments in the last 100" % [kind, int(len_m), t_best / 100.0, wv._drawn])
			check(wv._drawn <= 100 * 12, "%s %d m: at most 12 pieces a wire (%d for 100)" % [kind, int(len_m), wv._drawn])
	for kind: String in ["string", "vector"]:
		for len_m: int in [5, 12]:
			var ratio: float = best["%s_%d" % [kind, len_m]] / maxf(best["number_%d" % len_m], 0.001)
			check(ratio < 2.0, "a %s wire of %d m costs %.2f times a solid one (it was 5 to 7 times)" % [kind, len_m, ratio])
	check(wv.material_override is ShaderMaterial and WireView.SHADER.contains("discard"), "the gaps are cut by the shader")
	if Config.args.has("shot"): await _picture(wv)
	print("[pl-wires] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(1 if fails else 0)

func _picture(wv: WireView) -> void:
	var cam := Camera3D.new(); add_child(cam); cam.current = true
	cam.position = Vector3(2.5, 0.6, 5.0); cam.look_at(Vector3(2.5, -0.3, 0.0))
	var sky := WorldEnvironment.new(); sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR; sky.environment.background_color = Color(0.18, 0.2, 0.24)
	add_child(sky)
	wv._mesh.clear_surfaces()
	wv._mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var y := 0.0
	for kind: String in ["number", "string", "vector"]:
		wv.draw_one(Vector3(0, y, 0), Vector3(5, y, 0), kind, cam.global_position)
		y -= 0.4
	wv._mesh.surface_end()
	for i in 6: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(str(Config.args.shot))
	print("[pl-wires] saved ", Config.args.shot)
