class_name AnchorFlow
extends RefCounted
## The flow graph of an Anchor area (docs/FACTORY.md section 9 and the addendum). A machine nobody watches does not tick: every machine
## keeps the rates it measured while it was loaded (FMachine.rate_out, over its last 60 loaded seconds) and this runs them as a rate
## calculation, in chunks of a few seconds, upstream machines first: produced = min(rate x dt, ingredients in stock, room in the outputs,
## fuel left); vein cells are consumed as counts and written to the world when their column is loaded; products are handed to the machines
## their output belts lead to. No physics, no items on belts (they stand still), nothing is made from nothing and nothing is lost: what
## finds no room stays in the machine's output and the machine waits ("storage full").
const CHUNK := 5.0
const DIRS6 := [Vector3i(0, 0, -1), Vector3i(1, 0, 0), Vector3i(0, 0, 1), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0)]

## Runs `seconds` of flow for the machines in `ms` (already ordered upstream first). Returns the number of items made.
static func run(am: AnchorManager, rec: AnchorManager.Rec, ms: Array, seconds: float, chunk := CHUNK) -> int:
	var made := 0
	var left := seconds
	while left > 0.0001:
		var dt := minf(left, chunk)
		left -= dt
		for m: FMachine in ms: made += _produce(am, rec, m, dt)
		for m: FMachine in ms: _push(am, m, dt)
	return made

## Machines of a set in the order items travel: a machine comes after every machine that feeds it (cycles are cut at the lowest pid).
static func order(fm: FactoryManager, ms: Array) -> Array:
	var indeg := {}
	var out := {}
	for m: FMachine in ms: indeg[m.pid] = 0
	for m: FMachine in ms:
		var ts := targets(fm, m)
		out[m.pid] = ts
		for t: FMachine in ts: if indeg.has(t.pid): indeg[t.pid] += 1
	var result: Array = []
	var ready: Array = ms.filter(func(m: FMachine) -> bool: return indeg[m.pid] == 0)
	var seen := {}
	while result.size() < ms.size():
		if ready.is_empty():
			for m: FMachine in ms: if not seen.has(m.pid): ready.append(m); break
		var m: FMachine = ready.pop_front()
		if seen.has(m.pid): continue
		seen[m.pid] = true; result.append(m)
		for t: FMachine in out[m.pid]:
			if indeg.has(t.pid):
				indeg[t.pid] -= 1
				if indeg[t.pid] <= 0 and not seen.has(t.pid): ready.append(t)
	return result

## The machines a machine hands its products to: neighbouring machines that take from it and the machines its output belts lead to.
static func targets(fm: FactoryManager, m: FMachine) -> Array:
	var out: Array = []
	for d in 6:
		var t := ahead(fm, m, m.cell + DIRS6[d])
		if t != null and t != m and t not in out: out.append(t)
	return out

## The machine in a cell, or the one a belt in the cell leads to (a belt that leads back into `from` counts as nothing).
static func ahead(fm: FactoryManager, from: FMachine, cell: Vector3i) -> FMachine:
	var k := BeltSim.key_of(cell)
	var t: FMachine = fm.machine_at.get(k)
	if t != null:
		if t.logic == "hopper": return null
		return t if t.takes_from(from.cell) else null
	if fm.sim.belts.has(k):
		if fm.sim.outs.get(k) == BeltSim.key_of(from.cell): return null
		var tr := fm.trace_from(cell)
		var dst: FMachine = fm.machines.get(int(tr.get("pid", 0)))
		return dst if dst != null and dst != from else null
	return null

# --- production ----------------------------------------------------------------------------------------------------------

static func _produce(am: AnchorManager, rec: AnchorManager.Rec, m: FMachine, dt: float) -> int:
	if not m.enabled or m.power == 0.0: return 0
	match m.logic:
		"drill": return _drill(am, rec, m, dt)
		"recipe": return _recipes(am, rec, m, dt)
	return 0

static func _carry(am: AnchorManager, key: String, add: float) -> float:
	var f: float = float(am.carry.get(key, 0.0)) + add
	am.carry[key] = f
	return f

static func _burn(am: AnchorManager, rec: AnchorManager.Rec, m: FMachine, work_s: float) -> void:
	if m.power >= 0.0 or not m.is_burner(): return
	var b := m.flow_burn(work_s)
	for i: String in b["items"]: rec.add_used(i, int(b["items"][i]))

