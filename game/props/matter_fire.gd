class_name MatterFire
extends RefCounted
## Server rules of fire and heat on props (docs/DEPTH.md section 6): a burning prop has fuel = its material's fuel
## seconds, loses 5 HP per second, and every SLOW seconds tests the 8 nearest props within its radius + 0.5 m: a
## flammable one ignites with chance 0.06 x flam (above x2, below x0.5), never when wet. Lit flames and stoves are heat
## sources too: they light flammable neighbours, light unlit candles (state row `heat`) and cook food (rows `heat`).
## Fire is limited like every effect of the simulation: host rule "fire", 24 burning props, the instigator's rights
## (PropManager.may_modify and GameMode.can_edit_block) and 12 ignitions per second per player. Blocks next to a source
## are lit through CellSim.ignite when the simulation offers it, and burning blocks heat and light props through
## CellSim.is_burning.

const CAP := 24                  ## burning props in the whole world
const BASE_CHANCE := 0.06
const NEAREST := 8
const FUSE := 2.5                ## seconds from the first flame to the blast of an explosive prop
const DAMAGE_PER_SECOND := 5.0
const RATE := 12.0               ## ignitions per second one player may start
const TOUCH := 0.35              ## share of the ignition chance for what only touches a lit candle or torch, not its flame
const MELT_REACH := 0.3          ## a flame warms ice and snow this much farther than it lights wood
const GRID := 2.0                ## metres per cell of the target buckets: a source only looks at the buckets around it

var m: PropMatter
var rng := RandomNumberGenerator.new()
var burning := {}                ## pid -> {fuel: float, by: int, origin: Vector3i}
var _grid := {}                  ## Vector3i bucket -> Array[Prop] of what can react to heat, rebuilt every tick
var _grid_r := 0.0               ## largest radius of anything in the buckets
var _queue: Array = []           ## sources (Dictionary) and burning cells (Vector3i)
var _qi := 0
var _seen := {}                  ## pids a burning block already acted on in this round
var fixtures := {}               ## pid -> true for every prop that is a light or heat fixture (kept by PropMatter)

func _init(matter: PropMatter) -> void:
	m = matter
	rng.seed = 0x7f1e

# --- ignition -------------------------------------------------------------------------------------------------

## Server: set `p` on fire for `by`; `origin` is the cell where the whole fire started (contained fires stop 32 cells
## from it). False when refused.
func ignite(p: Prop, by: int, origin: Vector3i) -> bool:
	if not m.live(p) or burning.has(p.pid): return false
	if Materials.flam[p.mat] == 0 or m.is_wet(p) or burning.size() >= CAP or m.world.sim.frozen: return false
	var cell := Vector3i(p.global_position.floor())
	if not _may(p, by, cell, origin): return false
	if by != 0 and not PropNet.take(m._buckets, by, RATE, RATE * 2.0): return false
	burning[p.pid] = {"fuel": fuel_of(p), "by": by, "origin": origin}
	if by != 0: p.last_toucher = by
	m._set_flag(p.pid, PropMatter.BURN, true)
	m._fx("ignite", p.global_position, 1.0, p.mat)
	return true

## Seconds a prop burns: its material's fuel scaled by its size (explosives: the fuse).
func fuel_of(p: Prop) -> float:
	var fuel := Materials.fuel[p.mat]
	if fuel == Materials.FUSE: return FUSE
	fuel *= clampf(maxf(p.size.x, maxf(p.size.y, p.size.z)) / 0.6, 0.6, 2.5) * (0.5 if Materials.flam[p.mat] >= 3 else 1.0)
	return maxf(fuel, 1.0)

## A burning prop was swapped (it broke): the wreckage burns on with what its own size and material can feed, never more
## than what was left.
func refuel(p: Prop) -> void:
	var b: Dictionary = burning.get(p.pid, {})
	if b.is_empty(): return
	b.fuel = minf(float(b.fuel), fuel_of(p))

func _may(p: Prop, by: int, cell: Vector3i, origin: Vector3i) -> bool:
	var lv := m.world.sim.level("fire")
	if lv == "off": return false
	if lv == "contained" and Vector3(cell).distance_to(Vector3(origin)) > Rules.CONTAIN_RADIUS: return false
	var pl: PlayerInfo = m.world.sim.player_of(by) if by != 0 else null
	if pl == null: return true   # the map, or an instigator who left and whose effects have ended
	return m.world.props.may_modify(pl, p) and m.world.mode.can_edit_block(pl, cell, 0)

