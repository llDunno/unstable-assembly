class_name DebrisSim
extends Node
## World member `world.debris`: blocks that lost their connection to the ground fall as rigid bodies (docs/VISION.md
## moonshot 4). Server: every removed solid block is noted; next tick the removed cells that touch are one cut, and a
## bounded depth first search (DebrisCut, spread over ticks by a time budget) looks for pieces that no longer reach the
## ground. A piece waits DELAY seconds (dust and a creak), then its blocks become one or more DebrisBody bodies: pieces
## above the body limit crumble into parts. A body that has come to rest turns back into blocks on the grid (nearest
## axis orientation, in free cells the cutter may edit) or breaks into shards when that is not possible. Host rule
## `debris` (off | contained | on, core/rules.gd): contained ignores the player's own clicks and keeps pieces small.
## Rights are those of the player whose cut it was (`CellSim.can_break`), so a mode's block bounds hold; protected
## blocks, the bottom layer, columns that are not in memory and anything over the search cap count as ground (that last case creaks and counts in stats.too_big).
## Clients draw mirrors of the bodies from SPAWN, SNAP, STATE and GONE (DebrisMsg, ids 520-529).

const BUDGET_US := 1200           ## search time per tick
const DELAY := 0.45               ## from finding a piece to its blocks coming loose
const SNAP_HZ := 20.0
const KILL_Y := -40.0
const REST_TIME := 1.0            ## seconds without motion before a body tries to turn back into blocks
const RUBBLE_UP := 24            ## how far up its column a cell of a wedged piece looks for a free place
const LIFE := 45.0                ## a body still moving after this long is landed or broken
const FORCE_TIME := 3.0          ## at rest this long a body that leans or lies tilted is put on the grid anyway
const BREAK_TIME := 10.0          ## at rest this long and still no place for its blocks: it breaks up
const MAX_CUTS := 48
const IMPACT_SPREAD: Array[Vector3i] = [Vector3i.ZERO, Vector3i.RIGHT, Vector3i.LEFT, Vector3i.BACK, Vector3i.FORWARD]
const MAX_GROUP := 4000           ## removed cells in one cut
const MAX_STARTS := 3000
const MAX_MIRRORS := 96
const SPAWN_BATCH := 6
const LIMITS := {
	"contained": {"search": 1024, "body": 48, "bodies": 12, "cells": 400, "hand": false},
	"on": {"search": 4096, "body": 96, "bodies": 32, "cells": 1600, "hand": true},
}

var world: World
var bodies := {}                  ## id -> DebrisBody (server: real bodies, clients: mirrors)
var stats := {"cuts": 0, "pieces": 0, "spawned": 0, "landed": 0, "broke": 0, "crumbled": 0, "lost": 0, "dropped": 0, "searched": 0, "retries": 0, "too_big": 0, "chunked": 0}
var cells_live := 0               ## server: cells inside bodies
var throttle := 1.0               ## server: the tick watchdog lets the searches run every 1/throttle step
var paused := false              ## server: the watchdog holds new searches and detachments (bodies in the air keep falling)
var cost_us := 0                 ## server: microseconds searches and detachments used since the watchdog last looked
var _thr := 0.0
var search_us := 0                ## server: microseconds the searches used in the last tick

var _clock := 0.0
var _removed := {}                ## cell -> peer, since the last tick
var _hand := {}                   ## cell -> true for a player's own click
var _cuts: Array[DebrisCut] = []
var _known := {}                  ## cells known to be grounded (valid until something is removed)
var _pieces: Array = []           ## [{due, cells, by, tries}] waiting to come loose
var _pending := {}                ## cell -> true for cells of those pieces
var _busy := 0
var _armed := false
var _next_id := 1
var _spawn_out: Array = []
var _snap_acc := 0.0
var _tick := 0
var _mesh_q: Array[DebrisBody] = []
var _fx_tokens := 6.0

func setup(w: World) -> void:
	world = w
	Net.on_client(DebrisMsg.SPAWN, _cl_spawn)
	Net.on_client(DebrisMsg.SNAP, _cl_snap)
	Net.on_client(DebrisMsg.STATE, _cl_state)
	Net.on_client(DebrisMsg.GONE, _cl_gone)
	Net.on_client(DebrisMsg.FX, _cl_fx)
	if Net.is_server():
		w.voxels.block_changed.connect(_on_block)
		w.voxels.hand_edited.connect(_on_hand)
		w.voxels.region_unloading.connect(_on_unloading)

