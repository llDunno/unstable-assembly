class_name VoxelWorld
extends Node3D
## OWNER A. Bounded chunked block world, 128 x 48 x 128 by default (larger sizes stream: see ColumnStreamer), chunks of 16^3 bytes (block ids, 0 = air).
## Server: authoritative data, collision, edit validation, chunk streaming. Clients: replicated data,
## collision and (threaded) meshes. Every edit goes through _write() so that dirty flags, wake-ups,
## TNT and replication cannot be forgotten.

signal block_changed(cell: Vector3i, old: int, new: int, by: int)  ## server and clients, by = peer id or 0
signal hand_edited(peer: int, cell: Vector3i, old: int, new: int)  ## server: a player's own click was accepted (not blasts, not the simulation)
## Per-region hooks (a region is one 16 x 16 column of the streamed world, key = z * nx + x). Other systems store and
## restore their own data with it: on unloading/saving add entries to `data` (plain Variants, no objects); on loading
## `data` holds what was stored, empty for a column that was never saved. The server only. Default worlds emit
## region_loading once per column after generation and never unload.
signal region_loading(key: int, data: Dictionary)
signal region_unloading(key: int, data: Dictionary)
signal region_saving(key: int, data: Dictionary)   ## autosave / save slot: the region stays loaded
signal column_added(key: int)                       ## streamed worlds, both sides: a column's blocks are now in memory (before its collision or mesh exist)
signal column_dropped(key: int)                     ## streamed worlds, both sides: a column left memory
signal configured                                  ## the world size changed (clients: when the server's WORLD_INFO arrived)

const SIZE := Vector3i(128, 48, 128)
const CS := 16
const NX := 8
const NY := 3
const NZ := 8
const COUNT := NX * NY * NZ
const REACH := 6.5
const TNT_DELAY := 1.5
const TNT_RADIUS := 4.0
const TNT_DAMAGE := 60.0
const EDIT_RATE := 12.0
const REQUEST_RATE := 10.0    ## client side throttle, below EDIT_RATE
const REQUEST_BURST := 20.0
const WINDOW := 24            ## chunks in flight per syncing peer
const PER_FRAME := 6          ## chunks sent per peer per frame
const SYNC_TIMEOUT := 20.0
const FRAME_BUDGET_US := 4000
const COL := 1
const MESH := 2

class Chunk:
	var data := PackedByteArray()   ## empty = all air, else 4096 cells: block ids, or indices into pal when pal is set
	var pal := PackedInt32Array()   ## palette of 16 bit block ids (pal[0] = air, up to 256 entries); empty = a byte is the id
	var n := 0                      ## non-air cells
	var loaded := true              ## false on a client until the server's copy arrived
	var want := COL | MESH          ## which products this chunk may build (streamed worlds switch them per distance)
	var col: ColumnStreamer.Col     ## streamed worlds: the column this chunk belongs to
	var dirty := 0
	var queued := false
	var job := -1                   ## WorkerThreadPool task id while a build is in flight
	var enc := PackedByteArray()    ## cached wire encoding
	var pending := PackedInt32Array()  ## edits (x, y, z, id) received before the chunk itself
	var wake := AABB()
	var has_wake := false
	var body: StaticBody3D          ## collision of solid blocks (Layers.WORLD)
	var pick: StaticBody3D          ## ray-only shapes of aimable non-solid blocks, ladders (Layers.PICK)
	var mesh_solid: MeshInstance3D
	var mesh_trans: MeshInstance3D

class SyncJob:
	signal finished
	var peer := 0
	var next := 0
	var sent := 0
	var acked := 0
	var idle := 0.0

var world: World
var _map_sea := 0              ## the sea level the map gave; while `sea` still equals it, only cells open to the sky count (no caves, tunnels or mines)
var sea := 0                   ## cells below this height that are not solid are water (0 = no sea); written by SeaLevel only
var size := SIZE              ## this world's size in blocks (a multiple of 16); SIZE is the default
var nx := NX
var ny := NY
var nz := NZ
var count := COUNT
var streaming := false        ## larger than the default: only columns near players are in memory
var streamer: ColumnStreamer
var _chunks: Array = []       ## Chunk, or null for a column that is not in memory (streamed worlds)
var _meshes := false          ## build render meshes (everything except a dedicated server)
var _remote := false          ## remote client: data arrives from the server
var _go := false              ## collision and meshing may start
var _finished := false
var _loaded := 0
var _ack_due := 0
var _queue: Array[int] = []
var _inflight := 0
var _boost := false          ## the main thread waits for the jobs (_flush_blocking): high priority, all worker threads
var _results: Array = []
var _mutex := Mutex.new()
var _out_by := 0
var _out_w := PackedInt32Array()   ## server: edits (chunk index, cell index, id) not yet sent
var _syncs: Array[SyncJob] = []
var _wake_q: Array[AABB] = []
var _wake_shape := BoxShape3D.new()
var _bounds: StaticBody3D
var _tokens := REQUEST_BURST
var _token_time := 0.0

