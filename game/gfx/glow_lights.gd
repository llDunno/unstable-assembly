class_name GlowLights
extends Node3D
## Real light for glowing blocks (lamp, neon): a small pool of omni lights is moved to the glow blocks nearest to
## the camera. The cell list is scanned chunk by chunk (natively, with PackedByteArray.find) and kept current from
## VoxelWorld.block_changed. Pool size follows the quality level: none on low.
const COLORS := {"lamp": Color(1.0, 0.82, 0.5), "neon_pink": Color(1.0, 0.3, 0.7), "neon_cyan": Color(0.3, 0.9, 1.0)}
var world: World
var _ids := {}               ## block id -> colour
var _cells := {}             ## Vector3i -> colour
var _lights: Array[OmniLight3D] = []
var _scan := 0
var _scan_done := false
var _t := 0.0

func _ready() -> void:
	name = "GlowLights"
	for k: String in COLORS: _ids[Registry.block_id(k)] = COLORS[k]
	world.voxels.block_changed.connect(_on_block)
	world.voxels.column_added.connect(_scan_column)     # streamed worlds: columns arrive and leave while the game runs, each is scanned as it comes
	world.voxels.column_dropped.connect(_drop_column)
	Config.setting_changed.connect(func(k: String): if Quality.is_key(k): _resize())
	_resize()

func _pool_size() -> int: return [0, 6, 12][Quality.level()]

func _resize() -> void:
	var n := _pool_size()
	while _lights.size() > n: _lights.pop_back().queue_free()
	while _lights.size() < n:
		var l := OmniLight3D.new(); l.omni_range = 10.0; l.light_energy = 0.0; l.shadow_enabled = false; l.omni_attenuation = 1.6
		add_child(l); _lights.append(l)

func _on_block(c: Vector3i, _old: int, new: int, _by: int) -> void:
	if _ids.has(new): _cells[c] = _ids[new]
	else: _cells.erase(c)

func _process(dt: float) -> void:
	if world == null or world.voxels == null: return
	if not _scan_done and not world.voxels.streaming and world.voxels.is_idle(): _scan_step()
	_t -= dt
	if _t > 0.0 or _lights.is_empty(): return
	_t = 0.2
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	var p := cam.global_position
	var near: Array = []
	for c: Vector3i in _cells:
		var d := Vector3(c).distance_squared_to(p)
		if d < 2500.0: near.append([d, c])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in _lights.size():
		var l := _lights[i]
		if i < near.size():
			var c: Vector3i = near[i][1]
			l.position = Vector3(c) + Vector3(0.5, 0.5, 0.5)
			l.light_color = _cells[c]; l.light_energy = 1.8
		else:
			l.light_energy = 0.0

func _scan_column(ck: int) -> void:
	var vox := world.voxels
	var cx := ck % vox.nx; var cz := ck / vox.nx
	for cy in vox.ny: _scan_chunk((cy * vox.nz + cz) * vox.nx + cx)

func _drop_column(ck: int) -> void:
	var vox := world.voxels
	for c: Vector3i in _cells.keys():
		if (c.z >> 4) * vox.nx + (c.x >> 4) == ck: _cells.erase(c)

func _scan_chunk(i: int) -> void:
	var vox := world.voxels
	var ch: VoxelWorld.Chunk = vox._chunks[i]
	if ch == null or ch.data.is_empty(): return
	var o := vox.origin_of(i)
	for id: int in _ids:
		var local := id if ch.pal.is_empty() else ch.pal.find(id)
		if local < 0: continue
		var k := ch.data.find(local)
		while k >= 0:
			_cells[o + Vector3i(k & 15, k >> 8, (k >> 4) & 15)] = _ids[id]
			k = ch.data.find(local, k + 1)

func _scan_step() -> void:
	var vox := world.voxels
	for k in 16:
		if _scan >= vox.count:
			_scan_done = true; return
		_scan_chunk(_scan)
		_scan += 1
