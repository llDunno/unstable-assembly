extends Node
## Pictures of the clothes, hair and faces of the human characters (team C1).
##   ./gd shot 90 -- --no-ui --no-save --test=res://tests/c1_shot.gd --scene=view --set=top_tee,bot_work --prefix=c1_a
## Scenes: view (man and woman from several sides), poses (one outfit in many clips), faces (close-ups of the six faces),
##         hair (all hair styles), preset (one preset outfit, both bodies), game (next to props of the game).
## Arguments: --set=<garment ids> --hair=<catalogue id> --face=<catalogue id> --skin=<palette> --haircol=<palette> --angles=0,90,180,270
##            --zoom=full|upper|head|hands|feet --lod=0|1|2 --clip=<clip> --t=<seconds into the clip> --colors=<main,second,trim palette indices>
var cam: Camera3D
var prefix := "c1"

func _ready() -> void:
	prefix = str(Config.args.get("prefix", "c1"))
	HumanChar.debug_bare = Config.args.has("bare")
	get_tree().create_timer(float(Config.args.get("limit", 85.0))).timeout.connect(func(): print("[c1] timeout"); get_tree().quit(1))
	_env()
	await get_tree().create_timer(0.3).timeout
	await call(str(Config.args.get("scene", "view")))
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
	var fl := MeshInstance3D.new(); var pl := PlaneMesh.new(); pl.size = Vector2(60, 60); fl.mesh = pl
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.42, 0.55, 0.38); pl.material = m; add_child(fl)

func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../%s_%s.png" % [prefix, name])
	print("[c1] shot ", name)

func look(from: Vector3, at: Vector3, fov: float = 38.0) -> void:
	cam.fov = fov; cam.position = from; cam.look_at(at)

## An outfit dictionary from the arguments.
func outfit(body: int, extra := {}) -> Dictionary:
	if Config.args.has("preset"):            # --preset=<n>: the n-th ready outfit (both bodies get the same one, with their own body number when --bodyswap)
		var pr: Dictionary = (HumanChar.presets()[int(Config.args["preset"])] as Dictionary).duplicate(true)
		if body != int(pr["body"]): pr["body"] = body
		return pr
	var parts := {}
	var mf := HumanChar.manifest()
	for id: String in str(Config.args.get("set", "")).split(",", false):
		if mf.has(id): parts[str(mf[id].slot)] = {"id": id}
	if Config.args.has("hair"):
		if str(Config.args["hair"]) != "none": parts["hair"] = str(Config.args["hair"])
	else: parts["hair"] = "hair_side"
	if Config.args.has("face"): parts["face"] = str(Config.args["face"])
	var cols := [int(Config.args.get("skin", 3 if body == 7 else 6)), int(Config.args.get("haircol", 14 if body == 7 else 13)), 49, 28, 26, 56]
	if Config.args.has("colors"):
		var c := str(Config.args["colors"]).split(",")
		for i in c.size(): cols[2 + i] = int(c[i])
	var o := {"body": body, "colors": cols, "parts": parts, "sliders": ({"shoulders": float(Config.args["shoulders"])} if Config.args.has("shoulders") else {}), "acc": []}
	o.merge(extra, true)
	return o

func human(o: Dictionary, pos: Vector3, clip := "", t := 0.0) -> Node3D:
	if clip == "": clip = str(Config.args.get("clip", "Idle_Loop"))
	var c := CharBuilder.build(o, int(Config.args.get("lod", 0)), true)
	add_child(c); c.position = pos
	if Config.args.has("rest"):          # the bind pose itself, no clip
		(c.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D).reset_bone_poses()
		return c
	var ap := c.get_node("AnimationPlayer") as AnimationPlayer
	ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	ap.play(clip)
	ap.seek(t, true)
	ap.pause()
	return c

