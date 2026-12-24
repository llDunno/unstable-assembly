class_name BeltSim
extends RefCounted
## Belts as segments (docs/FACTORY.md section 9). A belt cell has a direction (0 north -Z, 1 east, 2 south, 3 west) and a slope
## (-1 down, 0 flat, 1 up: the cell leads to the cell one higher or lower). Straight runs of up to SEG_MAX cells that only
## ever feed each other form one segment. A segment stores its items head first as item ids and the gaps between them
## (the first gap is the distance to the end of the segment), so a flowing segment only changes its first gap and a
## jammed one costs nothing. The rule is deterministic: the server and every client step it at the same fixed rate, the
## client waits for the server's events where a receiver is not a belt. Pure data, no nodes, no physics.
const SPACING := 0.25       ## smallest distance between two items: 4 per cell
const SEG_MAX := 32
const BASE_SPEED := 2.0     ## cells per second
const STEP := 0.1           ## fixed simulation step, 10 Hz
const EPS := 0.0005
const SURF := 0.25          ## belt surface height above the cell floor
const DIRS: Array[Vector3i] = [Vector3i(0, 0, -1), Vector3i(1, 0, 0), Vector3i(0, 0, 1), Vector3i(-1, 0, 0)]
const OFF := 1 << 20
const EV_IN := 0            ## [EV_IN, segment key, item index, distance from the end of the segment]
const EV_OUT := 1           ## [EV_OUT, segment key]: the head item left through a receiver that is not a belt

class Seg:
	var key := 0
	var cells: Array[int] = []   ## cell keys, start to end
	var dir := 0
	var slope := 0
	var len := 1.0
	var ids := PackedByteArray()
	var gaps := PackedFloat32Array()
	var tail := 0.0              ## sum of the gaps: distance of the last item from the end
	var jam := false
	var out_key := -1            ## cell the end leads to
	var ms := PackedFloat32Array()  ## distance the first k items moved in the last step (rendering extrapolates with it)
	var k := 0
	var last_from := 0
	var speed := 1.0
	var active := true
	var corner := 0              ## 0 straight start, 1 / -1 the single feeder comes from the right / left
	var corner_dir := -1         ## direction of that feeder
	var sent := -1000.0
	var n_feed := 0              ## belts that feed the start cell

	func count() -> int: return ids.size()
	func room() -> float: return len - tail

## cell key -> belt code (dir | (slope + 1) << 2)
var belts := {}
var outs := {}               ## cell key -> key of the cell it leads to
var seg_of := {}             ## cell key -> Seg
var idx_of := {}             ## cell key -> index in its segment
var segs := {}               ## key -> Seg
var seg_list: Array[Seg] = []   ## sorted by key
var receiver := Callable()   ## (seg, item index) -> bool: take the head item through a non-belt end (server only)
var active_fn := Callable()  ## (cell) -> bool: false pauses the segments that start there (unloaded regions)
var record := false          ## server: collect events for the network
var events: Array = []
var speed_factor := 1.0
var step_us := 0             ## cost of the last step
var steps := 0
var _bulk := -1
## Client corrections: how many states arrived, how many replaced the local one, and the largest distance (cells) an item was off.
var stats := {"checked": 0, "replaced": 0, "max_drift": 0.0}
var _pending: Array = []

# --- cells ---------------------------------------------------------------------------------------------------------

static func key_of(c: Vector3i) -> int: return ((c.x + OFF) << 42) | ((c.y + OFF) << 21) | (c.z + OFF)
static func cell_of(k: int) -> Vector3i: return Vector3i(((k >> 42) & 0x1FFFFF) - OFF, ((k >> 21) & 0x1FFFFF) - OFF, (k & 0x1FFFFF) - OFF)
static func code_of(dir: int, slope: int) -> int: return dir | ((slope + 1) << 2)
static func dir_of(code: int) -> int: return code & 3
static func slope_of(code: int) -> int: return (code >> 2) - 1
static func out_cell(c: Vector3i, dir: int, slope: int) -> Vector3i: return c + DIRS[dir] + Vector3i(0, slope, 0)
static func dir_vec(dir: int, slope: int) -> Vector3: return Vector3(DIRS[dir]) + Vector3(0, slope, 0)

