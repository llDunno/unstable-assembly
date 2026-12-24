extends Node
## The player's side of the factory, through the real client path: the belt tool (lay, drag a line, remove), machines placed on the grid, E on a
## machine (panel and its actions), E on crates and heaps, and a world save that is loaded again.
## ./gd run -- --host --map=flatgrass --port=32731 --no-ui --no-save --test=res://tests/r_tool.gd
const T := preload("res://tests/b_util.gd")
var w: World
var fm: FactoryManager
var h: FactoryHandler
const G := 16

func _ready() -> void:
	get_tree().create_timer(70.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "r_tool"))
	while Game.world == null or Game.players.is_empty(): await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	w = Game.world; fm = w.factory; h = fm.view.handler
	T.player(1, Vector3(60.5, G, 58.5))
	await _belts()
	await _machines()
	await _use()
	await _save()
	T.finish(get_tree(), "r_tool")

func frames(n := 6) -> void:
	for i in n: await get_tree().process_frame

func _aim_at(cell: Vector3i) -> void:
	h.aim_override = {"from": Vector3(cell.x + 0.5, G + 2.5, cell.z + 0.5), "dir": Vector3.DOWN}
	h.tick(0.1, {})

func _belts() -> void:
	h.select("tool:belt")
	h.dir = 1; h._manual = true
	_aim_at(Vector3i(60, G - 1, 60))
	h.primary(true); h.primary(false)
	await frames()
	T.ok(fm.sim.has_belt(Vector3i(60, G, 60)) and BeltSim.dir_of(fm.sim.code_at(Vector3i(60, G, 60))) == 1, "LMB with the belt tool lays a belt facing east")
	# hold LMB and sweep over three cells and a corner: the line follows
	h.primary(true)
	for c in [Vector3i(61, G, 60), Vector3i(62, G, 60), Vector3i(62, G, 61), Vector3i(62, G, 62)]:
		_aim_at(Vector3i(c.x, G - 1, c.z)); await frames(3)
	h.primary(false)
	await frames()
	T.ok(fm.sim.belt_count() == 5, "dragging lays one belt per cell (%d)" % fm.sim.belt_count())
	T.ok(BeltSim.dir_of(fm.sim.code_at(Vector3i(62, G, 60))) == 2 and BeltSim.dir_of(fm.sim.code_at(Vector3i(62, G, 61))) == 2, "and the belt before a turn turns with it")
	var sg := fm.sim.seg_at(Vector3i(62, G, 61))
	T.ok(sg != null and sg.cells.size() >= 2, "the new line is one segment where it runs straight")
	# the belts have collision on the world layer, seen as kind belt by rays
	var hit := w.aim(Vector3(60.5, G + 2.0, 60.5), Vector3.DOWN, 5.0, Layers.WORLD)
	T.ok(hit.get("kind", "") == "belt", "a ray hits the belt as kind belt (%s)" % str(hit.get("kind", "")))
	# RMB removes
	h.secondary(true)
	_aim_at(Vector3i(60, G, 60)); h.tick(0.2, {})
	await frames()
	h.secondary(false)
	T.ok(not fm.sim.has_belt(Vector3i(60, G, 60)), "RMB takes the aimed belt away")
	var d0 := h.dir
	h.rotate_tool(); h.cycle_slope()
	T.ok(h.dir == (d0 + 1) % 4 and h.slope == 1, "R turns and the slope button cycles (%d, %d)" % [h.dir, h.slope])
	h.slope = 0
	h.deselect()

func _machines() -> void:
	h.select("prop:f_smelter")
	_aim_at(Vector3i(65, G - 1, 60))
	h.primary(true)
	await frames()
	var m := fm.machine_in(Vector3i(65, G, 60))
	T.ok(m != null and m.kind == "smelter", "a machine from the menu snaps onto the grid")
	var p := w.props.get_prop(m.pid)
	T.ok(absf(p.global_position.x - 65.5) < 0.01 and absf(p.global_position.y - (G + 0.5)) < 0.01, "at the middle of its cell")
	_aim_at(Vector3i(65, G - 1, 60))   # the cell is taken now
	T.ok(not h._valid, "a taken cell is refused")
	h.deselect()
	# a machine that was spawned the generic way is moved onto the grid
	var q := w.props.spawn("f_bin", Transform3D(Basis(Vector3.UP, 0.3), Vector3(70.3, G + 0.7, 60.2)), 1, true)
	var qpid := q.pid
	await frames(8)
	var found := false
	for mm: FMachine in fm.machines.values(): if mm.kind == "bin" and mm.cell == Vector3i(70, G, 60): found = true
	T.ok(found and w.props.get_prop(qpid) == null, "a machine spawned off the grid is put on it")

