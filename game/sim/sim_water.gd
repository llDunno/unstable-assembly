class_name SimWater
extends RefCounted
## Water. A non-solid block (id "water") written with VoxelWorld.set_block, so it never rebuilds collision. A source
## (poured from a bucket, or any water the map put there once something dug next to it) keeps its cell. Every step a
## water cell moves down if it can; otherwise it copies into empty side cells, up to 6 cells from where it last fell.
## Water on a settled pool spreads over the pool too, so stacked sources make deeper water. Removing a source drains
## the cells it made after 2 s, farthest first. Fire evaporates flowing water it touches. All of it is budgeted
## (48 moves per step), obeys the instigator's rights and rate, and the host rule "water".

const MAX_DIST := 6
const DRAIN_DELAY := 2.0
const SIDES: Array[Vector3i] = [Vector3i.RIGHT, Vector3i.LEFT, Vector3i.BACK, Vector3i.FORWARD]
const ADOPT_FROM: Array[Vector3i] = [Vector3i.UP, Vector3i.RIGHT, Vector3i.LEFT, Vector3i.BACK, Vector3i.FORWARD]   ## where a flow can be fed from

var sim: CellSim
var moves := 0                     ## cells moved or drained in the last step

var _id := 0
var _dist := {}                    ## Vector3i -> steps from the place it last fell (0 for sources)
var _src := {}                     ## Vector3i -> source cell this cell came from
var _fell := {}                    ## Vector3i -> true for cells that fell in from above
var _srcs := {}                    ## source cell -> {by, origin, cells, gone, todo}
var _queue: Array[Vector3i] = []
var _queued := {}
var _drains: Array[Vector3i] = []  ## sources whose cells are draining, in order
var _parked := {}                  ## Vector3i -> true: water cells that wait because nothing runs there; they cost nothing until released
var _park_keys: Array = []         ## snapshot of _parked that the release scan walks through
var _park_i := 0
const PARK_SCAN := 400             ## parked cells looked at per tick to see whether their place runs again

func _init(s: CellSim) -> void:
	sim = s
	_id = Registry.block_id("water")

func _v() -> VoxelWorld: return sim.world.voxels

func cell_count() -> int: return _dist.size()

## True when the water in `cell` has moved on from its source (a flow, a fall), false for a source block, still water and an empty cell.
func flowing(cell: Vector3i) -> bool: return _dist.has(cell) and not is_source(cell)

func is_idle() -> bool: return _queue.is_empty() and _drains.is_empty()

## Water cells waiting for a player to come near (or for the Overnight slot).
func parked_count() -> int: return _parked.size()

## Every source cell (the freezing of cold maps looks at them).
func source_cells() -> Array: return _srcs.keys()

func is_source(cell: Vector3i) -> bool: return _srcs.has(cell) and _src.get(cell) == cell

# --- API -----------------------------------------------------------------------------------------

## Server: a new source in the empty cell `cell` for `by`. False when refused.
func place_source(cell: Vector3i, by: int) -> bool:
	var v := _v()
	if not v.is_loaded(cell) or v.get_block(cell) != 0 or sim.level("water") == "off": return false
	if not sim.may("water", by, cell, cell) or not sim.spend(by): return false
	_register_source(cell, by)
	return v.set_block(cell, _id, by)

## Server: remove the water source or flow cell at `cell`; the cells of a source drain after 2 s. False when it is not water.
func scoop(cell: Vector3i, by: int) -> bool:
	var v := _v()
	if not v.is_fluid(cell) or not sim.may("water", by, cell, cell) or not sim.spend(by): return false
	return v.set_block(cell, 0, by)

## Fire touched the flowing water at `cell`: it turns to steam. Sources stay.
func evaporate(cell: Vector3i) -> void:
	if _dist.has(cell) and not _srcs.has(cell):
		_forget(cell)
		_v().set_block(cell, 0, 0)
		Net.broadcast(CellSim.WATER_FX, [cell, CellSim.WFX_STEAM], Proto.CH_CTRL)

# --- events ------------------------------------------------------------------------------------------