## Server: put the fire out. True when the prop was burning.
func extinguish(p: Prop) -> bool:
	if not burning.erase(p.pid): return false
	m._set_flag(p.pid, PropMatter.BURN, false)
	return true

func extinguish_all() -> void:
	for pid: int in burning.keys():
		burning.erase(pid)
		m._set_flag(pid, PropMatter.BURN, false)

func forget(pid: int) -> void:
	burning.erase(pid)
	fixtures.erase(pid)

## A prop was added or swapped: keep the list of fixtures.
func note(p: Prop) -> void:
	if PropState.fixture(p.def_id).is_empty(): fixtures.erase(p.pid)
	else: fixtures[p.pid] = true

## A player left: what they lit goes on under their rights while the simulation still keeps them, then as the map's fire, and their candles and lamps stop carrying their rights.
func player_left(peer: int) -> void:
	if not m.world.sim.keeps(peer):
		for pid: int in burning:
			if int(burning[pid].by) == peer: burning[pid].by = 0
	for p: Prop in m.world.props.props.values():
		if p.last_toucher == peer and not PropState.fixture(p.def_id).is_empty(): p.last_toucher = 0

# --- the step ---------------------------------------------------------------------------------------------------

## Every SLOW seconds (PropMatter): burn, gather the heat sources and the props that can react, and queue the work.
## What the sources do to their surroundings is done by `work`, a few hundred microseconds per physics step, so a
## world full of candles never makes one long step. `tick` does all of it at once (tests, tools).
func begin(dt: float) -> void:
	var props: Dictionary = m.world.props.props
	_burn(props, dt)
	_queue.clear(); _qi = 0
	_seen.clear()
	var cells := _block_fire()
	var sources := _sources(props)
	if sources.is_empty() and cells.is_empty(): return
	var targets: Array[Prop] = []
	for q: Prop in props.values():
		if is_instance_valid(q) and PropState.reactive(q.def_id, q.mat): targets.append(q)
	_bucket(targets)
	for s: Dictionary in sources: _queue.append(s)
	for c: Vector3i in cells.keys(): _queue.append(c)

## True while queued work is left.
func busy() -> bool: return _qi < _queue.size()

## Do queued work for about `budget_us` microseconds (at least one job).
func work(budget_us: int) -> void:
	var t0 := Time.get_ticks_usec()
	while _qi < _queue.size():
		var job: Variant = _queue[_qi]
		_qi += 1
		if job is Dictionary: _source_job(job)
		else: _cell_job(job)
		if Time.get_ticks_usec() - t0 >= budget_us: break
	if _qi >= _queue.size(): _queue.clear(); _qi = 0

## Everything at once.
func tick(dt: float) -> void:
	begin(dt)
	while busy(): work(1 << 30)

func _source_job(s: Dictionary) -> void:
	if not is_instance_valid(s.p): return
	_act(s)
	if s.ignite: _light_blocks(s)

func _bucket(targets: Array[Prop]) -> void:
	_grid.clear()
	_grid_r = 0.0
	for q: Prop in targets:
		var k := _key(q.global_position)
		var a: Array = _grid.get(k, [])
		a.append(q)
		_grid[k] = a
		_grid_r = maxf(_grid_r, q.radius())

func _key(pos: Vector3) -> Vector3i:
	return Vector3i((pos / GRID).floor())

## Targets whose centre is within `reach` of `pos` (a superset: the exact tests follow).
func _near(pos: Vector3, reach: float) -> Array[Prop]:
	var out: Array[Prop] = []
	var r := reach + _grid_r
	var lo := _key(pos - Vector3.ONE * r)
	var hi := _key(pos + Vector3.ONE * r)
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				var a: Array = _grid.get(Vector3i(x, y, z), [])
				for o: Variant in a:
					if is_instance_valid(o): out.append(o)
	return out