func has_belt(c: Vector3i) -> bool: return belts.has(key_of(c))
func belt_count() -> int: return belts.size()
func code_at(c: Vector3i) -> int: return belts.get(key_of(c), -1)

func item_count() -> int:
	var n := 0
	for sg: Seg in seg_list: n += sg.ids.size()
	return n

## World position of the surface at parameter t (0 = back face of the start cell, len = front face of the end cell).
static func point(sg: Seg, t: float) -> Vector3:
	var c := cell_of(sg.key)
	var v := dir_vec(sg.dir, sg.slope)
	return Vector3(c) + Vector3(0.5, SURF, 0.5) - Vector3(DIRS[sg.dir]) * 0.5 + v * t

func seg_at(c: Vector3i) -> Seg: return seg_of.get(key_of(c))

## Index of the cell inside its segment.
func index_in_seg(c: Vector3i) -> int: return idx_of.get(key_of(c), -1)

# --- editing -------------------------------------------------------------------------------------------------------

## Places or turns a belt. Returns the item ids that no longer fit anywhere (almost never: only when a rebuild must squeeze items).
func set_belt(c: Vector3i, dir: int, slope: int) -> PackedByteArray:
	var k := key_of(c)
	var code := code_of(dir, slope)
	var old_out := outs.get(k, -1) as int
	if belts.get(k, -1) == code: return PackedByteArray()
	belts[k] = code
	var o := out_cell(c, dir, slope)
	outs[k] = key_of(o)
	if _bulk >= 0:
		_pending.append(k); _pending.append(old_out); _pending.append(key_of(o))
		return PackedByteArray()
	return _rebuild([k, old_out, key_of(o)])

## Lays many belts and rebuilds the segments once at the end (loading a world, a client joining).
func begin_bulk() -> void: _bulk = 0

func end_bulk() -> PackedByteArray:
	_bulk = -1
	var t := _pending
	_pending = []
	return _rebuild(t) if not t.is_empty() else PackedByteArray()

## Removes a belt. Returns the ids of the items that lay on it (and any that did not fit afterwards).
func remove_belt(c: Vector3i) -> PackedByteArray:
	var k := key_of(c)
	if not belts.has(k): return PackedByteArray()
	var old_out := outs[k] as int
	belts.erase(k); outs.erase(k)
	return _rebuild([k, old_out])

func clear() -> void:
	belts.clear(); outs.clear(); seg_of.clear(); idx_of.clear(); segs.clear(); seg_list.clear(); events.clear()

# --- segmentation (canonical: depends only on the belts, never on the order they were placed in) --------------------------

func _feeders(k: int) -> Array[int]:
	var out: Array[int] = []
	var c := cell_of(k)
	var own_out := outs.get(k, -1) as int
	for d in 4:
		for s in range(-1, 2):
			var fk := key_of(c - DIRS[d] - Vector3i(0, s, 0))
			if belts.get(fk, -1) == code_of(d, s) and fk != own_out: out.append(fk)
	return out

func _chain_next(k: int) -> int:
	var n := outs.get(k, -1) as int
	if n < 0 or not belts.has(k) or not belts.has(n) or belts[n] != belts[k]: return -1
	var f := _feeders(n)
	return n if f.size() == 1 and f[0] == k else -1

func _chain_pred(k: int) -> int:
	if not belts.has(k): return -1
	var f := _feeders(k)
	if f.size() != 1 or belts[f[0]] != belts[k]: return -1
	return f[0] if _chain_next(f[0]) == k else -1