## A block changed: water that appeared without us is a source (a map's pond, a test), water that vanished is forgotten
## (a source drains its cells), and water around a cell that opened up starts to flow.
func on_changed(cell: Vector3i, old: int, id: int, by: int) -> void:
	var v := _v()
	if old == _id and id != _id: _forget(cell); _parked.erase(cell)
	if id == _id:
		if not _dist.has(cell): _register_source(cell, by)
		_enqueue(cell)
		return
	if sim.level("water") == "off": return
	for d in SimFire.DIRS:
		var n := cell + d
		if v.get_block(n) == _id:
			if not _dist.has(n): _register_source(n, by, cell)
			_enqueue(n)

func _register_source(cell: Vector3i, by: int, origin := Vector3i(-1, -1, -1)) -> void:
	_dist[cell] = 0; _src[cell] = cell
	var cells := {cell: true}
	var old: Dictionary = _srcs.get(cell, {})
	if not old.is_empty() and old.gone: cells.merge(old.cells)   # a source poured again where one drained: its cells are fed again
	_srcs[cell] = {"by": by, "origin": cell if origin.x < 0 else origin, "cells": cells, "gone": false, "todo": []}

func _enqueue(cell: Vector3i) -> void:
	_parked.erase(cell)
	if _queued.has(cell): return
	_queued[cell] = true
	_queue.append(cell)

## The cell no longer holds water. If it was a source, its cells drain after 2 s.
func _forget(cell: Vector3i) -> void:
	var s: Vector3i = _src.get(cell, Vector3i(-1, -1, -1))
	if not _dist.has(cell): return
	_dist.erase(cell); _src.erase(cell); _fell.erase(cell)
	var info: Dictionary = _srcs.get(s, {})
	if info.is_empty(): return
	info.cells.erase(cell)
	if s == cell:
		info.gone = true
		info.due = sim.now + DRAIN_DELAY
		_drains.append(s)

## Server: finish every drain at once (a world saved now has no orphaned cells of sources that are gone).
func settle() -> void:
	for s: Vector3i in _drains:
		var info: Dictionary = _srcs.get(s, {})
		if info.is_empty() or not info.gone: continue
		for c: Vector3i in info.cells.keys():
			if _src.get(c) != s or _adopt_elsewhere(c, s): continue
			_dist.erase(c); _src.erase(c); _fell.erase(c)
			_v().set_block(c, 0, info.by)
		_srcs.erase(s)
	_drains.clear()

## Streamed worlds: the column `key` leaves memory. Its water blocks stay as they are; the simulation forgets them.
func region_gone(key: int) -> void:
	var v := _v()
	for c: Vector3i in _dist.keys():
		if v.region_key(c) != key: continue
		var s: Vector3i = _src.get(c, Vector3i(-1, -1, -1))
		var info: Dictionary = _srcs.get(s, {})
		if not info.is_empty(): (info.cells as Dictionary).erase(c)
		_dist.erase(c); _src.erase(c); _fell.erase(c)
	for s: Vector3i in _srcs.keys():
		if v.region_key(s) == key: _srcs.erase(s)
	_drains = _drains.filter(func(s: Vector3i) -> bool: return _srcs.has(s))
	var keep: Array[Vector3i] = []
	for c: Vector3i in _queue:
		if v.region_key(c) == key: _queued.erase(c)
		else: keep.append(c)
	_queue = keep
	for c: Vector3i in _parked.keys():
		if v.region_key(c) == key: _parked.erase(c)

# --- stepping ----------------------------------------------------------------------------------------

func tick() -> void:
	moves = 0
	_drain()
	_release_parked()
	var n := _queue.size()
	while n > 0 and moves < CellSim.WATER_CAP and not sim.over_budget():
		n -= 1
		var c: Vector3i = _queue.pop_front()
		_queued.erase(c)
		if _v().get_block(c) != _id or not _dist.has(c): continue
		_spread(c)

