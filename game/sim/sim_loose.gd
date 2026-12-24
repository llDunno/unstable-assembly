class_name SimLoose
extends RefCounted
## Loose blocks (sand, gravel, snow, charcoal): when the cell under one becomes air or water it waits 0.15 s, then the
## server finds the landing cell (the first cell above something solid or above a block already on its way down),
## clears the source and writes the landing cell after sqrt(2h/20) s. Clients animate a cube meanwhile (CellSim.FALL).
## The cell above is checked on the next step, so a column falls bottom-up in exactly two writes per block. A player in
## the landing cell takes 10 x h damage (cap 40) and is lifted on top; a block that lands on fire smothers it.

const DELAY := 0.15
const NEXT := 0.1
const GRAVITY := 20.0
const PLAYER_DAMAGE := 10
const DAMAGE_CAP := 40

var sim: CellSim
var started := 0                 ## falls started in the last step
var _pending := {}               ## cell -> [due time, instigator]
var _flying := []                ## [lands at, from, to, block id, instigator, height]
var _reserved := {}              ## landing cells of blocks on their way down

func _init(s: CellSim) -> void:
	sim = s

func is_idle() -> bool: return _pending.is_empty() and _flying.is_empty()

func flying_count() -> int: return _flying.size()

## Server: land everything that is on its way down and drop what waits to fall, at once, so a world that is saved right now
## has no block in the air and none that is missing. Clients see the blocks arrive in their normal chunk updates.
func settle() -> void:
	var v := sim.world.voxels
	for _pass in 4:
		var list := _flying
		_flying = []
		for f: Array in list: _land(f)
		var cells: Array = _pending.keys()
		_pending.clear()
		cells.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return a.y < b.y)
		for c: Vector3i in cells:
			var id := v.get_block(c)
			if not _is_loose(id): continue
			var land := _landing(c)
			if land == c: continue
			v.set_block(c, 0, 0)
			v.set_block(land, id, 0)
		if _flying.is_empty() and _pending.is_empty(): break
	_reserved.clear()

## A cell changed: a loose block placed with nothing under it falls, and the block above a cell that stopped being
## solid may fall.
func on_changed(cell: Vector3i, old: int, id: int, by: int) -> void:
	if _is_loose(id): _schedule(cell, by, DELAY)
	if BlockTable.solid[id] == 0: _schedule(cell + Vector3i.UP, by, NEXT if _is_loose(old) else DELAY)
	if _is_loose(id) and sim.fire.cells.has(cell + Vector3i.DOWN): sim.fire.douse(cell + Vector3i.DOWN, SimFire.OUT_SMOTHER)

## Streamed worlds: the column `key` leaves memory. Blocks on their way down land now, waiting ones are forgotten.
func region_gone(key: int) -> void:
	var v := sim.world.voxels
	var keep := []
	for f: Array in _flying:
		if v.region_key(f[1]) == key or v.region_key(f[2]) == key: _land(f)
		else: keep.append(f)
	_flying = keep
	for c: Vector3i in _pending.keys():
		if v.region_key(c) == key: _pending.erase(c)

func _is_loose(id: int) -> bool:
	return id != 0 and Materials.loose[BlockTable.mat[id]] == Materials.LOOSE_FALLS

func _schedule(cell: Vector3i, by: int, delay: float) -> void:
	if _pending.has(cell) or not sim.world.voxels.is_loaded(cell): return
	if not _is_loose(sim.world.voxels.get_block(cell)): return
	_pending[cell] = [sim.now + delay, by]

