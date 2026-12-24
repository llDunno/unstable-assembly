class_name ColumnStreamer
extends RefCounted
## Streaming of large worlds for one VoxelWorld. The unit is a column (a "region" for the region_* signals): 16 x 16
## blocks over the full height.
## Server: keeps only columns near players, awake props and pins in memory (data), builds collision for a smaller
## radius, generates missing columns on worker threads (or reads edited ones from the RegionStore), saves edited
## columns when they leave memory, and sends each client the columns around it by distance and view direction,
## through an ACK window and a bandwidth cap. Live edits are sent only for columns the client has.
## Client: receives and drops columns, builds collision near the local player, meshes everything it holds.
## Studied ideas (no code taken): Luanti's active blocks and per-client send queue limited by a block count and
## ordered by distance; Minecraft-style view radius.

const WINDOW := 10             ## columns in flight per client
const TICK := 0.25             ## seconds between interest updates
const KEEP_SECONDS := 6.0      ## a column stays in memory this long after the last interest
const INIT_RADIUS := 3         ## columns around the spawn points a joining client must have before it plays
const AUTOSAVE := 20.0
const LOADS_PER_FRAME := 3

class Col:
	var ck := 0
	var cx := 0
	var cz := 0
	var dirty := false
	var enc := PackedByteArray()   ## cached wire encoding
	var col_on := false
	var mesh_on := false
	var seen := 0.0
	var last_active := 0           ## unix time the column last had collision (players, awake props or a full pin)
	var tracked := false           ## pinned at some point: its last_active is stored with it

class PeerView:
	var peer := 0
	var sent := {}                 ## ck -> true: columns the client has (or is being sent)
	var order: Array[int] = []     ## sent, not yet acknowledged, in send order
	var init := {}                 ## ck -> true: must be acknowledged before the join completes
	var focus := Vector3.ZERO
	var dir := Vector3(0, 0, -1)
	var tokens := 0.0
	var bytes := 0                 ## column and edit bytes sent in total
	var bytes_mark := 0
	var cols_sent := 0
	var idle := 0.0
	var done := false
	var job: VoxelWorld.SyncJob
	var scan := 0.0
	var queue: Array[int] = []

var v: VoxelWorld
var map: MapDef
var store: RegionStore
var cols := {}                     ## ck -> Col (columns in memory)
var view_cols := 8
var col_cols := 3
var kbps := 600.0
var peers := {}                    ## peer -> PeerView
var stats := {"generated": 0, "from_disk": 0, "unloaded": 0, "gen_us": 0, "saved_regions": 0, "parked": 0, "proc_us": 0, "proc_n": 0, "proc_max": 0}
var _pins := {}                    ## ck -> {owner: {n: pin count, reason: String, level: int}}
var _persist := false
var _tick_us := 0.0                ## moving average of one interest update
var _loading := {}                 ## ck -> task id
var _results: Array = []
var _mutex := Mutex.new()
var _t := 0.0
var _prop_t := 0.0
var _save_t := 0.0
var _now := 0.0
var _got := 0
var _init_total := 1
var _guarded := false
var _dir := ""
var _workers := 2
var _meta := {}

func _init(world: VoxelWorld, m: MapDef) -> void:
	v = world; map = m
	_workers = clampi(OS.get_processor_count() - 2, 1, 6)

# --- setup -----------------------------------------------------------------------------------------------

func init_server(seed_v: int) -> void:
	view_cols = clampi(int(Config.sv("view_distance", 8)), 3, 20)
	col_cols = clampi(int(Config.sv("collision_distance", 3)), 2, view_cols)
	kbps = float(Config.sv("stream_kbps", 600))
	var base := str(Config.sv("world_dir", ""))
	_persist = base != "" or bool(Config.sv("persist", false)) or (Game.services != null and Game.services.want_persist)
	var persist := _persist
	if base == "":
		base = "user://worlds/%s_%dx%dx%d" % [map.id, v.size.x, v.size.y, v.size.z] if persist else "user://worlds/_session_%d" % OS.get_process_id()
	_dir = base
	_open_store(persist, seed_v)
	map.seed_value = v.seed_value
	preload_around(_spawn_points(), 2)

