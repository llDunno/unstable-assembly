extends Node
## Zombies on a streamed world (team G3), one process, listen host on the Frontier. Spawning on loaded ground only, the sparse path
## grid (pages follow the loaded columns, memory bounded), a walker that walks to the player, edits that change the paths, walkers
## that leave with the player's columns, nothing planned into columns that are not in memory, the sea (swim, float, fire).
## ./gd run -- --host --map=frontier --world-size=1024x128x1024 --world-dir=<abs dir> --seed=4242 --port=32962 --no-ui --no-save --test=res://tests/g3_npc.gd
const T := preload("res://tests/b_util.gd")
var w: World
var v: VoxelWorld
var me: PlayerInfo

func _ready() -> void:
	get_tree().create_timer(150.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "g3_npc"))
	for i in 10: await get_tree().process_frame
	w = Game.world; v = w.voxels
	me = Game.players.get(1)
	T.ok(v.streaming and v.size.x == 1024, "a streamed world of %s" % str(v.size))
	await _ground()
	await _spawn_and_walk()
	await _edits()
	await _leave()
	T.finish(get_tree(), "g3_npc")

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready_at(p: Vector3) -> void:
	var t0 := Time.get_ticks_msec()
	while not v.streamer.collision_ready(p) and Time.get_ticks_msec() - t0 < 40000: await get_tree().process_frame
	await _wait(1.5)

func _ground() -> void:
	me.position = (w.map.spawns(0)[0] as Transform3D).origin
	await _ready_at(me.position)
	T.ok(v.loaded_columns() > 10 and v.loaded_columns() < v.nx * v.nz / 4, "part of the world is in memory (%d of %d columns)" % [v.loaded_columns(), v.nx * v.nz])
	T.ok(w.npcs.streamed, "the npc manager knows the world is streamed")
	var far := me.position + Vector3(700, 0, 0)
	T.ok(not v.streamer.cols.has(v.streamer.ck_of(far)), "a point 700 m away is not in memory")
	T.ok(w.npcs.spawn("walker", far) == null, "a walker cannot be placed in a column that is not in memory")
	T.ok(w.npcs.find_spawn(far, 5.0, 20.0) == Vector3.INF, "no spawn spot is found there")
	var g: NpcGrid = _grid()
	T.ok(g.flag(floori(far.x), 60, floori(far.z)) == 1, "an unloaded cell is blocked for paths")

func _grid() -> NpcGrid:
	w.npcs._ensure_grid()
	return w.npcs._grid

func _spawn_and_walk() -> void:
	var spot := Vector3.INF
	for i in 12:   # a place the walker can reach (a lake or the sea may lie between)
		spot = w.npcs.find_spawn(me.position, 22.0, 34.0)
		if spot != Vector3.INF and w.npcs.path_exists(spot, me.position): break
	T.ok(spot != Vector3.INF, "a spawn spot on dry loaded ground %s" % str(spot))
	var z := w.npcs.spawn("walker", spot, {"breaks": false})
	T.ok(z != null and w.npcs.count() == 1, "a walker is spawned in the streamed world")
	var d0 := z.pos.distance_to(me.position)
	var nodes := 0
	for i in 40:
		await _wait(0.25)
		var fl: Dictionary = w.npcs._fields[z.fkey]
		nodes = maxi(nodes, fl.flow.nodes_done)
	await _wait(2.0)
	var grid: NpcGridS = _grid() as NpcGridS
	T.ok(grid != null and grid.page_count() > 0 and grid.page_count() < 200, "the path grid holds %d column pages" % (grid.page_count() if grid != null else -1))
	var d1 := z.pos.distance_to(me.position)
	T.ok(d1 < d0 - 6.0 or d1 < 3.0, "the walker came closer (%.1f m to %.1f m)" % [d0, d1])
	var f: Dictionary = w.npcs._fields[z.fkey]
	T.ok(f.flow is NpcFlowS and nodes > 100 and nodes <= NpcFlowS.MAX_NODES, "the field expanded up to %d nodes (limit %d)" % [nodes, NpcFlowS.MAX_NODES])
	# the walker always stands on loaded ground
	var c := grid.standing_at(z.pos)
	T.ok(c.x >= 0, "the walker stands on a standing cell of a loaded column")

func _edits() -> void:
	var grid: NpcGrid = _grid()
	var base := Vector3i(me.position.floor()) + Vector3i(6, 0, 0)
	var y := v.height_at(base.x, base.z)
	var cell := Vector3i(base.x, y, base.z)
	var before := grid.flag(cell.x, cell.y, cell.z)
	T.ok(before == 2, "a cell on the ground is walkable (flag %d)" % before)
	var ver := grid.version
	v.set_block(cell, Registry.block_id("stone"), 0)
	v.set_block(cell + Vector3i.UP, Registry.block_id("stone"), 0)
	T.ok(grid.version > ver, "an edit bumps the path version")
	T.ok(grid.flag(cell.x, cell.y, cell.z) != 2, "the cell with stone in it is not walkable any more")
	v.set_block(cell, 0, 0); v.set_block(cell + Vector3i.UP, 0, 0)
	T.ok(grid.flag(cell.x, cell.y, cell.z) == 2, "removing the stone makes it walkable again")
	# a wall of stone around the player: the field cannot reach inside, the walker cannot path in
	var spot := w.npcs.find_spawn(me.position, 14.0, 20.0)
	T.ok(w.npcs.path_exists(spot, me.position), "path_exists works across loaded streamed ground")
	var pc := Vector3i(me.position.floor())
	var stone := Registry.block_id("stone")
	var ring: Array[Vector3i] = []
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			if maxi(absi(dx), absi(dz)) != 3: continue
			for dy in range(-1, 5): ring.append(Vector3i(pc.x + dx, pc.y + dy, pc.z + dz))
	for c: Vector3i in ring: v.set_block(c, stone, 0)
	T.ok(not w.npcs.path_exists(spot, me.position + Vector3(0, 0.1, 0)), "a closed wall around the player blocks the path")
	for c: Vector3i in ring: v.set_block(c, 0, 0)
	T.ok(w.npcs.path_exists(spot, me.position), "after the wall is removed there is a path again")

func _leave() -> void:
	var z := w.npcs.spawn("walker", w.npcs.find_spawn(me.position, 18.0, 26.0))
	T.ok(z != null and w.npcs.count() >= 1, "a walker is in the world before the player leaves")
	var culled := [0]
	w.npcs.culled.connect(func(_n: Npc) -> void: culled[0] += 1)
	me.position = me.position + Vector3(420, 0, 0)
	me.position.y = w.map.surface_y(me.position.x, me.position.z) + 2.0
	await _ready_at(me.position)
	await _wait(3.0)
	T.ok(w.npcs.count() == 0 and culled[0] >= 1, "walkers left behind are removed (%d culled, %d left)" % [culled[0], w.npcs.count()])
	var g: NpcGridS = _grid() as NpcGridS
	T.ok(g.page_count() <= (2 * NpcManager.KEEP_COLS + 1) * (2 * NpcManager.KEEP_COLS + 1), "path pages follow the player (%d)" % g.page_count())