func frame_for(zoom: String, spread: float) -> void:
	match zoom:
		"upper": look(Vector3(0, 1.3, -3.4), Vector3(0, 1.25, 0), 20.0)
		"torso": look(Vector3(0, 1.2, -2.6), Vector3(0, 1.2, 0), 18.0)
		"hips": look(Vector3(0, 0.95, -2.2), Vector3(0, 0.95, 0), 16.0)
		"legs": look(Vector3(0, 0.55, -2.4), Vector3(0, 0.55, 0), 20.0)
		"neck": look(Vector3(0, 1.5, -1.5), Vector3(0, 1.5, 0), 14.0)
		"head": look(Vector3(0, 1.66, -1.6), Vector3(0, 1.66, 0), 14.0)
		"hands": look(Vector3(0, 1.0, -2.2), Vector3(0, 1.0, 0), 22.0)
		"feet": look(Vector3(0, 0.25, -2.6), Vector3(0, 0.25, 0), 20.0)
		"knee": look(Vector3(-0.2, 0.52, -1.3), Vector3(-0.2, 0.52, 0), 18.0)
		_: look(Vector3(0, 1.0, -5.2), Vector3(0, 0.9, 0), 24.0)

func view() -> void:
	var m := human(outfit(7), Vector3(-0.55, 0, 0), str(Config.args.get("clip", "Idle_Loop")), float(Config.args.get("t", 0.0)))
	var w := human(outfit(8), Vector3(0.55, 0, 0), str(Config.args.get("clip", "Idle_Loop")), float(Config.args.get("t", 0.0)))
	var zoom := str(Config.args.get("zoom", "full"))
	if zoom != "full": m.position.x = -0.32; w.position.x = 0.32
	await get_tree().create_timer(0.8).timeout
	for a: String in str(Config.args.get("angles", "0,90,180,270")).split(","):
		m.rotation_degrees.y = float(a); w.rotation_degrees.y = float(a)
		frame_for(zoom, 0.55)
		await _snap("a%s" % a)

## One outfit in many clips (the extreme poses), both bodies, from the front and the side.
func poses() -> void:
	var clips: Array = str(Config.args.get("clips", "Idle_Loop,Walk_Loop,Sprint_Loop,Crouch_Idle_Loop,Sitting_Idle_Loop,Pistol_Aim_Neutral,Jump_Loop,Climb_Up_1m_RM,Swim_Fwd_Loop")).split(",")
	var i := 0
	for c: String in clips:
		var anim := (HumanChar.library("m") as AnimationLibrary)
		if not anim.has_animation(c): print("[c1] no clip ", c); continue
		var len := anim.get_animation(c).length
		var m := human(outfit(7), Vector3(-0.55, 0, 0), c, len * float(Config.args.get("tf", 0.35)))
		var w := human(outfit(8), Vector3(0.55, 0, 0), c, len * float(Config.args.get("tf", 0.35)))
		m.rotation_degrees.y = float(Config.args.get("rot", 35)); w.rotation_degrees.y = float(Config.args.get("rot", 35))
		look(Vector3(0, 1.1, -4.6), Vector3(0, 0.9, 0), 26.0)
		await get_tree().process_frame
		await _snap("pose_%02d" % i)
		m.queue_free(); w.queue_free()
		await get_tree().process_frame
		i += 1

## A motion strip: 14 frames of a clip, one body, from the side.
func motion() -> void:
	var clip := str(Config.args.get("clip", "Jog_Fwd_Loop"))
	var lib := HumanChar.library("m")
	var len := lib.get_animation(clip).length
	var bodies: Array = str(Config.args.get("bodies", "7")).split(",")
	var cs := []
	for b: String in bodies:
		cs.append(human(outfit(int(b)), Vector3(0.0, 0, 0), clip, 0.0))
	var n := int(Config.args.get("n", 14))
	for k in n:
		for c: Node3D in cs:
			var ap := c.get_node("AnimationPlayer") as AnimationPlayer
			ap.seek(len * k / float(n), true)
			c.rotation_degrees.y = float(Config.args.get("rot", 60))
		look(Vector3(0, 1.0, -3.6), Vector3(0, 0.95, 0), 24.0)
		await get_tree().process_frame
		await _snap("m_%02d" % k)

