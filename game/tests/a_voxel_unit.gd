extends Node
## Voxel unit test (no network): generation, chunk encode/decode round trip with queued edits, save/load,
## bounds and edit rules, collision after finish_generation and after an edit.
## Run: ./gd run -- --no-ui --no-save --test=res://tests/a_voxel_unit.gd
var _fails := 0

func _check(ok: bool, what: String) -> void:
	print("[a_unit] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func() -> void: print("[a_unit] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _world() -> VoxelWorld:
	var v := VoxelWorld.new(); add_child(v); v.setup(null)
	return v

func _terrain(v: VoxelWorld) -> void:
	var grass := Registry.block_id("grass"); var dirt := Registry.block_id("dirt")
	var stone := Registry.block_id("stone"); var bedrock := Registry.block_id("bedrock")
	for z in 128:
		for x in 128:
			var h := 20 + int(4.0 * sin(x * 0.1) * cos(z * 0.13))
			v.gen_set(Vector3i(x, 0, z), bedrock)
			for y in range(1, h - 3): v.gen_set(Vector3i(x, y, z), stone)
			for y in range(maxi(1, h - 3), h): v.gen_set(Vector3i(x, y, z), dirt)
			v.gen_set(Vector3i(x, h, z), grass)
	v.gen_fill(Vector3i(10, 30, 10), Vector3i(14, 34, 14), Registry.block_id("glass"))
	v.gen_fill(Vector3i(20, 30, 10), Vector3i(24, 34, 14), Registry.block_id("leaves"))

func _wait_idle(v: VoxelWorld) -> void:
	for i in 600:
		if v.is_idle(): return
		await get_tree().process_frame

func _ray_down(v: VoxelWorld, x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 60, z), Vector3(x, -5, z), Layers.WORLD)
	var h := v.get_world_3d().direct_space_state.intersect_ray(q)
	return h.position.y if not h.is_empty() else -999.0