func _open_store(persist: bool, seed_v: int) -> void:
	store = RegionStore.new(_dir, v.ny, v.nx)
	var meta := store.read_meta()
	var same: bool = persist and meta.get("map", "") == map.id and _size_is(meta.get("size", []))
	if not same:
		for f in DirAccess.get_files_at(_dir): DirAccess.remove_absolute(_dir.path_join(f))
		meta = {"map": map.id, "size": [v.size.x, v.size.y, v.size.z], "seed": seed_v, "format": RegionStore.FORMAT}
		store.write_meta(meta)
	v.seed_value = int(meta.seed)
	_pins.clear()
	if same:
		for p: Array in meta.get("pins", []): _pins.get_or_add(int(p[0]), {})[str(p[1])] = {"n": int(p[4]), "reason": str(p[2]), "level": int(p[3])}
	_meta = meta

func _size_is(a: Variant) -> bool:   # JSON gives floats
	return a is Array and a.size() == 3 and int(a[0]) == v.size.x and int(a[1]) == v.size.y and int(a[2]) == v.size.z

func _save_meta() -> void:
	if store == null or not _persist: return
	var pins := []
	for ck: int in _pins:
		for o: String in _pins[ck]: pins.append([ck, o, _pins[ck][o].reason, _pins[ck][o].level, _pins[ck][o].n])
	_meta["pins"] = pins
	store.write_meta(_meta)

func init_client(view: int, col: int, init_total: int) -> void:
	view_cols = view; col_cols = col; _init_total = init_total

func shutdown() -> void:
	for ck: int in _loading: WorkerThreadPool.wait_for_task_completion(_loading[ck])
	_loading.clear()
	if store != null:
		flush_dirty()
		for ck: int in cols.keys(): _unload(ck)
		store.flush()

func _spawn_points() -> Array:
	var out: Array = []
	if v.world != null and v.world.map != null:
		for t in [0, 1, 2]:
			for xf: Transform3D in v.world.map.spawns(t): out.append(xf.origin)
	return out

# --- columns ---------------------------------------------------------------------------------------------

func ck_of(p: Vector3) -> int:
	return clampi(floori(p.z) >> 4, 0, v.nz - 1) * v.nx + clampi(floori(p.x) >> 4, 0, v.nx - 1)

func _cell_of(p: Vector3) -> Vector2i:
	return Vector2i(clampi(floori(p.x) >> 4, 0, v.nx - 1), clampi(floori(p.z) >> 4, 0, v.nz - 1))

func _circle(c0: Vector2i, r: int, into: Dictionary) -> void:
	var r2 := r * r + r
	for dz in range(-r, r + 1):
		var z := c0.y + dz
		if z < 0 or z >= v.nz: continue
		for dx in range(-r, r + 1):
			var x := c0.x + dx
			if x < 0 or x >= v.nx: continue
			var d := dx * dx + dz * dz
			if d > r2: continue
			var k := z * v.nx + x
			if not into.has(k) or into[k] > d: into[k] = d

## Server: synchronously load (and give collision to) the columns around these points. Used before play starts.
func preload_around(points: Array, r: int) -> void:
	var want := {}
	for p: Vector3 in points: _circle(_cell_of(p), r, want)
	for ck: int in want:
		if cols.has(ck): continue
		_install(ck, _produce(ck, true))
		_set_flags(cols[ck], true, v._meshes)
	v._flush_blocking()

## {chunks, pals, extras} for ck: from disk when it was saved, else generated.
func _produce(ck: int, count_stats: bool) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var r: Variant = store.read_column(ck)
	var disk: bool = r != null
	if r == null: r = {"chunks": map.column(ck % v.nx, ck / v.nx, v.size, v.seed_value), "pals": [], "extras": {}}
	r["disk"] = disk
	if count_stats: _count(disk, Time.get_ticks_usec() - t0)
	return r

func _count(disk: bool, us: int) -> void:
	stats.gen_us += us
	if disk: stats.from_disk += 1
	else: stats.generated += 1

func _load_job(ck: int) -> void:
	var t0 := Time.get_ticks_usec()
	var r := _produce(ck, false)
	var us := Time.get_ticks_usec() - t0
	_mutex.lock()
	_results.append([ck, r, r.disk, us])
	_mutex.unlock()

