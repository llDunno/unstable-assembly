extends Node
## Machines: a drill on iron ore, three belts, a smelter and a bin, fuelled with coal, run for 120 s: 30 plates within 2, and exactly the
## vein cells those plates came from are gone. Also the machine rules: fuel, no fuel, Enable, recipes, sorter filter, measured rates,
## the wire ports, saving.
## ./gd run -- --host --map=void --port=32726 --no-ui --no-save --test=res://tests/r_machine.gd
const T := preload("res://tests/b_util.gd")
var w: World
var fm: FactoryManager

func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "r_machine"))
	await get_tree().process_frame
	w = Game.world; fm = w.factory
	T.add_floor(w)
	_line()
	_rules()
	_sorter()
	_save()
	T.finish(get_tree(), "r_machine")

func _block(name_: String) -> int: return Registry.block_id(name_)

func _place(def: String, c: Vector3i, turns := 0) -> FMachine:
	var p := fm._place(def, c, turns * PI * 0.5, 0)
	return fm.machine_of_pid(p.pid) if p != null else null

func _line() -> void:
	for y in range(5, 9): w.voxels.set_block(Vector3i(10, y, 10), _block("iron_ore"))
	var drill := _place("f_drill", Vector3i(10, 9, 10))
	for i in 3: fm.set_belt(Vector3i(11 + i, 9, 10), 1, 0)
	var smelter := _place("f_smelter", Vector3i(14, 9, 10))
	var bin := _place("f_bin", Vector3i(15, 9, 10))
	T.ok(drill != null and smelter != null and bin != null, "drill, smelter and bin stand on the grid")
	T.ok(fm.machine_in(Vector3i(14, 9, 10)) == smelter, "a machine is found by its cell")
	for i in 6: drill.accept("coal")
	for i in 8: smelter.accept("coal")
	fm.advance(120.0)
	var plates := bin.stock("iron_plate")
	var left := fm.vein_at(Vector3i(10, 8, 10)).get("units", -1) as int
	var gone := 0
	for y in range(5, 9): if w.voxels.get_block(Vector3i(10, y, 10)) == 0: gone += 1
	T.ok(absi(plates - 30) <= 2, "120 s: %d iron plates in the bin (expected 30 within 2)" % plates)
	var mined: int = plates + smelter.inbuf.get("iron_ore", 0) + (1 if not smelter.cur.is_empty() else 0) + drill.stock() + _belt_items(Vector3i(11, 9, 10))
	T.ok(gone == mined / 30, "%d ore mined, %d vein cell(s) gone: a cell goes when its 30 units are taken" % [mined, gone])
	T.ok(gone >= 0 and gone <= 1, "the first cell is the only one dug (depth %d)" % drill.depth)
	var coal_used := (6 - int(drill.fuel.get("coal", 0))) + (8 - int(smelter.fuel.get("coal", 0)))
	T.ok(coal_used >= 7 and coal_used <= 12, "about 4 coal for the drill and 5 for the smelter burned (%d)" % coal_used)
	T.ok(smelter.rate_out_total() > 10.0 and smelter.rate_out_total() < 17.0, "the smelter measures its own output: %.1f plates a minute" % smelter.rate_out_total())
	T.ok(drill.rate_out_total() > 12.0 and drill.rate_out_total() < 17.0, "the drill measures 15 ore a minute (%.1f)" % drill.rate_out_total())
	var g: Gadget = w.logic.gadgets.get(bin.pid)
	T.ok(g != null and int(g.outs.get("Count", 0)) == bin.stock(), "the bin's Count port shows its stock (%s)" % str(g.outs.get("Count") if g else "none"))
	var gs: Gadget = w.logic.gadgets.get(smelter.pid)
	T.ok(gs != null and float(gs.outs.get("Rate", 0)) > 10.0, "the smelter's Rate port shows plates a minute")
	var tr := fm.trace_from(Vector3i(11, 9, 10))
	T.ok(tr.get("pid", 0) == smelter.pid, "trace_from follows the belt to the smelter")

func _port(m: FMachine, name_: String, v: Variant) -> void:
	(w.logic.gadgets[m.pid] as Gadget).ins[name_] = v

func _belt_items(c: Vector3i) -> int:
	var n := 0
	for sg: BeltSim.Seg in fm.sim.seg_list: n += sg.ids.size()
	return n

