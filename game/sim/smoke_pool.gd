class_name SmokePool
extends RefCounted
## Smoke that rises, pools under ceilings and leaves through holes (docs/DEPTH.md item 222). Client side and cosmetic: a small cell
## model fed with the burning cells the client knows. Each step a few burning cells put smoke into the cell just under the ceiling
## above them (found by looking up the column; a fire under open sky puts nothing in: its plume is the particles of FireView). Smoke
## in a cell with free air above rises a cell per step, smoke under a ceiling or under a thick layer spreads sideways and thickens
## downward when it is full, smoke that rises where no ceiling is left is gone: that is how it leaves by a door, a window or a hole.
## `cells` maps Vector3i to a density 0..1; `SmokeView` draws it. Nothing here touches the network or the world.
const MAX_CELLS := 420
const MAX_RISE := 24
const SOURCES_PER_STEP := 14
const INJECT := 0.5
const DECAY := 0.985
const MIN_DENSITY := 0.006
const FULL := 0.55            ## a cell with more smoke than this thickens the layer downward
const STAY := 0.55            ## share of a pooled cell's smoke that stays when it spreads
const THICK := 0.5            ## a cell with this much smoke over it holds the smoke below it back from rising

var cells := {}               ## Vector3i -> density
var _v: VoxelWorld
var _rng := RandomNumberGenerator.new()

func _init() -> void:
	_rng.seed = 222

func clear() -> void: cells.clear()

## True when the cell stops smoke (a solid block).
func _solid(c: Vector3i) -> bool: return _v.is_solid(c)

## The air cell just under the first solid block above `from` (within MAX_RISE), or (-1, -1, -1) under open sky.
func under_ceiling(from: Vector3i) -> Vector3i:
	var c := from + Vector3i.UP
	if _solid(c): return from
	for i in MAX_RISE:
		var n := c + Vector3i.UP
		if _solid(n): return c
		c = n
	return Vector3i(-1, -1, -1)

## One step (4 per second): `sources` are the burning cells to take smoke from.
func step(sources: Array, voxels: VoxelWorld) -> void:
	_v = voxels
	var n := 0
	for s: Vector3i in sources:
		if n >= SOURCES_PER_STEP: break
		if _rng.randf() > 0.6: continue
		n += 1
		var top := under_ceiling(s)
		if top.y < 0: continue
		cells[top] = minf(1.0, float(cells.get(top, 0.0)) + INJECT)
	var next := {}
	for c: Vector3i in cells:
		var d: float = cells[c] * DECAY
		var up := c + Vector3i.UP
		var stacked := _solid(up) or float(cells.get(up, 0.0)) >= THICK
		if not stacked:
			if under_ceiling(c).y < 0: continue   # nothing above: out through a hole, a door or a window
			_add(next, up, d)
			continue
		var free: Array[Vector3i] = []
		for dir: Vector3i in [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.BACK, Vector3i.FORWARD]:
			if not _solid(c + dir): free.append(c + dir)
		var keep := d if free.is_empty() else d * STAY
		var give := d - keep
		if d > FULL and not _solid(c + Vector3i.DOWN):
			_add(next, c + Vector3i.DOWN, d * 0.3); keep -= d * 0.3   # a full layer thickens downward
		_add(next, c, keep)
		for f in free: _add(next, f, give / free.size())
	cells.clear()
	for c: Vector3i in next:
		if next[c] >= MIN_DENSITY: cells[c] = minf(next[c], 1.0)
	if cells.size() > MAX_CELLS:
		var keys: Array = cells.keys()
		keys.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return cells[a] > cells[b])
		for i in range(MAX_CELLS, keys.size()): cells.erase(keys[i])

static func _add(into: Dictionary, c: Vector3i, d: float) -> void:
	if d > 0.0: into[c] = float(into.get(c, 0.0)) + d

## Total smoke in the model (tests).
func total() -> float:
	var t := 0.0
	for c: Vector3i in cells: t += cells[c]
	return t
