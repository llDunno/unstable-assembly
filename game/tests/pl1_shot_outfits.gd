extends Node
## Wave 7: six dressed bodies (random outfits, a fixed seed) aiming the physgun up, ahead and down, from three sides: do sleeves, jackets and gloves still look whole when the arm is
## raised to the aim? Pictures only.
## ./gd shot 80 -- --no-vsync --no-ui --no-save --test=res://tests/pl1_shot_outfits.gd --prefix=shot_pl1_out [--held=12] [--seed=5]
var cam: Camera3D
var avs: Array[Avatar] = []

func _ready() -> void:
	get_tree().create_timer(70.0).timeout.connect(func(): print("[pl1] timeout"); get_tree().quit(1))
	cam = Camera3D.new(); add_child(cam); cam.current = true; cam.fov = 30.0
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-48, 35, 0); sun.shadow_enabled = true; sun.light_energy = 1.1; add_child(sun)
	var we := WorldEnvironment.new(); var e := Environment.new(); var sky := Sky.new(); sky.sky_material = ProceduralSkyMaterial.new()
	e.background_mode = Environment.BG_SKY; e.sky = sky; e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; e.ambient_light_energy = 0.9; we.environment = e; add_child(we)
	var fl := MeshInstance3D.new(); var pl := PlaneMesh.new(); pl.size = Vector2(60, 60); fl.mesh = pl
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.42, 0.55, 0.38); pl.material = m; add_child(fl)
	var rng := RandomNumberGenerator.new(); rng.seed = int(Config.args.get("seed", 5))
	for i in 6:
		var o := Outfit.random(rng); o.body = 7 + i % 2
		var av := Avatar.new(); add_child(av); av.show_tag = false; av.manual_clock = true
		av.set_view({"outfit": o, "key": "o%d" % i, "team_color": Color(0, 0, 0, 0)}, 0)
		av.position = Vector3(-3.75 + i * 1.5, 0, 0)
		av.set_held(int(Config.args.get("held", 12)))
		avs.append(av)
	await get_tree().create_timer(0.5).timeout
	var pre := str(Config.args.get("prefix", "shot_pl1_out"))
	var F := PMsg.F_GROUND | PMsg.F_ALIVE
	for pv: Array in [["up", 1.0], ["flat", 0.0], ["down", -1.0]]:
		for f in 40:
			for av in avs: av.update_motion(1.0 / 60.0, Vector3.ZERO, 0.0, pv[1], F)
			await get_tree().process_frame
		for cv: Array in [["front", Vector3(0, 1.45, -6.5)], ["side", Vector3(8.5, 1.45, -3.0)]]:
			cam.position = cv[1]; cam.look_at(Vector3(0, 1.3, 0))
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://../%s_%s_%s.png" % [pre, pv[0], cv[0]])
	print("[pl1] outfit pictures done")
	get_tree().quit(0)
