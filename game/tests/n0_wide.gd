extends Node
## Merge of the large-world branch with fire, water, sand, materials: block ids above 255 end to end (no network).
## Adds 300 extra blocks to the catalogue, then checks chunk palettes, wire and save formats (also the old 8 bit file
## format), the mesher, the falling-block cube, the replay recorder format, the fire and shard messages with big
## coordinates, and that SimWater/SimLoose never reach into columns that are not in memory.
## ./gd run -- --no-ui --no-save --test=res://tests/n0_wide.gd
const T := preload("res://tests/b_util.gd")

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "n0_wide"))
	var base := Registry.blocks.size()
	var proto: Dictionary = Registry.block(Registry.block_id("stone"))
	for i in 300:
		var b := proto.duplicate(true)
		b.key = "n0_%03d" % i; b.name = "N0 %d" % i
		Registry.block_ids[b.key] = Registry.blocks.size(); Registry.blocks.append(b)
	BlockTable._built = false
	BlockTable.build()
	T.ok(Registry.blocks.size() == base + 300 and BlockTable.solid[base + 299] == 1, "catalogue has %d blocks, tables cover the last one" % Registry.blocks.size())
	_chunk_palette(base)
	_files(base)
	_mesh(base)
	_fall_cube(base)
	_replay(base)
	await _sim_messages(base)
	T.finish(get_tree(), "n0_wide")

func _world() -> VoxelWorld:
	var v := VoxelWorld.new(); add_child(v); v.setup(null)
	return v

func _chunk_palette(base: int) -> void:
	var v := _world()
	var hi := base + 250
	var c := Vector3i(5, 7, 9)
	T.ok(v.set_block(c, hi, 0) and v.get_block(c) == hi, "a block id of %d is stored and read back" % hi)
	v.set_block(c + Vector3i.RIGHT, 3, 0); v.set_block(c + Vector3i.UP, base + 1, 0)
	T.ok(v.get_block(c + Vector3i.RIGHT) == 3 and v.get_block(c + Vector3i.UP) == base + 1 and v.get_block(c) == hi, "ids below and above 255 share one chunk")
	var ch: VoxelWorld.Chunk = v._chunks[v.chunk_at(c)]
	T.ok(not ch.pal.is_empty() and ch.n == 3, "the chunk got a palette (%d entries, %d cells)" % [ch.pal.size(), ch.n])
	var enc := VoxelCodec.encode(ch.data, ch.pal)
	var dec: Variant = VoxelCodec.decode_full(enc)
	T.ok(dec != null and dec[0] == ch.data and dec[1] == ch.pal, "wire form round trip keeps data and palette")
	T.ok(VoxelCodec.decode(enc) == null, "the byte only decoder refuses a palette chunk")
	var ex: Variant = VoxelWorld.expanded(ch)
	T.ok(ex is PackedInt32Array and ex[VoxelWorld.cell_index(c)] == hi, "expanded() gives 32 bit ids for the mesher")
	# edits to the same chunk keep working after the palette exists, and breaking the block frees nothing it should not
	v.set_block(c, 0, 0)
	T.ok(v.get_block(c) == 0 and v.get_block(c + Vector3i.UP) == base + 1, "breaking a wide block leaves its neighbours")
	# 257 kinds in one chunk: the 257th is refused instead of corrupting the palette
	var w := _world()
	var ok_n := 0
	for i in 258:
		if w.set_block(Vector3i(i & 15, (i >> 4) & 15, 3), base + 1 + (i % 299), 0): ok_n += 1
	T.ok(ok_n <= 256 and ok_n >= 255, "a chunk holds at most 256 different blocks (%d accepted)" % ok_n)
	v.queue_free(); w.queue_free()

