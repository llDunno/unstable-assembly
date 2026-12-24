class_name SimFire
extends RefCounted
## Fire. A burning cell is a flammable block with fuel = its material's fuel in seconds. Twice a second each burning
## cell tries to light its flammable neighbours with chance 0.06 x flam (above x2, below x0.5); a neighbour that touches
## water never lights. At fuel 0 the block becomes air (30% of wood: loose charcoal). Water beside it, a loose block on
## top or a removed block puts a fire out. Props near a flame are handed to PropMatter, players next to one burn for
## 3 s at 5 HP per second until they crouch or wade. Fire is an overlay: only burn-out writes a block. Caps: 192 burning
## cells in total, shared between the active instigators; every ignition obeys the instigator's rights, the host rule
## and its rate budget. Burning cells are sent to clients as ignite and out lists (CellSim.FIRE).

const DIRS: Array[Vector3i] = [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.BACK, Vector3i.FORWARD]
const CYCLE := 0.5                 ## seconds between two looks at the same burning cell
const SPREAD := 0.06               ## chance per cycle and flam point to light a neighbour
const FUSE_SECONDS := 0.8          ## flames on TNT before the block goes (VoxelWorld lights the fuse then)
const CHARCOAL_CHANCE := 0.3
const OUT_BURNT := 0
const OUT_WATER := 1
const OUT_SMOTHER := 2
const OUT_GONE := 3
const BURN_SECONDS := 3.0
const BURN_DAMAGE := 5
const ACTIVE_SECONDS := 20.0
const IMMUNE_SECONDS := 1.5       ## after crouching or wading a player does not catch fire again at once
const SEND_EVERY := 0.5
const MAX_SEND := 900              ## cells in one FIRE message

var sim: CellSim
var cells := {}                    ## Vector3i -> [fuel, instigator, origin, last time looked at]
var by_count := {}                 ## instigator -> burning cells
var _immune := {}                  ## peer -> time until which they cannot catch fire
var _seen := {}                    ## instigator -> time of the last ignition they asked for
var burning := {}                  ## peer -> [seconds left, damage clock, instigator]

var _order: Array[Vector3i] = []
var _cursor := 0
var _on := PackedInt32Array()      ## x, y, z, 0 per cell that caught fire since the last send
var _off := PackedInt32Array()     ## x, y, z, OUT_* per cell that went out
var _send_t := 0.0
var _charcoal := 0
var _flam := PackedByteArray()       ## block id -> flam of its material
var _loose := PackedByteArray()      ## block id -> 1 for blocks that fall
var _nb := PackedInt32Array()        ## scratch: the six neighbours of the cell being looked at
var _contact := 0                    ## ticks since players were last checked for contact

func _init(s: CellSim) -> void:
	sim = s
	_charcoal = Registry.block_id("charcoal")
	_flam.resize(BlockTable.MAX_IDS); _loose.resize(BlockTable.MAX_IDS); _nb.resize(6)
	for id in range(1, BlockTable.count):
		_flam[id] = Materials.flam[BlockTable.mat[id]]
		_loose[id] = 1 if Materials.loose[BlockTable.mat[id]] == Materials.LOOSE_FALLS else 0

func _v() -> VoxelWorld: return sim.world.voxels

## True when the block id burns at all.
static func flammable(id: int) -> bool:
	return id != 0 and Materials.flam[BlockTable.mat[id]] > 0

func fuel_of(id: int) -> float:
	var f: float = Materials.fuel[BlockTable.mat[id]]
	return FUSE_SECONDS if f == Materials.FUSE else f

## Is there water (a cell of it) touching the six faces of `cell`?
func wet(cell: Vector3i) -> bool:
	var v := _v()
	for d in DIRS: if v.is_fluid(cell + d): return true
	return false

# --- starting and stopping -------------------------------------------------------------------------

## Light the block at `cell` for `by`; `origin` is where this fire started (the contained radius is measured from it).
func ignite(cell: Vector3i, by: int, origin: Vector3i) -> bool:
	if cells.has(cell) or sim.level("fire") == "off": return false
	var v := _v()
	var id := v.get_block(cell)
	if not flammable(id) or wet(cell): return false
	if not sim.may("fire", by, cell, origin): return false
	by = sim.instigator(by)
	if _share_full(by): return false
	if cells.size() >= CellSim.FIRE_CAP or not sim.spend(by): return false
	cells[cell] = [fuel_of(id), by, origin, sim.now]
	by_count[by] = by_count.get(by, 0) + 1
	_order.append(cell)
	_on.append(cell.x); _on.append(cell.y); _on.append(cell.z); _on.append(0)
	return true