func _exit_tree() -> void:
	if world != null and world.voxels != null and world.voxels.block_changed.is_connected(_on_block):
		world.voxels.block_changed.disconnect(_on_block)

## The host rule level: "off", "contained" or "on".
func level() -> String: return world.sim.level("debris")

## True when nothing is being searched, waiting or falling.
func is_idle() -> bool: return _cuts.is_empty() and _pieces.is_empty() and bodies.is_empty() and _removed.is_empty()

# --- server: noticing cuts -------------------------------------------------------------------------

func _on_block(cell: Vector3i, old: int, id: int, by: int) -> void:
	if BlockTable.solid[old] == 1 and BlockTable.solid[id] == 0:
		_known.clear()
		if _busy == 0 and _armed: _removed[cell] = by

## Server: the removal of `cell` was made for a player (undo, chip, blueprint, AI server): under `contained` it is no cut.
func mark_hand(cell: Vector3i) -> void:
	if _armed and Net.is_server(): _hand[cell] = true

func _on_hand(_peer: int, cell: Vector3i, _old: int, new: int) -> void:
	if new == 0: _hand[cell] = true

## Server: one step of `dt` seconds. The physics frame calls it; tests may call it to run faster than real time.
func step(dt: float) -> void:
	if not _armed:
		_armed = true; _removed.clear(); _hand.clear()
		return
	_clock += dt
	if not world.sim.frozen and not paused: _intake()
	elif not _removed.is_empty() and world.sim.frozen: _removed.clear(); _hand.clear()
	var work := not paused
	if work and throttle < 1.0:
		_thr += throttle
		if _thr < 1.0: work = false
		else: _thr -= 1.0
	if work:
		var t0 := Time.get_ticks_usec()
		_run_cuts()
		_detach_due()
		cost_us += Time.get_ticks_usec() - t0
	_bodies_step(dt)
	_flush_spawns()

## Server: step in 0.1 s slices (the pieces' clock only; bodies move in real time).
func advance(seconds: float) -> void:
	for i in roundi(seconds / 0.1): step(0.1)

func _physics_process(dt: float) -> void:
	if world != null and Net.is_server(): step(dt)

## Groups the removed cells of the last tick that touch, and makes a cut of each group with a hole worth searching.
func _intake() -> void:
	if _removed.is_empty(): return
	var removed := _removed; var hand := _hand
	_removed = {}; _hand = {}
	var lv := level()
	if lv == "off": return
	var lim: Dictionary = LIMITS[lv]
	var v := world.voxels
	var seen := {}
	for c0: Vector3i in removed:
		if seen.has(c0): continue
		var group: Array[Vector3i] = []
		var queue: Array[Vector3i] = [c0]
		seen[c0] = true
		var all_hand := true
		var by := 0
		while not queue.is_empty() and group.size() < MAX_GROUP:
			var c: Vector3i = queue.pop_back()
			group.append(c)
			if not hand.has(c): all_hand = false
			if by == 0: by = int(removed[c])
			for d in DebrisCut.DIRS:
				var n := c + d
				if removed.has(n) and not seen.has(n):
					seen[n] = true; queue.append(n)
		if all_hand and not lim.hand: continue
		var st := {}
		for c in group:
			for d in DebrisCut.DIRS:
				var n := c + d
				if not removed.has(n) and v.is_loaded(n) and BlockTable.solid[v.get_block(n)] == 1: st[n] = true
		if st.is_empty(): continue
		if _cuts.size() >= MAX_CUTS:
			stats.dropped += 1; continue
		var cut := DebrisCut.new()
		cut.by = by; cut.hand = all_hand; cut.origin = c0; cut.cap = lim.search
		var arr: Array = st.keys()
		arr.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return a.y < b.y)
		for s: Vector3i in arr.slice(0, MAX_STARTS): cut.starts.append(s)
		_cuts.append(cut)
		stats.cuts += 1