static func _drill(am: AnchorManager, rec: AnchorManager.Rec, m: FMachine, dt: float) -> int:
	var rate := m.rate_out_total()
	if rate <= 0.0: return 0
	var f := _carry(am, "d%d" % m.pid, rate * dt / 60.0)
	var n := int(floorf(f))
	if n <= 0: return 0
	var cells := am.ore_of(m)
	var made := 0
	var t := float(m.def.time)
	for e: Dictionary in cells:
		if n <= 0: break
		var room := m.out_cap() - m.total(m.outbuf)
		if room <= 0: break
		var take := mini(mini(n, room), int(e.units) if not e.deep else 1000000)
		if take <= 0: continue
		if m.power < 0.0 and m.is_burner():
			var can := int(floorf(m.heat_left() / (t * float(m.def.get("heat_rate", 1.0)) * (2.0 if e.deep else 1.0))))
			take = mini(take, can)
			if take <= 0: break
		_burn(am, rec, m, float(take) * t * (2.0 if e.deep else 1.0))
		am.take_ore(e, take)
		m._add(m.outbuf, str(e.item), take)
		rec.add_made(str(e.item), take)
		n -= take; made += take
	am.carry["d%d" % m.pid] = minf(f - float(made), 1.0)
	return made

static func _recipes(am: AnchorManager, rec: AnchorManager.Rec, m: FMachine, dt: float) -> int:
	var made := 0
	var fm := am.fm
	for r: Dictionary in Recipes.for_machine(m.kind):
		if m.recipe_id != "" and r.id != m.recipe_id: continue
		if fm.recipe_gate.is_valid() and not fm.recipe_gate.call(r): continue
		var o0: String = r["out"].keys()[0]
		var rate: float = float(m.rate_out.get(o0, 0.0))
		if rate <= 0.0: continue
		var key := "r%d:%s" % [m.pid, str(r.id)]
		var f := _carry(am, key, rate * dt / 60.0 / float(r["out"][o0]))
		var k := int(floorf(f))
		if k <= 0: continue
		for i: String in r["in"]: k = mini(k, int(m.inbuf.get(i, 0)) / int(r["in"][i]))
		for o: String in r["out"]: k = mini(k, (m.out_cap() - int(m.outbuf.get(o, 0))) / int(r["out"][o]))
		if m.power < 0.0 and m.is_burner():
			k = mini(k, int(floorf(m.heat_left() / (float(r.time) * float(m.def.get("heat_rate", 1.0))))))
		if k <= 0:
			am.carry[key] = minf(f, 1.0); continue
		_burn(am, rec, m, float(k) * float(r.time))
		for i: String in r["in"]:
			m._take(m.inbuf, i, int(r["in"][i]) * k); rec.add_used(i, int(r["in"][i]) * k)
		for o: String in r["out"]:
			m._add(m.outbuf, o, int(r["out"][o]) * k); rec.add_made(o, int(r["out"][o]) * k)
			made += int(r["out"][o]) * k
		am.carry[key] = minf(f - float(k), 1.0)
	return made

# --- moving products -------------------------------------------------------------------------------------------------------

static func _push(am: AnchorManager, m: FMachine, dt: float) -> void:
	if m.outbuf.is_empty() or m.logic == "sorter": return
	if m.logic == "store" and not m.enabled: return
	var ts := targets(am.fm, m)
	if ts.is_empty(): return
	var budget := 1000000
	if m.logic == "store": budget = maxi(1, roundi(float(m.def.rate) * dt))
	for item: String in m.outbuf.keys():
		if m.logic == "store" and m.filter != "" and item != m.filter: continue
		var left := mini(int(m.outbuf[item]), budget)
		var i := 0
		var tries := 0
		while left > 0 and tries < ts.size():
			var t: FMachine = ts[i % ts.size()]
			i += 1
			var share := maxi(1, left / ts.size()) if ts.size() > 1 else left
			var got := give(am.fm, m, t, item, mini(share, left), 0)
			if got <= 0: tries += 1; continue
			tries = 0
			m._take(m.outbuf, item, got); left -= got; budget -= got
		if budget <= 0: break

## Hands items to a machine; a sorter forwards them the way it would turn them.
static func give(fm: FactoryManager, from: FMachine, t: FMachine, item: String, n: int, depth: int) -> int:
	if t.logic == "sorter":
		if not t.enabled or depth > 4: return 0
		var dirs: Array[int] = [t.facing]
		if t.filter != "" and item != t.filter: dirs = [(t.facing + 3) % 4, (t.facing + 1) % 4]
		for d in dirs:
			var nxt := ahead(fm, t, t.cell + BeltSim.DIRS[d])
			if nxt != null:
				var g := give(fm, t, nxt, item, n, depth + 1)
				if g > 0: return g
		return 0
	return t.flow_give(item, n) if t.takes_from(from.cell) and t.can_accept(item) else 0
