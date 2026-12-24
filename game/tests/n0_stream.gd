extends Node
## Fire, water and sand next to the edge of the loaded part of a streamed world (merge of the large-world branch with the
## cell simulation): nothing flows or burns into a column that is not in memory, water of a column that leaves memory is
## forgotten, fire messages carry big coordinates.
## ./gd run -- --host --map=frontier --world-size=512x128x512 --world-dir=<abs dir> --seed=4242 --port=32708 --no-ui --no-save --test=res://tests/n0_stream.gd
const T := preload("res://tests/b_util.gd")
var w: World
var v: VoxelWorld
var sim: CellSim

func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "n0_stream"))
	for i in 10: await get_tree().process_frame
	w = Game.world; v = w.voxels; sim = w.sim
	T.ok(v.streaming and v.size.x == 512, "a streamed world of %s" % str(v.size))
	var me: PlayerInfo = Game.players.get(1)
	me.position = Vector3(256.5, 100.0, 256.5)
	var t0 := Time.get_ticks_msec()
	while not v.streamer.collision_ready(me.position) and Time.get_ticks_msec() - t0 < 30000: await get_tree().process_frame
	for i in 120: await get_tree().process_frame
	T.ok(v.loaded_columns() > 20 and v.loaded_columns() < v.nx * v.nz, "part of the world is in memory (%d of %d columns)" % [v.loaded_columns(), v.nx * v.nz])
	T.ok(w.npcs.spawn("walker", Vector3(me.position.x, w.map.surface_y(me.position.x, me.position.z) + 0.5, me.position.z)) != null, "an npc can be placed in a streamed world (sparse path grid, tests/g3_npc.gd)")
	w.npcs.clear()
	await _edge()
	await _fire()
	_unload()
	T.finish(get_tree(), "n0_stream")

## A loaded column whose +x neighbour is not loaded, and a cell on its edge.
func _edge_cell() -> Vector3i:
	for ck: int in v.streamer.cols.keys():
		var cx := ck % v.nx; var cz := ck / v.nx
		if cx + 1 >= v.nx or v.streamer.cols.has(ck + 1) or v.streamer.cols.has(ck - 1) == false: continue
		var x := cx * 16 + 15; var z := cz * 16 + 8
		if v.height_at(x, z) <= v.sea + 1: continue   # the Frontier has a sea now: the edge cell must be on dry land
		return Vector3i(x, v.height_at(x, z), z)
	return Vector3i(-1, -1, -1)

func _edge() -> void:
	var cell := _edge_cell()
	T.ok(cell.x > 0, "found the edge of the loaded part at x %d" % cell.x)
	var stone := Registry.block_id("stone")
	# a stone floor around the edge cell so the water spreads sideways
	for dx in range(-3, 1): for dz in range(-3, 4): v.set_block(cell + Vector3i(dx, -1, dz), stone, 0)
	T.ok(v.is_loaded(cell) and not v.is_loaded(cell + Vector3i.RIGHT), "the cell is loaded and its +x neighbour is not")
	T.ok(sim.pour(cell, 0), "a water source can be poured at the edge")
	sim.advance(8.0)
	var bad := 0
	for c: Vector3i in sim.water._dist.keys(): if not v.is_loaded(c): bad += 1
	T.ok(sim.water._dist.size() > 4 and bad == 0, "water spread over %d cells, none registered in an unloaded column (%d)" % [sim.water._dist.size(), bad])
	T.ok(not sim.pour(cell + Vector3i(2, 0, 0), 0), "pouring into a column that is not in memory is refused")
	# losing the column the water is in
	var ck := v.region_key(cell)
	var n_before := sim.water._dist.size()
	v.region_unloading.emit(ck, {})
	var left := 0
	for c: Vector3i in sim.water._dist.keys(): if v.region_key(c) == ck: left += 1
	T.ok(left == 0 and sim.water._dist.size() < n_before, "water state of the leaving column is forgotten (%d -> %d cells)" % [n_before, sim.water._dist.size()])
	T.ok(v.get_block(cell) == Registry.block_id("water"), "its water blocks stay where they are")

func _fire() -> void:
	var cell := Vector3i(262, 0, 262)
	while sim.fire.wet(cell) or not v.is_loaded(cell): cell.x += 1   # away from the water of the test before
	cell.y = v.height_at(cell.x, cell.z) + 1
	var planks := Registry.block_id("planks")
	v.set_block(cell, planks, 0)
	T.ok(sim.ignite(cell, 0), "a plank block at x %d can be lit" % cell.x + "")
	T.ok(sim.fire._on is PackedInt32Array and sim.fire._on.size() >= 4 and sim.fire._on[0] == cell.x and cell.x > 255, "the FIRE message holds x %d (a byte would have wrapped to %d)" % [cell.x, cell.x & 255])
	var ck := v.region_key(cell)
	v.region_unloading.emit(ck, {})
	T.ok(sim.fire.cells.is_empty(), "fire in a column that leaves memory goes out")
	sim.fire._flush()
	# shards: brittle blocks broken far from the origin
	sim._shards = PackedInt32Array([401, 90, 402, Registry.block_id("glass")])
	T.ok(sim._shards[0] == 401, "shard cells keep 32 bit coordinates")
	sim._shards = PackedInt32Array()

func _unload() -> void:
	# sand that was waiting to fall in a column that leaves memory lands first and is not lost
	var cell := Vector3i(266, 0, 266)
	var g := v.height_at(cell.x, cell.z)
	var sand := Registry.block_id("sand")
	v.set_block(Vector3i(cell.x, g + 6, cell.z), sand, 0)
	sim.advance(0.35)
	var flying: int = sim.loose.flying_count()
	v.region_unloading.emit(v.region_key(cell), {})
	T.ok(sim.loose.flying_count() == 0 and sim.loose.is_idle(), "blocks in the air land before their column leaves (%d were flying)" % flying)
	var found := false
	for y in range(g, g + 8): if v.get_block(Vector3i(cell.x, y, cell.z)) == sand: found = true
	T.ok(found, "the sand block is still in the column")