func _init() -> void:
	for i in COUNT: _chunks.append(Chunk.new())

func setup(w: World) -> void:
	world = w
	if w != null and Net.is_server() and w.map != null:
		var want := WorldSize.resolve(w.map)
		if want != SIZE: configure(want)
	BlockTable.build()
	ChunkMesher.init_tables()
	_meshes = not Net.is_dedicated()
	_remote = Net.is_remote_client()
	if _remote:
		for c in _chunks: c.loaded = false
	if _meshes: BlockAtlas.materials()
	Net.on_server(Proto.BLOCK_REQ, _sv_block_req, [Proto.V3I, Proto.I], EDIT_RATE)
	Net.on_server(Proto.CHUNK_ACK, _sv_ack, [Proto.I], 120.0, false)
	Net.on_client(Proto.CHUNK, _cl_chunk)
	Net.on_client(Proto.BLOCK_DENY, _cl_deny)
	Net.on_client(Proto.WORLD_INFO, _cl_world_info)
	Net.on_client(Proto.COLUMN, _cl_column)
	Net.on_client(Proto.COLUMN_DROP, _cl_column_drop)
	Net.on_client(Proto.BLOCK_SETW, _cl_block_setw)
	if w == null or w.map.id != "void": _make_bounds()
	_apply_sea()
	if w != null and Net.is_client(): w.add_handler(BlockHandler.new())
	if _remote: Game.loading_progress.emit(0.0)

func _exit_tree() -> void:
	Proto.large = false
	for c in _chunks:
		if c != null and c.job >= 0: WorkerThreadPool.wait_for_task_completion(c.job); c.job = -1
	if streamer != null: streamer.shutdown()
	for j in _syncs: j.finished.emit()
	_syncs.clear()

## Switch to a streamed world of this size (before anything is generated or received).
func configure(sz: Vector3i) -> void:
	size = sz; nx = sz.x >> 4; ny = sz.y >> 4; nz = sz.z >> 4; count = nx * ny * nz
	streaming = sz != SIZE
	_chunks.clear()
	if streaming: _chunks.resize(count)
	else:
		for i in count: _chunks.append(Chunk.new())
	if _bounds != null: _make_bounds()
	if world != null and world.map != null: world.map.size = sz
	Proto.large = streaming
	_apply_sea()
	configured.emit()

## The map's own sea (Frontier) from the world size; a mode that writes `sea` later (flood) overrides it.
func _apply_sea() -> void:
	sea = world.map.sea_cells() if world != null and world.map != null else 0
	_map_sea = sea

# --- cells ----------------------------------------------------------------------------------------

## The session number world messages carry (0 without a world, as in unit tests).
func sess() -> int: return world.session if world != null else 0

func in_bounds(c: Vector3i) -> bool: return c.x >= 0 and c.y >= 0 and c.z >= 0 and c.x < size.x and c.y < size.y and c.z < size.z

## Chunk and origin helpers for the default size (static); chunk_at() and origin_of() follow this world's size.
static func chunk_index(c: Vector3i) -> int: return ((c.y >> 4) * NZ + (c.z >> 4)) * NX + (c.x >> 4)

static func cell_index(c: Vector3i) -> int: return (c.y & 15) * 256 + (c.z & 15) * 16 + (c.x & 15)

static func chunk_origin(ci: int) -> Vector3i: return Vector3i(ci % NX, ci / (NX * NZ), (ci / NX) % NZ) * CS

func chunk_at(c: Vector3i) -> int: return ((c.y >> 4) * nz + (c.z >> 4)) * nx + (c.x >> 4)

func origin_of(ci: int) -> Vector3i: return Vector3i(ci % nx, ci / (nx * nz), (ci / nx) % nz) * CS

func get_block(c: Vector3i) -> int:
	if not in_bounds(c): return 0
	var ch: Chunk = _chunks[chunk_at(c)]
	if ch == null or ch.data.is_empty(): return 0
	var b := ch.data[cell_index(c)]
	return b if ch.pal.is_empty() else ch.pal[b]

## False for a cell in a column that is not in memory (streamed worlds); air there reads as 0.
func is_loaded(c: Vector3i) -> bool: return in_bounds(c) and _chunks[chunk_at(c)] != null

## True when a position named by a spawn request is plausible: inside the world plus a margin (at least 400 m, as before).
func near_world(p: Vector3) -> bool:
	return p.is_finite() and p.x > -400.0 and p.z > -400.0 and p.x < maxf(400.0, size.x + 64.0) and p.z < maxf(400.0, size.z + 64.0) \
		and p.y > -10.0 and p.y < maxf(200.0, size.y + 72.0)

## True when the cell stops bodies. Air, water and ladders are not solid: ask this, never `get_block(c) != 0`.
func is_solid(c: Vector3i) -> bool: return BlockTable.solid[get_block(c)] == 1

