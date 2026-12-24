extends Node
## Checks for the "mistakes and waste" step of docs/plans/WEAK_PCS.md (A1 sky clock, A2 settings change, A3 anti-aliasing, solid dress range). Runs headless:
##   ./gd run --rule-scale=0.2 -- --host --port=35042 --no-save --map=meadow --mode=sandbox --test=res://tests/wp_check.gd
var fails := 0
var _sum := 0.0
var _max := 0.0
var _count := false

func _process(dt: float) -> void:
	if _count: _sum += dt; _max = maxf(_max, dt)

func _check(ok: bool, what: String) -> void:
	print("[wp_check] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void: print("[wp_check] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	while Game.world == null or Game.me() == null or not Game.me().ready: await get_tree().process_frame
	var g := Game.world.get_node_or_null("Gfx") as GfxEnv
	if g == null: print("[wp_check] FAIL no Gfx"); get_tree().quit(1); return
	# A1: the sky shader must not read TIME (that makes the engine rebuild the sky lighting map every frame); the clock is a global parameter that moves
	var code := (g.sky_mat.shader as Shader).code
	var rx := RegEx.new(); rx.compile("\\bTIME\\b")
	var no_time := true
	for line in code.split("\n"):
		if not line.strip_edges().begins_with("//") and rx.search(line.split("//")[0]) != null: no_time = false
	_check(no_time, "A1: sky.gdshader does not read TIME")
	# the clock is the sum of the frame steps (not wall time): over 60 frames it must advance by the sum of those steps, whatever the frame rate is
	# (run with "--fixed-fps 60" and the film-time case shows: wall time then runs several times faster than the film)
	var c0 := CloudClock.seconds; var w0 := Time.get_ticks_msec(); _sum = 0.0; _max = 0.0; _count = true
	for _i in 60: await get_tree().process_frame
	_count = false
	var adv := CloudClock.seconds - c0; var wall := float(Time.get_ticks_msec() - w0) * 0.001
	print("[wp_check] cloud clock +%.3f s, frame steps %.3f s, wall %.3f s" % [adv, _sum, wall])
	_check(adv > 0.0 and absf(adv - _sum) <= 2.0 * _max + 0.001, "A1: the cloud clock follows the frame steps (clock %.3f, steps %.3f)" % [adv, _sum])
	_check(CloudClock.value == CloudClock.seconds, "A1: the value given to the shader is the clock")
	var f0 := CloudClock.seconds; CloudClock.update(5.0); CloudClock.update(5.0)
	_check(CloudClock.seconds - f0 <= 5.0, "A1: two callers in one frame count the step once")
	# A2 and A3: a settings change through the panel's own path keeps SSAO and shadows tied to the level; MSAA follows the level
	var vp := g.get_viewport()
	for l in [0, 1, 2]:
		Config.set_setting("quality", l)
		await get_tree().process_frame
		SettingsPanel.apply_video()
		_check(g.env.ssao_enabled == (l >= 1), "A2: level %d after apply_video: SSAO %s" % [l, g.env.ssao_enabled])
		_check(g.sun.shadow_enabled, "A2: level %d after apply_video: sun shadows on" % l)
		_check((vp.msaa_3d == Viewport.MSAA_2X) == (l >= 1) and (l >= 1 or vp.msaa_3d == Viewport.MSAA_DISABLED), "A3: level %d: MSAA %d" % [l, vp.msaa_3d])
	Config.set_setting("ssao", false); SettingsPanel.apply_video()
	_check(not g.env.ssao_enabled, "A2: the SSAO switch still turns it off on High")
	Config.set_setting("ssao", true); Config.set_setting("shadows", false); SettingsPanel.apply_video()
	_check(not g.sun.shadow_enabled, "A2: the shadows switch still turns them off")
	Config.set_setting("shadows", true); SettingsPanel.apply_video()
	# Deadlands' sky: set_time every frame must not write the sky when nothing visible changes; a settings change must not give the moon shadows
	var dn := YDayNight.new(); add_child(dn)
	_check(dn.attach(Game.world), "Y: day and night attach to the world's sky")
	dn.set_time(40.0); var r0 := g.sun.rotation_degrees; var top0: Color = g.sky_mat.get_shader_parameter("top_color")
	dn.set_time(40.2)
	_check(g.sun.rotation_degrees == r0, "Y: a step of 0.2 s writes nothing")
	dn.set_time(40.0 + 3.0 * YDayNight.STEP); _check(g.sun.rotation_degrees != r0, "Y: a step of 1.5 s moves the sun")
	dn.set_time(YDayNight.DAY + 60.0); dn.set_time(YDayNight.DAY + 100.0)
	_check((g.sky_mat.get_shader_parameter("top_color") as Color) != top0, "Y: night changes the sky colour")
	var moon := g.get_node("Moon") as DirectionalLight3D
	for l in [0, 1, 2]:
		Config.set_setting("quality", l); SettingsPanel.apply_video()
		_check(not moon.shadow_enabled and g.sun.shadow_enabled, "Y: level %d after apply_video: moon without shadows, sun with" % l)
	Config.set_setting("quality", 2)
	moon.queue_free(); dn.queue_free()
	# B1: block and column jobs use all worker threads only while a loading screen is up
	var ls := get_tree().root.find_children("*", "LoadingScreen", true, false)
	if ls.is_empty(): print("[wp_check] skip B1: no loading screen in this run (--no-ui)")
	else:
		var scr := ls[0] as LoadingScreen
		for _i in 3: await get_tree().process_frame
		_check(not Game.loading_up, "B1: no loading screen, normal priority (loading_up %s)" % Game.loading_up)
		scr.begin("Test", "x"); await get_tree().process_frame; await get_tree().process_frame
		_check(Game.loading_up, "B1: loading screen up: high priority")
		scr.finish(); await get_tree().create_timer(1.0).timeout
		_check(not Game.loading_up, "B1: loading screen gone: back to low priority")
	# A4: the dungeon pieces share one material and one texture
	var mats: Array = []
	for n in ["banner_blue", "wall", "barrel_large"]:
		var path := "res://assets/models/dungeon/%s.gltf.glb" % n
		if not ResourceLoader.exists(path): continue
		var inst: Node = (load(path) as PackedScene).instantiate()
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			for sidx in (mi as MeshInstance3D).mesh.get_surface_count(): mats.append((mi as MeshInstance3D).mesh.surface_get_material(sidx))
		inst.free()
	_check(mats.size() >= 2 and mats.all(func(m): return m == mats[0]), "A4: %d dungeon surfaces of different pieces use one material instance" % mats.size())
	_check(mats[0] is BaseMaterial3D and (mats[0] as BaseMaterial3D).albedo_texture != null and (mats[0] as BaseMaterial3D).albedo_texture.resource_path.ends_with("dungeon_shared.png"), "A4: its texture is dungeon_shared.png")
	# fairness: on Low a solid dress piece is seen as far as at every other level
	var pieces: Array = []
	var d := DirAccess.open("res://assets/dress/")
	for f in d.get_files(): if f.ends_with(".res"): pieces.append(f.get_basename()); if pieces.size() == 2: break
	var ranges := {}
	for l in [0, 2]:
		Config.set_setting("quality", l)
		var root := Node3D.new(); add_child(root)
		MapDress.place(root, [[pieces[0], Vector3(5, 0, 5), 0.0, null, {"solid": true}], [pieces[1], Vector3(8, 0, 5), 0.0]], 95.0)
		var solid_r := -1.0; var plain_r := -1.0
		for c in root.get_children():
			if c is MeshInstance3D:
				if str(c.name).ends_with("k"): solid_r = (c as MeshInstance3D).visibility_range_end
				else: plain_r = (c as MeshInstance3D).visibility_range_end
		ranges[l] = [solid_r, plain_r]
		root.queue_free()
	_check(ranges[0][0] > 0.0 and is_equal_approx(ranges[0][0], ranges[2][0]), "dress: solid piece range Low %s = High %s" % [ranges[0][0], ranges[2][0]])
	_check(ranges[0][1] > 0.0 and ranges[0][1] < ranges[2][1], "dress: a piece that cannot be hit is still shortened on Low (%s < %s)" % [ranges[0][1], ranges[2][1]])
	Config.set_setting("quality", 2)
	print("[wp_check] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(0 if fails == 0 else 1)
