extends Node
## Pictures of the wave 2 factory: a powered hall with splitter, merger, assembler, generator and pylon, tunnel, silo, machines with problem signs, a
## truck at its loader and unloader, the order board and monitor windows. PNGs land in <work>/shots/r2_<name>.png.
## ./gd shot 120 -- --no-ui --host --no-save --port=32830 --map=flatgrass --test=res://tests/r_shot2.gd
var _cam: Camera3D
var _dir := ""
var w: World
var fm: FactoryManager
const G := 16

func _ready() -> void:
	get_tree().create_timer(140.0).timeout.connect(func() -> void: print("[r_shot2] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_cam.get_viewport().get_texture().get_image().save_png("%s/r2_%s.png" % [_dir, name_])
	print("[r_shot2] ", name_)

func _look(pos: Vector3, at: Vector3, fov := 60.0) -> void:
	_cam.fov = fov; _cam.position = pos; _cam.look_at(at)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func put(kind: String, c: Vector3i, dir := 0) -> FMachine:
	var p := fm._place("f_" + kind, c, float((4 - dir) % 4) * PI * 0.5, 1)
	return fm.machine_of_pid(p.pid)

func port(m: FMachine, n: String, v: Variant) -> void: (w.logic.gadgets[m.pid] as Gadget).ins[n] = v

func line(from: Vector3i, dir: int, n: int) -> void:
	for i in n: fm.set_belt(from + BeltSim.DIRS[dir] * i, dir, 0)

func _run() -> void:
	while Game.world == null: await get_tree().process_frame
	w = Game.world; fm = w.factory
	var t0 := Time.get_ticks_msec()
	while not w.voxels.is_idle() or Time.get_ticks_msec() - t0 < 2500: await get_tree().process_frame
	_cam = Camera3D.new(); _cam.far = 300; w.add_child(_cam); _cam.current = true
	_dir = ProjectSettings.globalize_path("res://../shots")
	DirAccess.make_dir_recursive_absolute(_dir)
	var o := Vector3i(50, G, 50)
	# the hall: two iron bins merge into one belt, a splitter shares it between two gear assemblers and a tunnel under a crossing belt to a silo
	var iron := put("bin", o + Vector3i(0, 0, 0)); iron.outbuf["iron_plate"] = 240
	var iron2 := put("bin", o + Vector3i(0, 0, 4)); iron2.outbuf["iron_plate"] = 240
	line(o + Vector3i(1, 0, 0), 1, 2); line(o + Vector3i(1, 0, 4), 1, 2)
	fm.set_belt(o + Vector3i(3, 0, 0), 2, 0); fm.set_belt(o + Vector3i(3, 0, 1), 2, 0)
	fm.set_belt(o + Vector3i(3, 0, 4), 0, 0); fm.set_belt(o + Vector3i(3, 0, 3), 0, 0)
	var mer := put("merger", o + Vector3i(3, 0, 2), 1)
	line(o + Vector3i(4, 0, 2), 1, 2)
	var spl := put("splitter", o + Vector3i(6, 0, 2), 1)
	fm.set_belt(o + Vector3i(6, 0, 1), 0, 0); var a_gear := put("assembler", o + Vector3i(6, 0, 0), 0)
	fm.set_belt(o + Vector3i(6, 0, 3), 2, 0); var a_gear2 := put("assembler", o + Vector3i(6, 0, 4), 2)
	port(a_gear, "Recipe", "gear"); port(a_gear2, "Recipe", "gear")
	fm.set_belt(o + Vector3i(7, 0, 2), 1, 0)
	var tin := put("tunnel_in", o + Vector3i(8, 0, 2), 1)
	line(o + Vector3i(10, 0, 0), 2, 5)   # the crossing belt
	var tout := put("tunnel_out", o + Vector3i(12, 0, 2), 1)
	line(o + Vector3i(13, 0, 2), 1, 2)
	var silo := put("silo", o + Vector3i(15, 0, 2))
	port(silo, "Enable", 0.0)
	var a_wire := a_gear2
	var gen := put("generator", o + Vector3i(9, 0, 6)); for i in 6: gen.accept("coal")
	put("pylon", o + Vector3i(8, 0, 4))
	# trouble: an assembler far from the pylon (no power), one with nothing to build with, a bin that is full
	var a_far := put("assembler", o + Vector3i(15, 0, 8), 2); port(a_far, "Recipe", "circuit"); a_far.inbuf["iron_plate"] = 5
	var a_none := put("assembler", o + Vector3i(11, 0, 8), 2); port(a_none, "Recipe", "motor")
	a_none.inbuf["gear"] = 1
	put("pylon", o + Vector3i(12, 0, 6))
	var full := put("bin", o + Vector3i(13, 0, 8)); full.outbuf["glass"] = 240
	put("sorter", o + Vector3i(1, 0, 8))
	# the truck, loader and unloader beside it, powered by their own generator
	var tb := Vector3i(30, G, 60)
	var truck := w.props.spawn("vehicle_truck_red", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(tb.x + 0.5, G + 0.95, tb.z + 0.5)), 1, true)
	var ldr := put("loader", tb + Vector3i(0, 0, -3), 2)
	var unl := put("unloader", tb + Vector3i(0, 0, 3), 0)
	var g2 := put("generator", tb + Vector3i(3, 0, -3)); for i in 4: g2.accept("coal")
	put("pylon", tb + Vector3i(2, 0, -2))
	var s2 := put("bin", tb + Vector3i(0, 0, -7)); s2.outbuf["iron_plate"] = 100
	line(tb + Vector3i(0, 0, -6), 2, 3)
	line(tb + Vector3i(0, 0, 4), 0, 0)
	fm.advance(25.0)
	var out2 := put("bin", tb + Vector3i(0, 0, 8)); port(out2, "Enable", 0.0)
	line(tb + Vector3i(0, 0, 4), 2, 4)
	port(unl, "Filter", "iron_plate")
	# the board and the monitor, a loose pair of crates
	var board := put("board", Vector3i(40, G, 46), 2)
	var mon := put("monitor", Vector3i(43, G, 46), 2)
	fm.advance(10.0)
	var p: PlayerInfo = Game.players[1]
	fm.orders.balance(p)
	fm.orders.post(p, "gear", 20, 100, 20)
	fm.orders.post(p, "circuit", 10, 250, 60)
	var oo: Array = fm.orders.open
	for i in 14: board.accept(fm.orders.open[0].item) if board.can_accept(fm.orders.open[0].item) else null
	await _wait(3.0)
	print("[r_shot2] plates in silo ", silo.stock("iron_plate"), " gears ", a_gear.stock("gear"), "+", a_gear2.stock("gear"), " cargo ", fm.cargo.count(truck.pid), " problems ", a_far.problem_text(), " / ", a_none.problem_text(), " / ", full.problem_text())
	_look(Vector3(56, G + 8, 40), Vector3(60, G, 54), 56)
	await _snap("hall")
	_look(Vector3(54.5, G + 4.2, 62.5), Vector3(57.5, G + 0.5, 53), 58)
	await _snap("hall_close")
	_look(Vector3(52.5, G + 3.0, 47), Vector3(55.5, G + 0.5, 52.5), 62)
	await _snap("splitter")
	_look(Vector3(60.5, G + 2.6, 63.5), Vector3(64.5, G + 0.8, 58.5), 62)
	await _snap("problems")
	_look(Vector3(60.4, G + 1.8, 48.6), Vector3(62.0, G + 0.6, 52.5), 60)
	await _snap("tunnel")
	_look(Vector3(40.5, G + 5, 48), Vector3(30.5, G + 0.6, 60.5), 62)
	await _snap("truck")
	_look(Vector3(26.5, G + 2.2, 54.5), Vector3(30.5, G + 1.0, 60.5), 58)
	await _snap("truck_close")
	fm.view.panel.show_info(board.pid, fm.panel_info(board.pid, p))
	_look(Vector3(41, G + 2, 49), Vector3(41.5, G + 1, 46), 60)
	await _snap("board")
	fm.view.panel.close()
	fm.view.panel.show_info(mon.pid, fm.panel_info(mon.pid, p))
	await _snap("monitor")
	fm.view.panel.close()
	fm.view.panel.show_info(a_far.pid, fm.panel_info(a_far.pid, p))
	await _snap("panel_assembler")
	fm.view.panel.close()
	fm.view.panel.show_info(spl.pid, fm.panel_info(spl.pid, p))
	await _snap("panel_splitter")
	fm.view.panel.close()
	fm.view.panel.show_info(ldr.pid, fm.panel_info(ldr.pid, p))
	await _snap("panel_loader")
	print("[r_shot2] PASS")
	get_tree().quit(0)
