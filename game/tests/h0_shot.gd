extends Node
## Humans pictures: ./gd shot 90 -- --no-ui --no-save --test=res://tests/h0_shot.gd --scene=lineup --prefix=shot_h0
var cam: Camera3D
var prefix := "shot_h0"

func _ready() -> void:
	prefix = str(Config.args.get("prefix", "shot_h0"))
	get_tree().create_timer(80.0).timeout.connect(func(): print("[h0] timeout"); get_tree().quit(1))
	_env()
	await get_tree().create_timer(0.3).timeout
	await call(str(Config.args.get("scene", "lineup")))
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
	print("[h0] shot ", name)

func look(from: Vector3, at: Vector3, fov: float = 38.0) -> void:
	cam.fov = fov; cam.position = from; cam.look_at(at)

func human(body: int, pos: Vector3, skin := 3, hair := 14, clip := "Idle_Loop", extra := {}) -> Node3D:
	var o := {"body": body, "colors": [skin, hair, 49, 28, 26, 56], "parts": {"hair": "hair_side"}, "sliders": {}}
	o.merge(extra, true)
	var c := CharBuilder.build(o, int(extra.get("lod", 0)), true)
	add_child(c); c.position = pos
	var ap := c.get_node("AnimationPlayer") as AnimationPlayer
	ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	ap.play(clip)
	return c

func lineup() -> void:
	human(7, Vector3(-0.6, 0, 0), 3, 14, "Idle_Loop")
	human(8, Vector3(0.6, 0, 0), 6, 13)
	look(Vector3(0, 1.1, 4.2), Vector3(0, 0.9, 0), 34.0)
	await get_tree().create_timer(1.0).timeout
	await _snap("front")
	look(Vector3(0, 1.1, -4.2), Vector3(0, 0.9, 0), 34.0)
	await _snap("back")
	look(Vector3(0.0, 1.62, 1.1), Vector3(0, 1.62, 0), 30.0)
	await _snap("faces")

func hands() -> void:
	var c := human(7, Vector3(0, 0, 0))
	var ap := c.get_node("AnimationPlayer") as AnimationPlayer
	ap.seek(0.0, true); ap.pause()
	look(Vector3(0.0, 0.9, 2.2), Vector3(0, 0.9, 0), 40.0)
	await get_tree().create_timer(0.5).timeout
	await _snap("hands_front")
	var sk: Skeleton3D = c.get_node("Rig/Skeleton3D")
	for n in ["pelvis", "hand_l", "index_03_l", "thigh_l"]:
		var i := sk.find_bone(n)
		print(n, " pose ", sk.get_bone_pose(i), " global ", sk.get_bone_global_pose(i).origin, " rest global ", sk.get_bone_global_rest(i).origin)

## Avatar in motion: the real class the game uses. frames = pictures every `step` physics frames.
func motion() -> void:
	var av := Avatar.new(); add_child(av); av.show_tag = false
	var o := Outfit.default_for(int(Config.args.get("body", 7)))
	av.set_view({"outfit": o, "key": "k", "team_color": Color(0, 0, 0, 0)}, 0)
	look(Vector3(0, 1.0, -4.0), Vector3(0, 0.9, 0), 38.0)
	var clips: Array = str(Config.args.get("clips", "idle,walk,run,sprint,crouch,air,sit,aim,shoot,hit,dead")).split(",")
	var x := 0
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
			"back": vel = Vector3(0, 0, 2.4)
			"strafe": vel = Vector3(3.5, 0, 0)
			"aim", "shoot": held = 1
			"dead": flags = PMsg.F_GROUND
		av.set_held(held)
		av.rotation.y = 0.0
		var frames := int(Config.args.get("n", 14))
		var step := int(Config.args.get("step", 4))
		for f in frames * step:
			av.update_motion(1.0 / 60.0, vel, 0.0, 0.0 if c != "aim" else 0.3, flags)
			if c == "shoot" and f == 0: av.shoot()
			if c == "hit" and f == 0: av.hurt()
			if c == "dead" and f == 0: pass
			await get_tree().physics_frame
			if f % step == step - 1: await _snap("%s_%02d" % [c, f / step])