func _install(ck: int, r: Dictionary) -> void:
	if cols.has(ck): return
	var c := Col.new()
	c.ck = ck; c.cx = ck % v.nx; c.cz = ck / v.nx; c.seen = _now
	var arr: Array = r.chunks; var pals: Array = r.pals
	for cy in v.ny:
		var ch := VoxelWorld.Chunk.new()
		ch.data = arr[cy] if cy < arr.size() else PackedByteArray()
		ch.pal = pals[cy] if cy < pals.size() else PackedInt32Array()
		ch.n = VoxelCodec.solid_count(ch.data); ch.col = c; ch.want = 0
		v._chunks[(cy * v.nz + c.cz) * v.nx + c.cx] = ch
	cols[ck] = c
	if v.streamer == self and store != null:   # server side
		var ex: Dictionary = r.get("extras", {})
		c.last_active = int(ex.get("_la", 0)); c.tracked = ex.has("_la") or _pins.has(ck)
		v.region_loading.emit(ck, ex)
	v.column_added.emit(ck)

func _chunk_of(c: Col, cy: int) -> VoxelWorld.Chunk: return v._chunks[(cy * v.nz + c.cz) * v.nx + c.cx]

## Switch what a loaded column builds. Newly wanted products are marked dirty; dropped ones are freed at once.
func _set_flags(c: Col, col_on: bool, mesh_on: bool) -> void:
	mesh_on = mesh_on and v._meshes
	if c.col_on == col_on and c.mesh_on == mesh_on: return
	var was_mesh := c.mesh_on
	c.col_on = col_on; c.mesh_on = mesh_on
	var want := (VoxelWorld.COL if col_on else 0) | (VoxelWorld.MESH if mesh_on else 0)
	for cy in v.ny:
		var ch := _chunk_of(c, cy)
		var old := ch.want
		ch.want = want
		if old & ~want: v._clear_chunk(ch, old & ~want)
		if want & ~old: v._mark((cy * v.nz + c.cz) * v.nx + c.cx, want & ~old)
	if mesh_on and not was_mesh:   # the neighbours gained a loaded neighbour: their border faces change
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx_ := c.cx + d.x; var nz_ := c.cz + d.y
			if nx_ < 0 or nx_ >= v.nx or nz_ < 0 or nz_ >= v.nz: continue
			var n: Col = cols.get(nz_ * v.nx + nx_)
			if n != null and n.mesh_on:
				for cy in v.ny: v._mark((cy * v.nz + nz_) * v.nx + nx_, VoxelWorld.MESH)

func _data_of(c: Col) -> Array:
	var out: Array = []
	for cy in v.ny: out.append(_chunk_of(c, cy).data)
	return out

func _pals_of(c: Col) -> Array:
	var out: Array = []
	for cy in v.ny: out.append(_chunk_of(c, cy).pal)
	return out

func _unload(ck: int) -> void:
	var c: Col = cols.get(ck)
	if c == null: return
	if store != null:
		var ex := {}
		v.region_unloading.emit(ck, ex)
		if c.tracked: ex["_la"] = c.last_active
		if c.dirty or not ex.is_empty(): store.put_column(ck, _data_of(c), _pals_of(c), ex)
	for cy in v.ny:
		var idx := (cy * v.nz + c.cz) * v.nx + c.cx
		var ch := v._chunks[idx] as VoxelWorld.Chunk
		v.free_chunk(ch)
		v._chunks[idx] = null
	cols.erase(ck)
	stats.unloaded += 1
	v.column_dropped.emit(ck)

func _ready_col(c: Col) -> bool:
	for cy in v.ny:
		var ch := _chunk_of(c, cy)
		if ch.n > 0 and (ch.job >= 0 or ch.queued or ch.dirty & VoxelWorld.COL != 0): return false   # fully buried chunks have no body
	return true

## True while the column under this position has no collision body at all (not yet built, or not loaded). A body being rebuilt after an edit still counts as present.
func ground_missing(p: Vector3) -> bool:
	var c: Col = cols.get(ck_of(p))
	return c == null or not c.col_on

