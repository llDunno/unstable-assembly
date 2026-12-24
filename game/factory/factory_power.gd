class_name FactoryPower
extends RefCounted
## Electricity for the machines (docs/FACTORY.md section 4). Generators offer kW, machines ask for kW, every machine on a net gets the same share
## min(1, supply / demand). Two backends behind one small interface:
##  * the world's own electric nets (`world.sim.electric`, branch agent/P1: set_supply, set_demand, supplied, net_of, net_stats), used whenever it
##    exists, so conduction, cables, water trips and the brown-out lamps all apply;
##  * a simple own grid when it does not: machines that touch (within LINK_TOUCH cells) are on one net, a Pylon links everything within its range.
## Burners keep burning fuel while they have any, the grid only takes over for the ones that ran dry. Server only; the share of each machine is
## handed to FactoryManager.power_provider.
const LINK_TOUCH := 1.8
const REBUILD := 3.0

var fm: FactoryManager
var external: Object                     ## a SimElectric-like object (tests may set a stand-in), null = detect world.sim.electric
var use_world_nets := true               ## false = always the own grid (tests that step the factory by hand with `advance`, the electric sim runs on real time)
var share := {}                          ## pid -> 0..1 for machines on a net with a generator, absent = on no net
var info := {}                           ## pid -> {net, supply, demand, share, machines, ext}
var _comp := {}                          ## own grid: pid -> component id
var _t := 99.0
var _sent := {}                          ## pid -> last watts given to the external grid

func _init(m: FactoryManager) -> void:
	fm = m
	m.machine_added.connect(func(_x: FMachine) -> void: _t = 99.0)
	m.machine_removed.connect(func(pid: int) -> void: _t = 99.0; share.erase(pid); info.erase(pid); _sent.erase(pid))

## The electric backend in use, null for the own grid.
func electric() -> Object:
	if external != null and is_instance_valid(external): return external
	if not use_world_nets: return null
	var s := fm.world.sim
	if s != null and "electric" in s:
		var e: Variant = s.get("electric")
		if e is Object and (e as Object).has_method("set_demand"): return e
	return null

static func is_participant(m: FMachine) -> bool:
	return m.logic == "generator" or m.logic == "pylon" or m.needs_power() or (m.is_burner() and float(m.def.get("power_kw", 0.0)) > 0.0)

func _range_of(m: FMachine) -> float:
	return float(m.def.get("range", 0)) if m.logic == "pylon" else LINK_TOUCH

## Called before every machine step.
func update(dt: float) -> void:
	_t += dt
	var el := electric()
	if el != null: _update_ext(el)
	else: _update_own()

# --- the world's electric nets -----------------------------------------------------------------------------------------------

## A pylon links, without touching, every machine that takes part within its range (the world's nets get the link through `set_links`).
func _link_pylons(el: Object) -> void:
	if not el.has_method("set_links"): return
	for m: FMachine in fm.machines.values():
		if m.logic != "pylon": continue
		var near: Array = []
		for o: FMachine in fm.machines.values():
			if o != m and is_participant(o) and Vector3(m.cell - o.cell).length() <= maxf(_range_of(m), _range_of(o)): near.append(o.pid)
		el.call("set_links", m.pid, near)
		if not _sent.has(m.pid): el.call("set_demand", m.pid, 0.0); _sent[m.pid] = 0.0

func _update_ext(el: Object) -> void:
	if _t >= REBUILD: _t = 0.0; _link_pylons(el)
	var nets := {}
	for m: FMachine in fm.machines.values():
		if not is_participant(m): continue
		var w := 0.0
		if m.logic == "generator": w = m.supply_kw * 1000.0
		elif m.logic != "pylon": w = m.demand_kw() * 1000.0
		if m.logic == "generator":
			if absf(float(_sent.get(m.pid, -1.0)) - w) > 0.5:
				if m.def.get("water", false): el.call("set_supply", m.pid, w, true, true)   # a water wheel stands in water
				else: el.call("set_supply", m.pid, w, true)
				_sent[m.pid] = w
		elif m.logic != "pylon":
			if absf(float(_sent.get(m.pid, -1.0)) - w) > 0.5: el.call("set_demand", m.pid, w); _sent[m.pid] = w
		var net := int(el.call("net_of", m.pid))
		if net == 0:
			share.erase(m.pid); info.erase(m.pid)
			if m.logic == "generator": m.load = 0.0
			continue
		var st: Dictionary = el.call("net_stats", net)
		var supply := float(st.get("supply", 0.0)) / 1000.0
		var demand := float(st.get("demand", 0.0)) / 1000.0
		var s := float(el.call("supplied", m.pid)) if m.logic != "generator" else (1.0 if supply > 0.0 else 0.0)
		if m.logic != "generator" and m.logic != "pylon": share[m.pid] = clampf(s, 0.0, 1.0)
		else: share.erase(m.pid)
		if m.logic == "generator": m.load = 1.0 if supply <= 0.0 and demand > 0.0 else (clampf(demand / supply, 0.0, 1.0) if supply > 0.0 else 0.0)
		info[m.pid] = {"net": net, "supply": supply, "demand": demand, "share": clampf(s, 0.0, 1.0), "ext": true,
			"live": bool(el.call("is_live", m.pid)), "tripped": bool(el.call("is_tripped", m.pid))}
		nets[net] = true
	for k: int in info.keys(): if not fm.machines.has(k): info.erase(k)

