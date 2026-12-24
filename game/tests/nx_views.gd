extends Node
## Pictures of fixed views of one map, with the luma numbers of tests/pl1l_light.gd (mean, contrast, share of near-black and near-white, and `centre`: the mean of the lower middle of the picture, the floor in a floor view), for the
## before and after pictures of a map that was dressed. Not a pass or fail test: it always passes when every picture was made.
##   ./gd shot 300 --resolution 1280x720 -- --host --map=vault_row --mode=heist --no-vsync --no-save --no-ui --port=35080 \
##        --test=res://tests/nx_views.gd --out=<absolute dir> --tag=before --views="name:x,y,z:tx,ty,tz;name2:..." [--fov=70] [--ui=1 (keep the UI)]
## A view is the eye position and the point looked at, in world metres. The world is looked at as it stands after the map and the mode have started.
var _cam: Camera3D
var _rows: Array[String] = []

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 280.0))).timeout.connect(func() -> void: print("[nx_views] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	var out := str(Config.args.get("out", ProjectSettings.globalize_path("res://../shots/nx")))
	var tag := str(Config.args.get("tag", "view"))
	if Config.args.has("quality"): Config.set_setting("quality", int(Config.args.quality))   # --quality=0|1|2: Low, Medium, High (not saved with --no-save)
	DirAccess.make_dir_recursive_absolute(out)
	var wh := str(Config.args.get("size", "1280x720")).split("x")
	var win := get_window()
	win.borderless = true; win.mode = Window.MODE_WINDOWED; win.position = Vector2i.ZERO; win.size = Vector2i(int(wh[0]), int(wh[1]))
	var t0 := Time.get_ticks_msec()
	while Game.world == null or Game.world.map == null or Game.world.players.local == null or Game.world.get_node_or_null("Gfx") == null:
		await get_tree().process_frame
		if Time.get_ticks_msec() - t0 > 40000: print("[nx_views] FAIL the world did not come up"); get_tree().quit(1); return
	var w: World = Game.world
	while not w.voxels.is_idle() or Time.get_ticks_msec() - t0 < 3500: await get_tree().process_frame
	await get_tree().create_timer(float(Config.args.get("wait", 1.5))).timeout
	print("[nx_views] mode title: ", w.mode.title() if w.mode != null else "-")
	if Config.args.has("heist_end"):   # the end panel of a Heist round: red cracked blue's vault, blue never got into red's
		var hm: Variant = w.mode
		hm.times = {1: 83.0, 2: -1.0}; hm.crackers = {1: "Ada", 2: ""}
		hm._finish()
		await get_tree().create_timer(1.5).timeout
	if Config.args.has("avatars"):   # Rolling Fortress: that many people arrive on the deck one after the other (V4Truck.deck_point) and stand there
		var tr: V4Truck = w.mode.truck
		var rng := RandomNumberGenerator.new(); rng.seed = 5
		var spots: Array = []
		for i in int(Config.args.avatars): spots.append(tr.deck_point(rng, spots))
		for i in spots.size():
			var av := Avatar.new(); av.show_tag = false; tr.prop.add_child(av)
			av.set_view({"outfit": WardrobeHub.default_look(5 + i * 3), "team_color": Color(0, 0, 0, 0), "key": "nx%d" % i}, 0)
			av.global_position = spots[i]; av.global_rotation = tr.prop.global_rotation
			av.update_motion(0.016, Vector3.ZERO, av.rotation.y, 0.0, PMsg.F_ALIVE | PMsg.F_GROUND)
		var cp: Vector3 = tr.prop.global_transform * Vector3(0, 3.2, -9.0); var tp: Vector3 = tr.prop.global_transform * Vector3(0, 0.2, -2.5)
		Config.args["views"] = "deck:%f,%f,%f:%f,%f,%f" % [cp.x, cp.y, cp.z, tp.x, tp.y, tp.z]
		var cp2: Vector3 = tr.prop.global_transform * Vector3(-6, 8.0, -7.0)
		Config.args["views"] += ";deck2:%f,%f,%f:%f,%f,%f" % [cp2.x, cp2.y, cp2.z, tp.x, tp.y, tp.z]
	_cam = Camera3D.new(); _cam.fov = float(Config.args.get("fov", 70.0)); _cam.far = 900.0; w.add_child(_cam); _cam.current = true
	var views := str(Config.args.get("views", "")).split(";", false)
	var n := 0
	for v: String in views:
		var parts := v.split(":")
		if parts.size() < 3: continue
		_cam.global_position = _vec(parts[1]); _cam.look_at(_vec(parts[2]), Vector3.UP)
		for i in 8: await get_tree().process_frame
		await get_tree().create_timer(float(Config.args.get("settle", 0.5))).timeout   # things that look at the camera every so often (the price tags of Last Stand, 5 times a second) catch up
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/%s_%s.png" % [out, tag, parts[0]])
		if Config.args.has("fps"):   # --fps=1: the mean frame time of 120 frames in this view (vsync off)
			var t1 := Time.get_ticks_usec()
			for i in 120: await get_tree().process_frame
			print("[nx_views] frame_ms ", parts[0], " ", snappedf((Time.get_ticks_usec() - t1) / 120000.0, 0.01))
		if Config.args.has("ls_dump"):   # Last Stand: where every price tag is and whether it is drawn
			for vw: Node in Game.world.find_children("*", "ZLsView", true, false):
				for id: String in vw._tags:
					var tg: Node3D = vw._tags[id]; var lb := tg.get_node("L") as Label3D
					var dd := tg.global_position - _cam.global_position
					var hit := _cam.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(_cam.global_position, tg.global_position - dd / dd.length() * 0.8, Layers.WORLD))
					print("[nx_views] ray ", id, " hit ", hit.get("position", "none"), " ", (hit.get("collider") as Node).get_class() if hit.has("collider") else "")
					print("[nx_views] tag ", id, " at ", tg.global_position, " tag.visible ", tg.visible, " label.visible ", lb.visible, " lift ", lb.position.y, " text ", lb.text.replace("\n", "|"), " dist ", snappedf(_cam.global_position.distance_to(tg.global_position), 0.1), " aabb ", lb.get_aabb().size, " pixel ", lb.pixel_size)
		if Config.args.has("cells"):   # "x,y,z" : the block ids along z around that cell (what stands in front of a door)
			var cc := _vec(str(Config.args.cells))
			var line := ""
			for dz in range(-4, 5): line += " z%d=%d" % [int(cc.z) + dz, Game.world.voxels.get_block(Vector3i(int(cc.x), int(cc.y), int(cc.z) + dz))]
			print("[nx_views] cells", line)
		var m := measure(img)
		var row := "%s,%s,%.3f,%.3f,%.3f,%.3f,%.3f" % [tag, parts[0], m.mean, m.contrast, m.black, m.white, m.centre]
		_rows.append(row); print("[nx_views] ", row)
		n += 1
	var f := FileAccess.open("%s/%s_views.csv" % [out, tag], FileAccess.WRITE)
	if f != null: f.store_string("tag,view,mean,contrast,black,white,centre\n" + "\n".join(_rows) + "\n")
	print("[nx_views] PASS ", n, " pictures")
	get_tree().quit(0)

func _vec(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))

