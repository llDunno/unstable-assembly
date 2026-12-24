class_name FFlow
extends RefCounted
## The behaviour of the wave 2 machines (docs/FACTORY.md section 4): splitter, merger, tunnel in and out, generator, pylon, loader, unloader,
## order board and monitor. FMachine calls in here for every logic named in OWN; the recipe machines (assembler) and stores (silo) need no code.
const OWN := ["splitter", "merger", "tunnel_in", "tunnel_out", "generator", "pylon", "loader", "unloader", "board", "monitor"]
## Logics that do their own pushing (FMachine._eject, which tries all six neighbours, is not used for them).
const NO_EJECT := ["splitter", "merger", "tunnel_in", "tunnel_out", "generator", "pylon", "loader", "board", "monitor"]
const OUT_CAP := 4
const TUNNEL_BASE := 0.5      ## seconds an item needs to enter and leave a tunnel
const TUNNEL_PER_CELL := 0.1

static func power_on() -> bool: return str(Config.sv("factory_power", "on")).to_lower() not in ["off", "false", "0", "no"]

static func can_accept(m: FMachine, item: String) -> bool:
	match m.logic:
		"splitter": return m.enabled and m.total(m.outbuf) < 2
		"merger": return m.enabled and m.total(m.outbuf) < OUT_CAP
		"tunnel_in": return m.enabled and m.link_pid != 0 and m.queue.size() < 12
		"generator": return not m.def.get("water", false) and m._is_fuel(item) and m.total(m.fuel) < int(m.def.fuel_cap)
		"loader":
			if not m.enabled or m.link_pid == 0 or m.cool > 0.0 or m.home == null: return false
			if m.filter != "" and item != m.filter: return false
			if m.needs_power() and m.power <= 0.0: return false
			if not m.home.cargo.still_near(m.link_pid, Vector3(m.cell) + Vector3(0.5, 0.5, 0.5)): return false
			return m.home.cargo.room(m.link_pid, item) > 0
		"board": return m.home != null and m.home.orders != null and m.total(m.inbuf) < int(m.def.cap) and m.home.orders.wants(item)
	return false

static func takes_from(m: FMachine, from: Vector3i) -> bool:
	var d := from - m.cell
	var flat := Vector3i(d.x, 0, d.z)
	match m.logic:
		"splitter": return flat == -BeltSim.DIRS[m.facing]
		"tunnel_in": return flat != BeltSim.DIRS[m.facing]
		"merger":
			if flat == BeltSim.DIRS[m.facing]: return false
			# fairness: of the sources that asked a moment ago the one served longest ago goes first
			var key := BeltSim.key_of(from)
			m.seen[key] = m.now
			m.pending_src = key
			var mine: int = m.served.get(key, -1)
			for k: int in m.seen:
				if k != key and m.now - float(m.seen[k]) < 0.6 and int(m.served.get(k, -1)) < mine: return false
			return true
	return true

static func accept(m: FMachine, item: String) -> void:
	match m.logic:
		"splitter": m._add(m.outbuf, item, 1)
		"merger":
			m._add(m.outbuf, item, 1)
			m.serial += 1; m.served[m.pending_src] = m.serial
		"tunnel_in": m.queue.append([item, m.now + TUNNEL_BASE + TUNNEL_PER_CELL * m.link_dist])
		"generator": m._add(m.fuel, item, 1)
		"loader":
			m.home.cargo.add(m.link_pid, item, 1)
			m._count(m._cnt_out, item, 1)
			m.cool = 1.0 / float(m.def.rate); m.lit_until = m.now + 1.0
		"board": m._add(m.inbuf, item, 1)

static func tick(m: FMachine, dt: float, fm: FactoryManager) -> void:
	match m.logic:
		"splitter": _splitter(m, fm)
		"merger": _push_front(m, fm, 2)
		"tunnel_in": _tunnel_in(m, fm)
		"tunnel_out": _push_front(m, fm, 2)
		"generator": _water_wheel(m, fm) if m.def.get("water", false) else _generator(m, dt)
		"loader": _vehicle_machine(m, fm, true)
		"unloader": _vehicle_machine(m, fm, false)

# --- splitter, merger, tunnel ----------------------------------------------------------------------------------------------

## The cells a splitter gives to, in the order left, front, right.
static func exits(m: FMachine) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	for off in [3, 0, 1]: out.append(m.cell + BeltSim.DIRS[(m.facing + off) % 4])
	return out

static func _splitter(m: FMachine, fm: FactoryManager) -> void:
	var sent := 0
	while sent < 2 and not m.outbuf.is_empty():
		var item: String = m.outbuf.keys()[0]
		var live: Array[Vector3i] = []
		for c in exits(m): if fm.has_receiver(c, m.cell): live.append(c)
		if live.is_empty(): break
		var order: Array[Vector3i] = live.duplicate()
		var ratio := clampf(m.ratio, 0.0, 1.0)
		if live.size() == 2 and m.credit + ratio < 1.0: order = [live[1], live[0]]
		elif live.size() == 3:
			var r := m.rr % 3
			order = [live[r], live[(r + 1) % 3], live[(r + 2) % 3]]
		var done := false
		for c in order:
			if fm.deliver(c, item, m.cell):
				done = true
				if live.size() == 2:
					m.credit += ratio
					if m.credit >= 1.0: m.credit -= 1.0
				m.rr += 1
				break
		if not done: break
		m._take(m.outbuf, item, 1); m._count(m._cnt_out, item, 1); sent += 1
	m.working = sent > 0
	if sent == 0 and m.total(m.outbuf) >= 2: m.problem = FMachine.P_FULL