# --- the own grid --------------------------------------------------------------------------------------------------------------

func _update_own() -> void:
	if _t >= REBUILD: _t = 0.0; _rebuild()
	var sums := {}
	for m: FMachine in fm.machines.values():
		var c: int = _comp.get(m.pid, -1)
		if c < 0: continue
		var s: Dictionary = sums.get_or_add(c, {"supply": 0.0, "demand": 0.0, "gens": 0, "n": 0})
		s.n += 1
		if m.logic == "generator": s.gens += 1; s.supply += m.supply_kw
		elif m.logic != "pylon": s.demand += m.demand_kw()
	for c: int in sums:
		var s: Dictionary = sums[c]
		s["share"] = (1.0 if float(s.demand) <= float(s.supply) else float(s.supply) / float(s.demand)) if float(s.supply) > 0.0 else 0.0
	for m: FMachine in fm.machines.values():
		var c: int = _comp.get(m.pid, -1)
		if c < 0 or int(sums[c].gens) == 0:
			share.erase(m.pid); info.erase(m.pid)
			if m.logic == "generator": m.load = 0.0
			continue
		var s: Dictionary = sums[c]
		if m.logic == "generator":
			m.load = 1.0 if float(s.supply) <= 0.0 and float(s.demand) > 0.0 else (clampf(float(s.demand) / float(s.supply), 0.0, 1.0) if float(s.supply) > 0.0 else 0.0)
		if m.logic != "generator" and m.logic != "pylon": share[m.pid] = float(s.share)
		else: share.erase(m.pid)
		info[m.pid] = {"net": c, "supply": float(s.supply), "demand": float(s.demand), "share": float(s.share), "machines": int(s.n), "ext": false, "live": float(s.supply) > 0.0, "tripped": false}

func _rebuild() -> void:
	var nodes: Array[FMachine] = []
	for m: FMachine in fm.machines.values(): if is_participant(m): nodes.append(m)
	var parent := {}
	for m in nodes: parent[m.pid] = m.pid
	for i in nodes.size():
		var a := nodes[i]
		for j in range(i + 1, nodes.size()):
			var b := nodes[j]
			var reach := maxf(_range_of(a), _range_of(b))
			if Vector3(a.cell - b.cell).length() <= reach: _union(parent, a.pid, b.pid)
	_comp.clear()
	for m in nodes: _comp[m.pid] = _find(parent, m.pid)

static func _find(parent: Dictionary, x: int) -> int:
	while int(parent[x]) != x:
		parent[x] = parent[parent[x]]
		x = int(parent[x])
	return x

static func _union(parent: Dictionary, a: int, b: int) -> void:
	var ra := _find(parent, a); var rb := _find(parent, b)
	if ra != rb: parent[maxi(ra, rb)] = mini(ra, rb)

# --- what the rest of the factory asks ------------------------------------------------------------------------------------------

## Gives a machine its share when it is on one of the nets; one that left a net returns to burning fuel (a share set by hand with set_power stays).
func apply(m: FMachine) -> void:
	var s := share_of(m.pid)
	if s >= 0.0: m.power = s; m.on_grid = true
	elif m.on_grid: m.power = -1.0; m.on_grid = false

## FactoryManager.power_provider (the same rule as a callable for other layers): -1 = not on a net (burners burn, power machines stand still), else the share 0..1.
func share_of(pid: int) -> float:
	var m: FMachine = fm.machines.get(pid)
	if m == null: return -1.0
	var s: float = share.get(pid, -1.0)
	if s < 0.0: return -1.0
	if m.is_burner() and (m.heat > 0.0 or m.total(m.fuel) > 0): return -1.0
	return s

## {net, supply, demand, share, ...} in kW of the net a machine is on, {} when it is on none.
func info_of(pid: int) -> Dictionary: return info.get(pid, {})

func net_count() -> int:
	var seen := {}
	for d: Dictionary in info.values(): seen[d.net] = true
	return seen.size()
