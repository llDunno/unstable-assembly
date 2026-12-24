extends Node
## Undead pictures (no window opens when run through ./gd shot):
##   ./gd shot 90 -- --no-ui --no-save --test=res://tests/c2_shot.gd --scene=variants --prefix=shot_c2
##   scenes: variants (every kind and variant, idle, one camera yaw --yaw=0|90|180|270), faces (close-ups), clip (--kind=walker --clip=walk --n=14 --step=0.06 [--move=1] [--yaw=90])
##   crowd (--n=60 --dist=30 ...), props (the game's props next to one of each kind)
var cam: Camera3D
var prefix := "shot_c2"

func _ready() -> void:
	prefix = str(Config.args.get("prefix", "shot_c2"))
	get_tree().create_timer(85.0).timeout.connect(func(): print("[c2] timeout"); get_tree().quit(1))
	_env()
	await get_tree().create_timer(0.3).timeout
	await call(str(Config.args.get("scene", "variants")))
	get_tree().quit()

func _env() -> void:
	cam = Camera3D.new(); add_child(cam); cam.current = true
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-48, 35, 0); sun.shadow_enabled = true; sun.light_energy = 1.1; add_child(sun)
	var we := WorldEnvironment.new(); var e := Environment.new()
	var sky := Sky.new(); var pm := ProceduralSkyMaterial.new(); sky.sky_material = pm
	e.background_mode = Environment.BG_SKY; e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = e; add_child(we)
	# floor with a stripe every 0.5 m (to see feet slide) and a dark line every 2 m
	var fl := MeshInstance3D.new(); var pl := PlaneMesh.new(); pl.size = Vector2(80, 80); fl.mesh = pl
	var m := ShaderMaterial.new(); var sh := Shader.new()
	sh.code = "shader_type spatial; varying vec3 wp; void vertex(){ wp = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; } void fragment(){ float a = step(0.93, fract(wp.z / 0.5)); float b = step(0.97, fract(wp.z / 2.0)); float c = step(0.97, fract(wp.x / 2.0)); vec3 col = vec3(0.42, 0.55, 0.38); col = mix(col, vec3(0.30, 0.40, 0.28), a); col = mix(col, vec3(0.15, 0.2, 0.14), max(b, c)); ALBEDO = col; ROUGHNESS = 0.9; }"
	m.shader = sh; fl.material_override = m; add_child(fl)

func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../%s_%s.png" % [prefix, name])
	print("[c2] shot ", name)

func look(from: Vector3, at: Vector3, fov: float = 38.0) -> void:
	cam.fov = fov; cam.position = from; cam.look_at(at)

func orbit(center: Vector3, dist: float, yaw_deg: float, height: float, fov: float = 34.0) -> void:
	var y := deg_to_rad(yaw_deg)
	look(center + Vector3(sin(y) * dist, height, cos(y) * dist), center + Vector3(0, height * 0.55, 0), fov)

## A character with its animation player stepped by hand.
func spawn(kind: String, vi: int, pos: Vector3, lod := 0, yaw := 0.0) -> Dictionary:
	var c := UndeadBuild.instance(kind, vi, lod)
	add_child(c); c.position = pos; c.rotation.y = yaw
	var ap := AnimationPlayer.new(); ap.name = "AnimationPlayer"
	c.add_child(ap)
	ap.add_animation_library("", UndeadBuild.library(UndeadBuild.sex_of(kind, vi)))
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	return {"node": c, "ap": ap}

func play(h: Dictionary, kind: String, clip: String, t := 0.0) -> void:
	var ap: AnimationPlayer = h.ap
	var nm := "%s_%s" % [kind, clip]
	ap.play(nm); ap.seek(t, true)
	ap.advance(0.0)

func variants() -> void:
	var clip := str(Config.args.get("clip", "idle"))
	var only := str(Config.args.get("kind", ""))
	var x := 0.0
	var tt := float(Config.args.get("t", 0.3))
	for k: String in UndeadBuild.kinds():
		if only != "" and k != only: continue
		for vi in UndeadBuild.variant_count(k):
			var h := spawn(k, vi, Vector3(x, 0, 0), 0, 0.0)
			play(h, k, clip, tt)
			x += 1.5 if k != "brute" else 2.2
	var cx := (x - 1.5) * 0.5
	var span := maxf(x, 3.0)
	for yaw in str(Config.args.get("yaws", "0,90,180,270")).split(","):
		var y := deg_to_rad(float(yaw))
		# the row runs along X: front and back views look along Z, side views along X (so the row is seen end on: use a wider spread)
		var dist := span * 0.95 + 2.5
		if int(float(yaw)) % 180 == 90: dist = span * 0.5 + 6.0
		look(Vector3(cx, 1.45, 0) + Vector3(sin(y), 0, -cos(y)) * dist, Vector3(cx, 0.9, 0), 36.0 if only == "" else 30.0)
		await get_tree().create_timer(0.3).timeout
		await _snap("var_%s_%s_%s" % [only if only != "" else "all", clip, yaw])

func faces() -> void:
	var x := 0.0
	var hs := []
	for k: String in UndeadBuild.kinds():
		if str(Config.args.get("kind", "")) != "" and k != str(Config.args.kind): continue
		for vi in UndeadBuild.variant_count(k):
			var h := spawn(k, vi, Vector3(x, 0, 0), 0)
			play(h, k, str(Config.args.get("clip", "idle")), 0.2)
			hs.append(h)
			x += 1.6
	await get_tree().create_timer(0.3).timeout
	var i := 0
	for h in hs:
		var sk: Skeleton3D = (h.node as Node3D).get_node("Rig/Skeleton3D")
		var hp: Vector3 = (h.node as Node3D).to_global(sk.get_bone_global_pose(sk.find_bone("Head")).origin)
		hp = sk.to_global(sk.get_bone_global_pose(sk.find_bone("Head")).origin)
		var side := float(Config.args.get("yaw", 0.0))
		var y := deg_to_rad(side)
		look(hp + Vector3(0.0 + sin(y), 0.05, -cos(y)) * float(Config.args.get("dist", 1.1)), hp + Vector3(0, 0.03, 0), 30.0)
		await get_tree().create_timer(0.15).timeout
		await _snap("face_%02d" % i)
		i += 1

func clip() -> void:
	var kind := str(Config.args.get("kind", "walker")); var vi := int(Config.args.get("var", 0)); var cl := str(Config.args.get("clip", "walk"))
	var n := int(Config.args.get("n", 14)); var step := float(Config.args.get("step", 0.07)); var yaw := float(Config.args.get("yaw", 90.0))
	var h := spawn(kind, vi, Vector3(0, 0, 0), 0, 0.0)
	var ap: AnimationPlayer = h.ap
	var nm := "%s_%s" % [kind, cl]
	var a := ap.get_animation(nm)
	var sc: float = (h.node as Node3D).scale.y
	var v := float(a.get_meta("speed", 0.0)) * sc * float(Config.args.get("move", 1.0))
	ap.play(nm)
	var t0 := float(Config.args.get("t0", 0.0))
	ap.seek(t0, true)
	print("[c2] clip ", nm, " len ", a.length, " speed ", v, " scale ", sc)
	var x := 0.0
	for i in n:
		ap.advance(step if i > 0 else 0.0)
		if i > 0: (h.node as Node3D).position.z -= v * step
		var cp: Vector3 = (h.node as Node3D).position
		orbit(cp, float(Config.args.get("dist", 5.0)), yaw, 1.3 * sc + 0.3, float(Config.args.get("fov", 34.0)))
		await get_tree().process_frame
		await _snap("%s_%s_%02d" % [kind, cl, i])