func faces() -> void:
	var ids := ["face_neutral", "face_wry", "face_tired", "face_grin", "face_stern", "face_scarred"]
	var body := int(Config.args.get("body", 7))
	var k := 0
	for fid: String in ids:
		var o := outfit(body, {"parts": {"face": fid, "hair": str(Config.args.get("hair", "hair_side"))}})
		var c := human(o, Vector3(0, 0, 0))
		c.rotation_degrees.y = float(Config.args.get("rot", 0))
		look(Vector3(0, 1.66, -1.5), Vector3(0, 1.64, 0), 13.0)
		await get_tree().process_frame
		await _snap("f%d_%s" % [body, fid.trim_prefix("face_")])
		c.queue_free()
		await get_tree().process_frame
		k += 1

func hairs() -> void:
	var body := int(Config.args.get("body", 7))
	var ids: Array = str(Config.args.get("ids", "hair_crop,hair_side,hair_swept,hair_curls,hair_bun,hair_ponytail,hair_braids,hair_afro,hair_buzz,hair_long")).split(",")
	for hid: String in ids:
		var parts := {"hair": hid}
		var acc := []
		if Config.args.has("acc"): acc.append({"id": str(Config.args["acc"]), "point": WardrobeCatalog.points_of(str(Config.args["acc"]))[0]})
		var o := outfit(body, {"parts": parts, "acc": acc})
		var c := human(o, Vector3(0, 0, 0))
		c.rotation_degrees.y = float(Config.args.get("rot", 35))
		look(Vector3(0, 1.66, -1.6), Vector3(0, 1.64, 0), 15.0)
		await get_tree().process_frame
		await _snap("h%d_%s" % [body, hid.trim_prefix("hair_")])
		c.queue_free()
		await get_tree().process_frame

## Accessories on the body: --ids=<accessory ids> --body=7 --rot=35
func accs() -> void:
	var body := int(Config.args.get("body", 7))
	for aid: String in str(Config.args.get("ids", "head_hardhat")).split(","):
		var pt: String = WardrobeCatalog.points_of(aid)[0]
		var o := outfit(body, {"acc": [{"id": aid, "point": pt}]})
		var c := human(o, Vector3(0, 0, 0))
		c.rotation_degrees.y = float(Config.args.get("rot", 35))
		match pt:
			"head_top", "hair", "face": look(Vector3(0, 1.62, -1.9), Vector3(0, 1.62, 0), 14.0)
			"neck", "chest", "shoulder_l", "shoulder_r": look(Vector3(0, 1.4, -2.7), Vector3(0, 1.4, 0), 18.0)
			"back": look(Vector3(0, 1.25, 2.9), Vector3(0, 1.25, 0), 22.0)
			_: look(Vector3(0, 1.1, -2.9), Vector3(0, 1.1, 0), 22.0)
		await get_tree().process_frame
		await _snap("acc_%s_%d" % [aid, body])
		c.queue_free()
		await get_tree().process_frame

## The eight preset outfits from four sides: pr<N>_a<angle>.png. --only=<n> for one; --clip, --t as everywhere.
func presets() -> void:
	var all := HumanChar.presets()
	var angles: Array = str(Config.args.get("angles", "0,90,180,270")).split(",")
	var zoom := str(Config.args.get("zoom", "full"))
	for i in all.size():
		if Config.args.has("only") and int(Config.args["only"]) != i: continue
		var o: Dictionary = (all[i] as Dictionary).duplicate(true)
		for slot: String in str(Config.args.get("drop", "")).split(",", false):      # --drop=top,outerwear: leave these slots out;  --nopat: no patterns;  --noacc
			(o["parts"] as Dictionary).erase(slot)
		if Config.args.has("nopat"):
			for slot: String in o["parts"]:
				if o["parts"][slot] is Dictionary: (o["parts"][slot] as Dictionary).erase("pat")
		if Config.args.has("noacc"): o["acc"] = []
		var c := CharBuilder.build(o, int(Config.args.get("lod", 0)), true)
		add_child(c)
		var ap := c.get_node("AnimationPlayer") as AnimationPlayer
		var clip := str(Config.args.get("clip", "Idle_Loop"))
		ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		ap.play(clip); ap.seek(float(Config.args.get("t", 0.0)), true); ap.pause()
		await get_tree().process_frame
		for a: String in angles:
			c.rotation_degrees.y = float(a)
			match zoom:
				"upper": look(Vector3(0, 1.3, -3.2), Vector3(0, 1.25, 0), 20.0)
				"full": look(Vector3(0, 0.92, -4.4), Vector3(0, 0.92, 0), 24.0)
				_: frame_for(zoom, 0.55)
			await _snap("pr%d_a%s" % [i, a])
		print("[c1] preset ", i, " ", o.get("name"), " tris ", c.get_meta("tris"))
		c.queue_free()
		await get_tree().process_frame