func _use() -> void:
	var m := fm.machine_in(Vector3i(65, G, 60))
	var p: PlayerInfo = Game.players[1]
	var ok := fm.on_use(p, {"kind": "prop", "ref": m.pid})
	await frames()
	T.ok(ok and fm.view.panel.visible and fm.view.panel.pid == m.pid, "E on a machine opens its panel")
	m.outbuf["iron_plate"] = 5
	Net.to_server(FMsg.PANEL_ACT, [m.pid, "recipe", "glass"])
	Net.to_server(FMsg.PANEL_ACT, [m.pid, "take", "iron_plate"])
	await frames()
	T.ok((w.logic.gadgets[m.pid] as Gadget).ins.get("Recipe", "") == "glass", "the panel's recipe choice reaches the Recipe port")
	T.ok(m.stock("iron_plate") == 0 and fm.loose_crates() >= 1, "Take crate puts the products on the ground")
	Net.to_server(FMsg.PANEL_ACT, [m.pid, "enable", "0"])
	await frames()
	T.ok(not m.enabled or float((w.logic.gadgets[m.pid] as Gadget).ins.get("Enable", 1.0)) == 0.0, "the panel switch writes Enable")
	fm.view.panel.close()
	# crates and heaps
	var cr := fm.make_crate("coal", 7, Vector3(60.5, G + 0.5, 64.5), 1)
	var hp: Dictionary = fm.spill({"sand": 500}, Vector3(62.5, G + 0.5, 61.5), 2)
	await frames()
	T.ok(fm.on_use(p, {"kind": "prop", "ref": cr.pid}), "E on a crate tells what it holds")
	var heap := -1
	for pid: int in fm.heaps: heap = pid
	var before: int = fm.crates[heap][1]
	fm.on_use(p, {"kind": "prop", "ref": heap})
	T.ok(fm.crates[heap][1] == before - 20, "E on a heap takes a crate from it")
	T.ok(not fm.on_use(p, {"kind": "prop", "ref": 99999}), "E on anything else is not ours")

func _save() -> void:
	for pid: int in fm.crates.keys(): w.props.remove(pid)
	for m: FMachine in fm.machines.values(): w.props.remove(m.pid)
	for k: int in fm.sim.belts.keys(): fm._remove_belt(BeltSim.cell_of(k), 0)
	for pid: int in fm.crates.keys(): w.props.remove(pid)
	var d := FactoryDemo.build(w, Vector3i(80, G, 80))
	var sm := fm.machine_in(d.cells.smelter)
	sm.accept("coal"); sm.accept("iron_ore"); sm.accept("iron_ore")
	fm.machine_in(d.cells.hopper).outbuf["coal"] = 12
	fm.advance(25.0)
	var belts := fm.sim.belt_count()
	var items := fm.sim.item_count()
	var snapshot := {}
	for m: FMachine in fm.machines.values(): snapshot[m.cell] = m.save()
	var data: Variant = JSON.parse_string(JSON.stringify(w.props.save_data()))
	for pid: int in fm.crates.keys(): w.props.remove(pid)
	for m: FMachine in fm.machines.values(): w.props.remove(m.pid)
	for k: int in fm.sim.belts.keys(): fm._remove_belt(BeltSim.cell_of(k), 0)
	for pid: int in fm.crates.keys(): w.props.remove(pid)
	fm.limbo.clear()
	T.ok(fm.machines.is_empty() and fm.sim.belt_count() == 0, "the line is gone")
	w.props.load_data(data)
	T.ok(fm.machines.size() == snapshot.size(), "the saved machines come back (%d)" % fm.machines.size())
	var same := true
	for m: FMachine in fm.machines.values():
		var s: Dictionary = snapshot.get(m.cell, {})
		var a_: String = JSON.stringify(JSON.parse_string(JSON.stringify(m.save())))
		var b_: String = JSON.stringify(JSON.parse_string(JSON.stringify(s)))
		if s.is_empty() or a_ != b_:
			same = false; print("[r_tool] differs ", m.kind, " ", a_, " vs ", b_)
	T.ok(same, "with their buffers, heat, recipe and drill depth")
	T.ok(fm.sim.belt_count() == belts, "the belts come back (%d of %d)" % [fm.sim.belt_count(), belts])
	T.ok(fm.sim.item_count() == items, "with the items on them (%d of %d)" % [fm.sim.item_count(), items])
	fm.advance(40.0)
	var bin := fm.machine_in(d.cells.bin)
	T.ok(bin.stock("iron_plate") >= 1, "and the line carries on and makes plates (%d)" % bin.stock("iron_plate"))
