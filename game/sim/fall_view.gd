class_name FallView
extends Node3D
## Cubes of loose blocks on their way down. The server clears the block at the top and writes it at the bottom after
## sqrt(2h/20) s; this draws the block in between with the same gravity and a puff of dust where it lands.
static var _meshes := {}
var world: World
var _items: Array = []   ## [node, from y, to y, time, duration, landing cell, block id]

static func clear_cache() -> void: _meshes.clear()

## A unit cube textured like block `id`, built by the chunk mesher so it matches the world exactly.
static func cube_mesh(id: int) -> ArrayMesh:
	if _meshes.has(id): return _meshes[id]
	var mid := PackedInt32Array()   # 32 bit cells: any block id
	mid.resize(VoxelCodec.CHUNK_BYTES)
	mid[0] = id
	var src := []
	for i in 27: src.append(PackedByteArray())
	src[13] = mid
	var out := ChunkMesher.build(ChunkMesher.make_pad(src), true)
	var mats: Array[ShaderMaterial] = BlockAtlas.materials()
	var mesh := ArrayMesh.new()
	var bufs: Array = out.bufs
	for k in 3:
		var b: ChunkMesher.Buf = bufs[k]
		if b.pos.is_empty(): continue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b.arrays())
		mesh.surface_set_material(mesh.get_surface_count() - 1, mats[k])
	_meshes[id] = mesh
	return mesh

func start(from: Vector3i, to: Vector3i, id: int, seconds: float) -> void:
	if Net.is_dedicated(): return
	var mi := MeshInstance3D.new()
	mi.mesh = cube_mesh(id)
	mi.position = Vector3(from)
	mi.scale = Vector3.ONE * 0.995
	add_child(mi)
	_items.append([mi, float(from.y), float(to.y), 0.0, seconds, to, id])

func _process(dt: float) -> void:
	var i := 0
	while i < _items.size():
		var it: Array = _items[i]
		it[3] += dt
		var mi: MeshInstance3D = it[0]
		var t: float = minf(it[3], it[4])
		mi.position.y = maxf(float(it[2]), float(it[1]) - 10.0 * t * t)
		if it[3] >= it[4] + 0.04:
			_landed(it)
			mi.queue_free()
			_items.remove_at(i)
		else:
			i += 1

func _landed(it: Array) -> void:
	var cell: Vector3i = it[5]
	var h := float(it[1]) - float(it[2])
	var pos := Vector3(cell) + Vector3(0.5, 0.0, 0.5)
	var col := Color(Registry.block(it[6]).color)
	Fx.dust(world, pos, col, int(3 + h), 0.45 + 0.1 * h, 0.8 + 0.2 * h, 0.2)
	if h >= 2.0: Sfx.play("land", pos, -6.0)
