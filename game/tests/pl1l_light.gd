extends Node
## Wave 6 light measurement (docs/POLISH_PLAN.md section 8): the SAME two views of every map, picture and numbers.
##   ./gd shot 600 --resolution 1280x720 -- --host --map=meadow --mode=sandbox --no-vsync --no-save --no-ui --port=34280 \
##        --test=res://tests/pl1l_light.gd --out=<absolute dir> --tag=after [--maps=town,arena] [--size=960x540]
## One process walks through the maps with Game.change_session. Views (the rule, so every map is judged the same way):
##   eye   the first spawn of team 0, eye height, looking at the middle of the world, 4 degrees down; a grown human stands 6 m ahead
##   high  10 m behind and 9 m above that spawn, looking at a point 14 m in front of it
## Per picture it prints and writes (<out>/<tag>_light.csv): mean luma 0..1 (sRGB, Rec.709 weights), contrast (p95 - p5 of luma), the share of
## near-black (< 0.08) and near-white (> 0.92) pixels, the sun (elevation above the horizon, azimuth degrees) and the sun's strength.
## Pictures: <out>/<tag>_<map>_<eye|high>.png. Dark maps are fine only where they are chosen (docs/DESIGN.md "One light").
const BLACK := 0.08
const WHITE := 0.92
var _cam: Camera3D
var _rows: Array[String] = []
var _fails := 0

func _ready() -> void:
	var lim := float(Config.args.get("limit", 560.0))
	get_tree().create_timer(lim).timeout.connect(func() -> void: print("[pl1l] FAIL timeout"); _write(str(Config.args.get("out", "")), str(Config.args.get("tag", "light"))); get_tree().quit(1))
	_run.call_deferred()

func _maps() -> Array:
	if Config.args.has("maps"): return str(Config.args.maps).split(",", false)
	var out := []
	for id: String in Registry.MAPS:
		if id.begins_with("lesson_") or id == "surf_custom": continue
		out.append(id)
	return out

func _run() -> void:
	var out := str(Config.args.get("out", ProjectSettings.globalize_path("res://../shots/light")))
	var tag := str(Config.args.get("tag", "light"))
	DirAccess.make_dir_recursive_absolute(out)
	var wh := str(Config.args.get("size", "1280x720")).split("x")
	var win := get_window()
	win.borderless = true; win.mode = Window.MODE_WINDOWED; win.position = Vector2i.ZERO; win.size = Vector2i(int(wh[0]), int(wh[1]))
	_rows.append("map,view,mean,contrast,black,white,sun_elev,sun_az,sun_energy,ambient,exposure,frame_ms,worst_ms")
	var list := _maps()
	for i in list.size():
		var id: String = list[i]
		if Game.map_id != id: Game.change_session(id, "sandbox")
		await _settle(id)
		await _pictures(id, out, tag)
	_write(out, tag)
	print("[pl1l] ", "PASS" if _fails == 0 else "FAIL", " ", _rows.size() - 1, " rows")
	get_tree().quit(0 if _fails == 0 else 1)

func _write(out: String, tag: String) -> void:
	if out == "": return
	var f := FileAccess.open("%s/%s_light.csv" % [out, tag], FileAccess.WRITE)
	if f != null: f.store_string("\n".join(_rows) + "\n")

## The world of `id` is up, meshed and has its sky.
func _settle(id: String) -> void:
	var t0 := Time.get_ticks_msec()
	while Game.world == null or Game.world.map == null or Game.world.map.id != id or Game.world.players.local == null or Game.world.get_node_or_null("Gfx") == null:
		await get_tree().process_frame
		if Time.get_ticks_msec() - t0 > 40000: print("[pl1l] FAIL world of ", id, " did not come up"); _fails += 1; return
	var w: World = Game.world
	while not w.voxels.is_idle() or Time.get_ticks_msec() - t0 < 2500: await get_tree().process_frame
	await get_tree().create_timer(1.2).timeout

