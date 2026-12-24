class_name EditLog
extends RefCounted
## Server: I can undo a disaster (docs/DEPTH.md item 275). Every block change of the last half hour is written down with who caused
## it (the player whose hand, blast, fire, water or falling sand it was, 0 for the map) and what caused it: by hand, by the simulation
## or other (blasts, scripts). `/rollback <player|sim> <minutes>` puts the blocks back that this player (or the simulation) changed
## in that time, as long as nobody else changed the cell after them, a few hundred cells per tick so the server keeps running.
## Props are not restored (`/cleanup` and undo exist for them). Member `world.ping.journal`. Memory only: a new map starts a new log.
const KEEP_SECONDS := 1800.0
const MAX_ENTRIES := 60000
const PER_STEP := 300           ## cells put back per physics frame
const DROP := 4000              ## entries dropped at once when the journal is full
const CAUSE_OTHER := 0
const CAUSE_HAND := 1
const CAUSE_SIM := 2
var world: World
var entries: Array = []         ## [time seconds, cell, old, new, by, cause]
var busy := false               ## a rollback is still putting cells back
var _names := {}                ## peer -> last known name (players who left can still be named)
var time_shift := 0.0         ## seconds added to the clock (tests move time with it)

func setup(w: World) -> void:
	world = w
	if not Net.is_server(): return
	world.voxels.block_changed.connect(_on_changed)
	world.voxels.hand_edited.connect(_on_hand)

func _now() -> float: return Time.get_ticks_msec() / 1000.0 + time_shift

func _on_changed(cell: Vector3i, old: int, id: int, by: int) -> void:
	if old == id: return
	var cause := CAUSE_SIM if world.sim != null and world.sim.in_step else CAUSE_OTHER
	entries.append([_now(), cell, old, id, by, cause])
	if by != 0 and not _names.has(by):
		var p: PlayerInfo = Game.players.get(by)
		if p != null: _names[by] = p.name
	if entries.size() > MAX_ENTRIES + DROP: entries = entries.slice(DROP)   # in chunks: popping the front one by one would move the whole array every time

func _on_hand(_peer: int, cell: Vector3i, _old: int, _id: int) -> void:
	if not entries.is_empty() and entries.back()[1] == cell: entries.back()[5] = CAUSE_HAND

## Drops what is older than the keeping time (the interface tick calls it).
func prune() -> void:
	var cut := _now() - KEEP_SECONDS
	var n := 0
	while n < entries.size() and float(entries[n][0]) < cut: n += 1
	if n > 0: entries = entries.slice(n)

## Peer id for a name or id (also for players who left), 0 when unknown.
func peer_of(q: String) -> int:
	if q.is_valid_int(): return int(q)
	var ql := q.to_lower()
	for p: PlayerInfo in Game.players.values(): if p.name.to_lower() == ql: return p.id
	for peer: int in _names: if str(_names[peer]).to_lower() == ql: return peer
	for p: PlayerInfo in Game.players.values(): if p.name.to_lower().begins_with(ql): return p.id
	return 0

func name_of(peer: int) -> String:
	var p: PlayerInfo = Game.players.get(peer)
	return p.name if p != null else str(_names.get(peer, "player %d" % peer))

## What a rollback of `who` ("sim" or a peer id) over the last `minutes` would do: {cells: [[cell, id], ...], blocked: n} where
## `blocked` counts the cells that were changed by somebody else afterwards (they stay as they are). Does not change anything.
func plan(who: Variant, minutes: float) -> Dictionary:
	var since := _now() - minutes * 60.0
	var wanted := {}            # cells that have an entry of mine inside the window (the rest of the journal is not touched)
	for e: Array in entries: if float(e[0]) >= since and _mine(e, who): wanted[e[1]] = true
	var per_cell := {}          # cell -> indices in time order
	for i in entries.size():
		var e: Array = entries[i]
		if wanted.has(e[1]): (per_cell.get_or_add(e[1], []) as Array).append(i)
	var out: Array = []
	var blocked := 0
	for cell: Vector3i in per_cell:
		var idx: Array = per_cell[cell]
		var target := -1
		var j := idx.size() - 1
		while j >= 0:   # the newest run of entries that are mine and inside the window
			var e: Array = entries[idx[j]]
			if not _mine(e, who) or float(e[0]) < since: break
			target = int(e[2]); j -= 1
		if target < 0 and j == idx.size() - 1:
			# the newest change is not mine: if an older one is, somebody built over it
			for k in idx: if _mine(entries[k], who) and float(entries[k][0]) >= since: blocked += 1; break
			continue
		if target < 0: continue
		var last: Array = entries[idx.back()]
		if world.voxels.get_block(cell) != int(last[3]): blocked += 1; continue   # changed without the log noticing
		if target != int(last[3]): out.append([cell, target])
	return {"cells": out, "blocked": blocked}

func _mine(e: Array, who: Variant) -> bool:
	if who is String: return int(e[5]) == CAUSE_SIM
	return int(e[4]) == int(who)

## Puts the blocks back (a few hundred per physics frame). Returns the plan at once; `done` fires when the last cell was written.
signal done(restored: int, skipped: int)
func rollback(who: Variant, minutes: float) -> Dictionary:
	var p := plan(who, minutes)
	if busy: return {"cells": [], "blocked": 0, "busy": true}
	busy = true
	_run(p.cells, int(p.blocked))
	return p

func _run(cells: Array, blocked: int) -> void:
	var tree := world.get_tree()
	await tree.physics_frame   # `done` always arrives later than the call, so callers can await it
	if not is_instance_valid(world) or world.voxels == null: busy = false; return
	var restored := 0
	var skipped := blocked
	var i := 0
	while i < cells.size():
		for k in PER_STEP:
			if i >= cells.size(): break
			var c: Array = cells[i]; i += 1
			var cell: Vector3i = c[0]; var id: int = c[1]
			if id != 0 and BlockTable.solid[id] == 1 and world.players.overlaps_player(AABB(Vector3(cell), Vector3.ONE)): skipped += 1; continue
			if world.voxels.set_block(cell, id, 0): restored += 1
		if i < cells.size():
			await tree.physics_frame
			if not is_instance_valid(world) or world.voxels == null: busy = false; return   # the world was restarted meanwhile
	busy = false
	done.emit(restored, skipped)
