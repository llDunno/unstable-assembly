extends Node
## Polish wave 4 (team block), gate item 96: no full-screen flash over 3 a second, also with several causes at once. Windowed (invisible desktop),
## listen host at night. For 6 s the screen gets everything that flashes at the same time: explosions beside the camera (12 a second), bullet impacts a
## metre from it (12 a second), blocks broken and placed in front of it (10 a second), hits on the player (8 a second). Every frame is read back,
## reduced to 32 x 18 cells of relative luminance, and a "flash" is counted the WCAG way: a rise of 10 % luminance over a quarter of the screen.
##   APPDATA=<fresh> ./gd shot 90 -- --host --map=flatgrass --mode=sandbox --port=P --no-save --no-first-run --no-vsync --hour=22.5 --out=<dir> [--gate=0] --test=res://tests/pl2_flash.gd
## Writes <dir>/values.flash.json: flash.wcag_per_second_max (limit 3), flash.mean_peaks_per_second_max, flash.fps, flash.frames.
var w: World
var values := {}

static func _lin(c: float) -> float:
	return c / 12.92 if c <= 0.03928 else pow((c + 0.055) / 1.055, 2.4)

func _grid() -> PackedFloat32Array:
	var img := get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.resize(32, 18, Image.INTERPOLATE_BILINEAR)
	var out := PackedFloat32Array(); out.resize(32 * 18)
	for y in 18: for x in 32:
		var c := img.get_pixel(x, y)
		out[y * 32 + x] = 0.2126 * _lin(c.r) + 0.7152 * _lin(c.g) + 0.0722 * _lin(c.b)
	return out

static func _peaks(ts: Array, ys: Array, thr: float) -> Array:
	var out := []; var dir := 0
	var ext := float(ys[0]); var ext_t := float(ts[0])
	for i in ys.size():
		var m: float = ys[i]
		if dir >= 0:
			if m > ext: ext = m; ext_t = ts[i]
			elif ext - m >= thr: out.append(ext_t); dir = -1; ext = m
		else:
			if m < ext: ext = m
			elif m - ext >= thr: dir = 1; ext = m; ext_t = ts[i]
	return out

static func _max_per_second(times: Array) -> int:
	var best := 0
	for i in times.size():
		var n := 0
		for j in range(i, times.size()): if float(times[j]) - float(times[i]) < 1.0: n += 1
		best = maxi(best, n)
	return best

func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func() -> void: print("[pl2fl] FAIL timeout"); get_tree().quit(2))
	if not "scratch" in OS.get_user_data_dir(): print("[pl2fl] FAIL not an isolated data folder, refusing to go on"); get_tree().quit(1); return
	_run()

func _run() -> void:
	while Game.world == null or Game.world.players == null or Game.world.players.local == null or not Game.world.players.local.alive: await get_tree().process_frame
	await get_tree().create_timer(2.5).timeout
	w = Game.world
	Comfort.gate_off = int(Config.args.get("gate", 1)) == 0
	w.ping.clock.set_hour(float(Config.args.get("hour", 22.5)))
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var layer := CanvasLayer.new(); add_child(layer)
	var hud := Hud.new(); layer.add_child(hud); hud.bind_world()
	var l := w.players.local
	l.bot = {"yaw": 0.0, "pitch": -0.05}
	var cam := w.players.camera()
	var stone := Registry.block_id("stone")
	await get_tree().create_timer(1.5).timeout
	var ts := []; var mean := []; var rises := []
	var prev := _grid()
	var t0 := Time.get_ticks_msec() / 1000.0
	var next_boom := 0.0; var next_hit := 0.0; var next_imp := 0.0; var next_blk := 0.0
	var counts := {"explosions": 0, "hurts": 0, "impacts": 0, "blocks": 0}
	var fwd := -cam.global_basis.z
	while true:
		var t := Time.get_ticks_msec() / 1000.0 - t0
		if t > 6.0: break
		if t >= next_boom:
			next_boom += 1.0 / 12.0; counts.explosions += 1
			Fx.explosion(w, cam.global_position + cam.global_basis * Vector3(randf_range(-2, 2), -0.5, -randf_range(5, 8)), 3.0)
		if t >= next_imp:
			next_imp += 1.0 / 12.0; counts.impacts += 1
			Fx.impact(w, cam.global_position + fwd * 1.0 + cam.global_basis * Vector3(randf_range(-0.5, 0.5), randf_range(-0.6, 0.3), 0.0), -fwd)
		if t >= next_blk:
			next_blk += 0.1; counts.blocks += 1
			var c := Vector3i((cam.global_position + fwd * 3.0 + Vector3(randf_range(-1.5, 1.5), randf_range(-1.5, 0.0), 0.0)).floor())
			if counts.blocks % 2 == 0: BlockFx.broken(w, c, stone, false)
			else: BlockFx.placed(w, c, stone, false)
		if t >= next_hit:
			next_hit += 0.125; counts.hurts += 1
			w.combat.local_hurt.emit(20, Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)))
		await RenderingServer.frame_post_draw
		var g := _grid()
		var s := 0.0; var up := 0
		for i in g.size():
			s += g[i]
			if g[i] - prev[i] >= 0.1: up += 1
		ts.append(t); mean.append(s / g.size())
		if float(up) / g.size() >= 0.25: rises.append(t)
		prev = g
	var distinct := []   # rise frames closer than 0.1 s are one flash
	for r: float in rises: if distinct.is_empty() or r - float(distinct.back()) > 0.1: distinct.append(r)
	var best_peaks := 0
	for thr: float in [0.01, 0.02, 0.05]: best_peaks = maxi(best_peaks, _max_per_second(_peaks(ts, mean, thr)))
	values["flash.wcag_per_second_max"] = _max_per_second(distinct)
	values["flash.wcag_total"] = distinct.size()
	values["flash.mean_peaks_per_second_max"] = best_peaks
	values["flash.fps"] = snappedf(float(ts.size()) / 6.0, 0.1)
	values["flash.gate"] = 0 if Comfort.gate_off else 1
	print("[pl2fl] gate %s, %d frames (%.0f fps), %s in 6 s: WCAG-style flashes %d (at most %d in any second), mean-luminance peaks at most %d in any second" % ["off" if Comfort.gate_off else "on", ts.size(), values["flash.fps"], str(counts), distinct.size(), values["flash.wcag_per_second_max"], best_peaks])
	get_viewport().get_texture().get_image().save_png("res://../deliver/block/flash_storm_night.png")
	var out := str(Config.args.get("out", ""))
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
		FileAccess.open(out.path_join("values.flash.json"), FileAccess.WRITE).store_string(JSON.stringify(values, " "))
	Comfort.gate_off = false
	var ok: bool = int(values["flash.wcag_per_second_max"]) <= 3 or Comfort.gate_off
	print("[pl2fl] ", "ALL OK" if ok else "FAIL: more than 3 flashes in a second")
	get_tree().quit(0 if ok else 1)