func _pictures(id: String, out: String, tag: String) -> void:
	var w: World = Game.world
	if _cam != null and is_instance_valid(_cam): _cam.queue_free()
	_cam = Camera3D.new(); _cam.fov = 70.0; _cam.far = 900.0; w.add_child(_cam); _cam.current = true
	var sp: Vector3 = (w.map.spawns(0)[0] as Transform3D).origin
	var mid := Vector3(w.map.size.x * 0.5, sp.y, w.map.size.z * 0.5)
	var dir := Vector3(mid.x - sp.x, 0, mid.z - sp.z)
	dir = Vector3(0, 0, -1) if dir.length() < 8.0 else dir.normalized()
	# a grown human 6 m ahead of the eye (the scale and the skin tone against the light)
	var av := Avatar.new(); av.show_tag = false; w.add_child(av)
	av.set_view({"outfit": WardrobeHub.default_look(5), "team_color": Color(0, 0, 0, 0), "key": "pl1l"}, 0)
	var ground := float(w.voxels.height_at(floori(sp.x + dir.x * 6.0), floori(sp.z + dir.z * 6.0)))
	av.global_position = Vector3(sp.x + dir.x * 6.0, maxf(ground, sp.y), sp.z + dir.z * 6.0); av.rotation.y = atan2(-dir.x, -dir.z) + PI
	av.update_motion(0.016, Vector3.ZERO, av.rotation.y, 0.0, PMsg.F_ALIVE | PMsg.F_GROUND)
	_cam.global_position = sp + Vector3(0, 1.7, 0); _cam.look_at(sp + Vector3(0, 1.7, 0) + dir * 10.0 + Vector3(0, -0.7, 0), Vector3.UP)
	await _snap(id, "eye", out, tag)
	_cam.global_position = sp - dir * 10.0 + Vector3(0, 9, 0); _cam.look_at(sp + dir * 14.0, Vector3.UP)
	await _snap(id, "high", out, tag)
	av.queue_free()

func _snap(id: String, view: String, out: String, tag: String) -> void:
	for i in 6: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s_%s_%s.png" % [out, tag, id, view])
	var m := measure(img)
	var g := Game.world.get_node("Gfx") as GfxEnv
	var to_sun := g.sun.global_transform.basis.z   # the light travels along -Z of the sun node; the sun itself is the other way
	var elev := rad_to_deg(asin(clampf(to_sun.y, -1.0, 1.0)))
	var az := fposmod(rad_to_deg(atan2(to_sun.x, -to_sun.z)), 360.0)   # 0 = towards -Z, 90 = towards +X
	# frame time of this view: 45 frames after the picture (no VSync; noisy on a shared PC, compare with the same run on unchanged code)
	var t0 := Time.get_ticks_usec(); var last := t0; var worst := 0.0
	for i in 45:
		await get_tree().process_frame
		var now := Time.get_ticks_usec(); worst = maxf(worst, float(now - last) / 1000.0); last = now
	var row := "%s,%s,%.3f,%.3f,%.3f,%.3f,%.1f,%.0f,%.2f,%.2f,%.2f,%.2f,%.1f" % [id, view, m.mean, m.contrast, m.black, m.white, elev, az, g.sun.light_energy, g.env.ambient_light_energy, g.env.tonemap_exposure, float(last - t0) / 1000.0 / 45.0, worst]
	_rows.append(row)
	print("[pl1l] ", row)

## Luma statistics of a picture: mean, contrast (p95 - p5), share of near-black and near-white pixels.
static func measure(img: Image) -> Dictionary:
	var im := img.duplicate() as Image
	im.convert(Image.FORMAT_RGB8)
	im.resize(320, 180, Image.INTERPOLATE_BILINEAR)
	var d := im.get_data()
	var hist := PackedInt32Array(); hist.resize(256)
	var n := d.size() / 3
	var sum := 0.0; var black := 0; var white := 0
	for i in n:
		var l := (0.2126 * d[i * 3] + 0.7152 * d[i * 3 + 1] + 0.0722 * d[i * 3 + 2]) / 255.0
		sum += l
		hist[int(l * 255.0 + 0.5)] += 1
		if l < BLACK: black += 1
		elif l > WHITE: white += 1
	var acc := 0; var p5 := 0; var p95 := 255
	for k in 256:
		acc += hist[k]
		if acc < n * 0.05: p5 = k
		if acc < n * 0.95: p95 = k + 1
	return {"mean": sum / n, "contrast": float(p95 - p5) / 255.0, "black": float(black) / n, "white": float(white) / n}