func aimside() -> void:
	var av := Avatar.new(); add_child(av); av.show_tag = false
	av.set_view({"outfit": Outfit.default_for(7), "key": "k", "team_color": Color(0, 0, 0, 0)}, 0)
	av.set_held(1)
	for f in 40: 
		av.update_motion(1.0 / 60.0, Vector3.ZERO, 0.0, 0.0, PMsg.F_GROUND | PMsg.F_ALIVE)
		await get_tree().physics_frame
	look(Vector3(3.0, 1.4, -1.0), Vector3(0, 1.3, -0.4), 30.0)
	await _snap("aim_side")
	look(Vector3(0.0, 1.5, -3.0), Vector3(0, 1.4, 0), 30.0)
	await _snap("aim_front")

## First proof in the game's own classes: man and woman (Avatar) driven by update_motion beside props of the game (a door, chair, table, barrel).
func proof() -> void:
	var props := {"proto_door_a": Vector3(2.3, 0, 0.9), "furniture_table_medium": Vector3(-2.4, 0, 0.6), "dungeon_barrel_large": Vector3(1.4, 0, 1.2), "furniture_chair_a": Vector3(-1.5, 0, 0.5)}
	for id: String in props:
		if not Registry.has_prop(id): continue
		var v := Registry.prop_visual(id); add_child(v); v.position = props[id] + Vector3(0, Registry.prop_size(id).y * 0.5, 0)
	var avs: Array[Avatar] = []
	for b in [7, 8]:
		var av := Avatar.new(); add_child(av); av.show_tag = false
		av.set_view({"outfit": Outfit.default_for(b), "key": "k%d" % b, "team_color": Color(0, 0, 0, 0)}, 0)
		av.position = Vector3(-0.45 if b == 7 else 0.45, 0, 0)
		avs.append(av)
	avs[1].set_view({"outfit": _woman(), "key": "kw", "team_color": Color(0, 0, 0, 0)}, 0)
	look(Vector3(-0.8, 1.35, -4.6), Vector3(0.0, 0.95, 0.4), 36.0)
	var clips: Array = str(Config.args.get("clips", "idle,walk,run,sprint,air,crouch,sit,aim,shoot,hit,dead")).split(",")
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
			"back": vel = Vector3(0, 0, 2.4)
			"strafe": vel = Vector3(3.5, 0, 0)
			"aim", "shoot", "hit": held = 1
			"dead": flags = PMsg.F_GROUND
		var warm := int(Config.args.get("warm", 30))
		var frames := int(Config.args.get("n", 14)); var step := int(Config.args.get("step", 4))
		var f_all := warm + frames * step
		for f in f_all:
			for av in avs:
				av.set_held(held)
				av.update_motion(1.0 / 60.0, vel, 0.0, 0.0, flags if not (c in ["walk", "run", "sprint"]) else flags)
			if f == warm and c == "shoot": for av in avs: av.shoot()
			if f == warm and c == "hit": for av in avs: av.hurt()
			await get_tree().physics_frame
			if f >= warm and (f - warm) % step == step - 1: await _snap("%s_%02d" % [c, (f - warm) / step])

func _woman() -> Outfit:
	var o := Outfit.default_for(8)
	o.colours = [6, 13, 56, 28, 26, 56]
	return o

## The three levels of detail side by side, through Avatar.set_view (near, mid 12 to 35 m, far).
func lods() -> void:
	for i in 3:
		for b in [7, 8]:
			var av := Avatar.new(); add_child(av); av.show_tag = false
			av.set_view({"outfit": Outfit.default_for(b) if b == 7 else _woman(), "key": "k%d%d" % [b, i], "team_color": Color(0, 0, 0, 0)}, i)
			av.position = Vector3((i - 1) * 2.0 + (-0.4 if b == 7 else 0.4), 0, 0)
			av.update_motion(0.016, Vector3.ZERO, 0.0, 0.0, PMsg.F_GROUND | PMsg.F_ALIVE)
	look(Vector3(0, 1.1, -6.2), Vector3(0, 0.9, 0), 34.0)
	await get_tree().create_timer(1.0).timeout
	await _snap("lods")

