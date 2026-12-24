extends Node
## Close-up pictures of the preset outfits in any clip and from any camera (garment work).
##   ./gd shot 100 -- --no-ui --no-save --test=res://tests/h4_shot.gd --only=0 --clip=Walk_Loop --t=0.3 --rot=30 --cam=0,1.0,-1.5 --at=0,1.0,0 --fov=20 --prefix=x [--lod=1] [--drop=top,gloves] [--nobody]
##   --presets=0,3,5 renders several (one picture each: <prefix>_<n>.png); --views="cam;at;fov|cam;at;fov" renders several cameras per preset (<prefix>_<n>_v<k>.png)
var cam: Camera3D
var prefix := "h4"

func _ready() -> void:
	prefix = str(Config.args.get("prefix", "h4"))
	get_tree().create_timer(float(Config.args.get("limit", 85.0))).timeout.connect(func(): print("[h4] timeout"); get_tree().quit(1))
	cam = Camera3D.new(); add_child(cam); cam.current = true
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-48, 35, 0); sun.shadow_enabled = true; sun.light_energy = 1.1; add_child(sun)
	var we := WorldEnvironment.new(); var e := Environment.new()
	var sky := Sky.new(); sky.sky_material = ProceduralSkyMaterial.new()
	e.background_mode = Environment.BG_SKY; e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = e; add_child(we)
	var fl := MeshInstance3D.new(); var pl := PlaneMesh.new(); pl.size = Vector2(60, 60); fl.mesh = pl
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.42, 0.55, 0.38); pl.material = m; add_child(fl)
	await get_tree().create_timer(0.3).timeout
	await run()
	get_tree().quit()

func vec(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))

func run() -> void:
	var all := HumanChar.presets()
	var ids: Array = str(Config.args.get("presets", str(Config.args.get("only", "0,1,2,3,4,5,6,7")))).split(",")
	var views: Array = str(Config.args.get("views", "%s;%s;%s" % [Config.args.get("cam", "0,0.9,-4.4"), Config.args.get("at", "0,0.9,0"), Config.args.get("fov", "24")])).split("|")
	for sid: String in ids:
		var i := int(sid)
		var o: Dictionary = (all[i] as Dictionary).duplicate(true)
		for slot: String in str(Config.args.get("drop", "")).split(",", false): (o["parts"] as Dictionary).erase(slot)
		if Config.args.has("noacc"): o["acc"] = []
		for slot: String in ["top", "bottom", "outerwear", "shoes", "gloves"]:       # --c_outerwear=4,13,51 : the three colours of one garment
			if Config.args.has("c_" + slot) and (o["parts"] as Dictionary).has(slot):
				var cc: Array = []
				for x in str(Config.args["c_" + slot]).split(","): cc.append(int(x))
				o["parts"][slot]["c"] = cc
		if Config.args.has("swap"): o["body"] = 15 - int(o["body"])      # the same outfit on the other body (7 <-> 8)
		var c := CharBuilder.build(o, int(Config.args.get("lod", 0)), true)
		add_child(c)
		var ap := c.get_node("AnimationPlayer") as AnimationPlayer
		var clip := str(Config.args.get("clip", "Idle_Loop"))
		ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		ap.play(clip)
		ap.seek(float(Config.args.get("t", 0.0)) * (ap.get_animation(clip).length if Config.args.has("tf") else 1.0), true)
		ap.pause()
		if Config.args.has("rest"): (c.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D).reset_bone_poses()      # the bind pose (T pose)
		if Config.args.has("plain"): (c.find_children("Body", "MeshInstance3D", true, false)[0] as MeshInstance3D).set_blend_shape_value(0, float(Config.args["plain"]))
		c.rotation_degrees.y = float(Config.args.get("rot", 0))
		await get_tree().process_frame
		for k in views.size():
			var v: PackedStringArray = (views[k] as String).split(";")
			cam.fov = float(v[2]); cam.position = vec(v[0]); cam.look_at(vec(v[1]))
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var nm := "%s_%d" % [prefix, i] + ("" if views.size() == 1 else "_v%d" % k)
			get_viewport().get_texture().get_image().save_png("res://../%s.png" % nm)
			print("[h4] shot ", nm, " tris ", c.get_meta("tris"), " plan ", c.get_meta("plan", {}))
		c.queue_free()
		await get_tree().process_frame
