class_name ReplayVoxels
extends Node3D
## OWNER H. Render-only copy of the block world for replays: chunk data from a keyframe, block edits from the event
## stream, meshes built on worker threads with the game's own ChunkMesher. No collision, no network.
const NX := 8
const NY := 3
const NZ := 8
const COUNT := 192

var chunks: Array = []           ## PackedByteArray per chunk, or PackedInt32Array when a chunk holds ids above 255
var focus := Vector3.ZERO
var radius := INF                ## chunks farther than this from focus are not meshed (end-screen replays)
var shadow: VoxelWorld           ## data-only VoxelWorld (never set up) so GfxEnv's grass and lamp lights can read the blocks
var _mesh: Array[MeshInstance3D] = []
var _trans: Array[MeshInstance3D] = []
var _dirty := {}                 ## chunk index -> true
var _job := {}                   ## chunk index -> task id
var _results: Array = []
var _mutex := Mutex.new()
var _queue: Array[int] = []

func _init() -> void:
	chunks.resize(COUNT); _mesh.resize(COUNT); _trans.resize(COUNT)
	for i in COUNT: chunks[i] = PackedByteArray()
	shadow = VoxelWorld.new()

func _ready() -> void:
	BlockTable.build()
	ChunkMesher.init_tables()

## Replace everything with the chunk data of a keyframe (copied: edits must not reach the keyframe, it is loaded again when seeking back).
func load_chunks(src: Array) -> void:
	_wait_all()
	for i in COUNT:
		var d: Variant = src[i]
		if (d as PackedByteArray).size() == 8192:   # 16 bit ids (see ReplayRecorder._chunk_bytes)
			var w := PackedInt32Array(); w.resize(4096)
			for k in 4096: w[k] = d[k * 2] | (d[k * 2 + 1] << 8)
			d = w
		else: d = (d as PackedByteArray).duplicate()
		chunks[i] = d
		_shadow_chunk(i, d)
		_dirty[i] = true
	_requeue()

func _requeue() -> void:
	_queue.clear()
	for i: int in _dirty.keys():
		if chunks[i].is_empty():
			_set_mesh(i, null, null); _dirty.erase(i); continue
		if _in_range(i): _queue.append(i)
	_queue.sort_custom(func(a: int, b: int) -> bool: return _centre(a).distance_squared_to(focus) < _centre(b).distance_squared_to(focus))

func _centre(i: int) -> Vector3:
	return Vector3((i % NX) * 16 + 8, (i / (NX * NZ)) * 16 + 8, ((i / NX) % NZ) * 16 + 8)

func _in_range(i: int) -> bool: return radius == INF or _centre(i).distance_to(focus) <= radius + 14.0

## The shadow world keeps the same blocks (with a palette when ids above 255 occur).
func _shadow_chunk(i: int, d: Variant) -> void:
	var ch: VoxelWorld.Chunk = shadow._chunks[i]
	if d is PackedByteArray:
		ch.data = d.duplicate(); ch.pal = PackedInt32Array(); ch.n = VoxelCodec.solid_count(d); return
	ch.data = PackedByteArray(); ch.pal = PackedInt32Array(); ch.n = 0
	var o := shadow.origin_of(i)
	for k in 4096:
		if d[k] != 0: shadow._write(o + Vector3i(k & 15, k >> 8, (k >> 4) & 15), d[k])

## Edits with ids above 255: (cell, id) pairs, cell = (y * 128 + z) * 128 + x.
func apply_wide(pairs: PackedInt32Array) -> void:
	for k in range(0, pairs.size() - 1, 2): _edit(pairs[k], pairs[k + 1])
	_requeue()

## Packed edits: (((y * 128 + z) * 128 + x) << 8) | id.
func apply(packed: PackedInt32Array) -> void:
	for v in packed: _edit(v >> 8, v & 255)
	_requeue()

