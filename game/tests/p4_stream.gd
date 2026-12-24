extends Node
## Falling debris in the streamed Frontier world on a listen host: a tower cut at its foot falls and lands, a piece next to
## a column that is not in memory counts as ground, a body over a column that unloads lands first, digging the terrain
## costs little, a save settles bodies in flight.
## ./gd run -- --host --map=frontier --world-size=512x128x512 --world-dir=<abs dir> --seed=4242 --port=32655 --no-ui --no-save --test=res://tests/p4_stream.gd
const T := preload("res://tests/b_util.gd")
var w: World
var v: VoxelWorld
var d: DebrisSim
var stone: int

func _ready() -> void:
	get_tree().create_timer(85.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "p4_stream"))
	for i in 10: await get_tree().process_frame
	w = Game.world; v = w.voxels; d = w.debris
	stone = Registry.block_id("stone")
	T.ok(v.streaming and Proto.large, "a streamed world of %s" % str(v.size))
	var me: PlayerInfo = Game.players.get(1)
	me.position = Vector3(256.5, 100.0, 256.5)
	var t0 := Time.get_ticks_msec()
	while not v.streamer.collision_ready(me.position) and Time.get_ticks_msec() - t0 < 30000: await get_tree().process_frame
	for i in 120: await get_tree().process_frame
	Config.set_rule("debris", "on")
	await _tower()
	await _dig()
	await _edge()
	await _unload()
	T.finish(get_tree(), "p4_stream")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func fill(lo: Vector3i, hi: Vector3i, id: int) -> void:
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1): v.set_block(Vector3i(x, y, z), id)

func count(lo: Vector3i, hi: Vector3i) -> int:
	var n := 0
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1): if v.get_block(Vector3i(x, y, z)) != 0: n += 1
	return n

func idle(max_s := 12.0) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < max_s * 1000.0 and not d.is_idle(): await wait(0.25)

func _tower() -> void:
	var gy := v.height_at(250, 250) + 3   # a platform clear of the terrain
	fill(Vector3i(246, gy - 3, 246), Vector3i(254, gy, 254), stone)
	fill(Vector3i(249, gy + 1, 249), Vector3i(251, gy + 8, 251), stone)
	await wait(0.2)
	var n0 := count(Vector3i(246, gy + 1, 246), Vector3i(254, gy + 12, 254))
	fill(Vector3i(249, gy + 1, 249), Vector3i(251, gy + 2, 251), 0)    # two floors at the foot
	await wait(1.0)
	T.ok(d.bodies.size() == 1 and (d.bodies.values()[0] as DebrisBody).cells == 54, "the streamed world's tower comes loose (%d bodies)" % d.bodies.size())
	# the snapshot path of a streamed world: encode for a viewer, decode as a client
	var b: DebrisBody = d.bodies.values()[0]
	var buf := StreamPeerBuffer.new()
	Proto.begin_view(Vector3(256, 100, 256)); Proto.write_origin(buf); Proto.put_pos(buf, b.global_position); Proto.put_quat(buf, b.global_basis.get_rotation_quaternion()); Proto.end_view()
	var rb := StreamPeerBuffer.new(); rb.data_array = buf.data_array
	Proto.read_origin(rb); var back := Proto.get_pos(rb); Proto.end_view()
	T.ok(back.distance_to(b.global_position) < 0.05, "positions survive the view-relative encoding (%.3f m)" % back.distance_to(b.global_position))
	await idle()
	T.ok(d.bodies.is_empty() and count(Vector3i(246, gy + 1, 246), Vector3i(254, gy + 12, 254)) == n0 - 18, "it landed again as blocks (%d of %d)" % [count(Vector3i(246, gy + 1, 246), Vector3i(254, gy + 12, 254)), n0 - 18])
	fill(Vector3i(246, gy - 3, 246), Vector3i(254, gy + 12, 254), 0)