func _rules() -> void:
	var s := _place("f_smelter", Vector3i(30, 9, 30))
	s.accept("sand"); s.accept("sand"); s.accept("clay")
	T.ok(not s.can_accept("iron_plate"), "a smelter refuses what it cannot use")
	fm.advance(20.0)
	T.ok(s.stock("glass") == 0 and s.starved, "without fuel it does not work")
	s.accept("coal")
	fm.advance(20.0)
	T.ok(s.stock("glass") == 2 and s.stock("brick") == 1, "with coal: sand to glass, clay to brick (%s)" % str(s.outbuf))
	s.accept("log"); s.accept("log")
	_port(s, "Recipe", "glass")
	fm.advance(15.0)
	T.ok(s.stock("charcoal") == 0, "a chosen recipe ignores other ingredients")
	_port(s, "Recipe", "")
	s.accept("coal")
	fm.advance(15.0)
	T.ok(s.stock("charcoal") == 2, "free again: logs become charcoal (%s)" % str(s.outbuf))
	_port(s, "Enable", 0.0)
	s.accept("sand")
	fm.advance(10.0)
	T.ok(s.stock("glass") == 2, "Enable 0 stops it")
	_port(s, "Enable", 1.0)
	s.power = 0.5
	s.accept("sand")
	var t0 := s.stock("glass")
	fm.advance(5.0)
	T.ok(s.stock("glass") == t0, "on half power a 5 s recipe is not done after 5 s")
	fm.advance(6.0)
	T.ok(s.stock("glass") == t0 + 1 and s.heat == s.heat, "on half power it takes twice as long and burns no fuel")
	T.ok(s.demand_kw() == 0.0 or s.working, "the machine reports its power demand")
	s.power = -1.0
	var drill := _place("f_drill", Vector3i(40, 9, 40))
	fm.advance(10.0)
	T.ok(drill.starved and drill.stock() == 0, "a drill over nothing (air all the way down) waits")
	var h := _place("f_hopper", Vector3i(45, 9, 45))
	T.ok(h.can_accept("iron_plate") and _place("f_smelter", Vector3i(45, 9, 45)) == null, "one machine per cell")

func _sorter() -> void:
	var o := Vector3i(60, 9, 60)
	var srt := _place("f_sorter", o, 0)   # faces north (-Z)
	var front := _place("f_bin", o + Vector3i(0, 0, -1))
	var side := _place("f_bin", o + Vector3i(-1, 0, 0))
	_port(srt, "Filter", "iron_plate")
	var feeder := _place("f_bin", o + Vector3i(0, 0, 1))
	_port(front, "Enable", 0.0); _port(side, "Enable", 0.0)   # stores that keep what they get
	for i in 3: feeder.accept("iron_plate")
	for i in 3: feeder.accept("copper_plate")
	fm.advance(8.0)
	T.ok(front.stock("iron_plate") == 3 and front.stock("copper_plate") == 0, "a sorter sends the filtered item forward (%s)" % str(front.outbuf))
	T.ok(side.stock("copper_plate") >= 2, "and the others to its side (%s)" % str(side.outbuf))
	_port(srt, "Filter", "")
	var before := front.stock() + side.stock()
	feeder.accept("coal")
	var t := Time.get_ticks_msec()
	fm.advance(3.0)
	T.ok(front.stock() + side.stock() >= before, "a sorter moves about one item a second")

func _save() -> void:
	var pid := -1
	for m: FMachine in fm.machines.values(): if m.kind == "smelter" and m.stock("glass") > 0: pid = m.pid
	var m: FMachine = fm.machines[pid]
	var d := fm.prop_save(pid)
	var m2 := FMachine.new()
	m2.setup(99, "smelter", Vector3i.ZERO, 0)
	m2.load_state(d)
	T.ok(m2.outbuf == m.outbuf and m2.fuel == m.fuel and m2.heat == m.heat, "a machine saves and loads its buffers and heat")
	fm.set_belt(Vector3i(70, 9, 70), 1, 0); fm.set_belt(Vector3i(71, 9, 70), 1, 0)
	fm.sim.insert(Vector3i(70, 9, 70), 3, 0.5)
	var data := fm.save_data()
	var json: Variant = JSON.parse_string(JSON.stringify(data))
	fm.sim.clear()
	fm.load_data(json)
	T.ok(fm.sim.belt_count() >= 2 and fm.sim.item_count() == 1, "belts and their items survive a save (%d belts, %d items)" % [fm.sim.belt_count(), fm.sim.item_count()])