func _edit(cell: int, id: int) -> void:
	var x := cell & 127; var z := (cell >> 7) & 127; var y := cell >> 14
	var ci := ((y >> 4) * NZ + (z >> 4)) * NX + (x >> 4)
	var d: Variant = chunks[ci]
	if d.is_empty():
		if id == 0: return
		d = PackedByteArray(); d.resize(4096)
	if id > 255 and d is PackedByteArray:   # this chunk needs 32 bit cells from now on
		var w := PackedInt32Array(); w.resize(4096)
		for k in 4096: w[k] = d[k]
		d = w
	d[(y & 15) * 256 + (z & 15) * 16 + (x & 15)] = id
	chunks[ci] = d
	shadow._write(Vector3i(x, y, z), id)
	shadow.block_changed.emit(Vector3i(x, y, z), 0, id, 0)
	_dirty[ci] = true
	var lx := x & 15; var ly := y & 15; var lz := z & 15
	var cx := x >> 4; var cy := y >> 4; var cz := z >> 4
	for dy in range(-1 if ly == 0 else 0, 2 if ly == 15 else 1):
		for dz in range(-1 if lz == 0 else 0, 2 if lz == 15 else 1):
			for dx in range(-1 if lx == 0 else 0, 2 if lx == 15 else 1):
				var nx := cx + dx; var ny := cy + dy; var nz := cz + dz
				if nx < 0 or ny < 0 or nz < 0 or nx >= NX or ny >= NY or nz >= NZ: continue
				_dirty[(ny * NZ + nz) * NX + nx] = true

func idle() -> bool: return _queue.is_empty() and _job.is_empty() and _results.is_empty()

## Starts and collects jobs. Call every frame; `blocking` waits until nothing is left (offline rendering).
func pump(max_jobs := 6, budget_us := 4000, blocking := false) -> void:
	while true:
		var deferred: Array[int] = []
		while _job.size() < max_jobs and not _queue.is_empty():
			var i: int = _queue.pop_front()
			if not _dirty.has(i): continue
			if _job.has(i): deferred.append(i); continue
			_dirty.erase(i)
			var src := _gather(i)
			_job[i] = WorkerThreadPool.add_task(_run.bind(i, src), false, "replay chunk")
		_queue.append_array(deferred)
		var start := Time.get_ticks_usec()
		while true:
			_mutex.lock()
			var r: Array = _results.pop_front() if not _results.is_empty() else []
			_mutex.unlock()
			if r.is_empty(): break
			WorkerThreadPool.wait_for_task_completion(_job[r[0]]); _job.erase(r[0])
			_apply(r[0], r[1])
			if not blocking and Time.get_ticks_usec() - start > budget_us: break
		if not blocking or (_queue.is_empty() and _job.is_empty()): return
		OS.delay_usec(200)

func _gather(i: int) -> Array:
	var o := Vector3i(i % NX, i / (NX * NZ), (i / NX) % NZ)
	var src := []
	for dy in range(-1, 2):
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var n := o + Vector3i(dx, dy, dz)
				if n.x < 0 or n.z < 0 or n.x >= NX or n.z >= NZ or n.y >= NY: src.append(PackedByteArray())
				elif n.y < 0: src.append(ChunkMesher.solid_fill())
				else: src.append(chunks[(n.y * NZ + n.z) * NX + n.x])
	return src

func _run(i: int, src: Array) -> void:
	var out := ChunkMesher.build(ChunkMesher.make_pad(src), true)
	_mutex.lock(); _results.append([i, out]); _mutex.unlock()

func _apply(i: int, out: Dictionary) -> void:
	var bufs: Array = out.bufs
	var mats := BlockAtlas.materials()
	var solid := ArrayMesh.new(); var trans := ArrayMesh.new()
	for k in 3:
		var b: ChunkMesher.Buf = bufs[k]
		if b.pos.is_empty(): continue
		var m := trans if k == 2 else solid
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b.arrays())
		m.surface_set_material(m.get_surface_count() - 1, mats[k])
	_set_mesh(i, solid if solid.get_surface_count() > 0 else null, trans if trans.get_surface_count() > 0 else null)

func _set_mesh(i: int, solid: Mesh, trans: Mesh) -> void:
	for pair: Array in [[_mesh, solid, true], [_trans, trans, false]]:
		var arr: Array = pair[0]
		var m: Mesh = pair[1]
		if m == null:
			if arr[i] != null: (arr[i] as Node).queue_free(); arr[i] = null
			continue
		if arr[i] == null:
			var mi := MeshInstance3D.new()
			mi.position = Vector3((i % NX) * 16, (i / (NX * NZ)) * 16, ((i / NX) % NZ) * 16)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if pair[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi); arr[i] = mi
		(arr[i] as MeshInstance3D).mesh = m

func _wait_all() -> void:
	for i: int in _job.keys(): WorkerThreadPool.wait_for_task_completion(_job[i])
	_job.clear(); _results.clear(); _queue.clear()

func _exit_tree() -> void:
	_wait_all()
	if is_instance_valid(shadow): shadow.free()