func _run() -> void:
	var a := _world()
	_check(a.in_bounds(Vector3i(127, 47, 127)) and not a.in_bounds(Vector3i(128, 0, 0)) and not a.in_bounds(Vector3i(0, -1, 0)), "in_bounds")
	_terrain(a)
	var t0 := Time.get_ticks_msec()
	a.finish_generation()
	print("[a_unit] finish_generation (collision, ", OS.get_processor_count(), " cores): ", Time.get_ticks_msec() - t0, " ms")
	_check(a.get_block(Vector3i(5, 0, 5)) == Registry.block_id("bedrock"), "get_block bedrock")
	_check(a.get_block(Vector3i(-1, 5, 5)) == 0 and a.get_block(Vector3i(5, 99, 5)) == 0, "get_block out of range is air")
	var h := 20 + int(4.0 * sin(50 * 0.1) * cos(60 * 0.13))
	_check(a.height_at(50, 60) == h + 1, "height_at (%d vs %d)" % [a.height_at(50, 60), h + 1])
	var hash_a := a.content_hash()
	_check(hash_a != 0 and hash_a == a.content_hash(), "content_hash stable")

	# physics collision exists for the terrain
	await get_tree().physics_frame
	await get_tree().physics_frame
	var y := _ray_down(a, 50.5, 60.5)
	_check(absf(y - (h + 1)) < 0.01, "collision top at %.2f (expected %d)" % [y, h + 1])
	_check(_ray_down(a, 12.5, 12.5) > 34.5, "glass collides")

	# round trip through the wire format, with edits that arrive before their chunks
	var b := _world()
	b._remote = true
	for c in b._chunks: c.loaded = false
	var c1 := Vector3i(50, h, 60); var c2 := Vector3i(51, h + 1, 60)
	var edit := PackedInt32Array([b.chunk_at(c1), VoxelWorld.cell_index(c1), 0, b.chunk_at(c2), VoxelWorld.cell_index(c2), Registry.block_id("brick")])
	b._cl_block_setw([7, edit, 0])
	var order := range(VoxelWorld.COUNT); order.reverse()
	var t1 := Time.get_ticks_usec()
	var bytes := 0
	for i: int in order:
		var enc := VoxelCodec.encode(a._chunks[i].data, a._chunks[i].pal)
		bytes += enc.size()
		b._cl_chunk([i, enc, 0])
	print("[a_unit] encode+decode all chunks: ", (Time.get_ticks_usec() - t1) / 1000, " ms, ", bytes, " bytes on the wire")
	_check(b._loaded == VoxelWorld.COUNT, "all chunks decoded")
	_check(b.get_block(Vector3i(50, h, 60)) == 0 and b.get_block(Vector3i(51, h + 1, 60)) == Registry.block_id("brick"), "queued edits applied after chunk load")
	a.set_block(Vector3i(50, h, 60), 0); a.set_block(Vector3i(51, h + 1, 60), Registry.block_id("brick"))
	_check(a.content_hash() == b.content_hash(), "hash equal after round trip")
	_check(VoxelCodec.decode(PackedByteArray([9])) == null and VoxelCodec.decode(PackedByteArray([1])) == null, "decode rejects garbage")

	# save and load
	_check(a.save_to("user://a_unit.vx") == OK, "save_to")
	var c := _world()
	c.finish_generation()
	_check(c.load_from("user://a_unit.vx") == OK, "load_from")
	_check(c.content_hash() == a.content_hash(), "hash equal after save/load")
	var f := FileAccess.open("user://a_unit_bad.vx", FileAccess.WRITE); f.store_string("not a world file at all"); f.close()
	_check(c.load_from("user://a_unit_bad.vx") != OK and c.load_from("user://missing.vx") != OK, "load_from rejects bad files")
	_check(c.content_hash() == a.content_hash(), "failed load leaves the world untouched")

	# edits
	await _wait_idle(a)
	var cell := Vector3i(50, h + 1, 60)
	_check(a.set_block(cell, Registry.block_id("tnt")) and a.get_block(cell) == Registry.block_id("tnt"), "set_block")
	_check(not a.set_block(cell, Registry.block_id("tnt")), "set_block same id reports no change")
	_check(not a.set_block(Vector3i(200, 0, 0), 1) and not a.set_block(cell, 250), "set_block rejects bad cell and id")
	var seen := []
	a.block_changed.connect(func(cc: Vector3i, o: int, n: int, by: int) -> void: seen.append([cc, o, n, by]))
	a.set_blocks([Vector3i(5, 0, 5), Vector3i(5, 1, 5), cell], 0, 3)
	_check(a.get_block(Vector3i(5, 0, 5)) == Registry.block_id("bedrock") and a.get_block(Vector3i(5, 1, 5)) == 0, "set_blocks keeps bedrock")
	_check(seen.size() == 2 and seen[0][3] == 3, "block_changed emitted (%d)" % seen.size())
	await _wait_idle(a)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(absf(_ray_down(a, 50.5, 60.5) - h) < 0.01 or absf(_ray_down(a, 50.5, 60.5) - (h)) < 1.01, "collision follows edit (%.2f)" % _ray_down(a, 50.5, 60.5))
	a.set_block(Vector3i(50, 40, 60), Registry.block_id("stone"))
	await _wait_idle(a)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(absf(_ray_down(a, 50.5, 60.5) - 41.0) < 0.01, "collision of a placed block (%.2f)" % _ray_down(a, 50.5, 60.5))

	# mesh timing: one chunk, one full world
	var pad_src := a._gather(VoxelWorld.chunk_index(Vector3i(50, h, 60)))
	var best := 1e9
	for i in 5:
		var t2 := Time.get_ticks_usec()
		var pad := ChunkMesher.make_pad(pad_src)
		var out := ChunkMesher.build(pad, true)
		best = minf(best, (Time.get_ticks_usec() - t2) / 1000.0)
		if i == 4: print("[a_unit] surface chunk: ", (out.col as PackedVector3Array).size() / 6, " collision quads, ", (out.bufs[0] as ChunkMesher.Buf).pos.size() / 4, " opaque quads")
	print("[a_unit] one chunk pad+mesh+collision: %.2f ms (best of 5)" % best)
	_check(best < 8.0, "chunk remesh under 8 ms")

	print("[a_unit] ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	get_tree().quit(_fails)