func _run_cuts() -> void:
	search_us = 0
	if _cuts.is_empty(): return
	var t0 := Time.get_ticks_usec()
	var deadline := t0 + BUDGET_US
	while not _cuts.is_empty():
		var cut := _cuts[0]
		var before := cut.cells_seen
		var done := cut.run(world.voxels, _known, deadline)
		stats.searched += cut.cells_seen - before
		if not done: break
		_cuts.pop_front()
		if cut.capped: _creak_big(cut)
		for p: PackedInt64Array in cut.pieces: _queue_piece(p, cut)
		if Time.get_ticks_usec() > deadline: break
	search_us = Time.get_ticks_usec() - t0

## A cut that found something too big to bring down: the structure groans and drops a little dust, so the player
## knows it was seen and refused (nothing silently stays in the air).
func _creak_big(cut: DebrisCut) -> void:
	stats.too_big += 1
	var at := Vector3(cut.origin) + Vector3.ONE * 0.5
	var m := BlockTable.mat[world.voxels.get_block(cut.starts[0])] if not cut.starts.is_empty() else 0
	Net.broadcast(DebrisMsg.FX, [world.session, DebrisMsg.FX_CREAK, at, m, 1.0], Proto.CH_CTRL)

## A floating piece was found: check the cutter's rights over every cell, then let it creak for DELAY seconds.
func _queue_piece(keys: PackedInt64Array, cut: DebrisCut) -> void:
	var cells: Array[Vector3i] = []
	for k in keys:
		var c := DebrisCut.cell(k)
		if _pending.has(c): return
		cells.append(c)
	if world.sim.level("loose") != "off" and cells.all(func(c: Vector3i) -> bool: return Materials.loose[BlockTable.mat[world.voxels.get_block(c)]] == Materials.LOOSE_FALLS): return   # sand: SimLoose lets it fall
	var rest := {}
	var lim: Dictionary = LIMITS.get(level(), {})
	var room := mini(int(lim.get("cells", 0)), int(lim.get("bodies", 0)) * int(lim.get("body", 0)) / 3)   ## what one piece may hold so that its crumbles fit the body limit
	if room > 0 and cells.size() > room:
		# more than the host's limits take in one go: the lowest part comes loose now, the rest sags down after it
		cells.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return a.y < b.y)
		for c in cells.slice(room): rest[c] = true
		cells = cells.slice(0, room)
		stats.chunked += 1
	if cut.by != 0:
		for c in cells: if not world.sim.can_break(cut.by, c): return
	for c in cells: _pending[c] = true
	_pieces.append({"due": _clock + DELAY, "cells": cells, "by": cut.by, "tries": 0, "rest": rest})
	stats.pieces += 1
	var mid := Vector3.ZERO
	var kinds := {}
	for c in cells:
		mid += Vector3(c) + Vector3.ONE * 0.5
		kinds[BlockTable.mat[world.voxels.get_block(c)]] = true
	mid /= cells.size()
	var m := int(kinds.keys()[0])
	Net.broadcast(DebrisMsg.FX, [world.session, DebrisMsg.FX_CREAK, mid, m, minf(1.0, 0.3 + cells.size() / 60.0)], Proto.CH_CTRL)

# --- server: pieces become bodies ---------------------------------------------------------------------

func _detach_due() -> void:
	var i := 0
	var spawned := 0
	while i < _pieces.size() and spawned < 2:
		var p: Dictionary = _pieces[i]
		if p.due > _clock: i += 1; continue
		var r := _detach(p)
		if r == 1:
			p.due = _clock + 1.0; stats.retries += 1; i += 1
			continue
		for c: Vector3i in p.cells: _pending.erase(c)
		_pieces.remove_at(i)
		if r == 0: spawned += 1