## Twelve different players in a fight: --scene=fight --n=12 frames, 0.15 s apart. Two groups of six, every outfit different (8 presets, 4 shuffled).
func fight() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 11
	var all := HumanChar.presets()
	var avs: Array[Avatar] = []
	var pos: Array[Vector3] = []
	var roles := ["aim", "run", "melee", "aim", "crouch", "hit", "aim", "run", "melee", "crouch", "aim", "sprint"]
	for i in 12:
		var o: Dictionary = (all[i] as Dictionary).duplicate(true) if i < all.size() else HumanChar.shuffle(rng)
		var av := Avatar.new(); add_child(av); av.show_tag = false
		av.set_view({"outfit": WardrobeSource.from_x1(o), "key": "f%d" % i, "team_color": Color(0.85, 0.2, 0.2, 0.0) if i < 6 else Color(0.2, 0.35, 0.9, 0.0)}, 0)
		var side := 0 if i < 6 else 1
		var k := i % 6
		var p := Vector3((k - 2.5) * 1.5 + rng.randf_range(-0.3, 0.3), 0, -3.2 + side * 6.4 + rng.randf_range(-0.6, 0.6))
		av.position = p; avs.append(av); pos.append(p)
	look(Vector3(11.0, 5.0, 3.0), Vector3(0, 0.8, 0), 36.0)
	var n := int(Config.args.get("n", 12)); var dt := 0.15
	for f in 60 + n * 9:
		for i in 12:
			var av := avs[i]; var role: String = roles[i]
			var toward := Vector3(0, 0, 1.0 if i < 6 else -1.0)
			var yaw := atan2(-toward.x, -toward.z)
			var vel := Vector3.ZERO; var flags := PMsg.F_GROUND | PMsg.F_ALIVE; var held := 0
			match role:
				"aim": held = 1
				"run": vel = toward * 4.5
				"sprint": vel = toward * 7.0; flags |= PMsg.F_SPRINT
				"crouch": flags |= PMsg.F_CROUCH; held = 1
				"melee": vel = toward * 2.0
			av.set_held(held)
			av.update_motion(1.0 / 60.0, vel, yaw, 0.0, flags)
			if role == "run" or role == "sprint" or role == "melee": av.position += vel / 60.0 * 0.5
			if f == 70 + i * 3 and role == "melee": av.act(HumanMotion.ACT_MELEE, 0)
			if f == 80 and role == "hit": av.hurt()
			if f % 20 == 0 and role == "aim": av.shoot()
		await get_tree().physics_frame
		if f >= 60 and (f - 60) % 9 == 8: await _snap("fight_%02d" % ((f - 60) / 9))

## A player sitting at the wheel of a car: --scene=car
func car() -> void:
	var id := "vehicle_car_sedan"
	var v := Registry.prop_visual(id); add_child(v)
	if Config.args.has("xray"): for m in v.find_children("*", "MeshInstance3D", true, false): (m as MeshInstance3D).transparency = 0.8
	var size := Registry.prop_size(id)
	var xf := Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.5, 0))
	v.transform = xf
	var s: Array = Registry.prop(id).get("seat", [0, 0, 0])
	var seat := xf * Transform3D(Basis(Vector3.UP, PI), Vector3(s[0], s[1], s[2]))
	var all := HumanChar.presets()
	var k := 0
	for which in [1, 4]:
		var av := Avatar.new(); add_child(av); av.show_tag = false
		av.set_view({"outfit": WardrobeSource.from_x1(all[which]), "key": "c%d" % which, "team_color": Color(0, 0, 0, 0)}, 0)
		av.transform = seat
		for f in 90: av.update_motion(1.0 / 60.0, Vector3.ZERO, seat.basis.get_euler().y, 0.0, PMsg.F_ALIVE | PMsg.F_SEATED | PMsg.F_DRIVER); await get_tree().physics_frame
		for cam_i in 3:
			match cam_i:
				0: look(Vector3(-4.2, 1.9, -0.8), seat.origin + Vector3(0, 0.5, 0), 40.0)
				1: look(Vector3(-2.4, 1.5, 1.6), seat.origin + Vector3(0, 0.5, 0), 36.0)
				2: look(Vector3(-3.5, 3.2, 3.5), seat.origin, 40.0)
			await _snap("car%d_%d" % [k, cam_i])
		av.queue_free(); k += 1