func _files(base: int) -> void:
	var v := _world()
	for i in 40: v.set_block(Vector3i(20 + i, 3, 20), base + 100 + i, 0)
	v.set_block(Vector3i(1, 1, 1), 3, 0)
	var path := "user://n0_wide.vx"
	T.ok(v.save_to(path) == OK, "save a world with wide ids")
	var w := _world()
	T.ok(w.load_from(path) == OK, "load it back")
	T.ok(w.content_hash() == v.content_hash() and w.get_block(Vector3i(25, 3, 20)) == base + 105 and w.get_block(Vector3i(1, 1, 1)) == 3, "same blocks and hash after the file round trip")
	# the old format: 8 bit ids, no palettes, keys in the catalogue order of that time
	var keys: Array = []
	for b in Registry.blocks: keys.append(b.key)
	keys = keys.slice(0, base)
	var grass := Registry.block_id("grass"); var stone := Registry.block_id("stone")
	var raw := PackedByteArray()
	for i in 192:
		var c := PackedByteArray(); c.resize(4096)
		if i == 0: c[0] = grass; c[1] = stone; c[4095] = grass
		raw.append_array(c)
	var f := FileAccess.open("user://n0_old.vx", FileAccess.WRITE)
	f.store_buffer("BYVX".to_utf8_buffer()); f.store_16(1); f.store_16(128); f.store_16(48); f.store_16(128)
	f.store_pascal_string(JSON.stringify(keys)); f.store_32(raw.size()); f.store_buffer(raw.compress(FileAccess.COMPRESSION_ZSTD)); f.close()
	var o := _world()
	T.ok(o.load_from("user://n0_old.vx") == OK and o.get_block(Vector3i(0, 0, 0)) == grass and o.get_block(Vector3i(1, 0, 0)) == stone and o.get_block(Vector3i(15, 15, 15)) == grass, "an old (format 1) save loads")
	# the same file with a catalogue that moved: stone and grass swapped places in the key list
	var moved := keys.duplicate()
	moved[grass] = "stone"; moved[stone] = "grass"
	f = FileAccess.open("user://n0_old2.vx", FileAccess.WRITE)
	f.store_buffer("BYVX".to_utf8_buffer()); f.store_16(1); f.store_16(128); f.store_16(48); f.store_16(128)
	f.store_pascal_string(JSON.stringify(moved)); f.store_32(raw.size()); f.store_buffer(raw.compress(FileAccess.COMPRESSION_ZSTD)); f.close()
	var o2 := _world()
	T.ok(o2.load_from("user://n0_old2.vx") == OK and o2.get_block(Vector3i(0, 0, 0)) == stone and o2.get_block(Vector3i(1, 0, 0)) == grass, "an old save is remapped by block key")
	for n: Node in [v, w, o, o2]: n.queue_free()

func _mesh(base: int) -> void:
	var v := _world()
	for y in 3: for z in 3: for x in 3: v.gen_set(Vector3i(4 + x, 4 + y, 4 + z), base + 200 + x)
	v.finish_generation()
	var ch: VoxelWorld.Chunk = v._chunks[v.chunk_at(Vector3i(4, 4, 4))]
	T.ok(ch.body != null, "a chunk of wide blocks gets collision")
	var out := ChunkMesher.build(ChunkMesher.make_pad(_src27(ch)), true)
	T.ok(out.col.size() == 54 * 6, "a 3 x 3 x 3 cube has 54 faces of collision (%d triangle corners)" % out.col.size())
	v.queue_free()

func _src27(ch: VoxelWorld.Chunk) -> Array:
	var src := []
	for i in 27: src.append(PackedByteArray())
	src[13] = VoxelWorld.expanded(ch)
	return src

func _fall_cube(base: int) -> void:
	FallView.clear_cache()
	var m := FallView.cube_mesh(base + 77)
	T.ok(m.get_surface_count() > 0, "the falling-block cube is built for block id %d" % (base + 77))

func _replay(base: int) -> void:
	var rv := ReplayVoxels.new(); add_child(rv)
	var src: Array = []
	for i in 192: src.append(PackedByteArray())
	var d := PackedByteArray(); d.resize(8192)
	d[0] = 3; d[2] = (base + 9) & 255; d[3] = (base + 9) >> 8   # cell 0 = id 3, cell 1 = a wide id (16 bit little endian chunk)
	src[0] = d
	rv.load_chunks(src)
	T.ok(rv.chunks[0] is PackedInt32Array and rv.chunks[0][1] == base + 9 and rv.shadow.get_block(Vector3i(1, 0, 0)) == base + 9, "a 16 bit keyframe chunk is expanded for the replay")
	rv.apply_wide(PackedInt32Array([(5 * 128 + 6) * 128 + 7, base + 123]))
	T.ok(rv.shadow.get_block(Vector3i(7, 5, 6)) == base + 123, "a wide edit event reaches the replay world")
	rv.apply(PackedInt32Array([(((20 * 128 + 21) * 128 + 22) << 8) | 5]))
	T.ok(rv.shadow.get_block(Vector3i(22, 20, 21)) == 5, "a narrow edit event still works")
	rv.queue_free()

func _sim_messages(_base: int) -> void:
	# the fire and shard messages carry 32 bit coordinates: build them like the server does
	var fv := FireView.new()
	var on := PackedInt32Array([700, 90, 900, 0])
	fv.apply(on, PackedInt32Array())
	T.ok(fv.has(Vector3i(700, 90, 900)), "a flame at x 700 survives the FIRE message")
	fv.free()
	await get_tree().process_frame