## Digging into the ground: how many cells does the search look at and how long does it take?
func _dig() -> void:
	var x0 := 270; var z0 := 270
	var top := v.height_at(x0, z0)
	var before: int = d.stats.searched
	var t0 := Time.get_ticks_usec()
	var worst := 0
	for i in 40:
		var c := Vector3i(x0 + i % 4, top - 1 - i / 4, z0 + (i / 2) % 3)
		v.set_block(c, 0, 1)
		await get_tree().physics_frame
		worst = maxi(worst, d.search_us)
	await wait(0.5)
	var per: float = float(int(d.stats.searched) - before) / 40.0
	print("[p4_stream] dig: %.0f cells searched per removed block, worst tick %d us, %d us in total" % [per, worst, Time.get_ticks_usec() - t0])
	T.ok(per < 120.0 and worst < 3000, "digging 40 blocks: %.0f cells per block, worst tick %d us" % [per, worst])
	T.ok(d.bodies.is_empty(), "digging brought nothing down")
	# a blast in the ground: thousands of removed cells in one cut
	var before2: int = d.stats.searched
	worst = 0
	var bx := 290; var bz := 290
	w.combat.explode(Vector3(bx + 0.5, v.height_at(bx, bz) - 1.5, bz + 0.5), 10.0, 60.0, 1)
	for i in 40:
		await get_tree().physics_frame
		worst = maxi(worst, d.search_us)
	print("[p4_stream] blast: %d cells searched, worst tick %d us, %d cuts waiting" % [int(d.stats.searched) - before2, worst, d._cuts.size()])
	T.ok(worst < 3000 and d._cuts.is_empty(), "a blast in the ground: %d cells searched, worst tick %d us" % [int(d.stats.searched) - before2, worst])

## A cut piece that touches a column which is not in memory counts as ground.
func _edge() -> void:
	var cell := Vector3i(-1, -1, -1)
	for ck: int in v.streamer.cols.keys():
		var cx := ck % v.nx; var cz := ck / v.nx
		if cx + 1 >= v.nx or v.streamer.cols.has(ck + 1) or not v.streamer.cols.has(ck - 1): continue
		cell = Vector3i(cx * 16 + 15, v.height_at(cx * 16 + 8, cz * 16 + 8) + 4, cz * 16 + 8)
		break
	T.ok(cell.x > 0 and v.is_loaded(cell) and not v.is_loaded(cell + Vector3i.RIGHT), "found the edge of the loaded part at %s" % str(cell))
	fill(cell + Vector3i(-3, -1, 0), cell + Vector3i(0, -1, 0), stone)     # a plank of 4 on a stone block...
	fill(cell + Vector3i(-3, 0, 0), cell + Vector3i(0, 3, 0), stone)
	await wait(0.2)
	fill(cell + Vector3i(-3, -1, 0), cell + Vector3i(0, -1, 0), 0)
	await wait(1.2)
	T.ok(d.bodies.is_empty() and count(cell + Vector3i(-3, 0, 0), cell + Vector3i(0, 3, 0)) == 16, "next to an unloaded column the piece counts as ground")
	fill(cell + Vector3i(-3, 0, 0), cell + Vector3i(0, 3, 0), 0)

func _unload() -> void:
	var gy := v.height_at(300, 300) + 3
	fill(Vector3i(298, gy - 1, 298), Vector3i(302, gy, 302), stone)
	fill(Vector3i(299, gy + 1, 299), Vector3i(301, gy + 3, 301), stone)
	await wait(0.2)
	fill(Vector3i(299, gy + 1, 299), Vector3i(301, gy + 1, 301), 0)
	await wait(0.9)
	T.ok(d.bodies.size() == 1, "a body in flight (%d)" % d.bodies.size())
	var ck := v.region_key(Vector3i(300, gy, 300))
	v.region_unloading.emit(ck, {})
	T.ok(d.bodies.is_empty() and d.stats.landed >= 2 and count(Vector3i(298, gy + 1, 298), Vector3i(302, gy + 6, 302)) == 18, "its column leaves memory: the body lands first (%d blocks)" % count(Vector3i(298, gy + 1, 298), Vector3i(302, gy + 6, 302)))
	# a save settles what is in the air
	fill(Vector3i(299, gy + 1, 299), Vector3i(301, gy + 3, 301), 0)
	fill(Vector3i(299, gy + 1, 299), Vector3i(301, gy + 3, 301), stone)
	await wait(0.2)
	fill(Vector3i(299, gy, 299), Vector3i(301, gy, 301), 0)
	fill(Vector3i(298, gy - 1, 298), Vector3i(302, gy - 1, 302), 0)
	await wait(0.9)
	T.ok(d.bodies.size() >= 1, "another body in flight")
	w.sim.settle()
	T.ok(d.bodies.is_empty(), "settle() leaves nothing in the air (landed %d, broke %d)" % [d.stats.landed, d.stats.broke])