func _burn(props: Dictionary, dt: float) -> void:
	for pid: int in burning.keys():
		var p: Prop = props.get(pid)
		var b: Dictionary = burning.get(pid, {})
		if p == null or not is_instance_valid(p) or b.is_empty(): burning.erase(pid); continue
		if m.world.voxels.is_fluid(Vector3i(p.global_position.floor())): m.douse(p); continue
		b.fuel = float(b.fuel) - dt
		var by: int = b.by
		if Materials.fuel[p.mat] == Materials.FUSE:
			if float(b.fuel) <= 0.0:
				extinguish(p)
				m.world.props.damage(p, p.max_health * 4.0 + 100.0, by)
			continue
		m.world.props.damage(p, DAMAGE_PER_SECOND * dt, by)
		if not props.has(pid) or not is_instance_valid(p): burning.erase(pid); continue
		if float(b.fuel) <= 0.0:
			var pos := p.global_position
			extinguish(p)
			m._fx("burnout", pos, p.size.length(), p.mat)
			if p.breakable and Materials.flam[p.mat] >= 2: m.world.props.remove(pid)   # wood, cloth and plants are consumed; plastic and food only char

## Heat and flame sources: {p, pos, r, by, origin, ignite, burner, nearest}.
func _sources(props: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for pid: int in burning:
		var p: Prop = props.get(pid)
		if p == null: continue
		var b: Dictionary = burning[pid]
		out.append({"p": p, "pos": p.global_position, "r": p.radius() + 0.5, "by": b.by, "origin": b.origin, "ignite": true, "burner": false,
			"nearest": NEAREST})
	for pid: int in fixtures:
		var p: Prop = props.get(pid)
		if p == null: continue
		var f: Dictionary = PropState.fixture(p.def_id)
		if f.is_empty() or f.heat <= 0.0 or not m.is_lit(p): continue
		var cell := Vector3i(p.global_position.floor())
		var pos := p.global_position
		if f.kind != "burner": pos = p.to_global(f.at[0] * p.size)
		out.append({"p": p, "pos": pos, "r": f.heat, "by": p.last_toucher, "origin": cell, "ignite": f.ignite, "burner": f.kind == "burner",
			"nearest": 99})
	return out

func _act(s: Dictionary) -> void:
	var src: Prop = s.p
	if not is_instance_valid(src): return
	var hits: Array = []
	var flame: bool = not s.burner and int(s.nearest) > NEAREST
	var reach := maxf(float(s.r), src.radius() * 2.0 + 0.15)
	if s.burner: reach = src.radius() + 0.7
	var pos: Vector3 = s.pos
	for q: Prop in _near(pos, reach):
		if q == src or not is_instance_valid(q): continue
		var gap := _burner_gap(src, q) if s.burner else _gap(q, pos)
		if gap <= float(s.r): hits.append([gap, q, 1.0])
		elif flame and _gap(q, src.global_position) - src.radius() <= 0.12: hits.append([gap, q, TOUCH])   # rests against the candle
	if hits.size() > int(s.nearest):
		hits.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		hits.resize(int(s.nearest))
	for h: Array in hits:
		var q: Prop = h[1]
		var by: int = s.by
		if not _may(q, by, Vector3i(q.global_position.floor()), s.origin): continue   # the same rule, level and rights as a hand with a lighter
		if not PropState.next(q.def_id, "heat").is_empty(): m.event(q, "heat", by)
		var flam := Materials.flam[q.mat]
		if flam > 0 and s.ignite and not burning.has(q.pid):
			var above := 2.0 if q.global_position.y > float(s.pos.y) + 0.2 else (0.5 if q.global_position.y < float(s.pos.y) - 0.2 else 1.0)
			if rng.randf() < BASE_CHANCE * flam * above * float(h[2]): ignite(q, by, s.origin)

## Distance from `pos` to the nearest point of the prop's box (0 inside).
func _gap(q: Prop, pos: Vector3) -> float:
	var local := q.to_local(pos)
	var half := q.size * 0.5
	return (local - local.clamp(-half, half)).length()

## Zone above a stove: footprint of the stove and 0.55 m over its top, as the distance outside it (0 inside).
func _burner_gap(stove: Prop, q: Prop) -> float:
	var local := stove.to_local(q.global_position)
	var half := stove.size * 0.5
	var above := local.y - half.y
	if absf(local.x) > half.x + 0.05 or absf(local.z) > half.z + 0.05 or above < -0.25 or above > 0.55: return 99.0
	return 0.0

## True when a burning prop, lit fixture or burning block is within r of pos.
func heat_at(pos: Vector3, r: float) -> bool:
	var props: Dictionary = m.world.props.props
	for pid: int in burning:
		var p: Prop = props.get(pid)
		if p != null and _gap(p, pos) <= r: return true
	for p: Prop in props.values():
		var f: Dictionary = PropState.fixture(p.def_id)
		if f.is_empty() or f.heat <= 0.0 or not m.is_lit(p): continue
		if f.kind == "burner":
			var local := p.to_local(pos)
			var half := p.size * 0.5
			if absf(local.x) <= half.x + r and absf(local.z) <= half.z + r and local.y > -half.y and local.y < half.y + 0.55 + r: return true
		elif pos.distance_to(p.to_global(f.at[0] * p.size)) <= f.heat + r: return true
	var c := Vector3i(pos.floor())
	for dx in range(-1, 2): for dy in range(-1, 2): for dz in range(-1, 2):
		if m.world.sim.is_burning(c + Vector3i(dx, dy, dz)): return true
	return false

# --- blocks -------------------------------------------------------------------------------------------------------

## The simulation's burning cells as {cell: [fuel, instigator, origin, ...]}.
func _block_fire() -> Dictionary:
	return m.world.sim.fire.cells

## One burning block heats the props touching it and may light them, for the instigator who lit the block.
func _cell_job(c: Vector3i) -> void:
	var info: Array = _block_fire().get(c, [])
	if info.is_empty(): return
	var centre := Vector3(c) + Vector3.ONE * 0.5
	for q: Prop in _near(centre, 0.9):
		if _seen.has(q.pid) or not _touches(q, centre): continue
		_seen[q.pid] = true
		_block_heat(q, c, int(info[1]), info[2])

func _touches(q: Prop, centre: Vector3) -> bool:
	var d := (q.global_position - centre).abs()
	return d.x <= _half(q).x + 0.8 and d.y <= _half(q).y + 0.8 and d.z <= _half(q).z + 0.8

func _half(q: Prop) -> Vector3:
	var e := q.size * 0.5
	var b := q.global_transform.basis
	return Vector3(absf(b.x.x) * e.x + absf(b.y.x) * e.y + absf(b.z.x) * e.z, absf(b.x.y) * e.x + absf(b.y.y) * e.y + absf(b.z.y) * e.z,
		absf(b.x.z) * e.x + absf(b.y.z) * e.y + absf(b.z.z) * e.z).min(Vector3.ONE * 2.5)

func _block_heat(q: Prop, cell: Vector3i, by: int, origin: Vector3i, boost := 1.0) -> void:
	if not _may(q, by, Vector3i(q.global_position.floor()), origin): return
	if not PropState.next(q.def_id, "heat").is_empty(): m.event(q, "heat", by)
	var flam := Materials.flam[q.mat]
	if flam > 0 and not burning.has(q.pid):
		var above := 2.0 if q.global_position.y > float(cell.y) + 1.2 else (0.5 if q.global_position.y < float(cell.y) - 0.2 else 1.0)
		if rng.randf() < BASE_CHANCE * flam * above * boost: ignite(q, by, origin)

## A flame or burning prop lights the flammable blocks touching it and warms the ice and snow it rests on (the heat of
## a flame reaches a little farther into a solid block than into the air).
func _light_blocks(s: Dictionary) -> void:
	var pos: Vector3 = s.pos
	var reach: float = minf(float(s.r), 1.5)
	var warm := minf(reach + MELT_REACH, 1.5)
	var lo := Vector3i((pos - Vector3.ONE * warm).floor()); var hi := Vector3i((pos + Vector3.ONE * warm).floor())
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				var c := Vector3i(x, y, z)
				var id := m.world.voxels.get_block(c)
				if id == 0: continue
				var mat := BlockTable.mat[id]
				var box := AABB(Vector3(c), Vector3.ONE)
				if Materials.melts[mat] == Materials.water:
					if pos.clamp(box.position, box.end).distance_to(pos) <= warm: m.world.sim.ice.heat(c, int(s.by), s.origin)
					continue
				var flam := Materials.flam[mat]
				if flam == 0 or box.get_center().distance_to(pos) - 0.5 > reach: continue
				var above := 2.0 if float(c.y) > pos.y else 1.0
				if rng.randf() < BASE_CHANCE * flam * above: m.world.sim.fire.ignite(c, int(s.by), s.origin)