## True when the cell holds water: a water block, or any open cell under the sea level of a flood (`sea`, flood/sea_level.gd).
func is_fluid(c: Vector3i) -> bool:
	var id := get_block(c)
	if BlockTable.fluid[id] == 1: return true
	if c.y >= sea or BlockTable.solid[id] == 1 or not in_bounds(c): return false
	if sea != _map_sea: return true   # a flood fills every open cell below its level
	for y in range(c.y + 1, size.y):   # the map's sea: a roof anywhere above keeps the cell dry (caves, tunnels, mines under hills)
		if BlockTable.solid[get_block(Vector3i(c.x, y, c.z))] == 1: return false
	return true

## y of the first non-solid cell above the highest solid block of the column (0 for an empty column).
func height_at(x: int, z: int) -> int:
	if x < 0 or z < 0 or x >= size.x or z >= size.z: return 0
	for y in range(size.y - 1, -1, -1):
		if BlockTable.solid[get_block(Vector3i(x, y, z))] == 1: return y + 1
	return 0

## The byte that stands for block `id` inside this chunk; a palette is created when an id of 256 or more appears.
func _local_id(ch: Chunk, id: int) -> int:
	if ch.pal.is_empty():
		if id < 256: return id
		var used := {}
		for b in ch.data: used[b] = true
		used.erase(0)
		var ids: Array = used.keys(); ids.sort()
		var map := PackedByteArray(); map.resize(256)
		var pal := PackedInt32Array([0])
		for b: int in ids: map[b] = pal.size(); pal.append(b)
		if not ids.is_empty():
			for k in VoxelCodec.CHUNK_BYTES: ch.data[k] = map[ch.data[k]]
		ch.pal = pal
	var k := ch.pal.find(id)
	if k >= 0: return k
	if ch.pal.size() >= 256: return -1
	ch.pal.append(id)
	return ch.pal.size() - 1

## The chunk's cells as block ids (what the mesher reads).
static func expanded(ch: Chunk) -> Variant:
	if ch.pal.is_empty() or ch.data.is_empty(): return ch.data
	var out := PackedInt32Array(); out.resize(VoxelCodec.CHUNK_BYTES)
	for k in VoxelCodec.CHUNK_BYTES: out[k] = ch.pal[ch.data[k]]
	return out

## Raw write. Returns the old id, or -1 when the cell already holds `id` or is out of range.
func _write(c: Vector3i, id: int) -> int:
	if not in_bounds(c): return -1
	var ch: Chunk = _chunks[chunk_at(c)]
	if ch == null: return -1
	var i := cell_index(c)
	if ch.data.is_empty():
		if id == 0: return -1
		ch.data.resize(VoxelCodec.CHUNK_BYTES)
	var local := _local_id(ch, id)
	if local < 0: return -1   # more than 256 different blocks in one chunk
	var old_local := ch.data[i]
	if old_local == local: return -1
	var old := old_local if ch.pal.is_empty() else ch.pal[old_local]
	ch.data[i] = local
	if old_local == 0: ch.n += 1
	elif local == 0: ch.n -= 1
	if not ch.enc.is_empty(): ch.enc = PackedByteArray()
	if ch.col != null: ch.col.dirty = true; ch.col.enc = PackedByteArray()
	return old

# --- generation -----------------------------------------------------------------------------------

func gen_set(c: Vector3i, id: int) -> void:
	var old := _write(c, id)
	if old >= 0 and _finished: _mark_cell(c, true, old, id)

func gen_fill(from: Vector3i, to: Vector3i, id: int) -> void:
	var lo := from.min(to).max(Vector3i.ZERO)
	var hi := from.max(to).min(size - Vector3i.ONE)
	for y in range(lo.y, hi.y + 1):
		for z in range(lo.z, hi.z + 1):
			for x in range(lo.x, hi.x + 1): gen_set(Vector3i(x, y, z), id)

## Server (and listen host): build collision for everything, then start meshing in the background.
func finish_generation() -> void:
	_finished = true; _go = true
	_mark_all(COL)
	_flush_blocking()
	if _meshes: _mark_all(MESH)
	for ck in nx * nz: region_loading.emit(ck, {})

func _mark_all(flags: int) -> void:
	for i in count:
		var ch: Chunk = _chunks[i]
		if ch != null and (ch.n > 0 or ch.body != null or ch.mesh_solid != null): _mark(i, flags)

# --- edits ----------------------------------------------------------------------------------------

## Server: apply and replicate. Returns false when nothing changed.
func set_block(c: Vector3i, id: int, by := 0) -> bool:
	if not BlockTable.valid(id): return false
	var old := _write(c, id)
	if old < 0: return false
	_changed(c, old, id, by)
	return true

## Server: an edit made for a player without a click of their own (undo, chips, blueprints, the AI server): like
## set_block, but falling debris counts a removal as the player's own hand, not as a cut of the map.
func set_block_hand(c: Vector3i, id: int, by := 0) -> bool:
	var ok := set_block(c, id, by)
	if ok and id == 0 and world != null and world.debris != null: world.debris.mark_hand(c)
	return ok