## 0 = became bodies, 1 = try again later (no room), 2 = dropped or searched again (the world changed under it).
func _detach(p: Dictionary) -> int:
	var v := world.voxels
	var lim: Dictionary = LIMITS.get(level(), {})
	if lim.is_empty() or world.sim.frozen: return 2
	var cells: Array = p.cells
	var set := {}
	var rest: Dictionary = p.get("rest", {})
	for c: Vector3i in cells: set[c] = true
	var changed := false
	for c: Vector3i in cells:
		if not v.is_loaded(c) or BlockTable.solid[v.get_block(c)] == 0: changed = true; break
		for d in DebrisCut.DIRS:
			var n := c + d
			if not set.has(n) and not rest.has(n) and v.is_loaded(n) and BlockTable.solid[v.get_block(n)] == 1: changed = true; break
		if changed: break
	if changed:
		var cut := DebrisCut.new()
		cut.by = p.by; cut.assume_cut = true; cut.cap = lim.search
		for c: Vector3i in cells: if v.is_loaded(c) and BlockTable.solid[v.get_block(c)] == 1: cut.starts.append(c); break
		if not cut.starts.is_empty() and _cuts.size() < MAX_CUTS: _cuts.append(cut)
		return 2
	var parts := _split(cells, lim.body)
	if bodies.size() + parts.size() > lim.bodies or cells_live + cells.size() > lim.cells:
		p.tries += 1
		if p.tries > 24:
			stats.dropped += 1; return 2
		return 1
	var mid := Vector3.ZERO
	for c: Vector3i in cells: mid += Vector3(c) + Vector3.ONE * 0.5
	mid /= cells.size()
	_busy += 1
	for part: Array in parts: _spawn_body(part, mid, parts.size() > 1, p.by)
	_busy -= 1
	_known.clear()
	if not rest.is_empty():   # what was left of an oversized piece hangs on nothing now: search it again
		var again := DebrisCut.new()
		again.by = p.by; again.assume_cut = true; again.cap = lim.search
		for c: Vector3i in rest: if v.is_loaded(c) and BlockTable.solid[v.get_block(c)] == 1: again.starts.append(c); break
		if not again.starts.is_empty() and _cuts.size() < MAX_CUTS: _cuts.append(again)
	return 0

## Pieces over `max_n` cells are cut along their longest axis until every part fits, then each part is split into its
## connected components (the cut may have severed it).
func _split(cells: Array, max_n: int) -> Array:
	var out := []
	var work := [cells]
	while not work.is_empty():
		var part: Array = work.pop_back()
		if part.size() <= max_n:
			out.append_array(_components(part)); continue
		var lo: Vector3i = part[0]; var hi := lo
		for c: Vector3i in part:
			lo = lo.min(c); hi = hi.max(c)
		var ext := hi - lo
		var ax := 0
		if ext.y > ext[ax]: ax = 1
		if ext.z > ext[ax]: ax = 2
		var sorted := part.duplicate()
		sorted.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return a[ax] < b[ax])
		work.append(sorted.slice(0, sorted.size() / 2)); work.append(sorted.slice(sorted.size() / 2))
	return out

func _components(part: Array) -> Array:
	var left := {}
	for c: Vector3i in part: left[c] = true
	var out := []
	for c0: Vector3i in part:
		if not left.has(c0): continue
		var comp := []
		var queue: Array[Vector3i] = [c0]
		left.erase(c0)
		while not queue.is_empty():
			var c: Vector3i = queue.pop_back()
			comp.append(c)
			for d in DebrisCut.DIRS:
				if left.erase(c + d): queue.append(c + d)
		out.append(comp)
	return out

func _spawn_body(part: Array, piece_mid: Vector3, crumbling: bool, by: int) -> void:
	var v := world.voxels
	var map := {}
	for c: Vector3i in part: map[c] = v.get_block(c)
	var g := DebrisShape.pack(map)
	for c: Vector3i in part: v.set_block(c, 0, by)
	var b := DebrisBody.new()
	var did := _new_id()
	b.setup(did, g.dims, g.ids, false)
	b.by = by
	b.shape_bytes = DebrisShape.encode(g.dims, g.ids)
	add_child(b)
	var centre := Vector3(g.lo) + Vector3(g.dims) * 0.5
	b.global_transform = Transform3D(Basis(), centre)
	if crumbling:
		var out := (centre - piece_mid)
		b.linear_velocity = (out.normalized() * 1.4 if out.length() > 0.1 else Vector3.ZERO) + Vector3(randf_range(-0.3, 0.3), 0.0, randf_range(-0.3, 0.3))
	else:
		b.linear_velocity = Vector3(randf_range(-0.4, 0.4), 0.0, randf_range(-0.4, 0.4))
	b.angular_velocity = Vector3(randf_range(-0.4, 0.4), randf_range(-0.2, 0.2), randf_range(-0.4, 0.4))
	bodies[did] = b
	cells_live += b.cells
	stats.spawned += 1
	if not Net.is_dedicated(): _mesh_q.append(b)
	_spawn_out.append(_entry(b))

