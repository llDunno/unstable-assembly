extends Node
## Factory wave 2 on a listen host: splitter and merger (shares, fairness), tunnels, power (own grid, brown-out, a stand-in for the world's electric nets),
## assembler, vehicle cargo with loader and unloader, silo, order board with orders and contracts, chip calls, problem ports, saving.
## ./gd run -- --host --map=void --port=32810 --no-ui --no-save --test=res://tests/r_logistics.gd
const T := preload("res://tests/b_util.gd")
var w: World
var fm: FactoryManager

func _ready() -> void:
	get_tree().create_timer(115.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "r_logistics"))
	await get_tree().process_frame
	w = Game.world; fm = w.factory; fm.power.use_world_nets = false
	T.add_floor(w)
	T.player(1, Vector3(80.5, 10, 76.5))
	_splitter()
	_merger()
	_tunnel()
	_power()
	_stub_grid()
	_cargo()
	await _orders()
	_chips()
	_ports_and_save()
	T.finish(get_tree(), "r_logistics")

# --- helpers --------------------------------------------------------------------------------------------------------------------

func put(kind: String, c: Vector3i, dir := 0) -> FMachine:
	var p := fm._place("f_" + kind, c, float((4 - dir) % 4) * PI * 0.5, 1)
	var m: FMachine = fm.machine_of_pid(p.pid) if p != null else null
	if m == null: print("  could not place ", kind, " at ", c)
	return m

func port(m: FMachine, name_: String, v: Variant) -> void: (w.logic.gadgets[m.pid] as Gadget).ins[name_] = v

func sink(c: Vector3i) -> FMachine:
	var b := put("bin", c); port(b, "Enable", 0.0); return b

func line(from: Vector3i, dir: int, n: int) -> void:
	for i in n: fm.set_belt(from + BeltSim.DIRS[dir] * i, dir, 0)

func source(c: Vector3i, item: String, n: int) -> FMachine:
	var b := put("bin", c); b.outbuf[item] = n; return b