## Every vehicle of the game with a seated driver (the man, a woman in every second one), the body of the vehicle 78 percent transparent; side view from the left.
## ./gd shot 90 -- --no-ui --no-save --test=res://tests/h0_shot.gd --scene=cars --prefix=scratch/cars
func cars() -> void:
	var defs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicles.json"))
	var all := HumanChar.presets()
	var k := 0
	for id: String in defs:
		var v := Registry.prop_visual(id); add_child(v)
		for m in v.find_children("*", "MeshInstance3D", true, false): (m as MeshInstance3D).transparency = float(Config.args.get("transparency", 0.78))
		var size := Registry.prop_size(id)
		var xf := Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.5, 0)).translated(Vector3(0, 0, 0))
		v.transform = xf
		var s: Array = Registry.prop(id).get("seat", [0, 0, 0])
		var seat := xf * Transform3D(Basis(Vector3.UP, PI), Vector3(s[0], s[1], s[2]))
		var av := Avatar.new(); add_child(av); av.show_tag = false
		av.set_view({"outfit": WardrobeSource.from_x1(all[0 if k % 2 == 0 else 1]), "key": "v%d" % k, "team_color": Color(0, 0, 0, 0)}, 0)
		av.seat_drop = VehicleManager.seat_drop_for(Registry.prop(id))
		av.transform = seat
		for f in 90: av.update_motion(1.0 / 60.0, Vector3.ZERO, seat.basis.get_euler().y, 0.0, PMsg.F_ALIVE | PMsg.F_SEATED | PMsg.F_DRIVER); await get_tree().physics_frame
		look(seat.origin + Vector3(-size.x * 2.6 - 2.0, 0.55, 0.0), seat.origin + Vector3(0, 0.55, 0), 30.0)
		await _snap("%02d_%s" % [k, id.replace("vehicle_", "")])
		print("[h0] ", id, " drop ", av.seat_drop)
		av.queue_free(); v.queue_free(); k += 1

## Humans (presets) and every undead kind at 8, 25 and 40 m from the camera, each with the level of detail the game gives it there (0 under 12 m, 1 under 35 m, 2 beyond).
## ./gd shot 90 -- --no-ui --no-save --test=res://tests/h0_shot.gd --scene=dist --prefix=scratch/dist [--fov=30]
func dist() -> void:
	var all := HumanChar.presets()
	var fov := float(Config.args.get("fov", 34.0))
	var kinds := UndeadBuild.kinds()
	var rows := [8.0, 25.0, 40.0]
	for which in ["humans", "undead"]:
		var nodes := []
		for ri in rows.size():
			var d: float = rows[ri]
			var lod := 0 if d < 12.0 else (1 if d < 35.0 else 2)
			var n := 5
			for k in n:
				var x := (k - (n - 1) * 0.5 + (ri - 1) * 0.33) * (d * 0.19)       # a different angle in every row so that a near figure does not hide a far one
				if which == "humans":
					var av := Avatar.new(); add_child(av); av.show_tag = false; av.manual_clock = true
					av.set_view({"outfit": WardrobeSource.from_x1(all[[0, 1, 2, 3, 7][k]]), "key": "d%d_%d" % [ri, k], "team_color": Color(0, 0, 0, 0)}, lod)
					av.position = Vector3(x, 0, -d); av.rotation.y = PI
					for f in 40: av.update_motion(1.0 / 60.0, Vector3.ZERO, PI, 0.0, PMsg.F_GROUND | PMsg.F_ALIVE)
					nodes.append(av)
				else:
					var c := UndeadBuild.instance(kinds[k], k % 3, lod)
					add_child(c); c.position = Vector3(x, 0, -d); c.rotation.y = PI
					var ap := AnimationPlayer.new(); ap.name = "AnimationPlayer"; c.add_child(ap)
					ap.add_animation_library("", UndeadBuild.library(UndeadBuild.sex_of(kinds[k], k % 3)))
					ap.play("%s_idle" % kinds[k]); ap.seek(0.3, true)
					nodes.append(c)
		look(Vector3(0, 1.6, 0), Vector3(0, 1.0, -22), fov)
		await get_tree().create_timer(0.6).timeout
		await _snap(which)
		for n: Node in nodes: n.queue_free()
		await get_tree().process_frame
