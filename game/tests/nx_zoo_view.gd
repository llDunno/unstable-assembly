extends Node
## How big the Machine Zoo's machines look from the place where a visitor stands to look at them (the yellow-orange mark in front of every stand), and pictures of it.
## For every machine (or the ones named in --idx=0,5,9) the camera stands at ZooWorld.view_spot (eye 1.7 m above the floor), looks at the middle of the machine and its stand, 80 degrees of
## field of view (the game's), 16 : 9. Every prop of the machine and the stand (the plinth or the pad) are projected into the picture: the share of the picture's width and height that
## the machine covers, and the machine with its stand. The goal: the machine with its stand covers at least a third of the width or of the height.
##   ./gd shot 280 --resolution 1920x1080 -- --host --map=machine_zoo --mode=sandbox --no-vsync --no-save --no-ui --port=35362 --test=res://tests/nx_zoo_view.gd --size=1920x1080 \
##        --out=<absolute dir> --tag=after [--idx=0,3,6] [--shots=0,3] [--fov=80]
## Prints "[zoo_view] id  machine w h  stand+machine w h" per machine, a csv next to the pictures, and FAIL lines for those under a third. Pass/fail: it fails when one is under a third.
var _cam: Camera3D

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 280.0))).timeout.connect(func() -> void: print("[zoo_view] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	var out := str(Config.args.get("out", ProjectSettings.globalize_path("res://../scratch/size")))
	var tag := str(Config.args.get("tag", "view"))
	DirAccess.make_dir_recursive_absolute(out)
	var wh := str(Config.args.get("size", "1920x1080")).split("x")
	var win := get_window()
	win.borderless = true; win.mode = Window.MODE_WINDOWED; win.position = Vector2i.ZERO; win.size = Vector2i(int(wh[0]), int(wh[1]))
	var t0 := Time.get_ticks_msec()
	while Game.world == null or Game.world.map == null or Game.world.players.local == null or Game.world.get_node_or_null("Gfx") == null:
		await get_tree().process_frame
		if Time.get_ticks_msec() - t0 > 40000: print("[zoo_view] FAIL the world did not come up"); get_tree().quit(1); return
	var w: World = Game.world
	while not w.voxels.is_idle() or Time.get_ticks_msec() - t0 < 3500: await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	var zoo: ZooWorld = w.get_meta("zoo")
	_cam = Camera3D.new(); _cam.fov = float(Config.args.get("fov", 80.0)); _cam.far = 900.0; w.add_child(_cam); _cam.current = true
	var n: int = ZooMachines.IDS.size()
	var idx: Array = []
	if Config.args.has("idx"): for s: String in str(Config.args.idx).split(","): idx.append(int(s))
	else: for i in n: idx.append(i)
	var shots: Array = []
	if Config.args.has("shots"): for s: String in str(Config.args.shots).split(","): shots.append(int(s))
	var rows := ["id,machine_w,machine_h,with_stand_w,with_stand_h"]
	var fails := 0
	for i: int in idx:
		var id: String = ZooMachines.IDS[i]
		var pids: Array = zoo.plots[id].pids
		var spot := ZooWorld.view_spot(i, float(zoo.floor_y))
		var eye := spot + Vector3(0, 1.7, 0)
		# the boxes: every prop of the machine, and the stand (plinth top or pad)
		var boxes: Array = []
		var lo := Vector3(INF, INF, INF); var hi := Vector3(-INF, -INF, -INF)
		for pid: int in pids:
			var p := w.props.get_prop(pid)
			if p == null: continue
			var s := Registry.prop_size(p.def_id) * 0.5
			var b := p.global_transform.basis
			var ext := (b * Vector3(s.x, 0, 0)).abs() + (b * Vector3(0, s.y, 0)).abs() + (b * Vector3(0, 0, s.z)).abs()
			var bb := AABB(p.global_position - ext, ext * 2.0)
			boxes.append(bb); lo = lo.min(bb.position); hi = hi.max(bb.end)
		var cell := ZooWorld.plot_cells(i)
		var stand := AABB(Vector3(cell.x0, float(zoo.floor_y) + (0.0 if ZooWorld.plinth_of(i) > 0.0 else -1.0 + 0.0), cell.z0), Vector3(cell.x1 + 1 - cell.x0, 1.0, cell.z1 + 1 - cell.z0))
		if ZooWorld.plinth_of(i) <= 0.0: stand = AABB(Vector3(cell.x0, float(zoo.floor_y) - 0.05, cell.z0), Vector3(cell.x1 + 1 - cell.x0, 0.05, cell.z1 + 1 - cell.z0))
		var mid := (lo + hi) * 0.5
		var look_at := Vector3(mid.x, minf(mid.y, float(zoo.floor_y) + ZooWorld.plinth_of(i) + 1.0), mid.z)
		_cam.global_position = eye; _cam.look_at(look_at, Vector3.UP)
		for k in 6: await get_tree().process_frame
		var vs := Vector2(get_viewport().get_visible_rect().size)
		var m := _rect(boxes, vs)
		var all: Array = boxes.duplicate(); all.append(stand)
		var ms := _rect(all, vs)
		var mw: float = m.size.x / vs.x; var mh: float = m.size.y / vs.y; var sw: float = ms.size.x / vs.x; var sh: float = ms.size.y / vs.y
		var good := maxf(sw, sh) >= 1.0 / 3.0
		if not good: fails += 1
		var line := "%s,%.3f,%.3f,%.3f,%.3f" % [id, mw, mh, sw, sh]
		rows.append(line)
		print("[zoo_view] %-17s machine %2.0f%% x %2.0f%%   with stand %2.0f%% x %2.0f%%  %s" % [id, mw * 100, mh * 100, sw * 100, sh * 100, "ok" if good else "FAIL (under a third)"])
		if shots.has(i):
			await get_tree().create_timer(0.4).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%02d_%s.png" % [out, tag, i, id])
	var f := FileAccess.open("%s/%s_zoo_view.csv" % [out, tag], FileAccess.WRITE)
	if f != null: f.store_string("\n".join(rows) + "\n")
	print("[zoo_view] ", "PASS" if fails == 0 else "FAIL", " ", idx.size() - fails, " of ", idx.size(), " machines fill a third of the picture with their stand")
	get_tree().quit(0 if fails == 0 else 1)

## The screen rectangle round the corners of the boxes (clipped to the picture).
func _rect(boxes: Array, vs: Vector2) -> Rect2:
	var lo := Vector2(INF, INF); var hi := Vector2(-INF, -INF)
	for bb: AABB in boxes:
		for k in 8:
			var q := bb.get_endpoint(k)
			if _cam.is_position_behind(q): continue
			var u := _cam.unproject_position(q)
			lo = lo.min(u); hi = hi.max(u)
	if lo.x == INF: return Rect2()
	return Rect2(lo, hi - lo).intersection(Rect2(Vector2.ZERO, vs))