## The cap is split between everyone who started a fire in the last 20 s: nobody may hold more than their share, so
## one arsonist cannot use up the fire for the others. Asking for a cell counts as being active, even when refused.
func _share_full(by: int) -> bool:
	_seen[by] = sim.now
	for k: int in _seen.keys(): if sim.now - float(_seen[k]) > ACTIVE_SECONDS: _seen.erase(k)
	return by_count.get(by, 0) >= maxi(CellSim.FIRE_CAP / _seen.size(), 8)

## Put the fire at `cell` out. `kind` is an OUT_* value (steam for water, a puff for the rest).
func douse(cell: Vector3i, kind := OUT_WATER) -> void:
	var e: Array = cells.get(cell, [])
	if e.is_empty(): return
	cells.erase(cell)
	var n: int = by_count.get(e[1], 1) - 1
	if n <= 0: by_count.erase(e[1])
	else: by_count[e[1]] = n
	_off.append(cell.x); _off.append(cell.y); _off.append(cell.z); _off.append(kind)

## Everything within `radius` metres of `center`: cells, props and players.
func douse_area(center: Vector3, radius: float, kind := OUT_WATER) -> int:
	var n := 0
	var r := ceili(radius)
	var c := Vector3i(center.floor())
	for x in range(-r, r + 1):
		for y in range(-r, r + 1):
			for z in range(-r, r + 1):
				var cell := c + Vector3i(x, y, z)
				if cells.has(cell) and (Vector3(cell) + Vector3.ONE * 0.5).distance_to(center) <= radius + 0.5:
					douse(cell, kind); n += 1
	for peer: int in burning.keys():
		var p: PlayerInfo = Game.players.get(peer)
		if p != null and (p.position + Vector3.UP).distance_to(center) <= radius + 1.0: stop_burning(peer)
	if sim.world.matter != null:
		for prop: Prop in sim.world.props.props.values():
			if is_instance_valid(prop) and prop.global_position.distance_to(center) <= radius + prop.radius():
				sim.world.matter.douse(prop, 30.0)
	return n

func extinguish_all() -> void:
	for c: Vector3i in cells.keys(): douse(c, OUT_GONE)
	for peer: int in burning.keys(): stop_burning(peer)

## A block changed: a burning block that was removed or replaced stops burning, a loose block placed on top smothers
## the fire under it, water beside a fire puts it out.
func on_changed(cell: Vector3i, old: int, id: int, _by: int) -> void:
	if cells.has(cell) and (id == 0 or id != old or not flammable(id)): douse(cell, OUT_GONE)
	if BlockTable.fluid[id] == 1 and not cells.is_empty():
		for d in DIRS:
			if cells.has(cell + d): douse(cell + d, OUT_WATER)

# --- stepping ------------------------------------------------------------------------------------------

func tick() -> void:
	_players()
	if not cells.is_empty():
		var quota := maxi(8, ceili(cells.size() / 5.0))
		var done := 0
		var wrapped := false
		while done < quota and not sim.over_budget():
			if _cursor >= _order.size():
				if wrapped: break
				wrapped = true
				_order.assign(cells.keys())
				_cursor = 0
				if _order.is_empty(): break
			var c := _order[_cursor]
			_cursor += 1
			if not cells.has(c): continue
			done += 1
			_step(c)
	_send_t += CellSim.TICK
	if _send_t >= SEND_EVERY: _flush()

func _step(c: Vector3i) -> void:
	var e: Array = cells[c]
	var dt: float = sim.now - e[3]
	if dt <= 0.0: return
	e[3] = sim.now
	if not sim.world.factory.runs_here(c): return   # nothing burns, spreads or burns out where nobody is near (docs/FACTORY.md addendum)
	var v := _v()
	if _flam[v.get_block(c)] == 0: douse(c, OUT_GONE); return
	var water_near := false
	var fuel_near := false
	var fluid := BlockTable.fluid
	for i in 6:
		var n := c + DIRS[i]
		var nid := v.get_block(n)
		_nb[i] = nid
		if nid != 0 and Materials.melts[BlockTable.mat[nid]] == Materials.water: sim.ice.heat(n, e[1], e[2])
		if fluid[nid] == 1:
			water_near = true
			sim.water.evaporate(n)
		elif i == 2 and nid != 0 and _loose[nid] == 1 and BlockTable.solid[nid] == 1:
			douse(c, OUT_SMOTHER); return
		elif _flam[nid] != 0: fuel_near = true
	if water_near: douse(c, OUT_WATER); return
	if sim.level("fire") == "off": douse(c, OUT_GONE); return
	e[0] -= dt
	if e[0] <= 0.0: _burn_out(c, v.get_block(c), e); return
	if not fuel_near: return
	var p0 := SPREAD * dt / CYCLE
	for i in 6:
		var f: int = _flam[_nb[i]]
		if f == 0: continue
		var n := c + DIRS[i]
		if cells.has(n): continue
		var chance := p0 * f * (2.0 if i == 2 else (0.5 if i == 3 else 1.0))
		if sim.rng.randf() < chance: ignite(n, e[1], e[2])