## Rebuilds the segments around changed cells.
func _rebuild(touch: Array) -> PackedByteArray:
	var region := {}
	var probe := {}
	for t: int in touch:
		if t < 0: continue
		probe[t] = true
		var c := cell_of(t)
		for d in 4: for s in range(-1, 2): probe[key_of(c + DIRS[d] + Vector3i(0, s, 0))] = true
	for p: int in probe:
		var sg: Seg = seg_of.get(p)
		if sg != null: region[sg.key] = sg
	# merge with the chains the changed segments belong to, so the result is the same as a fresh build
	var todo: Array = region.values()
	while not todo.is_empty():
		var sg: Seg = todo.pop_back()
		var n := _chain_next(sg.cells[sg.cells.size() - 1])
		var o: Seg = seg_of.get(n) if n >= 0 else null
		if o != null and not region.has(o.key): region[o.key] = o; todo.append(o)
		var p := _chain_pred(sg.cells[0])
		var ps: Seg = seg_of.get(p) if p >= 0 else null
		if ps != null and not region.has(ps.key): region[ps.key] = ps; todo.append(ps)
	var carried: Array = []   # [cell key, offset in the cell, item]
	var cells := {}
	for sg: Seg in region.values():
		var d := 0.0
		for i in sg.ids.size():
			d += sg.gaps[i]
			var s := maxf(sg.len - d, 0.0)
			var idx := mini(int(floorf(s)), sg.cells.size() - 1)
			carried.append([sg.cells[idx], s - idx, sg.ids[i]])
		for c in sg.cells: cells[c] = true; seg_of.erase(c); idx_of.erase(c)
		segs.erase(sg.key)
	for t: int in touch:
		if t >= 0 and belts.has(t): cells[t] = true
	var spill := PackedByteArray()
	# chain starts first, then cycles from their smallest key
	var order: Array = cells.keys()
	order.sort()
	var made: Array[Seg] = []
	for k: int in order:
		if not belts.has(k) or seg_of.has(k): continue
		if _chain_pred(k) >= 0 and cells.has(_chain_pred(k)): continue
		_grow(k, cells, made)
	for k: int in order:
		if belts.has(k) and not seg_of.has(k): _grow(k, cells, made)
	# put the items back
	var per := {}
	for e: Array in carried:
		var sg: Seg = seg_of.get(e[0])
		if sg == null: spill.append(e[2]); continue
		var s: float = float(idx_of[e[0]]) + float(e[1])
		if not per.has(sg): per[sg] = []
		per[sg].append([sg.len - s, e[2]])
	for sg: Seg in per:
		var list: Array = per[sg]
		list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var prev := -SPACING
		var kept := 0
		for e: Array in list:
			var d: float = maxf(e[0], prev + SPACING)
			if sg.ids.size() == 0: d = maxf(e[0], 0.0)
			if d > sg.len + EPS: spill.append(e[1]); continue
			sg.ids.append(e[1]); sg.gaps.append(d - (prev if kept > 0 else 0.0)); prev = d; kept += 1
		sg.tail = prev if kept > 0 else 0.0
		sg.jam = false
	_resort()
	return spill

func _grow(start: int, cells: Dictionary, made: Array[Seg]) -> void:
	var sg := Seg.new()
	sg.key = start
	var cur := start
	while true:
		sg.cells.append(cur)
		seg_of[cur] = sg; idx_of[cur] = sg.cells.size() - 1
		var n := _chain_next(cur)
		if n < 0 or seg_of.has(n) or sg.cells.size() >= SEG_MAX or not cells.has(n): break
		cur = n
	var code: int = belts[start]
	sg.dir = dir_of(code); sg.slope = slope_of(code)
	sg.len = float(sg.cells.size())
	sg.out_key = outs[sg.cells[sg.cells.size() - 1]]
	# a start cell fed from the side is a corner
	var f := _feeders(start)
	sg.n_feed = f.size()
	if f.size() == 1 and dir_of(belts[f[0]]) != sg.dir:
		var fd := dir_of(belts[f[0]])
		if (fd + 1) % 4 == sg.dir: sg.corner = 1   # the feeder turns right into this cell
		elif (sg.dir + 1) % 4 == fd: sg.corner = -1
		sg.corner_dir = fd
	segs[start] = sg
	made.append(sg)