static func _push_front(m: FMachine, fm: FactoryManager, budget: int) -> void:
	var front := m.cell + BeltSim.DIRS[m.facing]
	var sent := 0
	while sent < budget and not m.outbuf.is_empty():
		var item: String = m.outbuf.keys()[0]
		if not fm.deliver(front, item, m.cell): break
		m._take(m.outbuf, item, 1); m._count(m._cnt_out, item, 1); sent += 1
	m.working = sent > 0
	if sent == 0 and m.total(m.outbuf) >= OUT_CAP: m.problem = FMachine.P_FULL

## The first Tunnel out in front of an entrance (same direction, up to `range` cells).
static func find_exit(m: FMachine, fm: FactoryManager) -> FMachine:
	for d in range(1, int(m.def.get("range", 8)) + 1):
		var o: FMachine = fm.machine_at.get(BeltSim.key_of(m.cell + BeltSim.DIRS[m.facing] * d))
		if o != null and o.logic == "tunnel_out" and o.facing == m.facing: return o
	return null

static func _tunnel_in(m: FMachine, fm: FactoryManager) -> void:
	if m.now - m.scan_at >= 1.0 or m.link_pid == 0 and m.now - m.scan_at >= 0.4:
		m.scan_at = m.now
		var o := find_exit(m, fm)
		m.link_pid = o.pid if o != null else 0
		m.link_dist = float((o.cell - m.cell).length()) if o != null else 0.0
	var out: FMachine = fm.machines.get(m.link_pid)
	if out == null:
		m.link_pid = 0
		m._stall(FMachine.P_LINK)
		return
	var moved := 0
	while not m.queue.is_empty() and float(m.queue[0][1]) <= m.now and out.total(out.outbuf) < OUT_CAP:
		var item: String = m.queue[0][0]
		m.queue.remove_at(0)
		out._add(out.outbuf, item, 1); out._count(out._cnt_in, item, 1)
		m._count(m._cnt_out, item, 1); moved += 1
	m.working = not m.queue.is_empty()

# --- generator -------------------------------------------------------------------------------------------------------------

## Offers its supply while it has fuel; burns only for the share of it the net asks for (`load`, set by FactoryPower).
static func _generator(m: FMachine, dt: float) -> void:
	m.supply_kw = float(m.def.supply_kw) if (m.heat > 0.0 or m.total(m.fuel) > 0) else 0.0
	if m.supply_kw <= 0.0: m._stall(FMachine.P_FUEL); return   # nothing to burn: the net cannot even see it
	if m.load <= 0.0: return
	if m.heat <= 0.0:
		for item: String in m.fuel.keys():
			if int(m.fuel[item]) > 0:
				m._take(m.fuel, item, 1); m.heat += FactoryItems.fuel_of(item); break
	if m.heat <= 0.0:
		m.supply_kw = 0.0; m._stall(FMachine.P_FUEL); return
	m.heat -= dt * float(m.def.get("heat_rate", 1.0)) * clampf(m.load, 0.0, 1.0)
	m.lit_until = m.now + 1.5; m.working = true

## A water wheel needs no fuel: it turns while water runs past it. Every open side with flowing water (a cell the water sim moved, a falling stream) or sea of a flood
## gives half of its supply, so two sides are the full 40 kW. Still water does not turn it.
static func _water_wheel(m: FMachine, fm: FactoryManager) -> void:
	var sides := 0
	for d: Vector3i in [Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK, Vector3i.UP, Vector3i.DOWN]:
		if _runs(fm, m.cell + d): sides += 1
	m.supply_kw = float(m.def.supply_kw) * minf(1.0, float(sides) * 0.5) if m.enabled else 0.0
	if m.supply_kw <= 0.0: m._stall(FMachine.P_WATER); return
	m.lit_until = m.now + 1.5; m.working = m.load > 0.0

static func _runs(fm: FactoryManager, c: Vector3i) -> bool:
	var v := fm.world.voxels
	if not v.is_fluid(c): return false
	if c.y < v.sea: return true
	return fm.world.sim.water.flowing(c)

# --- loader and unloader ---------------------------------------------------------------------------------------------------

static func _vehicle_machine(m: FMachine, fm: FactoryManager, loading: bool) -> void:
	if m.now - m.scan_at >= 1.0:
		m.scan_at = m.now
		m.link_pid = fm.cargo.vehicle_near(Vector3(m.cell) + Vector3(0.5, 0.5, 0.5))
	if m.link_pid != 0 and fm.world.props.get_prop(m.link_pid) == null: m.link_pid = 0
	if m.link_pid == 0: m._stall(FMachine.P_VEHICLE); return
	m.want = true
	if loading and fm.cargo.room(m.link_pid, "") <= 0: m.problem = FMachine.P_FULL; return
	if m.needs_power() and m.power <= 0.0: m._stall(FMachine.P_POWER); return
	if loading:
		m.working = m.now < m.lit_until
		return
	if m.cool > 0.0 or m.total(m.outbuf) >= int(m.def.out_cap): return
	var item := m.filter if m.filter != "" else fm.cargo.first_item(m.link_pid)
	if item == "" or fm.cargo.take(m.link_pid, item, 1) == 0: return
	m._add(m.outbuf, item, 1); m._count(m._cnt_out, item, 1)
	m.cool = 1.0 / float(m.def.rate); m.working = true