## Server: batch edit (explosions). Bedrock and cores survive being cleared.
func set_blocks(cells: Array, id: int, by := 0, hand := false) -> void:
	if not BlockTable.valid(id): return
	for c: Vector3i in cells:
		if id == 0 and BlockTable.protected_[get_block(c)] == 1: continue
		if hand: set_block_hand(c, id, by)
		else: set_block(c, id, by)

func _changed(c: Vector3i, old: int, id: int, by: int) -> void:
	_mark_cell(c, true, old, id)
	if BlockTable.coll[old] != BlockTable.coll[id]: _note_wake(c)   # props only fall or rise when collision changed
	if Net.is_server():
		if by != _out_by and not _out_w.is_empty(): _flush_edits()
		_out_by = by
		_out_w.append(chunk_at(c)); _out_w.append(cell_index(c)); _out_w.append(id)
		if old == BlockTable.tnt and BlockTable.tnt > 0 and world != null: _ignite(c, by)
	block_changed.emit(c, old, id, by)

func _ignite(c: Vector3i, by: int) -> void:
	var w_ref: WeakRef = weakref(world)
	get_tree().create_timer(TNT_DELAY).timeout.connect(func() -> void:
		var w := w_ref.get_ref() as World
		if w != null and w.is_inside_tree() and w.combat != null:
			w.combat.explode(Vector3(c) + Vector3(0.5, 0.5, 0.5), TNT_RADIUS, TNT_DAMAGE, by))

func _flush_edits() -> void:
	if _out_w.is_empty(): return
	if streaming: streamer.send_edits(_out_by, _out_w)
	else: Net.broadcast(Proto.BLOCK_SETW, [_out_by, _out_w, sess()], Proto.CH_WORLD)
	_out_w = PackedInt32Array()

## Client: predict the edit at once and ask the server. id 0 = break. The server answers with BLOCK_SET
## (kept) or BLOCK_DENY (reverted).
func request_block(c: Vector3i, id: int) -> void:
	if not in_bounds(c) or not BlockTable.valid(id): return
	if Net.is_server():
		Net.to_server(Proto.BLOCK_REQ, [c, id], Proto.CH_WORLD)
		return
	var now := Time.get_ticks_msec() / 1000.0
	_tokens = minf(REQUEST_BURST, _tokens + (now - _token_time) * REQUEST_RATE); _token_time = now
	if _tokens < 1.0: return   # stay inside the server's limit instead of predicting edits it would drop silently
	var old := _write(c, id)
	if old < 0: return
	_tokens -= 1.0
	_mark_cell(c, true, old, id)
	block_changed.emit(c, old, id, Net.my_id())
	Net.to_server(Proto.BLOCK_REQ, [c, id], Proto.CH_WORLD)

## Client: seconds until the edit throttle lets a request through (0 = now).
func request_wait() -> float:
	if Net.is_server(): return 0.0
	var t := minf(REQUEST_BURST, _tokens + (Time.get_ticks_msec() / 1000.0 - _token_time) * REQUEST_RATE)
	return maxf(1.0 - t, 0.0) / REQUEST_RATE

func _sv_block_req(peer: int, d: Array) -> void:
	var c: Vector3i = d[0]; var id: int = d[1]
	if not in_bounds(c):
		# never silent (gate item 34); the flash goes to the nearest cell inside
		if world != null: world.ping.notify(peer, "That is the edge of the world", Vector3(c.clamp(Vector3i.ZERO, size - Vector3i.ONE)) + Vector3(0.5, 0.5, 0.5), IMsg.NOTE_REFUSE)
		return
	var cur := get_block(c)
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or world == null or not _may_edit(p, c, id, cur):
		Net.send(peer, Proto.BLOCK_DENY, [c, cur, sess()], Proto.CH_WORLD)
		# the words and the cell (the notice flashes that block: the look of a refusal)
		if p != null and world != null: world.ping.notify(peer, Refusals.block(world, p, c, id, cur), Vector3(c) + Vector3(0.5, 0.5, 0.5), IMsg.NOTE_REFUSE)
		return
	if set_block(c, id, peer): hand_edited.emit(peer, c, cur, id)

func _may_edit(p: PlayerInfo, c: Vector3i, id: int, cur: int) -> bool:
	if not BlockTable.valid(id) or id == cur: return false
	if id == 0:
		if BlockTable.protected_[cur] == 1 or BlockTable.hidden[cur] == 1: return false
		if world.verbs != null and not world.verbs.dig.allows(p.id, c, cur): return false   # digging takes time in some modes
	else:
		if not (cur == 0 or BlockTable.fluid[cur] == 1) or BlockTable.hidden[id] == 1: return false
	var eye := world.players.eye(p)
	var near := eye.clamp(Vector3(c), Vector3(c) + Vector3.ONE)
	if eye.distance_to(near) > REACH: return false
	if id != 0 and BlockTable.solid[id] == 1 and world.players.overlaps_player(AABB(Vector3(c), Vector3.ONE)): return false
	return world.mode.can_edit_block(p, c, id)

