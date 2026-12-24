extends Node
## Pictures of Millrace: the valley from the spawn with the HUD goal line, the Lighthouse at three phases, a field in four stages, the Anchor outline while
## placing, the board window, a running line with the new machines. PNGs land in <work>/shots/ml_<name>.png.
## ./gd shot 150 -- --host --no-save --port=32756 --map=millrace --mode=millrace --test=res://tests/r_ml_shot.gd
var _cam: Camera3D
var _dir := ""
var w: World
var fm: FactoryManager
var m: Node

func _snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/ml_%s.png" % [_dir, name_])
	print("[ml_shot] ", name_)

func _look(pos: Vector3, at: Vector3, fov := 62.0) -> void:
	_cam.fov = fov; _cam.position = pos; _cam.look_at(at)

func am_ok(a: FMachine) -> void:
	fm.anchors.recs[a.pid].flow_s = 5400.0
	fm.anchors.recs[a.pid].last_line = "Anchor at %d, %d ran 1.5 h: made 212 iron plate, used 101 coal, still running." % [a.cell.x, a.cell.z]

func _top(x: int, z: int) -> int:
	for y in range(45, 4, -1):
		var id := w.voxels.get_block(Vector3i(x, y, z))
		if id != 0 and Materials.of_block(id) != Materials.water: return y + 1
	return 20

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready() -> void:
	get_tree().create_timer(170.0).timeout.connect(func() -> void: print("[ml_shot] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	while Game.world == null or Game.players.is_empty(): await get_tree().process_frame
	w = Game.world; fm = w.factory; m = w.mode
	var t0 := Time.get_ticks_msec()
	while not w.voxels.is_idle() or Time.get_ticks_msec() - t0 < 3500: await get_tree().process_frame
	_dir = ProjectSettings.globalize_path("res://../shots")
	DirAccess.make_dir_recursive_absolute(_dir)
	var me: PlayerInfo = Game.players[1]
	await _wait(1.5)
	# 1. the valley from the spawn with the HUD
	_cam = Camera3D.new(); _cam.far = 400; w.add_child(_cam); _cam.current = true
	_look(Vector3(66, 30, 90), Vector3(58, 22, 64), 70)
	await _wait(0.5)
	await _snap("valley_hud")
	# the Lighthouse
	_look(Vector3(60, 30, 100), Vector3(42, 32, 60), 55)
	await _snap("lighthouse_dark")
	# the starter vein and a working line built by the guide's steps
	var sv: Vector3 = w.map.points("starter_vein")[0]
	var gy := int(sv.y)
	var ore := Vector3i(int(sv.x), gy, int(sv.z))
	var dp := fm._place("f_drill", ore, 0.0, 0)
	var hp := fm._place("f_hopper", ore + Vector3i(-1, 0, 0), 0.0, 0)
	fm.machine_of_pid(hp.pid).outbuf["coal"] = 30
	for i in 6: fm.set_belt(ore + Vector3i(1 + i, 0, 0), 1, 0)
	var sp := fm._place("f_smelter", ore + Vector3i(7, 0, 0), 0.0, 0)
	var h2 := fm._place("f_hopper", ore + Vector3i(7, 0, -1), 0.0, 0)
	fm.machine_of_pid(h2.pid).outbuf["coal"] = 30
	fm._place("f_oven", ore + Vector3i(7, 0, 3), 0.0, 0)
	fm._place("f_mill", ore + Vector3i(5, 0, 3), 0.0, 0)
	fm._place("f_assembler", ore + Vector3i(3, 0, 3), 0.0, 0)
	fm._place("f_foundry", ore + Vector3i(1, 0, 3), 0.0, 0)
	fm._place("f_press", ore + Vector3i(-1, 0, 3), 0.0, 0)
	var an := fm._place("f_anchor", ore + Vector3i(3, 0, -4), 0.0, 1)
	for i in 6: fm.machine_of_pid(an.pid).accept("coal")
	fm.farm.plant(1, Vector3i(1, 0, 0), "wheat") if false else null
	await _wait(25.0)
	_look(Vector3(ore.x + 3.5, gy + 7.0, ore.z - 11.0), Vector3(ore.x + 3.5, gy + 0.5, ore.z + 1.0), 62)
	await _snap("line_hud")
	_look(Vector3(ore.x + 3.5, gy + 4.0, ore.z + 10.0), Vector3(ore.x + 3.5, gy + 0.6, ore.z + 3.0), 58)
	await _snap("machines")
	# the Anchor close up
	_look(Vector3(ore.x + 6.2, gy + 2.2, ore.z - 7.5), Vector3(ore.x + 3.5, gy + 0.6, ore.z - 4.0), 48)
	await _snap("anchor")
	var ar: FMachine = fm.machine_of_pid(an.pid)
	am_ok(ar)
	fm.view.panel.show_info(an.pid, fm.panel_info(an.pid))
	await _wait(0.4)
	await _snap("panel_anchor")
	fm.view.panel.close()
	m.depots()[0].outbuf["gear"] = 40
	fm.view.panel.show_info(m.depots()[0].pid, fm.panel_info(m.depots()[0].pid))
	await _wait(0.4)
	await _snap("panel_depot")
	fm.view.panel.close()
	# 2. the field: three crops in four stages by the lake
	var fy := _top(70, 55)
	var rows := [50, 54, 56]
	for row in 3:
		for st in 4:
			var cx := 66 + st * 2
			var cz: int = rows[row]
			var c := Vector3i(cx, fy, cz)
			for y in range(fy - 6, fy + 4): w.voxels.set_block(Vector3i(cx, y, cz), Registry.block_id("grass") if y == fy - 1 else (Registry.block_id("dirt") if y < fy - 1 else 0), 0)
			var why := fm.farm.plant(1, c, FarmManager.kinds[row])
			if why != "": print("[ml_shot] plant: ", why)
			var cr: Dictionary = fm.farm.crops[BeltSim.key_of(c)]
			cr.p = float((FarmManager.defs[FarmManager.kinds[row]] as Dictionary).grow) * (float(st) + 0.2) / 4.0
			cr.stage = FarmManager.stage_of(FarmManager.kinds[row], float(cr.p))
			fm.farm._changed(BeltSim.key_of(c))
	for dx in range(64, 76):   # the irrigation ditch through the field
		for dz in [52]:
			for y in range(fy - 6, fy + 3): w.voxels.set_block(Vector3i(dx, y, dz), Registry.block_id("water") if y == fy - 1 else (Registry.block_id("dirt") if y < fy - 1 else 0), 0)
	await _wait(1.0)
	_look(Vector3(62.5, fy + 3.6, 62.5), Vector3(69, fy + 0.3, 53), 58)
	await _snap("field")
	_look(Vector3(65.0, fy + 1.0, 60.0), Vector3(69.0, fy + 0.35, 54.5), 50)
	await _snap("field_close")
	# 3. the Anchor outline while placing (the Anchor in the hand)
	var handler: FactoryHandler = fm.view.handler
	handler.select("prop:f_anchor")
	handler.aim_override = {"from": Vector3(60.5, gy + 3.0, 56.5), "dir": Vector3.DOWN}
	for i in 3: handler.tick(0.1, {})
	_look(Vector3(60, 52, 20), Vector3(60, 18, 58), 60)
	await _wait(0.3)
	await _snap("anchor_outline")
	handler.deselect()
	# 4. the Lighthouse with two rings lit, and the finished one
	var dep: FMachine = m.depots()[0]
	dep.outbuf["iron_plate"] = 100
	m.deliver_phase(me)
	dep.outbuf.clear(); dep.outbuf["gear"] = 300; dep.outbuf["glass"] = 200
	m.deliver_phase(me)
	await _wait(1.0)
	_look(Vector3(60, 30, 100), Vector3(42, 32, 60), 55)
	await _snap("lighthouse_two")
	dep.outbuf.clear(); dep.outbuf["steel"] = 320; dep.outbuf["concrete"] = 120; dep.outbuf["iron_plate"] = 14
	m.deliver_phase(me)
	me.position = Vector3(w.map.points("board")[0]) + Vector3(1.5, 0.5, 0)
	m.board_use(me)
	await _wait(1.0)
	_look(Vector3(55, 24, 76), Vector3(53, 22, 70), 60)
	await _snap("board_phase")
	(m._client as MlClient).close()
	for i in 3:
		var g: Dictionary = m.goods()
		dep.outbuf.clear()
		for k: String in g: dep.outbuf[k] = int(g[k])
		m.deliver_phase(me)
	await _wait(1.5)
	_look(Vector3(60, 30, 100), Vector3(42, 34, 60), 58)
	await _snap("lighthouse_lit")
	_look(Vector3(22, 33, 56), Vector3(60, 36, 62), 70)
	await _snap("beam")
	# 5. the board window
	me.position = Vector3(w.map.points("board")[0]) + Vector3(1.5, 0.5, 0)
	m.marks = 120
	m.board_use(me)
	await _wait(1.0)
	_look(Vector3(55, 24, 76), Vector3(53, 22, 70), 60)
	await _snap("board")
	print("[ml_shot] done")
	get_tree().quit(0)