## True when the column under this position is loaded and its collision exists.
func collision_ready(p: Vector3) -> bool:
	var c: Col = cols.get(ck_of(p))
	return c != null and c.col_on and _ready_col(c)

# --- pins (chunk loaders, machines) --------------------------------------------------------------------------

## Keep a region (column) in memory without any player near. level 0 "data": blocks and stored machine data only,
## no collision, no awake props, no meshes. Level 1 "simulated": also collision and props. The same owner may pin a
## key several times (counted). Returns false when a limit from server.cfg (pin_limit_owner, pin_limit_server) is hit.
func pin_region(key: int, owner: String, reason := "", level := 1) -> bool:
	if key < 0 or key >= v.nx * v.nz: return false
	var d: Dictionary = _pins.get(key, {})
	if not d.has(owner):
		var mine := 0
		for k: int in _pins: if _pins[k].has(owner): mine += 1
		if mine >= int(Config.sv("pin_limit_owner", 16)): return false
		if not _pins.has(key) and _pins.size() >= int(Config.sv("pin_limit_server", 64)): return false
	var e: Dictionary = d.get(owner, {"n": 0, "reason": reason, "level": level})
	e.n += 1; e.level = maxi(e.level, level); e.reason = reason
	d[owner] = e
	_pins[key] = d
	var c: Col = cols.get(key)
	if c != null: c.tracked = true
	_save_meta()
	return true

func unpin_region(key: int, owner: String) -> void:
	var d: Dictionary = _pins.get(key, {})
	if not d.has(owner): return
	d[owner].n -= 1
	if d[owner].n <= 0: d.erase(owner)
	if d.is_empty(): _pins.erase(key)
	_save_meta()

func pin_level(key: int) -> int:
	var lv := -1
	for o: Dictionary in _pins.get(key, {}).values(): lv = maxi(lv, o.level)
	return lv

func pins() -> Array:
	var out := []
	for ck: int in _pins: out.append({"key": ck, "owners": _pins[ck].keys(), "level": pin_level(ck), "loaded": cols.has(ck)})
	return out

## Unix time the region last had collision or a player; 0 when it never did. Works for unloaded regions too.
func last_active(key: int) -> int:
	var c: Col = cols.get(key)
	if c != null: return int(Time.get_unix_time_from_system()) if c.col_on else c.last_active
	var r: Variant = store.read_column(key) if store != null else null
	return int(r.extras.get("_la", 0)) if r != null else 0

## What pinned regions cost right now: columns in memory, bytes of block data, average interest update in microseconds.
func cost() -> Dictionary:
	var bytes := 0; var sim := 0; var data_only := 0
	for c: Col in cols.values():
		for cy in v.ny: bytes += _chunk_of(c, cy).data.size()
	for ck: int in _pins:
		if pin_level(ck) >= 1: sim += 1
		else: data_only += 1
	return {"loaded": cols.size(), "pinned_simulated": sim, "pinned_data": data_only, "block_bytes": bytes,
		"tick_us": _tick_us, "tick_us_per_loaded": _tick_us / maxf(1.0, cols.size())}

# --- per frame ----------------------------------------------------------------------------------------