func _cl_deny(d: Array) -> void:
	if Net.is_server() or d.size() < 3 or d[2] != sess(): return   # an answer of an earlier session must not write into this one
	_remote_write(d[0], d[1], 0)

func _remote_write(c: Vector3i, id: int, by: int) -> void:
	var ch: Chunk = _chunks[chunk_at(c)]
	if ch == null: return
	if not ch.loaded:
		ch.pending.append(c.x); ch.pending.append(c.y); ch.pending.append(c.z); ch.pending.append(id)
		return
	var old := _write(c, id)
	if old < 0: return
	_mark_cell(c, true, old, id)
	block_changed.emit(c, old, id, by)

# --- dirty tracking and background builds -----------------------------------------------------------

func _mark(i: int, flags: int, urgent := false) -> void:
	var ch: Chunk = _chunks[i]
	if ch == null: return
	if not _meshes: flags &= ~MESH
	flags &= ch.want
	if flags == 0: return
	ch.dirty |= flags
	if ch.queued: return
	ch.queued = true
	if urgent: _queue.push_front(i)
	else: _queue.append(i)

## A cell changed from `old` to `id`: its chunk needs a new mesh, and collision only when what the cell does to bodies
## changed (BlockTable.coll: air to water or water to air rebuilds nothing). Neighbours need a new mesh (borders,
## occlusion), and collision when they share a face and the collision class changed.
func _mark_cell(c: Vector3i, urgent: bool, old: int, id: int) -> void:
	if not _go: return
	var col := COL if BlockTable.coll[old] != BlockTable.coll[id] else 0
	var cx := c.x >> 4; var cy := c.y >> 4; var cz := c.z >> 4
	var lx := c.x & 15; var ly := c.y & 15; var lz := c.z & 15
	_mark((cy * nz + cz) * nx + cx, col | MESH, urgent)
	for dy in range(-1 if ly == 0 else 0, 2 if ly == 15 else 1):
		for dz in range(-1 if lz == 0 else 0, 2 if lz == 15 else 1):
			for dx in range(-1 if lx == 0 else 0, 2 if lx == 15 else 1):
				if dx == 0 and dy == 0 and dz == 0: continue
				var nx_ := cx + dx; var ny_ := cy + dy; var nz_ := cz + dz
				if nx_ < 0 or ny_ < 0 or nz_ < 0 or nx_ >= nx or ny_ >= ny or nz_ >= nz: continue
				var face := absi(dx) + absi(dy) + absi(dz) == 1
				_mark((ny_ * nz + nz_) * nx + nx_, MESH | (col if face else 0), urgent)

func _gather(i: int) -> Array:
	var o := origin_of(i) / CS
	var src := []
	for dy in range(-1, 2):
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var n := o + Vector3i(dx, dy, dz)
				if n.x < 0 or n.z < 0 or n.x >= nx or n.z >= nz or n.y >= ny: src.append(PackedByteArray())
				elif n.y < 0: src.append(ChunkMesher.solid_fill())
				else:
					var nc: Chunk = _chunks[(n.y * nz + n.z) * nx + n.x]
					src.append(PackedByteArray() if nc == null else expanded(nc))
	return src

func _pump(max_jobs: int) -> void:
	if not _go: return
	var deferred: Array[int] = []
	while _inflight < max_jobs and not _queue.is_empty():
		var i: int = _queue.pop_front()
		var ch: Chunk = _chunks[i]
		if ch == null: continue
		if ch.job >= 0: deferred.append(i); continue
		ch.queued = false
		var flags := ch.dirty & ch.want
		if flags == 0:
			ch.dirty = 0
			continue
		ch.dirty = 0
		if ch.n == 0:  # no cells, no faces
			_clear_chunk(ch, flags)
			continue
		var src := _gather(i)
		ch.job = WorkerThreadPool.add_task(_run_job.bind(ch, i, src, flags), _boost or Game.loading_up, "voxel chunk")
		_inflight += 1
	_queue.append_array(deferred)

func _run_job(ch: Chunk, i: int, src: Array, flags: int) -> void:
	var pad := ChunkMesher.make_pad(src)
	var out := ChunkMesher.build(pad, flags & MESH != 0)
	_mutex.lock()
	_results.append([ch, i, flags, out])
	_mutex.unlock()

func _clear_chunk(ch: Chunk, flags: int) -> void:
	if flags & COL:
		if ch.body: ch.body.queue_free(); ch.body = null
		if ch.pick: ch.pick.queue_free(); ch.pick = null
	if flags & MESH:
		if ch.mesh_solid: ch.mesh_solid.queue_free(); ch.mesh_solid = null
		if ch.mesh_trans: ch.mesh_trans.queue_free(); ch.mesh_trans = null