func _new_id() -> int:
	while bodies.has(_next_id) or _next_id == 0: _next_id = (_next_id % 65535) + 1
	var i := _next_id
	_next_id = (_next_id % 65535) + 1
	return i

func _entry(b: DebrisBody) -> Array:
	return [b.did, b.global_transform, b.shape_bytes, b.sleeping or b.held, b.mat, b.mass]

func _flush_spawns() -> void:
	if _spawn_out.is_empty(): return
	var list := _spawn_out
	_spawn_out = []
	for i in range(0, list.size(), SPAWN_BATCH):
		Net.broadcast(DebrisMsg.SPAWN, [world.session, list.slice(i, i + SPAWN_BATCH)], Proto.CH_CTRL)

# --- server: bodies ----------------------------------------------------------------------------------------

func _bodies_step(dt: float) -> void:
	_fx_tokens = minf(6.0, _fx_tokens + dt * 8.0)
	var v := world.voxels
	var hold := world.sim.frozen
	for b: DebrisBody in bodies.values():
		if not is_instance_valid(b): continue
		var p := b.global_position
		var cell := Vector3i(p.floor())
		if p.y < KILL_Y or p.x < -16.0 or p.z < -16.0 or p.x > v.size.x + 16.0 or p.z > v.size.z + 16.0:
			_remove(b, DebrisMsg.GONE_LOST); stats.lost += 1; continue
		var in_mem := v.is_loaded(Vector3i(clampi(cell.x, 0, v.size.x - 1), clampi(cell.y, 0, v.size.y - 1), clampi(cell.z, 0, v.size.z - 1)))
		b.hold(hold or not in_mem)
		if b.held: continue
		b.age += dt
		_impacts(b)
		if not is_instance_valid(b) or not bodies.has(b.did): continue
		var calm := b.sleeping or (b.linear_velocity.length() < 0.15 and b.angular_velocity.length() < 0.2)
		b.still = b.still + dt if calm else 0.0
		if (b.still >= REST_TIME or b.age > LIFE) and _clock >= b.next_land:
			if _try_land(b, b.age > LIFE or b.still >= FORCE_TIME): continue
			b.next_land = _clock + 0.6
			if b.age > LIFE + 20.0 or b.still > BREAK_TIME:
				_crumble(b); continue
	_snapshots(dt)

func _impacts(b: DebrisBody) -> void:
	if b.impacts.is_empty(): return
	var list := b.impacts
	b.impacts = []
	var worst := 0.0
	var at := b.global_position
	for e: Array in list:
		var dv: float = e[3]
		if dv > worst: worst = dv; at = e[2]
		match e[0]:
			"player": _hurt(b, int(e[1]), dv)
			"block":
				var dir: Vector3 = e[4]
				var probe: Vector3 = e[2] + (dir.normalized() * 0.15 if dir.length() > 0.1 else Vector3.DOWN * 0.15)
				var at_cell := Vector3i(probe.floor())
				for off in IMPACT_SPREAD: world.sim.hit_block(at_cell + off, dv, b.by, "impact")   # a pane cracks next to the one that was hit
	if worst >= 4.0 and _fx_tokens >= 1.0:
		_fx_tokens -= 1.0
		Net.broadcast(DebrisMsg.FX, [world.session, DebrisMsg.FX_HIT, at, b.mat, clampf(worst / 14.0, 0.15, 1.0)], Proto.CH_CTRL)
	var br: int = Materials.brittle[b.mat]
	if br >= 2 and worst >= Materials.break_dv(br): _break_up(b)

## A body that hits a player at speed hurts them: (speed lost - 3) x (1.5 + 0.6 x sqrt(cells)), 4 to 90, at most once per 0.7 s
## per body and player, through Combat.damage so the mode's rules and teams decide.
func _hurt(b: DebrisBody, peer: int, dv: float) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not p.alive or dv < 5.0 or _clock - float(b.hurt_at.get(peer, -9.0)) < 0.7: return
	b.hurt_at[peer] = _clock
	var amount := clampi(roundi((dv - 3.0) * (1.5 + 0.6 * sqrt(float(b.cells)))), 4, 90)
	var att: PlayerInfo = Game.players.get(world.sim.instigator(b.by))
	world.combat.damage(p, amount, att, "falling debris", -b.linear_velocity.normalized())