func process(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_process(dt)
	var us := Time.get_ticks_usec() - t0
	stats.proc_us += us; stats.proc_n += 1; stats.proc_max = maxi(stats.proc_max, us)

func _process(dt: float) -> void:
	_now += dt
	_t += dt
	if v._remote:
		if _t >= TICK:
			_t = 0.0; _client_tick()
		return
	if not Net.is_server() or store == null: return
	_install_results()
	if _t >= TICK:
		_t = 0.0; _server_tick()
		if not Net.is_dedicated(): _guard_local()   # the listen host waits for its ground too
	_prop_t += dt
	if _prop_t >= 0.5:
		_prop_t = 0.0; _park_props()
	_save_t += dt
	if _save_t >= AUTOSAVE:
		_save_t = 0.0; flush_dirty()
	if store.pending_count() > 0: stats.saved_regions += store.flush(1)
	_run_peers(dt)

func _install_results() -> void:
	var n := 0
	while n < LOADS_PER_FRAME:
		_mutex.lock()
		var r: Array = _results.pop_front() if not _results.is_empty() else []
		_mutex.unlock()
		if r.is_empty(): return
		n += 1
		var ck: int = r[0]
		if _loading.has(ck):
			WorkerThreadPool.wait_for_task_completion(_loading[ck]); _loading.erase(ck)
		_count(r[2], r[3])
		_install(ck, r[1])

## Everything that wants columns in memory: [data, collision, mesh], each ck -> squared distance.
func _interest() -> Array:
	var data := {}; var col := {}; var mesh := {}
	var host_here := not Net.is_dedicated()
	for pv: PeerView in peers.values(): _circle(_cell_of(pv.focus), view_cols + 1, data)
	for p: PlayerInfo in Game.players.values():
		if not p.ready: continue
		var c0 := _cell_of(p.position)
		_circle(c0, view_cols + 1, data)
		_circle(c0, col_cols, col)
		if host_here and p.id == 1: _circle(c0, view_cols, mesh)
	for pv: PeerView in peers.values():
		for ck: int in pv.init: data[ck] = 0; col[ck] = 0
	for ck: int in _pins:
		data[ck] = 0
		if pin_level(ck) >= 1: col[ck] = 0
	if v.world != null and v.world.props != null:
		for p: Prop in v.world.props.props.values():
			var gadget: bool = str(p.def.get("gadget", "")) != ""
			if (p.freeze or p.sleeping) and not gadget: continue
			var c0 := _cell_of(p.global_position)
			_circle(c0, 1, data); _circle(c0, 1, col)
	return [data, col, mesh]

func _server_tick() -> void:
	var t0 := Time.get_ticks_usec()
	var it := _interest()
	var want_data: Dictionary = it[0]; var want_col: Dictionary = it[1]; var want_mesh: Dictionary = it[2]
	var missing: Array[int] = []
	for ck: int in want_data:
		var c: Col = cols.get(ck)
		if c != null:
			c.seen = _now
			_set_flags(c, want_col.has(ck), want_mesh.has(ck))
		elif not _loading.has(ck): missing.append(ck)
	missing.sort_custom(func(a: int, b: int) -> bool: return want_data[a] < want_data[b])
	for ck in missing:
		if _loading.size() >= _workers: break
		_loading[ck] = WorkerThreadPool.add_task(_load_job.bind(ck), Game.loading_up, "column")
	for ck: int in cols.keys():
		var c: Col = cols[ck]
		if want_data.has(ck) or _pins.has(ck): continue
		if c.col_on or c.mesh_on: _set_flags(c, false, false)
		if _now - c.seen > KEEP_SECONDS: _unload(ck)
	var now := int(Time.get_unix_time_from_system())
	for c: Col in cols.values(): if c.col_on: c.last_active = now
	_tick_us = lerpf(_tick_us, float(Time.get_ticks_usec() - t0), 0.2)

## Props over a column without collision would fall into the void: hold them still until it is ready.
func _park_props() -> void:
	if v.world == null or v.world.props == null: return
	for p: Prop in v.world.props.props.values():
		if p.user_frozen: continue
		var ready := collision_ready(p.global_position)
		var parked: bool = p.get_meta("parked", false)
		if not ready and not parked:
			if p.sleeping or p.freeze: continue
			p.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC; p.freeze = true; p.set_meta("parked", true); stats.parked += 1
		elif ready and parked:
			p.set_meta("parked", false); p.freeze = false; p.sleeping = false
			v.world.props._awake[p.pid] = true

# --- sending (server) ----------------------------------------------------------------------------------

## Called by VoxelWorld.sync_to: tell the client the world's shape and stream the first columns; returns when the
## columns around the spawn points were acknowledged (or the peer is gone).
func sync_peer(peer: int) -> void:
	var pv := PeerView.new()
	pv.peer = peer
	var pts := _spawn_points()
	var seen := {}
	for p: Vector3 in pts: _circle(_cell_of(p), INIT_RADIUS, seen)
	if seen.size() > 400:
		seen.clear(); _circle(_cell_of(pts[0]), INIT_RADIUS, seen)
	if seen.is_empty(): _circle(_cell_of(Vector3(v.size) * 0.5), INIT_RADIUS, seen)
	pv.init = seen
	pv.focus = pts[0] if not pts.is_empty() else Vector3(v.size) * 0.5
	pv.tokens = kbps * 1024.0
	pv.job = VoxelWorld.SyncJob.new(); pv.job.peer = peer
	peers[peer] = pv
	Net.send(peer, Proto.WORLD_INFO, [v.size, v.seed_value, view_cols, col_cols, seen.size(), v.sess()], Proto.CH_WORLD)
	await pv.job.finished

func _finish(pv: PeerView) -> void:
	if pv.done: return
	pv.done = true
	pv.job.finished.emit()

func _run_peers(dt: float) -> void:
	for pv: PeerView in peers.values():
		if not (pv.peer in Net.peers()):
			peers.erase(pv.peer); _finish(pv); continue
		var info: PlayerInfo = Game.players.get(pv.peer)
		if info != null and info.ready and info.alive:
			pv.focus = info.position
			pv.dir = Basis.from_euler(Vector3(0, info.yaw, 0)) * Vector3.FORWARD
		pv.scan += dt
		if pv.scan >= TICK or (pv.queue.is_empty() and pv.scan > 0.05):
			pv.scan = 0.0; _plan_peer(pv)
		pv.tokens = minf(pv.tokens + dt * kbps * 1024.0, kbps * 1024.0 * 0.6)
		var sent_any := false
		while pv.order.size() < WINDOW and pv.tokens > 0.0 and not pv.queue.is_empty():
			var ck: int = pv.queue.pop_front()
			var c: Col = cols.get(ck)
			if c == null or pv.sent.has(ck): continue
			if c.enc.is_empty(): c.enc = RegionStore.encode_column(_data_of(c), _pals_of(c))
			Net.send(pv.peer, Proto.COLUMN, [ck, c.enc, v.sess()], Proto.CH_WORLD)
			pv.sent[ck] = true; pv.order.append(ck)
			pv.tokens -= c.enc.size(); pv.bytes += c.enc.size(); pv.cols_sent += 1
			sent_any = true
		pv.idle = 0.0 if sent_any or pv.order.is_empty() else pv.idle + dt
		if not pv.init.is_empty() and pv.idle > 30.0: pv.init.clear()
		if pv.init.is_empty(): _finish(pv)

## What the client should get next, nearest and most ahead first; and what it may drop.
func _plan_peer(pv: PeerView) -> void:
	var want := {}
	var c0 := _cell_of(pv.focus)
	_circle(c0, view_cols, want)
	for ck: int in pv.init: want[ck] = -1
	var list: Array[int] = []
	var dirv := Vector2(pv.dir.x, pv.dir.z)
	var score := {}
	for ck: int in want:
		if pv.sent.has(ck) or not cols.has(ck): continue
		list.append(ck)
		var dx := float(ck % v.nx - c0.x); var dz := float(ck / v.nx - c0.y)
		var d := dx * dx + dz * dz
		var ahead := (dx * dirv.x + dz * dirv.y) / maxf(sqrt(d), 0.001)
		score[ck] = -1.0 if want[ck] < 0 else d * (1.0 - 0.25 * ahead)
	list.sort_custom(func(a: int, b: int) -> bool: return score[a] < score[b])
	pv.queue = list
	var drop := PackedInt32Array()
	var far2 := (view_cols + 2) * (view_cols + 2)
	for ck: int in pv.sent.keys():
		var dx := ck % v.nx - c0.x; var dz := ck / v.nx - c0.y
		if dx * dx + dz * dz > far2 and not pv.init.has(ck):
			drop.append(ck); pv.sent.erase(ck); pv.order.erase(ck)
	if not drop.is_empty(): Net.send(pv.peer, Proto.COLUMN_DROP, [drop, v.sess()], Proto.CH_WORLD)

## Client acknowledgements: `n` columns arrived, oldest first.
func on_ack(peer: int, n: int) -> void:
	var pv: PeerView = peers.get(peer)
	if pv == null: return
	for i in mini(n, pv.order.size()):
		pv.init.erase(pv.order.pop_front())

## Edits (chunk index, cell index, id) triples, for the clients that hold those columns.
func send_edits(by: int, tri: PackedInt32Array) -> void:
	for pv: PeerView in peers.values():
		var mine := PackedInt32Array()
		for i in range(0, tri.size(), 3):
			var ci := tri[i]
			if pv.sent.has(((ci / v.nx) % v.nz) * v.nx + ci % v.nx):
				mine.append(ci); mine.append(tri[i + 1]); mine.append(tri[i + 2])
		if mine.is_empty(): continue
		Net.send(pv.peer, Proto.BLOCK_SETW, [by, mine, v.sess()], Proto.CH_WORLD)
		pv.bytes += mine.size() * 2

## Bytes sent to each peer since the last call, for reports: peer -> bytes.
func take_bytes() -> Dictionary:
	var out := {}
	for pv: PeerView in peers.values():
		out[pv.peer] = pv.bytes - pv.bytes_mark; pv.bytes_mark = pv.bytes
	return out

# --- client ------------------------------------------------------------------------------------------------

func client_column(ck: int, blob: PackedByteArray) -> void:
	var r: Variant = RegionStore.decode_column(blob, v.ny)
	if r == null or ck < 0 or ck >= v.nx * v.nz: return
	v._ack_due += 1
	_got += 1
	if cols.has(ck): _unload(ck)
	_install(ck, r)
	_set_flags(cols[ck], _near_local(cols[ck]), true)
	Game.loading_progress.emit(minf(1.0, float(_got) / float(maxi(_init_total, 1))))

func client_drop(keys: PackedInt32Array) -> void:
	for ck in keys: _unload(ck)

func _focus_local() -> Vector3:
	var l: Variant = v.world.players.local if v.world != null and v.world.players != null else null
	if l != null and is_instance_valid(l): return l.global_position
	var cam := v.get_viewport().get_camera_3d() if v.is_inside_tree() else null
	return cam.global_position if cam != null else Vector3(v.size) * 0.5

func _near_local(c: Col) -> bool:
	var f := _cell_of(_focus_local())
	var dx := c.cx - f.x; var dz := c.cz - f.y
	return dx * dx + dz * dz <= col_cols * col_cols + col_cols

func _client_tick() -> void:
	for c: Col in cols.values(): _set_flags(c, _near_local(c), true)
	_guard_local()

## The local player waits (frozen) while the ground under it has not arrived, instead of falling through the world.
func _guard_local() -> void:
	if v.world == null or v.world.players == null: return
	var l: Variant = v.world.players.local
	if l == null or not is_instance_valid(l): return
	var ready := collision_ready(l.global_position)
	if not ready and not l.frozen: l.frozen = true; _guarded = true
	elif ready and _guarded: l.frozen = false; _guarded = false

# --- persistence ------------------------------------------------------------------------------------------

## Queue every edited column in memory for saving (with other systems' region data) and write the regions.
func flush_dirty() -> void:
	for c: Col in cols.values():
		var ex := {}
		v.region_saving.emit(c.ck, ex)
		if c.tracked: ex["_la"] = c.last_active
		if c.dirty or not ex.is_empty():
			store.put_column(c.ck, _data_of(c), _pals_of(c), ex); c.dirty = false
	stats.saved_regions += store.flush()
	_save_meta()

## Save slot for a streamed world: the region files are the world; the slot file points at them.
func save_pointer(path: String) -> Error:
	flush_dirty()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null: return FileAccess.get_open_error()
	f.store_string(JSON.stringify({"streamed": true, "dir": _dir, "size": [v.size.x, v.size.y, v.size.z], "seed": v.seed_value, "map": map.id}))
	return OK

func load_pointer(path: String) -> Error:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary or not d.get("streamed", false): return ERR_FILE_UNRECOGNIZED
	if not _size_is(d.get("size", [])): return ERR_INVALID_DATA
	if str(d.dir) == _dir: return OK
	flush_dirty()
	for ck: int in cols.keys(): _unload(ck)
	_dir = str(d.dir)
	store = RegionStore.new(_dir, v.ny, v.nx)
	v.seed_value = int(d.seed); map.seed_value = v.seed_value
	preload_around(_spawn_points(), 2)
	return OK

func summary() -> Dictionary:
	return {"cols": cols.size(), "loading": _loading.size(), "pending_save": store.pending_count() if store != null else 0}