func _drain(budget_us: int) -> void:
	var start := Time.get_ticks_usec()
	while true:
		_mutex.lock()
		var r: Array = _results.pop_front() if not _results.is_empty() else []
		_mutex.unlock()
		if r.is_empty(): return
		_apply(r[0], r[1], r[2], r[3])
		if budget_us > 0 and Time.get_ticks_usec() - start > budget_us: return

func _apply(ch: Chunk, i: int, flags: int, out: Dictionary) -> void:
	if ch.job >= 0: WorkerThreadPool.wait_for_task_completion(ch.job); ch.job = -1
	_inflight -= 1
	if _chunks[i] != ch: return   # the column was unloaded while the build ran
	flags &= ch.want
	var origin := Vector3(origin_of(i))
	if flags & COL:
		ch.body = _set_body(ch.body, out.col, Layers.WORLD, origin)
		ch.pick = _set_body(ch.pick, out.pick, Layers.PICK, origin)
		if ch.has_wake:
			_wake_q.append(ch.wake); ch.has_wake = false
	if flags & MESH:
		var bufs: Array = out.bufs
		ch.mesh_solid = _set_mesh(ch.mesh_solid, origin, [bufs[0], bufs[1]], [0, 1], true)
		ch.mesh_trans = _set_mesh(ch.mesh_trans, origin, [bufs[2], bufs[3]], [2, 3], false)
	if ch.dirty != 0 and not ch.queued:
		ch.queued = true; _queue.append(i)

## Creates, updates or frees one chunk collision body from its triangles.
func _set_body(body: StaticBody3D, tris: PackedVector3Array, layer: int, origin: Vector3) -> StaticBody3D:
	if tris.is_empty():
		if body: body.queue_free()
		return null
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(tris)
	if body == null:
		body = StaticBody3D.new()
		body.collision_layer = layer; body.collision_mask = 0
		body.set_meta("kind", "block")
		body.position = origin
		body.add_child(CollisionShape3D.new())
		add_child(body)
	(body.get_child(0) as CollisionShape3D).shape = shape
	return body

func _set_mesh(mi: MeshInstance3D, origin: Vector3, bufs: Array, mats: Array, shadows: bool) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	var materials: Array[ShaderMaterial] = BlockAtlas.materials().duplicate()
	materials.append(WaterLook.material())   # index 3: water
	for k in bufs.size():
		var b: ChunkMesher.Buf = bufs[k]
		if b.pos.is_empty(): continue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b.arrays())
		mesh.surface_set_material(mesh.get_surface_count() - 1, materials[mats[k]])
	if mesh.get_surface_count() == 0:
		if mi: mi.queue_free()
		return null
	if mi == null:
		mi = MeshInstance3D.new()
		mi.position = origin
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	mi.mesh = mesh
	return mi

## Blocks until every pending build finished (server start-up, loading a save).
func _flush_blocking() -> void:
	_boost = true
	while not _queue.is_empty() or _inflight > 0 or not _results.is_empty():
		_pump(OS.get_processor_count())
		_drain(0)
		if _inflight > 0: OS.delay_usec(300)
	_boost = false

func _process(dt: float) -> void:
	_pump(12)
	_drain(FRAME_BUDGET_US)
	_pump(12)
	if streamer != null: streamer.process(dt)
	if Net.is_server():
		_flush_edits()
		_run_syncs(dt)
	if _ack_due > 0:
		Net.to_server(Proto.CHUNK_ACK, [_ack_due], Proto.CH_WORLD)
		_ack_due = 0

# --- waking props ---------------------------------------------------------------------------------

func _note_wake(c: Vector3i) -> void:
	if not Net.is_server(): return
	var ch: Chunk = _chunks[chunk_at(c)]
	if ch == null: return
	var box := AABB(Vector3(c), Vector3.ONE)
	ch.wake = ch.wake.merge(box) if ch.has_wake else box
	ch.has_wake = true

func _physics_process(_dt: float) -> void:
	if _wake_q.is_empty() or not is_inside_tree(): return
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _wake_shape; q.collision_mask = Layers.PROPS
	var left := 8
	while left > 0 and not _wake_q.is_empty():
		var box: AABB = _wake_q.pop_front()
		_wake_shape.size = box.size + Vector3.ONE * 0.5
		q.transform = Transform3D(Basis(), box.get_center())
		for r in space.intersect_shape(q, 64):
			var b := r.collider as RigidBody3D
			if b: b.sleeping = false
		left -= 1

# --- streaming ------------------------------------------------------------------------------------

## Server: stream every chunk to `peer`, a few per frame, with a window of unacknowledged chunks. Returns
## when all chunks were acknowledged or the peer is gone. Edits made meanwhile reach the peer through
## BLOCK_SET (the client queues edits for chunks it has not received yet).
func sync_to(peer: int) -> void:
	if peer == 1 or not Net.is_server() or not (peer in Net.peers()): return
	if streaming:
		await streamer.sync_peer(peer)
		return
	var j := SyncJob.new(); j.peer = peer
	_syncs.append(j)
	await j.finished