## In the game's own classes: presets as Avatars (update_motion) beside props of the game. --which=0,1,2,3 --clips=idle,walk,... --n=frames --step=physics frames
func game() -> void:
	var props := {"proto_door_a": Vector3(3.4, 0, 2.6), "furniture_table_medium": Vector3(-3.4, 0, 2.2), "dungeon_barrel_large": Vector3(2.0, 0, 2.7), "furniture_chair_a": Vector3(-2.1, 0, 1.9)}
	for id: String in props:
		if not Registry.has_prop(id): continue
		var v := Registry.prop_visual(id); add_child(v); v.position = props[id] + Vector3(0, Registry.prop_size(id).y * 0.5, 0)
	var all := HumanChar.presets()
	var which: Array = str(Config.args.get("which", "0,1,2,3")).split(",")
	var avs: Array[Avatar] = []
	var k := 0
	for w: String in which:
		var av := Avatar.new(); add_child(av); av.show_tag = false
		var o := WardrobeSource.from_x1(all[int(w)])
		av.set_view({"outfit": o, "key": "p%s" % w, "team_color": Color(0, 0, 0, 0)}, 0)
		av.position = Vector3((k - (which.size() - 1) * 0.5) * 1.15, 0, 0)
		avs.append(av)
		k += 1
	look(Vector3(0, 1.45, -5.6), Vector3(0.0, 0.95, 0.9), 36.0)
	var clips: Array = str(Config.args.get("clips", "idle,walk,run,crouch,sit,aim")).split(",")
	for c: String in clips:
		var vel := Vector3.ZERO; var flags := PMsg.F_GROUND | PMsg.F_ALIVE; var held := 0
		match c:
			"walk": vel = Vector3(0, 0, -2.4)
			"run": vel = Vector3(0, 0, -5.0)
			"sprint": vel = Vector3(0, 0, -8.0); flags |= PMsg.F_SPRINT
			"crouch": flags |= PMsg.F_CROUCH
			"crouchwalk": vel = Vector3(0, 0, -1.5); flags |= PMsg.F_CROUCH
			"air": flags = PMsg.F_ALIVE
			"sit": flags |= PMsg.F_SEATED
			"aim", "shoot", "hit": held = 1
			"dead": flags = PMsg.F_GROUND
		var warm := int(Config.args.get("warm", 40))
		var frames := int(Config.args.get("n", 1)); var step := int(Config.args.get("step", 4))
		for f in warm + frames * step:
			for av in avs:
				av.set_held(held)
				av.update_motion(1.0 / 60.0, vel, 0.0, 0.0, flags)
			if f == warm and c == "shoot": for av in avs: av.shoot()
			if f == warm and c == "hit": for av in avs: av.hurt()
			await get_tree().physics_frame
			if f >= warm and (f - warm) % step == step - 1: await _snap("%s_%02d" % [c, (f - warm) / step])

## All twelve skin tones: a row of men and a row of women in the default outfit, close enough to read the faces. --zoom=full for whole bodies.
func skins() -> void:
	for body in [7, 8]:
		var row := []
		for s in 12:
			var o := outfit(body, {"colors": [s, 14 if body == 7 else 13, 49, 28, 26, 56]})
			var c := human(o, Vector3((s - 5.5) * 0.62, 0, 0))
			row.append(c)
		look(Vector3(0, 1.42, -5.6), Vector3(0, 1.42, 0), 30.0 if Config.args.get("zoom", "upper") != "full" else 40.0)
		await get_tree().create_timer(0.5).timeout
		await _snap("skins_%d" % body)
		for c: Node3D in row: c.queue_free()
		await get_tree().process_frame
