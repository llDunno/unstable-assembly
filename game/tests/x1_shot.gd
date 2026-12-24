extends Node
## x1 pictures: ./gd shot 90 -- --no-ui --no-save --test=res://tests/x1_shot.gd --scene=lineup|walk|far|solo|items --prefix=shot_x1
## Characters stand on a floor under sun and sky; the camera is a plain Camera3D.
var cam: Camera3D
var prefix := "shot_x1"

func _ready() -> void:
	prefix = str(Config.args.get("prefix", "shot_x1"))
	_env()
	await get_tree().create_timer(0.3).timeout
	var scn := str(Config.args.get("scene", "lineup"))
	call(scn)

func _env() -> void:
	cam = Camera3D.new(); add_child(cam); cam.current = true
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-48, 35, 0); sun.shadow_enabled = true; sun.light_energy = 1.1; add_child(sun)
	var we := WorldEnvironment.new(); var e := Environment.new()
	var sky := Sky.new(); var pm := ProceduralSkyMaterial.new(); sky.sky_material = pm
	e.background_mode = Environment.BG_SKY; e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = e; add_child(we)
	var fl := MeshInstance3D.new(); var pl := PlaneMesh.new(); pl.size = Vector2(60, 60); fl.mesh = pl
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.42, 0.55, 0.38); pl.material = m; add_child(fl)

func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../%s_%s.png" % [prefix, name])
	print("[shot] ", name)

func _spawn(o: Dictionary, pos: Vector3, yaw: float = 180.0, anim: String = "Idle", lod: int = 0) -> Node3D:
	var c := CharBuilder.build(o, lod)
	add_child(c); c.position = pos; c.rotation_degrees.y = yaw
	var ap := c.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if ap:
		ap.get_animation(anim).loop_mode = Animation.LOOP_LINEAR
		ap.play(anim)
	return c

func _look(from: Vector3, at: Vector3, fov: float = 38.0) -> void:
	cam.fov = fov; cam.position = from; cam.look_at(at)

func lineup() -> void:
	var outs := WardrobeCatalog.outfits()
	for i in outs.size():
		var o: Dictionary = (outs[i] as Dictionary).duplicate(true)
		_spawn(o, Vector3((i - 3.5) * 1.1, 0, 0), 180.0 if i < 8 else 0.0)
	_look(Vector3(0, 1.25, -9.6), Vector3(0, 0.95, 0), 30.0)
	await get_tree().create_timer(1.0).timeout
	# characters face -Z when rotated 180 about Y: camera looks from -Z toward +Z, so they face the camera
	await _snap("lineup_front")
	cam.position = Vector3(0, 1.25, 9.6); cam.look_at(Vector3(0, 0.95, 0))
	await _snap("lineup_back")
	get_tree().quit()

func solo() -> void:
	var outs := WardrobeCatalog.outfits()
	var idx := int(Config.args.get("i", 0))
	var o: Dictionary = (outs[idx] as Dictionary).duplicate(true)
	_spawn(o, Vector3.ZERO, 180.0)
	var views := {"front": Vector3(0, 1.0, -3.6), "side": Vector3(3.6, 1.0, 0), "back": Vector3(0, 1.0, 3.6), "three": Vector3(-2.4, 1.3, -2.6)}
	await get_tree().create_timer(1.0).timeout
	for k: String in views:
		_look(views[k], Vector3(0, 0.92, 0), 34.0)
		await _snap("solo%d_%s" % [idx, k])
	_look(Vector3(0.0, 1.62, -1.5), Vector3(0, 1.58, 0), 30.0)
	await _snap("solo%d_head" % idx)
	get_tree().quit()

func walk() -> void:
	var outs := WardrobeCatalog.outfits()
	var names := ["Walking_A", "Running_A", "Death_A", "Sit_Chair_Idle", "Jump_Idle", "1H_Ranged_Aiming", "Running_Strafe_Left", "Hit_A"]
	for i in names.size():
		var o: Dictionary = (outs[i] as Dictionary).duplicate(true)
		_spawn(o, Vector3((i - 3.5) * 1.5, 0, 0), 180.0, names[i])
	_look(Vector3(0, 1.4, -9.5), Vector3(0, 0.9, 0), 30.0)
	await get_tree().create_timer(0.55).timeout
	await _snap("anim_a")
	await get_tree().create_timer(0.3).timeout
	await _snap("anim_b")
	get_tree().quit()

func far() -> void:
	var outs := WardrobeCatalog.outfits()
	for i in outs.size():
		_spawn((outs[i] as Dictionary).duplicate(true), Vector3((i - 3.5) * 4.0, 0, 30.0), 0.0, "Idle", 2)
	_look(Vector3(0, 1.7, 0), Vector3(0, 1.4, 30), 20.0)
	await get_tree().create_timer(1.0).timeout
	await _snap("far30")
	get_tree().quit()

func classic() -> void:
	var accs := [["head_hardhat", "back_pack", "face_goggles"], ["head_cone", "waist_belt", "chest_bib"], ["head_widebrim", "neck_scarf", "back_antenna"], ["head_cap", "sh_plate", "back_tube"], ["head_beanie", "neck_headphones", "chest_rig"]]
	for i in 5:
		var c := CharBuilder.build({"body": 2 + i, "acc": accs[i], "colors": [3, 14, 32 + i * 4, 25, 29, 56]})
		add_child(c); c.position = Vector3((i - 2) * 1.3, 0, 0); c.rotation_degrees.y = 180; c.scale = Vector3.ONE * 0.72
		var ap := c.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		ap.get_animation("Idle").loop_mode = Animation.LOOP_LINEAR; ap.play("Idle")
	_look(Vector3(0, 1.2, -6.5), Vector3(0, 0.9, 0), 30.0)
	await get_tree().create_timer(1.0).timeout
	await _snap("classic")
	get_tree().quit()

func classic1() -> void:
	var c := CharBuilder.build({"body": 2, "acc": ["head_hardhat", "back_pack", "face_goggles"], "colors": [3, 14, 32, 25, 29, 56]})
	add_child(c); c.rotation_degrees.y = 180; c.scale = Vector3.ONE * 0.72
	_look(Vector3(0, 1.3, -3.0), Vector3(0, 1.0, 0), 30.0)
	await get_tree().create_timer(0.5).timeout
	await _snap("classic1")
	get_tree().quit()