## Server: a blast at `pos` pushes the bodies near it (Combat.explode calls this).
func blast(pos: Vector3, radius: float, _dmg: float) -> void:
	for b: DebrisBody in bodies.values():
		if not is_instance_valid(b) or b.held: continue
		var d := pos.distance_to(b.global_position)
		if d >= radius: continue
		var fall := 1.0 - d / radius
		b.sleeping = false; b.still = 0.0
		b.apply_central_impulse(((b.global_position - pos).normalized() * 8.0 + Vector3.UP * 3.0) * fall * b.mass)

## Turns the body back into blocks: the nearest grid orientation, the first free place near its pose that the cutter may
## edit and no player stands in, dropped straight down until something holds it. `force` accepts a larger tilt (saves,
## unloading columns). False when there is no such place.
func _try_land(b: DebrisBody, force := false) -> bool:
	var v := world.voxels
	var rot: Variant = DebrisShape.nearest_grid(b.global_basis, 45.0 if force else 22.0)
	if rot == null:
		if not force: return false
		rot = Basis()
	var r: Basis = rot
	var half := Vector3(b.dims) * 0.5
	var w0 := b.global_position + r * (Vector3(0.5, 0.5, 0.5) - half)
	var base := Vector3i(w0.floor())
	var filled: Array = []
	for y in b.dims.y:
		for z in b.dims.z:
			for x in b.dims.x:
				var id := b.ids[x + b.dims.x * (z + b.dims.z * y)]
				if id != 0: filled.append([Vector3i((r * Vector3(x, y, z)).round()), id])
	var shifts: Array[Vector3i] = [Vector3i.ZERO, Vector3i.UP, Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1),
		Vector3i(1, 1, 0), Vector3i(-1, 1, 0), Vector3i(0, 1, 1), Vector3i(0, 1, -1), Vector3i(0, -1, 0), Vector3i(0, 2, 0)]
	var free_at: Variant = null
	var pick: Variant = null
	for s in shifts:
		if not _free(filled, base + s, b.by): continue
		if free_at == null: free_at = base + s
		if _supported(filled, base + s):
			pick = base + s; break
	if pick == null: pick = free_at
	if pick == null: return false
	var at: Vector3i = pick
	while _free(filled, at + Vector3i.DOWN, b.by) and not _supported(filled, at): at += Vector3i.DOWN
	for e: Array in filled: v.set_block(at + (e[0] as Vector3i), e[1], b.by)
	stats.landed += 1
	_remove(b, DebrisMsg.GONE_LANDED)
	return true

func _free(filled: Array, at: Vector3i, by: int) -> bool:
	var v := world.voxels
	var lo := at; var hi := at
	for e: Array in filled:
		var c: Vector3i = at + (e[0] as Vector3i)
		if not v.is_loaded(c) or BlockTable.solid[v.get_block(c)] == 1: return false
		if by != 0 and not world.sim.can_break(by, c): return false
		lo = lo.min(c); hi = hi.max(c)
	return not world.players.overlaps_player(AABB(Vector3(lo), Vector3(hi - lo + Vector3i.ONE)))

func _supported(filled: Array, at: Vector3i) -> bool:
	var v := world.voxels
	var mine := {}
	for e: Array in filled: mine[at + (e[0] as Vector3i)] = true
	for c: Vector3i in mine:
		var under := c + Vector3i.DOWN
		if not mine.has(under) and (under.y < 0 or BlockTable.solid[v.get_block(under)] == 1): return true
	return false

## A piece that is wedged and fits nowhere in one part becomes a heap of rubble: every cell goes to the nearest free place in its
## column, first down until something holds it. Only cells with no allowed place (rights, a player in the way) end as shards.
func _crumble(b: DebrisBody) -> void:
	var all := b.world_cells()
	all.sort_custom(func(p: Array, q: Array) -> bool: return p[0].y < q[0].y)
	var lost := PackedInt32Array()
	for e: Array in all:
		var c: Vector3i = e[0]
		var one := [[Vector3i.ZERO, e[1]]]
		var tries := 0
		while tries < RUBBLE_UP and not _free(one, c, b.by): c += Vector3i.UP; tries += 1
		if tries >= RUBBLE_UP:
			lost.append(e[0].x); lost.append(e[0].y); lost.append(e[0].z); lost.append(e[1]); continue
		while not _supported(one, c) and _free(one, c + Vector3i.DOWN, b.by): c += Vector3i.DOWN
		world.voxels.set_block(c, e[1], b.by)
	stats.crumbled += 1
	_remove(b, DebrisMsg.GONE_BROKE if not lost.is_empty() else DebrisMsg.GONE_LANDED, lost.slice(0, 160))