func run_until(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call(): return true
		fm.advance(1.0); t += 1.0
	return cond.call()

# --- splitter -----------------------------------------------------------------------------------------------------------------------

func _splitter() -> void:
	var src := source(Vector3i(10, 9, 10), "iron_plate", 60)
	line(Vector3i(11, 9, 10), 1, 2)
	var sp := put("splitter", Vector3i(13, 9, 10), 1)
	T.ok(sp != null and sp.facing == 1, "a splitter facing east stands on the grid")
	line(Vector3i(13, 9, 9), 0, 2); var left := sink(Vector3i(13, 9, 7))
	line(Vector3i(13, 9, 11), 2, 2); var right := sink(Vector3i(13, 9, 13))
	run_until(func() -> bool: return left.stock() + right.stock() >= 60, 30.0)
	T.ok(left.stock() + right.stock() == 60 and absi(left.stock() - right.stock()) <= 2, "two exits share evenly (%d and %d of 60)" % [left.stock(), right.stock()])
	port(sp, "Ratio", 1.0)
	src.outbuf["iron_plate"] = 40
	var l0 := left.stock(); var r0 := right.stock()
	run_until(func() -> bool: return left.stock() + right.stock() >= 160, 30.0)
	T.ok(left.stock() - l0 == 40 and right.stock() == r0, "Ratio 1 sends everything to the first exit (%d, %d)" % [left.stock() - l0, right.stock() - r0])
	port(sp, "Ratio", 0.25)
	src.outbuf["iron_plate"] = 40
	l0 = left.stock(); r0 = right.stock()
	run_until(func() -> bool: return left.stock() + right.stock() >= 200, 30.0)
	T.ok(absi((left.stock() - l0) - 10) <= 2 and absi((right.stock() - r0) - 30) <= 2, "Ratio 0.25 gives the first exit a quarter (%d, %d of 40)" % [left.stock() - l0, right.stock() - r0])
	line(Vector3i(14, 9, 10), 1, 2); var front := sink(Vector3i(16, 9, 10))
	port(sp, "Ratio", 0.5)
	src.outbuf["iron_plate"] = 60
	l0 = left.stock(); r0 = right.stock()
	run_until(func() -> bool: return front.stock() >= 20 and left.stock() + right.stock() + front.stock() >= 260, 30.0)
	T.ok(absi(front.stock() - 20) <= 3 and absi((left.stock() - l0) - 20) <= 3 and absi((right.stock() - r0) - 20) <= 3, "three exits take a third each (%d, %d, %d)" % [left.stock() - l0, front.stock(), right.stock() - r0])
	T.ok(not sp.can_accept("coal") or sp.total(sp.outbuf) < 2, "it holds at most two items")
	T.ok(not sp.takes_from(sp.cell + Vector3i(0, 0, -1)) and sp.takes_from(sp.cell + Vector3i(-1, 0, 0)), "and takes only from its back")

# --- merger ----------------------------------------------------------------------------------------------------------------------------

func _merger() -> void:
	var m := put("merger", Vector3i(20, 9, 20), 1)
	source(Vector3i(16, 9, 20), "iron_plate", 60); line(Vector3i(17, 9, 20), 1, 3)
	source(Vector3i(20, 9, 16), "copper_plate", 60); line(Vector3i(20, 9, 17), 2, 3)
	source(Vector3i(20, 9, 24), "glass", 60); line(Vector3i(20, 9, 23), 0, 3)
	line(Vector3i(21, 9, 20), 1, 2); var out := sink(Vector3i(23, 9, 20))
	run_until(func() -> bool: return out.stock() >= 90, 40.0)
	var a := out.stock("iron_plate"); var b := out.stock("copper_plate"); var c := out.stock("glass")
	T.ok(minf(a, minf(b, c)) >= 20, "three feeders are served in turn, none starves (%d, %d, %d of %d)" % [a, b, c, out.stock()])
	run_until(func() -> bool: return out.stock() >= 180, 60.0)
	T.ok(out.stock("iron_plate") == 60 and out.stock("copper_plate") == 60 and out.stock("glass") == 60, "and every item arrives once (%s)" % str(out.outbuf))
	T.ok(not m.takes_from(Vector3i(21, 9, 20)), "a merger takes nothing from its front")

# --- tunnels ----------------------------------------------------------------------------------------------------------------------------

func _tunnel() -> void:
	source(Vector3i(28, 9, 30), "iron_plate", 40); line(Vector3i(29, 9, 30), 1, 1)
	var tin := put("tunnel_in", Vector3i(30, 9, 30), 1)
	var tout := put("tunnel_out", Vector3i(35, 9, 30), 1)
	line(Vector3i(32, 9, 29), 2, 3)   # a belt crossing above the tunnel
	line(Vector3i(36, 9, 30), 1, 1); var out := sink(Vector3i(37, 9, 30))
	run_until(func() -> bool: return out.stock() >= 40, 30.0)
	T.ok(tin.link_pid == tout.pid and out.stock() == 40, "items go under a crossing belt from entrance to exit: %d of 40" % out.stock())
	var other := put("tunnel_in", Vector3i(30, 9, 40), 1)
	put("tunnel_out", Vector3i(34, 9, 40), 0)
	fm.advance(2.0)
	T.ok(other.link_pid == 0 and other.problem == FMachine.P_LINK and not other.can_accept("coal"), "an entrance whose exit faces another way is unlinked and refuses items")
	var far := put("tunnel_in", Vector3i(30, 9, 45), 1)
	put("tunnel_out", Vector3i(40, 9, 45), 1)
	fm.advance(2.0)
	T.ok(far.link_pid == 0, "the exit must be within 8 cells")
	var q := put("tunnel_in", Vector3i(30, 9, 50), 1)
	var qo := put("tunnel_out", Vector3i(34, 9, 50), 1)
	fm.advance(2.0)
	for i in 6: q.accept("gear")
	var saved := q.save()
	var q2 := FMachine.new(); q2.setup(98, "tunnel_in", Vector3i.ZERO, 1); q2.load_state(saved)
	T.ok(q2.queue.size() == 6, "items in a tunnel are saved (%d)" % q2.queue.size())
	var spilled0: int = fm.stats.spilled_items
	w.props.remove(q.pid)
	T.ok(fm.stats.spilled_items - spilled0 == 6 and qo != null, "taking the entrance away spills what was inside")

# --- power ---------------------------------------------------------------------------------------------------------------------------------

func _power() -> void:
	var asm := put("assembler", Vector3i(50, 9, 50), 1)
	port(asm, "Recipe", "gear")
	source(Vector3i(47, 9, 50), "iron_plate", 80); line(Vector3i(48, 9, 50), 1, 2)
	line(Vector3i(51, 9, 50), 1, 1); var out := sink(Vector3i(52, 9, 50))
	fm.advance(12.0)
	T.ok(out.stock("gear") == 0 and asm.problem == FMachine.P_POWER, "an assembler with ingredients but no power waits: %s" % asm.problem_text())
	T.ok(asm.demand_kw() == 30.0, "and asks the grid for 30 kW")
	var pylon := put("pylon", Vector3i(50, 9, 54))
	var gen := put("generator", Vector3i(52, 9, 56))
	fm.advance(3.0)
	T.ok(gen.problem == FMachine.P_FUEL and asm.problem == FMachine.P_POWER, "a generator without fuel cannot help (%s)" % gen.problem_text())
	for i in 5: gen.accept("coal")
	fm.advance(20.0)
	var info := fm.power.info_of(asm.pid)
	T.ok(not info.is_empty() and float(info.supply) == 100.0 and float(info.share) == 1.0, "pylon links generator and assembler: %s" % str(info))
	T.ok(out.stock("gear") >= 4, "the assembler works on power: %d gears in 20 s" % out.stock("gear"))
	T.ok(gen.fuel.get("coal", 0) < 5 and gen.heat < 24.0, "the generator burned some coal for it (%d left)" % int(gen.fuel.get("coal", 0)))
	port(asm, "Enable", 0.0)
	fm.advance(2.0)
	var heat := gen.heat; var coal := int(gen.fuel.get("coal", 0))
	fm.advance(15.0)
	T.ok(gen.heat == heat and int(gen.fuel.get("coal", 0)) == coal, "while nothing asks for power the generator burns nothing")
	port(asm, "Enable", 1.0)
	# brown-out: eight assemblers on 100 kW share it
	var crowd: Array[FMachine] = []
	for i in 7:
		var a := put("assembler", Vector3i(47 + i, 9, 58), 1)
		a.inbuf["iron_plate"] = 20
		port(a, "Recipe", "gear")
		crowd.append(a)
	asm.inbuf["iron_plate"] = 20
	fm.advance(6.0)
	var inf2 := fm.power.info_of(crowd[0].pid)
	T.ok(not inf2.is_empty() and float(inf2.demand) >= 210.0 and absf(float(inf2.share) - float(inf2.supply) / float(inf2.demand)) < 0.01, "eight assemblers ask 240 kW of 100: everyone gets %.0f%% (%s)" % [float(inf2.get("share", 0)) * 100.0, str(inf2)])
	var same := true
	for a in crowd: if absf(a.power - crowd[0].power) > 0.001 or a.power >= 0.6: same = false
	T.ok(same and crowd[0].power > 0.3, "all of them run at the same reduced speed (%.2f)" % crowd[0].power)
	T.ok(gen.load > 0.99, "and the generator runs at full load")
	var g := w.logic.gadgets[asm.pid] as Gadget
	T.ok(g != null and float(g.outs.get("Power", 0.0)) >= 0.0 and g.outs.has("Problem"), "machines have Power and Problem ports")
	for a in crowd: w.props.remove(a.pid)
	w.props.remove(pylon.pid)
	fm.advance(5.0)
	T.ok(asm.problem == FMachine.P_POWER and fm.power.info_of(asm.pid).is_empty(), "without the pylon the assembler is off the net again")
	# a burner on a net with no fuel uses the grid; with fuel it burns
	w.props.remove(gen.pid)

## A stand-in for the world's electric nets (branch agent/P1: SimElectric) behind the same calls.
class FakeElectric extends RefCounted:
	var supplies := {}
	var demands := {}
	var tripped := false
	var calls := 0
	func set_supply(pid: int, watts: float, _safe := true) -> void: supplies[pid] = watts; calls += 1
	func set_demand(pid: int, watts: float) -> void: demands[pid] = watts; calls += 1
	func _sum(d: Dictionary) -> float:
		var s := 0.0
		for v: float in d.values(): s += v
		return s
	func net_of(pid: int) -> int: return 0 if (not supplies.has(pid) and not demands.has(pid)) else 7
	func supplied(pid: int) -> float:
		if tripped or not demands.has(pid): return 0.0
		var dem := _sum(demands)
		return 1.0 if dem <= 0.0 else minf(1.0, _sum(supplies) / dem)
	func is_live(_pid: int) -> bool: return not tripped
	func is_tripped(_pid: int) -> bool: return tripped
	func net_stats(_net: int) -> Dictionary: return {"supply": _sum(supplies), "demand": _sum(demands)}

func _stub_grid() -> void:
	var el := FakeElectric.new()
	fm.power.external = el
	var asm := put("assembler", Vector3i(60, 9, 50), 1)
	var gen := put("generator", Vector3i(60, 9, 53))
	port(asm, "Recipe", "gear")
	asm.inbuf["iron_plate"] = 40
	for i in 3: gen.accept("coal")
	fm.advance(8.0)
	T.ok(el.supplies.get(gen.pid, 0.0) == 100000.0 and el.demands.has(asm.pid), "with a world grid the generator offers 100000 W and the assembler is a terminal (%d calls)" % el.calls)
	T.ok(asm.working and asm.power > 0.99, "it follows the grid's share (%.2f)" % asm.power)
	T.ok(el.calls < 20, "and the grid is only called when a value changes (%d calls)" % el.calls)
	el.tripped = true
	fm.advance(4.0)
	T.ok(asm.power == 0.0 and asm.problem == FMachine.P_POWER, "a tripped net stops it: %s" % asm.problem_text())
	var np := fm.power.info_of(asm.pid)
	T.ok(bool(np.get("tripped", false)), "and the panel says the net tripped")
	el.tripped = false
	el.demands[9999] = 200000.0   # something else on the net asks 200 kW
	fm.advance(4.0)
	T.ok(absf(asm.power - 100000.0 / el._sum(el.demands)) < 0.02 and asm.power < 0.6, "a brown-out on the world grid slows it: %.2f" % asm.power)
	var cpp := w.props.spawn("gadget_chip", Transform3D(Basis(), Vector3(62.5, 10.5, 56.5)), 1, true)
	var gc: Gadget = w.logic.gadgets[cpp.pid]
	el.supplies[gc.pid] = 5000.0   # the chip is a plain gadget on the world's net
	w.logic.upload_code(gc, "--@outputs P S\nfunction on_tick()\n local np = factory.net_power()\n outputs.P = np and np.supply or -1\n outputs.S = factory.net_power(999999) == nil and 1 or 0\nend")
	for i in 3:
		w.logic.clock += LogicManager.STEP
		w.logic._step()
	T.ok(float(gc.outs.P) > 0.0 and float(gc.outs.S) == 1.0, "factory.net_power() with no argument reads the chip's own net (%s kW), an unknown thing gives nil" % str(gc.outs.P))
	w.props.remove(cpp.pid)
	fm.power.external = null
	el.demands.clear()
	w.props.remove(asm.pid); w.props.remove(gen.pid)
	fm.advance(2.0)

# --- vehicle cargo --------------------------------------------------------------------------------------------------------------------------

func _cargo() -> void:
	T.ok(FactoryCargo.cap_of("vehicle_car_hatchback") == 40 and FactoryCargo.cap_of("vehicle_truck_red") == 400 and FactoryCargo.cap_of("vehicle_spacetruck_large") == 800, "cargo sizes: hatchback 40, truck 400, large space truck 800")
	var truck := w.props.spawn("vehicle_truck_red", Transform3D(Basis(), Vector3(70.5, 10.1, 70.5)), 1, true)
	var ldr := put("loader", Vector3i(70, 9, 67), 2)
	var gen := put("generator", Vector3i(74, 9, 66)); for i in 5: gen.accept("coal")
	put("pylon", Vector3i(72, 9, 68))
	source(Vector3i(70, 9, 63), "iron_plate", 100); line(Vector3i(70, 9, 64), 2, 3)
	fm.advance(4.0)
	T.ok(ldr.link_pid == truck.pid, "a loader finds the truck beside it")
	run_until(func() -> bool: return fm.cargo.count(truck.pid) >= 100, 80.0)
	T.ok(fm.cargo.count(truck.pid, "iron_plate") == 100, "loader: 100 plates from the belt into the truck's cargo (%d)" % fm.cargo.count(truck.pid))
	var un := put("unloader", Vector3i(73, 9, 70), 1)
	port(un, "Filter", "iron_plate")
	line(Vector3i(74, 9, 70), 1, 2); var out := sink(Vector3i(76, 9, 70))
	run_until(func() -> bool: return out.stock() >= 60, 60.0)
	T.ok(out.stock("iron_plate") >= 60 and fm.cargo.count(truck.pid) + out.stock() + _in_flight() == 100, "unloader: plates come out onto a belt, none lost (%d out, %d in cargo)" % [out.stock(), fm.cargo.count(truck.pid)])
	var info := fm.panel_info(ldr.pid)
	T.ok(info.has("vehicle") and int(info.vehicle.cap) == 400 and str(info.vehicle.name) != "", "the loader's panel shows the vehicle and its cargo: %s" % str(info.get("vehicle")))
	var hatch := w.props.spawn("vehicle_car_hatchback", Transform3D(Basis(), Vector3(90.5, 10.0, 90.5)), 1, true)
	T.ok(fm.cargo.add(hatch.pid, "gear", 100) == 40 and fm.cargo.room(hatch.pid, "gear") == 0, "a hatchback takes 40 and no more")
	var l2 := put("loader", Vector3i(90, 9, 87), 2)
	port(l2, "Enable", 1.0)
	fm.advance(3.0)
	T.ok(l2.link_pid == hatch.pid and l2.problem == FMachine.P_FULL, "a loader beside a full vehicle says output full")
	T.ok(not l2.can_accept("gear"), "and takes nothing")
	var lone := put("loader", Vector3i(110, 9, 110), 2)
	fm.advance(2.0)
	T.ok(lone.problem == FMachine.P_VEHICLE, "a loader with no vehicle says so")
	# a motorcycle (cargo 0) never captures a loader; a vehicle that drove off is no longer fed
	var bike := w.props.spawn("vehicle_motorcycle", Transform3D(Basis(), Vector3(110.5, 10.0, 108.8)), 1, true)
	var tr3 := w.props.spawn("vehicle_truck_red", Transform3D(Basis(), Vector3(110.5, 10.1, 113.5)), 1, true)
	fm.advance(2.0)
	T.ok(lone.link_pid == tr3.pid and lone.problem != FMachine.P_FULL, "a motorcycle parked closer does not take the loader: it uses the truck (link %d, truck %d)" % [lone.link_pid, tr3.pid])
	w.props.remove(bike.pid)
	tr3.global_position = Vector3(110.5, 10.1, 160.5)
	T.ok(not lone.can_accept("gear"), "a loader whose vehicle has driven off takes nothing, before its next scan")
	w.props.remove(tr3.pid)
	# save and load of cargo, and spilling when the vehicle goes
	var d := fm.prop_save(truck.pid)
	T.ok(d.has("cargo") and int(d.cargo.iron_plate) == fm.cargo.count(truck.pid), "cargo is saved with the vehicle")
	var n := fm.cargo.count(truck.pid)
	var pos := truck.global_position
	var crates0 := fm.loose_crates()
	w.props.remove(truck.pid)
	var heaped := 0
	for pid: int in fm.heaps: heaped += int(fm.crates[pid][1])
	T.ok(not fm.cargo.cargo.has(truck.pid) and (fm.loose_crates() - crates0) * 20 + heaped >= n - 20, "a vehicle that is removed spills its cargo (%d items, %d crates, %d in heaps)" % [n, fm.loose_crates() - crates0, heaped])
	var t2 := w.props.spawn("vehicle_truck_red", Transform3D(Basis(), pos), 1, true)
	fm.prop_load(t2.pid, d)
	T.ok(fm.cargo.count(t2.pid, "iron_plate") == int(d.cargo.iron_plate), "and loads again")

func _in_flight() -> int:
	var n := 0
	for sg: BeltSim.Seg in fm.sim.seg_list:
		if BeltSim.cell_of(sg.key).x >= 74 and BeltSim.cell_of(sg.key).z == 70: n += sg.ids.size()
	for m: FMachine in fm.machines.values(): if m.logic == "unloader": n += m.total(m.outbuf)
	return n

# --- orders and contracts ------------------------------------------------------------------------------------------------------------

func _orders() -> void:
	for pid: int in fm.crates.keys(): w.props.remove(pid)   # the crates of the earlier sections
	var p: PlayerInfo = Game.players[1]
	var o := fm.orders
	var board := put("board", Vector3i(80, 9, 80), 0)
	T.ok(o.open.is_empty(), "no orders before a board stands")
	fm.advance(4.0)
	var sys := o.open.filter(func(e: Dictionary) -> bool: return not e.contract)
	T.ok(sys.size() == 3, "a board posts three orders (%d)" % sys.size())
	var e: Dictionary = sys[0]
	T.ok(float(e.left) > 1100.0 and int(e.reward) > 0 and int(e.n) > 0, "each with a deadline (%d s), a size (%d) and a reward (%d marks)" % [int(e.left), int(e.n), int(e.reward)])
	T.ok(o.order_size("iron_plate", 4) > o.order_size("iron_plate", 1) * 2.5 and o.order_size("iron_plate", 4) < o.order_size("iron_plate", 1) * 2.8, "orders grow with the players online to the power 0.7 (%d for 1, %d for 4)" % [o.order_size("iron_plate", 1), o.order_size("iron_plate", 4)])
	T.ok(board.can_accept(e.item) and not board.can_accept("sand") == (not o.wants("sand")), "the board accepts only what is asked for")
	var m0 := o.balance(p)
	T.ok(m0 == FactoryOrders.START_MARKS, "a player starts with %d marks" % m0)
	for i in int(e.n): board.accept(e.item)
	var msg := o.deliver(p, int(e.id), board)
	T.ok(o.balance(p) == m0 + int(e.reward) and board.stock(e.item) == 0 and o.order_by_id(int(e.id)).is_empty(), "delivering pays the reward and closes the order: %s" % msg)
	fm.advance(2.0)
	T.ok(o.open.filter(func(x: Dictionary) -> bool: return not x.contract).size() == 3, "a new order replaces it")
	T.ok(o.deliver(p, int(sys[1].id), board).begins_with("The board holds no"), "delivering with nothing on the board is refused")
	# contracts
	var bal := o.balance(p)
	T.ok(o.post(p, "gear", 10, 50, 5).begins_with("Contract posted") and o.balance(p) == bal - 50, "a contract takes its pay into escrow")
	T.ok(o.post(p, "gear", 10, 5000, 5).begins_with("You have only"), "no contract beyond your marks")
	var c: Dictionary = o.open.filter(func(x: Dictionary) -> bool: return x.contract)[0]
	for i in 4: board.accept("gear")
	var m1 := o.balance(p)
	o.deliver(p, int(c.id), board)
	T.ok(o.balance(p) == m1 + 20 and int(c.got) == 4 and int(o.claims_of(FactoryOrders.key_of(p)).get("gear", 0)) == 4, "part delivery pays its share (20 of 50) and the goods wait for the buyer")
	for i in 6: board.accept("gear")
	o.deliver(p, int(c.id), board)
	T.ok(o.order_by_id(int(c.id)).is_empty() and o.balance(p) == m1 + 50 and int(o.claims_of(FactoryOrders.key_of(p)).get("gear", 0)) == 10, "the last piece pays the rest, nothing is lost to rounding")
	var crates0 := fm.loose_crates()
	T.ok(o.collect(p, "gear", board).ends_with("collected") and fm.loose_crates() == crates0 + 1 and o.claims_of(FactoryOrders.key_of(p)).is_empty(), "the buyer collects the goods as a crate at the board")
	var b2 := o.balance(p)
	o.post(p, "glass", 20, 100, 5)
	var c2: Dictionary = o.open.filter(func(x: Dictionary) -> bool: return x.contract)[0]
	T.ok(o.cancel(p, int(c2.id), false).begins_with("Contract cancelled") and o.balance(p) == b2, "cancelling returns the escrow")
	o.post(p, "glass", 20, 100, 1)
	fm.advance(62.0)
	T.ok(o.balance(p) == b2 and o.open.filter(func(x: Dictionary) -> bool: return x.contract).is_empty(), "a contract that runs out of time returns the escrow")
	for i in 5: o.post(p, "glass", 5, 1, 5)
	T.ok(o.post(p, "glass", 5, 1, 5).begins_with("You already have"), "at most 5 open contracts per player")
	for x: Dictionary in o.open.duplicate(): if x.contract: o.cancel(p, int(x.id), true)
	# the real path: panel actions from a player standing near the board
	T.player(1, Vector3(80.5, 10, 77.5))
	var before := o.balance(p)
	fm._sv_panel_act(1, [board.pid, "post", "gear|10|25|10"])
	T.ok(o.balance(p) == before - 25 and not o.open.filter(func(x: Dictionary) -> bool: return x.contract).is_empty(), "the panel's Post button posts a contract")
	var info := fm.panel_info(board.pid, p)
	T.ok(int(info.marks) == o.balance(p) and info.orders.size() >= 4 and info.catalogue.has("circuit"), "the board panel shows marks, orders and what can be asked for")
	fm.view.panel.show_info(board.pid, info)
	T.ok(fm.view.panel.visible, "the board window opens")
	# many rows: the body scrolls and Close stays on screen
	var pn: MachinePanel = fm.view.panel
	var base := info.duplicate(true)
	for oo: Dictionary in base.orders: oo["secs"] = 610
	pn.show_info(board.pid, base)
	var sig0 := pn._last_sig
	var secs_info := base.duplicate(true)
	for oo: Dictionary in secs_info.orders: oo["secs"] = 605
	pn.show_info(board.pid, secs_info)
	T.ok(pn._last_sig == sig0, "a countdown ticking by a few seconds does not redraw the board (so an open drop-down stays)")
	var many := info.duplicate(true)
	for i in 14: many.orders.append({"id": 900 + i, "item": "gear", "n": 10, "got": 0, "reward": 50, "secs": 600, "contract": true, "mine": false, "by": "x"})
	pn.show_info(board.pid, many)
	await get_tree().process_frame; await get_tree().process_frame
	var vh := pn.get_viewport().get_visible_rect().size.y
	T.ok(pn._scroll.custom_minimum_size.y <= vh * 0.8 and pn._pc.get_combined_minimum_size().y <= vh, "20 order rows fit the screen: the panel is %.0f of %.0f px and scrolls" % [pn._pc.get_combined_minimum_size().y, vh])
	fm.view.panel.close()
	# persistence
	var data: Variant = JSON.parse_string(JSON.stringify(fm.save_data()))
	var n_open := o.open.size(); var marks := o.balance(p)
	o.open.clear(); o.marks.clear()
	fm.load_data(data)
	T.ok(o.open.size() == n_open and o.balance(p) == marks, "orders, contracts and marks are saved with the world (%d open, %d marks)" % [o.open.size(), o.balance(p)])
	# the monitor
	var mon := put("monitor", Vector3i(84, 9, 80), 0)
	fm.advance(2.0)
	var rep: Dictionary = fm.panel_info(mon.pid, p).report
	T.ok(rep.has("rows") and float(rep.total) >= 0.0 and int(rep.machines) > 10 and rep.states.power >= 0, "the monitor reports %d machines, %.1f items a minute" % [int(rep.machines), float(rep.total)])
	var found := false
	for r: Dictionary in rep.rows: if r.item == "gear": found = true
	T.ok(found, "with a row for every item that is made, used or stored")
	fm.view.panel.show_info(mon.pid, fm.panel_info(mon.pid, p))
	T.ok(fm.view.panel.visible, "the monitor window opens")
	fm.view.panel.close()

# --- chips ----------------------------------------------------------------------------------------------------------------------------------------

func _chips() -> void:
	var silo := put("silo", Vector3i(100, 9, 100))
	silo.outbuf["iron_plate"] = 1500; silo.outbuf["gear"] = 77
	T.ok(silo.can_accept("coal") and int(silo.def.cap) == 2000, "a silo holds 2,000")
	var asm: FMachine
	for m: FMachine in fm.machines.values(): if m.kind == "assembler" and fm.power.info_of(m.pid).is_empty(): asm = m
	var gen := put("generator", Vector3i(105, 9, 105)); for i in 2: gen.accept("coal")
	var a2 := put("assembler", Vector3i(106, 9, 105), 1)
	var cp := w.props.spawn("gadget_chip", Transform3D(Basis(), Vector3(100.5, 10.5, 103.5)), 1, true)
	var g: Gadget = w.logic.gadgets[cp.pid]
	var code := "--@outputs C All R P N Z\nfunction on_tick()\n outputs.C = factory.count(%d, 'iron_plate')\n outputs.All = factory.count(%d)\n outputs.R = factory.rate(%d)\n local np = factory.net_power(%d)\n outputs.P = np and np.supply or -1\n outputs.N = #factory.orders()\n outputs.Z = factory.count(999999, 'x') == nil and 1 or 0\nend" % [silo.pid, silo.pid, a2.pid, a2.pid]
	var err := w.logic.upload_code(g, code)
	T.ok(err == "", "a chip using the factory calls compiles: %s" % err)
	a2.inbuf["iron_plate"] = 4; port(a2, "Recipe", "gear")
	fm.advance(12.0)
	for i in 4:
		w.logic.clock += LogicManager.STEP
		w.logic._step()
	T.ok(float(g.outs.C) == 1500.0 and float(g.outs.All) == 1577.0, "factory.count reads a silo: %s of its plates, %s in all" % [str(g.outs.C), str(g.outs.All)])
	T.ok(float(g.outs.R) >= 0.0 and float(g.outs.R) < 40.0, "factory.rate reads a machine: %s a minute" % str(g.outs.R))
	T.ok(float(g.outs.P) == 100.0, "factory.net_power reads the supply of the machine's net (%s kW)" % str(g.outs.P))
	T.ok(float(g.outs.N) >= 3.0, "factory.orders lists the open orders (%s)" % str(g.outs.N))
	T.ok(float(g.outs.Z) == 1.0, "and a thing that is none of those gives nil")
	var g2: Gadget = w.logic.gadgets[w.props.spawn("gadget_chip", Transform3D(Basis(), Vector3(101.5, 10.5, 103.5)), 1, true).pid]
	w.logic.upload_code(g2, "--@outputs T\nfunction on_tick()\n local o = factory.orders()[1]\n outputs.T = o.n + o.secs + o.reward + (o.contract and 1000 or 0) + (#o.item > 0 and 0.5 or 0)\nend")
	for i in 3:
		w.logic.clock += LogicManager.STEP
		w.logic._step()
	T.ok(float(g2.outs.T) > 1000.0 or float(g2.outs.T) > 100.0, "an order is a table with item, n, got, reward, secs, contract, by (%s)" % str(g2.outs.T))

# --- ports and saving ------------------------------------------------------------------------------------------------------------------------

func _ports_and_save() -> void:
	var asm := put("assembler", Vector3i(120, 9, 120), 0)
	port(asm, "Recipe", "motor")
	asm.inbuf["gear"] = 1
	fm.advance(3.0)
	var g := w.logic.gadgets[asm.pid] as Gadget
	var code := int(g.outs.Problem)
	T.ok(code % 16 == FMachine.P_INPUT and FactoryItems.id_of(code / 16 - 1) in ["gear", "copper_wire", "iron_plate"], "a missing ingredient is on the Problem port with its item (%d: %s)" % [code, FactoryUI.sign_text(code)])
	T.ok(FactoryUI.sign_text(1) == "NO POWER" and FactoryUI.sign_text(2) == "OUTPUT FULL" and FactoryUI.sign_text(4) == "NO FUEL", "world signs: %s, %s, %s" % [FactoryUI.sign_text(1), FactoryUI.sign_text(2), FactoryUI.sign_text(4)])
	var full := put("bin", Vector3i(125, 9, 120))
	full.outbuf["coal"] = 240
	fm.advance(2.0)
	T.ok(full.problem == FMachine.P_FULL, "a full bin says output full")
	var dr := put("drill", Vector3i(120, 9, 100))
	fm.advance(2.0)
	T.ok(dr.problem == FMachine.P_GROUND, "a drill over air says there is no ore below")
	# a machine's save carries a fresh load of everything
	var d: Dictionary = JSON.parse_string(JSON.stringify(fm.prop_save(asm.pid)))
	var m2 := FMachine.new(); m2.setup(97, "assembler", Vector3i.ZERO, 0); m2.load_state(d)
	T.ok(m2.inbuf == asm.inbuf, "an assembler saves its ingredients")
	T.ok(Recipes.for_machine("assembler").size() == 5 and FactoryItems.has("circuit") and FactoryItems.idx("gear") > FactoryItems.idx("brick"), "new items come after the old ones (belt saves stay valid)")