func _run_syncs(dt: float) -> void:
	for j: SyncJob in _syncs.duplicate():
		if not (j.peer in Net.peers()):
			_end_sync(j); continue
		var before := j.acked
		var sent_now := 0
		while j.next < count and j.sent - j.acked < WINDOW and sent_now < PER_FRAME:
			var ch: Chunk = _chunks[j.next]
			if ch.enc.is_empty(): ch.enc = VoxelCodec.encode(ch.data, ch.pal)
			Net.send(j.peer, Proto.CHUNK, [j.next, ch.enc, sess()], Proto.CH_WORLD)
			j.next += 1; j.sent += 1; sent_now += 1
		j.idle = 0.0 if (j.acked != before or sent_now > 0) else j.idle + dt
		if j.acked >= count or j.idle > SYNC_TIMEOUT: _end_sync(j)

func _end_sync(j: SyncJob) -> void:
	_syncs.erase(j)
	j.finished.emit()

func _sv_ack(peer: int, d: Array) -> void:
	if streaming:
		if streamer != null: streamer.on_ack(peer, clampi(d[0], 0, 64))
		return
	for j in _syncs:
		if j.peer == peer: j.acked = mini(j.sent, j.acked + clampi(d[0], 0, WINDOW * 2))

func _cl_chunk(d: Array) -> void:
	if Net.is_server() or streaming or d.size() < 3 or d[2] != sess(): return
	var i: int = d[0]
	var dec: Variant = VoxelCodec.decode_full(d[1])
	if i < 0 or i >= COUNT or dec == null: return
	var data: PackedByteArray = dec[0]
	var ch: Chunk = _chunks[i]
	_ack_due += 1
	if ch.loaded: return
	ch.data = data; ch.pal = dec[1]; ch.n = VoxelCodec.solid_count(data); ch.loaded = true; ch.enc = PackedByteArray()
	for k in range(0, ch.pending.size(), 4):
		_write(Vector3i(ch.pending[k], ch.pending[k + 1], ch.pending[k + 2]), ch.pending[k + 3])
	ch.pending = PackedInt32Array()
	_loaded += 1
	Game.loading_progress.emit(float(_loaded) / COUNT)
	if _loaded == COUNT: _start_remote()

## Client: the server announces the size of this world (before any chunk). Seed and map are for the far terrain.
func _cl_world_info(d: Array) -> void:
	if Net.is_server() or d.size() < 6 or d[5] != sess(): return
	var sz: Vector3i = d[0]
	if sz != size: configure(sz)
	seed_value = d[1]
	if sz != SIZE:
		streamer = ColumnStreamer.new(self, null)
		streamer.init_client(d[2], d[3], d[4])
		_go = true; _finished = true
	if world != null and world.map != null: world.map.seed_value = seed_value
	if sz != SIZE and not Net.is_server(): Game.loading_progress.emit(0.0)

func _cl_column(d: Array) -> void:
	if Net.is_server() or streamer == null or d.size() < 3 or d[2] != sess(): return
	streamer.client_column(d[0], d[1])

func _cl_column_drop(d: Array) -> void:
	if Net.is_server() or streamer == null or d.size() < 2 or d[1] != sess(): return
	streamer.client_drop(d[0])

## Edits are (chunk index, cell index, id) triples: no coordinate limit, ids up to 65535.
func _cl_block_setw(d: Array) -> void:
	if Net.is_server() or d.size() < 3 or d[2] != sess(): return
	var b: PackedInt32Array = d[1]
	for i in range(0, b.size() - 2, 3):
		var ci := b[i]; var k := b[i + 1]
		if ci < 0 or ci >= count or k < 0 or k >= VoxelCodec.CHUNK_BYTES: continue
		_remote_write(origin_of(ci) + Vector3i(k & 15, k >> 8, (k >> 4) & 15), b[i + 2], d[0])

func _start_remote() -> void:
	_finished = true; _go = true
	var cam := get_viewport().get_camera_3d()
	var at := cam.global_position if cam else Vector3(SIZE) * 0.5
	var order: Array[int] = []
	for i in COUNT: if _chunks[i].n > 0: order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		return (Vector3(chunk_origin(a)) + Vector3.ONE * 8.0).distance_squared_to(at) < (Vector3(chunk_origin(b)) + Vector3.ONE * 8.0).distance_squared_to(at))
	for i in order: _mark(i, COL | MESH)

## True once collision (and on clients the first full mesh pass) is complete.
func is_idle() -> bool: return _queue.is_empty() and _inflight == 0 and _results.is_empty()

## Server: stream the generated world from here on (called by World instead of MapDef.generate for large worlds).
func begin_stream(map: MapDef, seed_v: int) -> void:
	seed_value = seed_v
	_finished = true; _go = true
	streamer = ColumnStreamer.new(self, map)
	streamer.init_server(seed_v)