## The body is gone as blocks could not take it (brittle, or its column left memory): shards, no blocks.
func _break_up(b: DebrisBody) -> void:
	var packed := PackedInt32Array()
	var all := b.world_cells()
	var stride := maxi(1, ceili(all.size() / 40.0))
	for i in range(0, all.size(), stride):
		var c: Vector3i = all[i][0]
		packed.append(c.x); packed.append(c.y); packed.append(c.z); packed.append(all[i][1])
	stats.broke += 1
	_remove(b, DebrisMsg.GONE_BROKE, packed)

func _remove(b: DebrisBody, kind: int, shards := PackedInt32Array()) -> void:
	Net.broadcast(DebrisMsg.GONE, [world.session, b.did, kind, b.global_position, shards], Proto.CH_CTRL)
	bodies.erase(b.did)
	cells_live -= b.cells
	b.queue_free()

## Server: land (or break) everything in flight so a save has no piece in the air and none missing.
func settle() -> void:
	if not Net.is_server() or world == null: return
	for b: DebrisBody in bodies.values():
		if is_instance_valid(b) and not _try_land(b, true): _crumble(b)
	# searches under way and cuts noted this tick stay: after the save they still bring their pieces down

## Streamed worlds: the column `key` leaves memory. Bodies over it land now (or break), pieces waiting there are dropped.
func _on_unloading(key: int, _data: Dictionary) -> void:
	if not is_inside_tree(): return   # the world is being freed
	var v := world.voxels
	for b: DebrisBody in bodies.values():
		if is_instance_valid(b) and v.region_key(Vector3i(b.global_position.floor())) == key and not _try_land(b, true): _break_up(b)
	var keep := []
	for p: Dictionary in _pieces:
		if v.region_key(p.cells[0]) == key:
			for c: Vector3i in p.cells: _pending.erase(c)
		else: keep.append(p)
	_pieces = keep

# --- server: replication ----------------------------------------------------------------------------------

func _snapshots(dt: float) -> void:
	var rest := []
	var live := []
	for b: DebrisBody in bodies.values():
		if b.sleeping or b.held:
			if not b.rest_sent: b.rest_sent = true; rest.append(b)
		else:
			b.rest_sent = false; live.append(b)
	for b: DebrisBody in rest:
		Net.broadcast(DebrisMsg.STATE, [world.session, b.did, b.global_transform], Proto.CH_CTRL)
	_snap_acc += dt
	if _snap_acc < 1.0 / SNAP_HZ: return
	_snap_acc = 0.0
	_tick = (_tick + 1) & 0xffff
	if live.is_empty(): return
	for peer: int in Net.peers():
		var pl: PlayerInfo = Game.players.get(peer)
		var origin := pl.position if pl else Vector3.ZERO
		var buf := StreamPeerBuffer.new()
		buf.put_u16(_tick)
		var n := 0
		if Proto.large:
			Proto.begin_view(origin); Proto.write_origin(buf)
		for b: DebrisBody in live:
			if not Proto.near(origin, b.global_position): continue
			buf.put_u16(b.did)
			Proto.put_pos(buf, b.global_position); Proto.put_quat(buf, b.global_basis.get_rotation_quaternion())
			n += 1
		if Proto.large: Proto.end_view()
		if n > 0: Net.send(peer, DebrisMsg.SNAP, [world.session, buf.data_array], Proto.CH_SNAP)

## Server: the bodies a player who joins late has to see (called after the chunks and props were sent).
func sync_to(peer: int) -> void:
	if not Net.is_server() or world == null: return
	var list := []
	for b: DebrisBody in bodies.values(): if is_instance_valid(b): list.append(_entry(b))
	for i in range(0, list.size(), SPAWN_BATCH):
		Net.send(peer, DebrisMsg.SPAWN, [world.session, list.slice(i, i + SPAWN_BATCH)], Proto.CH_CTRL)

