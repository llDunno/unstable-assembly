extends Node
## Pictures of the factory: the demo line, belts with items, corners and ramps, the machines. PNGs land in <work>/shots/r_<name>.png.
## ./gd shot 120 -- --no-ui --host --no-save --port=32728 --map=flatgrass --test=res://tests/r_shot.gd
var _cam: Camera3D
var _dir := ""
var w: World
var fm: FactoryManager
const G := 16

func _ready() -> void:
	get_tree().create_timer(140.0).timeout.connect(func() -> void: print("[r_shot] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_cam.get_viewport().get_texture().get_image().save_png("%s/r_%s.png" % [_dir, name_])
	print("[r_shot] ", name_)

func _look(pos: Vector3, at: Vector3, fov := 60.0) -> void:
	_cam.fov = fov; _cam.position = pos; _cam.look_at(at)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _run() -> void:
	while Game.world == null: await get_tree().process_frame
	w = Game.world; fm = w.factory
	var t0 := Time.get_ticks_msec()
	while not w.voxels.is_idle() or Time.get_ticks_msec() - t0 < 2500: await get_tree().process_frame
	_cam = Camera3D.new(); _cam.far = 300; w.add_child(_cam); _cam.current = true
	_dir = ProjectSettings.globalize_path("res://../shots")
	DirAccess.make_dir_recursive_absolute(_dir)
	var o := Vector3i(50, G, 50)
	var d := FactoryDemo.build(w, o)
	var hop := fm.machine_in(d.cells.hopper)
	hop.outbuf["coal"] = 20
	# a closed ring with two ramps and corners, full of items
	var b := Vector3i(50, G, 62)
	var ring := [[0, 0, 0, 1, 0], [1, 0, 0, 1, 0], [2, 0, 0, 1, 0], [3, 0, 0, 1, 0], [4, 0, 0, 1, 1], [5, 1, 0, 1, 1], [6, 2, 0, 2, 0], [6, 2, 1, 2, 0],
		[6, 2, 2, 3, 0], [5, 2, 2, 3, -1], [4, 1, 2, 3, -1], [3, 0, 2, 3, 0], [2, 0, 2, 3, 0], [1, 0, 2, 3, 0], [0, 0, 2, 0, 0], [0, 0, 1, 0, 0]]
	for e: Array in ring: fm.set_belt(b + Vector3i(e[0], e[1], e[2]), e[3], e[4])
	var items := ["iron_plate", "copper_plate", "coal", "iron_ore", "sand", "glass", "brick", "log", "clay", "charcoal", "stone", "copper_ore", "gravel", "dirt"]
	var n := 0
	for e: Array in ring:
		for f in [0.12, 0.37, 0.62, 0.87]:
			if n % 3 != 2 and fm.sim.insert(b + Vector3i(e[0], e[1], e[2]), FactoryItems.idx(items[n % items.size()]), f): n += 1
			else: n += 1
	fm.make_crate("iron_plate", 14, Vector3(54, G + 1.0, 58), 0)
	fm.make_crate("coal", 20, Vector3(55.3, G + 1.0, 58.2), 0)
	fm.make_crate("glass", 9, Vector3(56.4, G + 1.0, 58.0), 0)
	fm.spill({"iron_ore": 300}, Vector3(60, G + 0.3, 58), 0)
	await _wait(14.0)
	for i in 12: fm.sim.insert(d.cells.iron_drill + Vector3i(1, 0, 0), FactoryItems.idx("iron_ore" if i % 2 == 0 else "coal"), 0.5) if false else null
	var idr := fm.machine_in(d.cells.iron_drill); var cdr := fm.machine_in(d.cells.coal_drill); var sm := fm.machine_in(d.cells.smelter)
	print("[r_shot] items on belts ", fm.sim.item_count(), " iron drill ", idr.outbuf, idr.fuel, idr.starved, " coal drill ", cdr.outbuf, cdr.fuel, " smelter ", sm.inbuf, sm.fuel, sm.outbuf, " drops ", fm.drops, " shown ", fm.view.belts.shown_items)
	_look(Vector3(46, G + 7, 42), Vector3(58, G, 52), 62)
	await _snap("overview")
	_look(Vector3(52.5, G + 1.6, 56.5), Vector3(55, G + 0.4, 51.5), 65)
	await _snap("line_close")
	_look(Vector3(60, G + 2.2, 55.2), Vector3(58.5, G + 0.7, 51.3), 55)
	await _snap("smelter")
	_look(Vector3(47, G + 5.5, 59.5), Vector3(53.5, G + 0.8, 63.2), 62)
	await _snap("loop")
	_look(Vector3(55.5, G + 1.3, 59.2), Vector3(56.2, G + 0.4, 57.5), 45)
	await _snap("crates")
	var smelter := fm.machine_in(d.cells.smelter)
	fm.view.panel.show_info(smelter.pid, fm.panel_info(smelter.pid))
	_look(Vector3(60, G + 2.2, 55.2), Vector3(58.5, G + 0.7, 51.3), 55)
	await _snap("panel")
	fm.view.panel.close()
	fm.view.handler.select("tool:belt")
	await _wait(0.5)
	await _snap("hud")
	fm.view.handler.deselect()
	# many items: nine rings of 64 belts with 2,000 items around the camera
	var items2 := FactoryItems.ids()
	var o2 := Vector3i(20, G, 20)
	var k := 0
	for r in 9:
		var base := o2 + Vector3i((r % 3) * 20, 0, (r / 3) * 20)
		var cells: Array[Vector3i] = []
		for i in 16: cells.append(base + Vector3i(i, 0, 0))
		for i in 16: cells.append(base + Vector3i(16, 0, i))
		for i in 16: cells.append(base + Vector3i(16 - i, 0, 16))
		for i in 16: cells.append(base + Vector3i(0, 0, 16 - i))
		for i in cells.size():
			var dd := cells[(i + 1) % cells.size()] - cells[i]
			fm.set_belt(cells[i], 1 if dd.x > 0 else (3 if dd.x < 0 else (2 if dd.z > 0 else 0)), 0)
		for c in cells:
			for f in [0.1, 0.35, 0.6, 0.85]:
				if fm.sim.insert(c, FactoryItems.idx(items2[k % items2.size()]), f): k += 1
				else: k += 1
	_look(Vector3(40, G + 14, 8), Vector3(40, G, 40), 70)
	await _wait(1.0)
	var total := 0
	var worst := 0
	for i in 90:
		await get_tree().process_frame
		total += fm.view.belts.frame_us; worst = maxi(worst, fm.view.belts.frame_us)
	await _snap("many")
	print("[r_shot] PASS many: %d items drawn, belt view %d us per frame on average (worst %d), %d items in the sim" % [fm.view.belts.shown_items, total / 90, worst, fm.sim.item_count()])
	get_tree().quit(0)