func _resort() -> void:
	seg_list.clear()
	var keys := segs.keys()
	keys.sort()
	for k: int in keys: seg_list.append(segs[k])

## Corner cells of a segment's start are drawn with an arc; this returns true when `c` is the first cell of a corner.
func corner_of(c: Vector3i) -> int:
	var sg: Seg = seg_of.get(key_of(c))
	return sg.corner if sg != null and sg.cells[0] == key_of(c) else 0

# --- items ---------------------------------------------------------------------------------------------------------

## Puts an item on the belt at the middle of cell `c` (or at distance `frac` from its back face). False when there is no room.
func insert(c: Vector3i, item: int, frac := 0.5) -> bool:
	var k := key_of(c)
	var sg: Seg = seg_of.get(k)
	if sg == null: return false
	var s := float(idx_of[k]) + frac
	return _insert_at(sg, item, sg.len - s, true)

func _insert_at(sg: Seg, item: int, d: float, check: bool) -> bool:
	var n := sg.ids.size()
	var cum := 0.0
	var i := 0
	var prev_cum := -1.0
	while i < n:
		var nc := cum + sg.gaps[i]
		if nc > d: break
		prev_cum = nc; cum = nc; i += 1
	if check:
		if prev_cum >= 0.0 and d - prev_cum < SPACING - EPS: return false
		if i < n and cum + sg.gaps[i] - d < SPACING - EPS: return false
		if d > sg.len + EPS or d < 0.0: return false
	d = clampf(d, 0.0, sg.len)
	if i == n:
		sg.ids.append(item); sg.gaps.append(d - (sg.tail if n > 0 else 0.0)); sg.tail = d
	else:
		var after_gap := cum + sg.gaps[i] - d
		var before := d - (cum if i > 0 else 0.0)
		# `cum` is the distance of item i-1 here (the loop stops before adding gap i)
		sg.ids.insert(i, item); sg.gaps[i] = after_gap; sg.gaps.insert(i, before)
	sg.jam = false
	if record: events.append([EV_IN, sg.key, item, d])
	return true

## Distance (from the end) of the item at index i.
func dist_of(sg: Seg, i: int) -> float:
	var d := 0.0
	for j in i + 1: d += sg.gaps[j]
	return d

func _pop_head(sg: Seg) -> int:
	var item := sg.ids[0]
	if sg.ids.size() == 1:
		sg.ids.clear(); sg.gaps.clear(); sg.tail = 0.0
	else:
		sg.gaps[1] = sg.gaps[0] + sg.gaps[1]
		sg.ids.remove_at(0); sg.gaps.remove_at(0)
	sg.jam = false
	return item

## Server: an item was taken from the head by something the client cannot see (event EV_OUT).
func apply_out(key: int) -> void:
	var sg: Seg = segs.get(key)
	if sg != null and sg.ids.size() > 0: _pop_head(sg)

func apply_in(key: int, item: int, d: float) -> void:
	var sg: Seg = segs.get(key)
	if sg != null: _insert_at(sg, item, d, false)

func drain_events() -> Array:
	var e := events
	events = []
	return e

# --- the step ------------------------------------------------------------------------------------------------------

func refresh_active() -> void:
	if not active_fn.is_valid(): return
	for sg: Seg in seg_list: sg.active = active_fn.call(cell_of(sg.key))