func player_left(_peer: int) -> void: pass

# --- client ---------------------------------------------------------------------------------------------------

func _cl_spawn(d: Array) -> void:
	if Net.is_server() or d.size() < 2 or d[0] != world.session: return
	for e: Array in d[1]:
		if e.size() < 6 or bodies.has(e[0]) or bodies.size() >= MAX_MIRRORS: continue
		var g := DebrisShape.decode(e[2])
		if g.is_empty(): continue
		var b := DebrisBody.new()
		b.setup(e[0], g.dims, g.ids, true)
		add_child(b)
		b.place(e[1])
		bodies[b.did] = b
		_mesh_q.append(b)

func _cl_snap(d: Array) -> void:
	if Net.is_server() or d.size() < 2 or d[0] != world.session: return
	var b := StreamPeerBuffer.new(); b.data_array = d[1]
	if b.get_available_bytes() < 2: return
	b.get_u16()
	Proto.read_origin(b)
	while b.get_available_bytes() >= 14:
		var body: DebrisBody = bodies.get(b.get_u16())
		var pos := Proto.get_pos(b)
		var q := Proto.get_quat(b)
		if body != null: body.push_sample(pos, q)
	Proto.end_view()

func _cl_state(d: Array) -> void:
	if Net.is_server() or d.size() < 3 or d[0] != world.session: return
	var b: DebrisBody = bodies.get(d[1])
	if b != null: b.place(d[2])

func _cl_gone(d: Array) -> void:
	if d.size() < 5 or d[0] != world.session: return
	var b: DebrisBody = bodies.get(d[1])
	var kind: int = d[2]
	var pos: Vector3 = d[3]
	var mat := b.mat if b != null else 0
	var col := b.color if b != null else Color(0.6, 0.6, 0.6)
	var mass := b.mass if b != null else 200.0
	if not Net.is_dedicated():
		match kind:
			DebrisMsg.GONE_LANDED:
				MatSound.play("hit", mat, pos, 1.0, mass)
				Fx.dust(world, pos, col, 8, 0.7, 1.4, 0.3)
			DebrisMsg.GONE_BROKE:
				MatSound.play("break", mat, pos, 1.0, mass)
				Fx.dust(world, pos, col, 8, 0.7, 1.4, 0.3)
				if world.sim.view != null and world.sim.view.fx != null and not (d[4] as PackedInt32Array).is_empty(): world.sim.view.fx.shards(d[4])
	if Net.is_server() or b == null: return
	bodies.erase(d[1])
	if kind == DebrisMsg.GONE_LANDED:   # the blocks come in their own message: keep the picture a moment so nothing blinks
		get_tree().create_timer(0.25).timeout.connect(func() -> void: if is_instance_valid(b): b.queue_free())
	else:
		b.queue_free()

func _cl_fx(d: Array) -> void:
	if Net.is_dedicated() or d.size() < 5 or d[0] != world.session: return
	var pos: Vector3 = d[2]
	match d[1]:
		DebrisMsg.FX_CREAK:
			MatSound.play("scrape", d[3], pos, d[4])
			Fx.dust(world, pos, Color(0.7, 0.68, 0.62), 5, 0.5, 0.8, 0.2)
		DebrisMsg.FX_HIT:
			MatSound.play("hit", d[3], pos, d[4], 300.0)

func _process(_dt: float) -> void:
	if Net.is_dedicated() or _mesh_q.is_empty(): return
	var t0 := Time.get_ticks_usec()
	while not _mesh_q.is_empty() and Time.get_ticks_usec() - t0 < 3000:
		var b: DebrisBody = _mesh_q.pop_front()
		if is_instance_valid(b) and not b.is_queued_for_deletion(): b.show_mesh()

## Text for the F3 overlay.
func load_text() -> String:
	if bodies.is_empty() and _pieces.is_empty() and _cuts.is_empty(): return ""
	return "debris: %d bodies (%d blocks), %d waiting, %d searches, search %.2f ms" % [bodies.size(), cells_live, _pieces.size(), _cuts.size(), float(search_us) / 1000.0]