func tick() -> void:
	started = 0
	var v := sim.world.voxels
	# landings first: they free reservations that blocks above are waiting for
	if not _flying.is_empty():
		var keep := []
		for f: Array in _flying:
			if f[0] <= sim.now: _land(f)
			else: keep.append(f)
		_flying = keep
	if _pending.is_empty(): return
	var keys := PackedInt64Array()
	for c: Vector3i in _pending:
		if _pending[c][0] <= sim.now: keys.append((c.y << 32) | (c.x << 16) | c.z)
	if keys.is_empty(): return
	keys.sort()   # lowest first: a column falls bottom-up
	var due: Array[Vector3i] = []
	for k in keys: due.append(Vector3i((k >> 16) & 0xffff, k >> 32, k & 0xffff))
	var level := sim.level("loose")
	for c in due:
		if started >= CellSim.FALL_CAP or sim.over_budget(): return
		var e: Array = _pending[c]
		if not sim.world.factory.runs_here(c): continue   # sand nobody watches stays where it is until somebody comes near
		var id := v.get_block(c)
		if not _is_loose(id) or level == "off":
			_pending.erase(c); continue
		var land := _landing(c)
		if land == c:
			_pending.erase(c); continue
		var by: int = e[1]
		if not sim.may("loose", by, c, c) or not sim.may("loose", by, land, c):
			_pending.erase(c); continue
		if not sim.spend(by, 2.0): continue   # waits for the instigator's budget
		_pending.erase(c)
		_start(c, land, id, by)

## The cell `c` would come to rest in: the lowest cell reachable from it that has something solid (or a reservation)
## under it. `c` itself when it is supported.
func _landing(c: Vector3i) -> Vector3i:
	var v := sim.world.voxels
	var land := c
	while land.y > 0:
		var n := land + Vector3i.DOWN
		if BlockTable.solid[v.get_block(n)] == 1 or _reserved.has(n): break
		land = n
	return land

func _start(c: Vector3i, land: Vector3i, id: int, by: int) -> void:
	if sim.world.factory.catch_block(c, land, id, by): return   # a hopper below swallows it
	var h := c.y - land.y
	var secs := sqrt(2.0 * h / GRAVITY)
	if not sim.world.voxels.set_block(c, 0, by): return
	_reserved[land] = true
	_flying.append([sim.now + secs, c, land, id, by, h])
	started += 1
	Net.broadcast(CellSim.FALL, [c, land, id, secs], Proto.CH_WORLD)

func _land(f: Array) -> void:
	var v := sim.world.voxels
	var to: Vector3i = f[2]
	var by: int = f[4]
	_reserved.erase(to)
	# somebody built where it was going to land: it comes to rest on top of that instead
	while v.in_bounds(to) and BlockTable.solid[v.get_block(to)] == 1: to += Vector3i.UP
	if not v.in_bounds(to): return
	_hurt(to, int(f[5]), by)
	var wet := v.is_fluid(to)
	v.set_block(to, f[3], by)
	if wet: Net.broadcast(CellSim.WATER_FX, [to, CellSim.WFX_SPLASH], Proto.CH_CTRL)

## A player inside the landing cell takes 10 x h damage (cap 40) and ends up on top of the block.
func _hurt(cell: Vector3i, h: int, by: int) -> void:
	var box := AABB(Vector3(cell), Vector3.ONE)
	for p: PlayerInfo in Game.players.values():
		if not p.alive or not p.ready: continue
		var sp := sim.world.players.server_player(p.id)
		var ph := sp.height if sp != null else PlayerManager.HEIGHT
		var feet := AABB(p.position + Vector3(-PlayerManager.RADIUS, 0.0, -PlayerManager.RADIUS), Vector3(PlayerManager.RADIUS * 2.0, ph, PlayerManager.RADIUS * 2.0))
		if not feet.intersects(box): continue
		var att: PlayerInfo = Game.players.get(sim.instigator(by))
		sim.world.combat.damage(p, mini(DAMAGE_CAP, PLAYER_DAMAGE * maxi(h, 1)), att, "falling block")
		var xf := Transform3D(Basis(Vector3.UP, p.yaw), Vector3(p.position.x, float(cell.y) + 1.02, p.position.z))
		sim.world.players.teleport(p, xf)