func _burn_out(c: Vector3i, id: int, e: Array) -> void:
	var by: int = e[1]
	douse(c, OUT_BURNT)
	var new_id := 0
	if BlockTable.mat[id] == Materials.wood and sim.rng.randf() < CHARCOAL_CHANCE: new_id = _charcoal
	if not sim.can_break(by, c): return
	_v().set_block(c, new_id, by)

## Props next to a few of the burning cells catch fire (PropMatter decides whether they burn).
# --- players ---------------------------------------------------------------------------------------------

func _players() -> void:
	for peer: int in burning.keys():
		var b: Array = burning[peer]
		var p: PlayerInfo = Game.players.get(peer)
		if p == null or not p.alive: stop_burning(peer); continue
		b[0] -= CellSim.TICK; b[1] += CellSim.TICK
		var sp := sim.world.players.server_player(peer)
		if (sp != null and sp.crouch) or _v().is_fluid(Vector3i((p.position + Vector3.UP * 0.9).floor())):
			stop_burning(peer); _immune[peer] = sim.now + IMMUNE_SECONDS; continue
		if b[1] >= 1.0:
			b[1] -= 1.0
			sim.world.combat.damage(p, BURN_DAMAGE, Game.players.get(sim.instigator(b[2])), "fire")
		if b[0] <= 0.0: stop_burning(peer)
	if cells.is_empty(): return
	_contact += 1
	if _contact < 3: return
	_contact = 0
	for p: PlayerInfo in Game.players.values():
		if not p.alive or not p.ready or sim.now < float(_immune.get(p.id, 0.0)) or not touches(p.position): continue
		var peer := p.id
		if burning.has(peer): burning[peer][0] = BURN_SECONDS
		else: start_burning(peer, _nearest_by(p.position))

## True when a burning cell is within 0.25 m of a body standing at `feet`.
func touches(feet: Vector3) -> bool:
	var lo := Vector3i((feet + Vector3(-0.6, 0.1, -0.6)).floor())
	var hi := Vector3i((feet + Vector3(0.6, 1.6, 0.6)).floor())
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				if cells.has(Vector3i(x, y, z)): return true
	return false

func _nearest_by(pos: Vector3) -> int:
	var best := 0
	var bd := 1e9
	for c: Vector3i in cells:
		var d := (Vector3(c) + Vector3.ONE * 0.5).distance_squared_to(pos + Vector3.UP)
		if d < bd: bd = d; best = cells[c][1]
	return best

## Server: a player catches fire for `by` (when the mode lets that player be hurt by them).
func start_burning(peer: int, by: int) -> bool:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not p.alive or sim.level("fire") == "off": return false
	var att: PlayerInfo = Game.players.get(sim.instigator(by))
	if not sim.world.mode.can_damage(att, p): return false
	if _v().is_fluid(Vector3i((p.position + Vector3.UP * 0.9).floor())): return false
	if burning.has(peer): burning[peer][0] = BURN_SECONDS; return true
	burning[peer] = [BURN_SECONDS, 0.0, by]
	Net.broadcast(CellSim.BURN, [peer, true], Proto.CH_CTRL)
	return true

func stop_burning(peer: int) -> void:
	if burning.erase(peer): Net.broadcast(CellSim.BURN, [peer, false], Proto.CH_CTRL)

func player_gone(peer: int) -> void:
	burning.erase(peer); _immune.erase(peer)

# --- network -----------------------------------------------------------------------------------------

func _flush() -> void:
	_send_t = 0.0
	if _on.is_empty() and _off.is_empty(): return
	var on := _on; var off := _off
	_on = PackedInt32Array(); _off = PackedInt32Array()
	for i in range(0, maxi(on.size(), off.size()), MAX_SEND * 4):
		Net.broadcast(CellSim.FIRE, [on.slice(i, i + MAX_SEND * 4), off.slice(i, i + MAX_SEND * 4)], Proto.CH_WORLD)

## Streamed worlds: the column `key` leaves memory, its fire goes out.
func region_gone(key: int) -> void:
	var v := _v()
	for c: Vector3i in cells.keys():
		if v.region_key(c) == key: douse(c, OUT_GONE)

## A late joiner gets every burning cell at once, then the burning players.
func sync_to(peer: int) -> void:
	var on := PackedInt32Array()
	for c: Vector3i in cells:
		on.append(c.x); on.append(c.y); on.append(c.z); on.append(0)
		if on.size() >= MAX_SEND * 4:
			Net.send(peer, CellSim.FIRE, [on, PackedInt32Array()], Proto.CH_WORLD); on = PackedInt32Array()
	if not on.is_empty(): Net.send(peer, CellSim.FIRE, [on, PackedInt32Array()], Proto.CH_WORLD)
	for who: int in burning: Net.send(peer, CellSim.BURN, [who, true], Proto.CH_CTRL)