## Parked water is looked at a few cells per tick; the ones whose place runs again go back into the queue.
func _release_parked() -> void:
	if _parked.is_empty(): return
	if _park_i >= _park_keys.size(): _park_keys = _parked.keys(); _park_i = 0
	var end := mini(_park_i + PARK_SCAN, _park_keys.size())
	var fm := sim.world.factory
	while _park_i < end:
		var c: Vector3i = _park_keys[_park_i]
		_park_i += 1
		if _parked.has(c) and fm.runs_here(c): _enqueue(c)

func _spread(c: Vector3i) -> void:
	if sim.level("water") == "off": return
	if not sim.world.factory.runs_here(c): _parked[c] = true; return   # nobody is near and no Overnight permission: the water waits where it is (docs/FACTORY.md addendum), parked so it does not eat the budget of the water that runs
	var v := _v()
	var s: Vector3i = _src[c]
	var info: Dictionary = _srcs.get(s, {})
	if info.is_empty() or info.gone: return
	var below := c + Vector3i.DOWN
	var bid := v.get_block(below)
	if bid == 0 and v.is_loaded(below):
		if not _put(below, 0, true, s, info): _enqueue(c)
		return
	var settled := BlockTable.solid[bid] == 1 or (BlockTable.fluid[bid] == 1 and not _fell.has(below))
	if not settled and not v.in_bounds(below): settled = true
	if not settled: return
	var d: int = _dist[c]
	if d >= MAX_DIST: return
	var again := false
	for dir in SIDES:
		var n := c + dir
		if v.is_loaded(n) and v.get_block(n) == 0:   # nothing flows into a column that is not in memory
			if not _put(n, d + 1, false, s, info): again = true
	if again: _enqueue(c)

## Writes a flow cell. False when it must wait (budget, rate); true when done or when the rules forbid it for good.
func _put(cell: Vector3i, d: int, fell: bool, s: Vector3i, info: Dictionary) -> bool:
	if moves >= CellSim.WATER_CAP: return false
	if not _v().is_loaded(cell): return true
	var by: int = info.by
	if not sim.may("water", by, cell, info.origin): return true
	if not sim.spend(by): return false
	_dist[cell] = d; _src[cell] = s
	if fell: _fell[cell] = true
	info.cells[cell] = true
	moves += 1
	_v().set_block(cell, _id, by)
	return true

func _drain() -> void:
	if _drains.is_empty(): return
	var keep: Array[Vector3i] = []
	for s: Vector3i in _drains:
		var info: Dictionary = _srcs.get(s, {})
		if info.is_empty() or not info.gone: continue
		if sim.now < float(info.due) or moves >= CellSim.WATER_CAP or sim.over_budget(): keep.append(s); continue
		if info.todo.is_empty() and not info.cells.is_empty():
			var list: Array = info.cells.keys()
			list.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return int(_dist.get(a, 0)) > int(_dist.get(b, 0)) or (_dist.get(a, 0) == _dist.get(b, 0) and a.y > b.y))
			info.todo = list
		while not info.todo.is_empty() and moves < CellSim.WATER_CAP and not sim.over_budget():
			var c: Vector3i = info.todo.pop_front()
			if _src.get(c) != s:
				info.cells.erase(c); continue
			moves += 1
			if _adopt_elsewhere(c, s): continue
			_dist.erase(c); _src.erase(c); _fell.erase(c); info.cells.erase(c)
			_v().set_block(c, 0, info.by)
		if info.todo.is_empty() and info.cells.is_empty(): _srcs.erase(s)
		else: keep.append(s)
	_drains = keep

## A cell of a draining source that touches water of a live source joins that source instead of draining.
func _adopt_elsewhere(c: Vector3i, s: Vector3i) -> bool:
	for d in ADOPT_FROM:
		var n := c + d
		var s2: Vector3i = _src.get(n, Vector3i(-1, -1, -1))
		if s2.x < 0 or s2 == s or int(_dist.get(n, 0)) >= MAX_DIST: continue
		var info2: Dictionary = _srcs.get(s2, {})
		if info2.is_empty() or info2.gone: continue
		_src[c] = s2; _dist[c] = int(_dist.get(n, 0)) + 1
		info2.cells[c] = true
		_srcs[s].cells.erase(c)
		_enqueue(c)
		return true
	return false