static func measure(img: Image) -> Dictionary:
	var im := img.duplicate() as Image
	im.convert(Image.FORMAT_RGB8)
	im.resize(320, 180, Image.INTERPOLATE_BILINEAR)
	var d := im.get_data()
	var hist := PackedInt32Array(); hist.resize(256)
	var n := d.size() / 3
	var sum := 0.0; var black := 0; var white := 0
	var csum := 0.0; var cn := 0   # the middle of the lower half (x 25 to 75 %, y 55 to 80 %): in the floor views the floor itself
	for i in n:
		var px := i % 320; var py := i / 320
		if px >= 80 and px < 240 and py >= 99 and py < 144: csum += (0.2126 * d[i * 3] + 0.7152 * d[i * 3 + 1] + 0.0722 * d[i * 3 + 2]) / 255.0; cn += 1
		var l := (0.2126 * d[i * 3] + 0.7152 * d[i * 3 + 1] + 0.0722 * d[i * 3 + 2]) / 255.0
		sum += l
		hist[int(l * 255.0 + 0.5)] += 1
		if l < 0.08: black += 1
		elif l > 0.92: white += 1
	var acc := 0; var p5 := 0; var p95 := 255
	for k in 256:
		acc += hist[k]
		if acc < n * 0.05: p5 = k
		if acc < n * 0.95: p95 = k + 1
	return {"centre": csum / maxf(cn, 1), "mean": sum / n, "contrast": float(p95 - p5) / 255.0, "black": float(black) / n, "white": float(white) / n}
