class_name HeistRules
extends RefCounted
## Team V5, Heist Night: the sealing rule. When the build time ends the server asks how long the cheapest way from the gate to the core would take for
## the attackers, walking through open cells and digging through blocks (hardness x 0.08 x the mode's dig scale seconds each, bedrock and cores are walls).
## The estimate ignores gravity and doors that gadgets open or close, so it is optimistic for the attackers, never unfair to the defenders. A vault that needs
## more than `LIMIT` of the attack time is opened: the blocks on that cheapest way are removed (the inspector's breach). Props never count: they can be moved.
const LIMIT := 0.4
const STEP_SECONDS := 0.2        ## walking one block
const AIM_SECONDS := 0.35        ## per block dug: turning and aiming

## {cost: seconds, path: Array[Vector3i], blocks: solid blocks on the path, found: bool}. Runs the whole job at once (tests and scripts); the mode uses Job in slices.
static func assess(world: World, team: int, dig_scale: float) -> Dictionary:
	var job := Job.new(world, team, dig_scale)
	while not job.step(1.0e9): pass
	return job.result

## The inspector's search in slices: step(budget_ms) works for about that long and returns true when the result is ready, so a 30 x 22 x 30 vault does not stall a server tick.
class Job extends RefCounted:
	var world: World
	var team: int
	var dig_scale: float
	var result := {}
	var _lo: Vector3i
	var _dims: Vector3i
	var _astar := AStar3D.new()
	var _weight := {}
	var _y := 0
	var _stage := 0          ## 0 points, 1 links, 2 search

	func _init(w: World, t: int, d: float) -> void:
		world = w; team = t; dig_scale = d
		_lo = HeistLayout.interior_min(t)
		_dims = HeistLayout.interior_max(t) - _lo + Vector3i.ONE

	func step(budget_ms: float) -> bool:
		var t0 := Time.get_ticks_usec()
		while _stage < 2 and float(Time.get_ticks_usec() - t0) < budget_ms * 1000.0:
			if _stage == 0: _points(_y)
			else: _links(_y)
			_y += 1
			if _y >= _dims.y: _y = 0; _stage += 1
		if _stage < 2: return false
		_search()
		return true

	func _points(y: int) -> void:
		for z in _dims.z:
			for x in _dims.x:
				var c := _lo + Vector3i(x, y, z)
				var id := world.voxels.get_block(c)
				var w := 1.0
				if BlockTable.solid[id] == 1:
					if BlockTable.protected_[id] == 1: continue
					w = (maxf(Materials.block_hardness(id), 1.0) * Dig.SECONDS_PER_HARDNESS * dig_scale + AIM_SECONDS) / STEP_SECONDS
				var i := HeistRules._index(_dims, x, y, z)
				_astar.add_point(i, Vector3(c), w)
				_weight[i] = w

	func _links(y: int) -> void:
		for z in _dims.z:
			for x in _dims.x:
				var a := HeistRules._index(_dims, x, y, z)
				if not _weight.has(a): continue
				if x + 1 < _dims.x and _weight.has(a + 1): _astar.connect_points(a, a + 1)
				if z + 1 < _dims.z and _weight.has(a + _dims.x): _astar.connect_points(a, a + _dims.x)
				if y + 1 < _dims.y and _weight.has(a + _dims.x * _dims.z): _astar.connect_points(a, a + _dims.x * _dims.z)

	func _search() -> void:
		var s := HeistLayout.start_cell(team) - _lo
		var g := HeistLayout.goal_cell(team) - _lo
		var si := HeistRules._index(_dims, s.x, s.y, s.z)
		var gi := HeistRules._index(_dims, g.x, g.y, g.z)
		if not _weight.has(si) or not _weight.has(gi):
			result = {"cost": INF, "path": [], "blocks": 0, "found": false}; return
		var ids := _astar.get_id_path(si, gi)
		var cost := 0.0
		var blocks := 0
		var path: Array[Vector3i] = []
		for k in ids.size():
			var c := Vector3i(_astar.get_point_position(ids[k]))
			path.append(c)
			if k == 0: continue
			cost += float(_weight[ids[k]]) * STEP_SECONDS
			if BlockTable.solid[world.voxels.get_block(c)] == 1: blocks += 1
		result = {"cost": cost if not ids.is_empty() else INF, "path": path, "blocks": blocks, "found": not ids.is_empty()}

static func _index(dims: Vector3i, x: int, y: int, z: int) -> int: return (y * dims.z + z) * dims.x + x

## Checks the vault and opens a breach when it is too tight. Returns {cost, limit, breached, removed} (cost before the breach).
static func enforce(world: World, team: int, attack_seconds: float, dig_scale: float) -> Dictionary:
	return breach(world, assess(world, team, dig_scale), attack_seconds)

## The second half of enforce, for a result that came from a Job.
static func breach(world: World, r: Dictionary, attack_seconds: float) -> Dictionary:
	var limit := attack_seconds * LIMIT
	var out := {"cost": r.cost, "limit": limit, "breached": false, "removed": 0}
	if float(r.cost) <= limit: return out
	for c: Vector3i in r.path:
		if BlockTable.solid[world.voxels.get_block(c)] == 1 and world.voxels.set_block(c, 0): out.removed += 1
	out.breached = true
	return out