func step(dt := STEP) -> void:
	var t0 := Time.get_ticks_usec()
	steps += 1
	for sg: Seg in seg_list:
		if not sg.active or sg.ids.is_empty(): continue
		if sg.jam:
			if sg.gaps[0] <= EPS: _try_out(sg)
			continue
		var budget := BASE_SPEED * speed_factor * sg.speed * dt
		var n := sg.ids.size()
		var prev_m := 0.0
		var moved := false
		var kk := 0
		var keep := mini(n, 64)
		if sg.ms.size() < keep: sg.ms.resize(keep)
		for i in n:
			var g := sg.gaps[i]
			var m := minf(budget, maxf((g if i == 0 else prev_m + g - SPACING), 0.0))
			sg.gaps[i] = g - m if i == 0 else g + prev_m - m
			if i < keep: sg.ms[i] = m
			kk = i + 1
			prev_m = m
			if m > 0.0: moved = true
			if m >= budget - 1e-9: break
		sg.k = mini(kk, keep)
		sg.tail = maxf(sg.tail - prev_m, 0.0)
		if not moved: sg.jam = true
		var guard := 0
		while not sg.ids.is_empty() and sg.gaps[0] <= EPS and guard < 4:
			if not _try_out(sg): break
			guard += 1
	step_us = Time.get_ticks_usec() - t0

func _try_out(sg: Seg) -> bool:
	var item := sg.ids[0]
	var ok := false
	var target: Seg = seg_of.get(sg.out_key)
	if target != null:
		if target.cells[0] == sg.out_key and outs.get(target.cells[0]) != sg.cells[sg.cells.size() - 1] and target.active:
			if target.ids.is_empty() or target.room() >= SPACING - EPS:
				# merging inputs take turns
				if target.n_feed > 1 and target.last_from == sg.key and _other_waiting(target, sg): return false
				target.last_from = sg.key
				if target.ids.is_empty():
					target.ids.append(item); target.gaps.append(target.len); target.tail = target.len
				else:
					target.ids.append(item); target.gaps.append(target.len - target.tail); target.tail = target.len
				target.jam = false
				ok = true
	elif receiver.is_valid():
		ok = receiver.call(sg, item)
		if ok and record: events.append([EV_OUT, sg.key])
	if ok: _pop_head(sg)
	return ok

## Another segment that also leads into `target` has a head item waiting.
func _other_waiting(target: Seg, me: Seg) -> bool:
	var tc := target.cells[0]
	var c := cell_of(tc)
	for d in 4:
		for s in range(-1, 2):
			var fk := key_of(c - DIRS[d] - Vector3i(0, s, 0))
			var f: Seg = seg_of.get(fk)
			if f != null and f != me and f.cells[f.cells.size() - 1] == fk and f.out_key == tc and not f.ids.is_empty() and f.gaps[0] <= EPS: return true
	return false

# --- state for corrections -----------------------------------------------------------------------------------------

## One segment as bytes: count, then per item the item index and the gap in 1/1024 cells.
func state_bytes(sg: Seg) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(2 + sg.ids.size() * 3)
	b.encode_u16(0, sg.ids.size())
	for i in sg.ids.size():
		b[2 + i * 3] = sg.ids[i]
		b.encode_u16(3 + i * 3, clampi(roundi(sg.gaps[i] * 1024.0), 0, 65535))
	return b

## Applies a correction. Returns true when the segment differed beyond `tol` (cells) and was replaced.
func apply_state(key: int, b: PackedByteArray, tol := 0.3) -> bool:
	var sg: Seg = segs.get(key)
	if sg == null or b.size() < 2: return false
	var n := b.decode_u16(0)
	if b.size() < 2 + n * 3: return false
	var same := n == sg.ids.size()
	stats.checked += 1
	if same:
		var d_a := 0.0
		var d_b := 0.0
		for i in n:
			d_a += sg.gaps[i]; d_b += b.decode_u16(3 + i * 3) / 1024.0
			stats.max_drift = maxf(stats.max_drift, absf(d_a - d_b))
			if sg.ids[i] != b[2 + i * 3] or absf(d_a - d_b) > tol: same = false
	if same: return false
	stats.replaced += 1
	sg.ids.resize(n); sg.gaps.resize(n)
	var sum := 0.0
	for i in n:
		sg.ids[i] = b[2 + i * 3]
		var g := b.decode_u16(3 + i * 3) / 1024.0
		sg.gaps[i] = g; sum += g
	sg.tail = sum
	sg.jam = false
	return true
