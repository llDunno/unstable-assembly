extends Node
## Dev picture: every baked dress piece on a grey floor with its name, to see what the kits give (tools_dev/dress_bake.gd).
## ./gd shot 40 -- --no-ui --no-save --test=res://tests/pl1d_catalog.gd --out=<absolute dir>
func _ready() -> void:
	var win := get_window(); win.borderless = true; win.mode = Window.MODE_WINDOWED; win.position = Vector2i.ZERO; win.size = Vector2i(1920, 1080)
	_run.call_deferred()

func _run() -> void:
	var root3 := Node3D.new(); add_child(root3)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(0.55, 0.65, 0.8)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color(0.6, 0.62, 0.66); env.environment.ambient_light_energy = 0.8
	root3.add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, 35, 0); sun.light_energy = 1.6; root3.add_child(sun)
	var floor_mi := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(120, 60); floor_mi.mesh = pm
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color(0.45, 0.47, 0.45); floor_mi.material_override = fm; root3.add_child(floor_mi)
	var names := ["rock_a", "rock_b", "rock_c", "pebble_a", "pebble_b", "pebble_c", "stone_path", "stone_round", "bollard", "planter", "ac_unit", "manhole", "drain", "kerb_3m", "kerb_corner", "post_steel",
		"shrub_a", "shrub_b", "shrub_c", "crate_a", "crate_b", "barrel", "lamp_floor", "vent_big", "computer", "chest", "fan_small", "column_round", "column_simple", "column_support", "column_pipes",
		"wall_astra", "wall_band", "wall_window", "wall_short", "wall_top", "wall_bottom", "wall_corner", "platform", "platform_rail", "door_frame", "stairs_4", "line_straight", "sign_plate", "dashes"]
	var items := []
	var x := -22.0; var z := 0.0; var rowh := 0.0
	for i in names.size():
		var sz := MapDress.size_of(names[i])
		var w := maxf(sz.x, sz.z) + 1.2
		if x + w > 22.0: x = -22.0; z += rowh + 1.8; rowh = 0.0
		items.append([names[i], Vector3(x + w * 0.5, 0.0, z), 0.0, 1.0])
		var l := Label3D.new(); l.text = names[i]; l.pixel_size = 0.012; l.position = Vector3(x + w * 0.5, 0.05, z + 1.0 + sz.z * 0.5); l.rotation_degrees = Vector3(-90, 0, 0); root3.add_child(l)
		x += w + 0.6; rowh = maxf(rowh, sz.z)
	MapDress.place(root3, items)
	var cam := Camera3D.new(); root3.add_child(cam)
	cam.position = Vector3(0, 34, z + 26.0); cam.look_at(Vector3(0, 0, z * 0.45)); cam.current = true; cam.fov = 55
	await get_tree().create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var out := str(Config.args.get("out", ProjectSettings.globalize_path("res://../deliver/dress")))
	img.save_png(out + "/catalog.png")
	cam.position = Vector3(0, 7, 20.0); cam.look_at(Vector3(0, 1.5, 4.0)); cam.fov = 70
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/catalog_low.png")
	print("[pl1d_catalog] done ", names.size())
	get_tree().quit(0)