var seed_value := 0

## Non-streamed generation of a column-based map (small sizes, tests): every column in order.
func generate_columns(m: MapDef, seed_v: int) -> void:
	for cz in nz:
		for cx in nx:
			var arr := m.column(cx, cz, size, seed_v)
			for cy in ny:
				var ch: Chunk = _chunks[(cy * nz + cz) * nx + cx]
				ch.data = arr[cy]; ch.n = VoxelCodec.solid_count(ch.data)

## Drop everything the chunk owns (nodes) before it leaves memory.
func free_chunk(ch: Chunk) -> void:
	_clear_chunk(ch, COL | MESH)
	ch.dirty = 0

## Region key (a 16 x 16 column of any height) of a cell, for the pin and region_* APIs.
func region_key(c: Vector3i) -> int: return clampi(c.z >> 4, 0, nz - 1) * nx + clampi(c.x >> 4, 0, nx - 1)

## Server: keep a region loaded with no player near, see ColumnStreamer.pin_region. Default worlds are always loaded.
func pin_region(key: int, owner: String, reason := "", level := 1) -> bool:
	return streamer.pin_region(key, owner, reason, level) if streamer != null else key >= 0 and key < nx * nz

func unpin_region(key: int, owner: String) -> void:
	if streamer != null: streamer.unpin_region(key, owner)

func pinned_regions() -> Array: return streamer.pins() if streamer != null else []
func region_cost() -> Dictionary: return streamer.cost() if streamer != null else {"loaded": nx * nz}
func region_last_active(key: int) -> int: return streamer.last_active(key) if streamer != null else int(Time.get_unix_time_from_system())

## Columns in memory (streamed worlds) or all of them.
func loaded_columns() -> int: return streamer.cols.size() if streamer != null else nx * nz

# --- bounds ---------------------------------------------------------------------------------------

## Invisible walls so nobody can leave the map sideways.
func _make_bounds() -> void:
	if _bounds != null: _bounds.queue_free()
	_bounds = StaticBody3D.new(); _bounds.name = "Bounds"
	_bounds.collision_layer = Layers.WORLD; _bounds.collision_mask = 0
	_bounds.set_meta("kind", "decor")
	var h := 400.0; var t := 2.0
	var w := float(size.x); var l := float(size.z)
	for r: Array in [[Vector3(-t / 2, 0, l / 2), Vector3(t, h, l + 2 * t)], [Vector3(w + t / 2, 0, l / 2), Vector3(t, h, l + 2 * t)],
			[Vector3(w / 2, 0, -t / 2), Vector3(w + 2 * t, h, t)], [Vector3(w / 2, 0, l + t / 2), Vector3(w + 2 * t, h, t)]]:
		var cs := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = r[1]
		cs.shape = b; cs.position = r[0]
		_bounds.add_child(cs)
	add_child(_bounds)

# --- persistence ----------------------------------------------------------------------------------

func _keys() -> Array:
	var keys := []
	for b in Registry.blocks: keys.append(b.key)
	return keys

func content_hash() -> int:
	var h := 17
	for i in count:
		var ch: Chunk = _chunks[i]
		if ch != null and ch.n > 0: h = (h * 31 + hash(ch.data) + (hash(ch.pal) if not ch.pal.is_empty() else 0) + i) & 0x7fffffff
	return h

## Hash of one column's blocks in memory (0 when it is not loaded); server and client compare these.
func column_hash(ck: int) -> int:
	var cx := ck % nx_cols(); var cz := ck / nx_cols()
	var h := 17
	for cy in ny:
		var ch: Chunk = _chunks[(cy * nz + cz) * nx + cx]
		if ch == null: return 0
		if ch.n > 0: h = (h * 31 + hash(ch.data) + (hash(ch.pal) if not ch.pal.is_empty() else 0) + cy) & 0x7fffffff
	return h

func nx_cols() -> int: return nx

func save_to(path: String) -> Error:
	if streaming: return streamer.save_pointer(path)
	var data: Array = []; var pals: Array = []
	for ch: Chunk in _chunks:
		data.append(ch.data if ch.n > 0 else PackedByteArray()); pals.append(ch.pal if ch.n > 0 else PackedInt32Array())
	return VoxelCodec.write_file(path, SIZE, _keys(), data, pals)

## Server, after finish_generation(): replace the world with a saved one and rebuild collision.
func load_from(path: String) -> Error:
	if streaming: return streamer.load_pointer(path)
	var r := VoxelCodec.read_file(path, SIZE)
	if r.has("error"): return r.error
	for i in COUNT:
		var ch: Chunk = _chunks[i]
		ch.data = r.chunks[i]; ch.pal = r.pals[i]; ch.n = VoxelCodec.solid_count(ch.data); ch.enc = PackedByteArray()
	_finished = true; _go = true
	_mark_all(COL | MESH)
	_flush_blocking()
	return OK
