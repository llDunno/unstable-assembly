class_name DebrisCut
extends RefCounted
## One cut: blocks were removed (a group of removed cells that touch), and the solid cells next to the hole (`starts`)
## may have lost their connection to the ground. The search is a depth first flood fill from each start, downwards
## first, so a piece that still stands on the ground is recognised after a column of cells instead of a whole volume.
## It stops as soon as it meets something anchored: the bottom layer of the world, a protected block, a column that is
## not in memory (streamed worlds), a cell already known to be grounded, or more than `cap` cells (too big to bring down: `capped`, and the sim lets the structure creak).
## What is left when the stack runs empty is a floating piece. Pieces only count when something grounded was found
## next to the same hole: a build that floated before the cut keeps floating. `run` works against a deadline, so a cut
## is spread over as many ticks as it needs.

const DIRS: Array[Vector3i] = [Vector3i.UP, Vector3i.RIGHT, Vector3i.LEFT, Vector3i.BACK, Vector3i.FORWARD, Vector3i.DOWN]   ## the last is tried first

var by := 0
var hand := false                 ## every removed cell was a player's own click
var origin := Vector3i.ZERO
var cap := 256
var starts: Array[Vector3i] = []
var pieces: Array = []            ## of PackedInt64Array (packed cells); only set when the cut counts
var assume_cut := false           ## the caller knows the cells were connected before (a piece searched again)
var grounded := false
var capped := false               ## the search gave up at `cap`: a piece that big is too big to bring down, it counts as ground
var done := false
var cells_seen := 0               ## cells visited in total (the load display and the tests read it)
var _next := 0
var _visited := {}
var _stack := PackedInt64Array()
var _big := {}                    ## cells of searches that ran into the cap (their starts are not searched again)
var _claimed := {}                ## cells of floating pieces found so far

static func key(c: Vector3i) -> int: return c.x | (c.z << 21) | (c.y << 42)
static func cell(k: int) -> Vector3i: return Vector3i(k & 0x1fffff, k >> 42, (k >> 21) & 0x1fffff)

## Works until `deadline` (Time.get_ticks_usec) or until the cut is decided. `known` is the shared cache of cells known to
## be grounded. Returns `done`.
func run(v: VoxelWorld, known: Dictionary, deadline: int) -> bool:
	while not done:
		if _stack.is_empty():
			if _next >= starts.size():
				_finish(); break
			var s := starts[_next]; _next += 1
			var k := key(s)
			if BlockTable.solid[v.get_block(s)] == 0: continue
			if known.has(k): grounded = true; continue
			if _claimed.has(k) or _big.has(k): continue
			_visited = {k: true}
			_stack.append(k)
		var anchored := false
		var n := 0
		while not _stack.is_empty() and not anchored and n < 24:
			n += 1
			var c := cell(_stack[_stack.size() - 1]); _stack.resize(_stack.size() - 1)
			cells_seen += 1
			if c.y <= 0 or BlockTable.protected_[v.get_block(c)] == 1: anchored = true; break
			for d in DIRS:
				var nb := c + d
				var nk := key(nb)
				if _visited.has(nk) or not v.in_bounds(nb): continue
				if not v.is_loaded(nb) or known.has(nk): anchored = true; break
				if BlockTable.solid[v.get_block(nb)] == 0: continue
				_visited[nk] = true
				_stack.append(nk)
			if _visited.size() > cap: anchored = true; capped = true
		if anchored:
			grounded = true
			if _visited.size() > cap:
				for k: int in _visited: _big[k] = true
			else:
				for k: int in _visited: known[k] = true
			_stack.clear()
		elif _stack.is_empty():
			var piece := PackedInt64Array(_visited.keys())
			for k: int in piece: _claimed[k] = true
			pieces.append(piece)
		if Time.get_ticks_usec() > deadline and not done: return false
	return done

func _finish() -> void:
	done = true
	if not (grounded or assume_cut): pieces.clear()
