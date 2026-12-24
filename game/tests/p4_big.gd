extends Node
## Falling debris, the large cases: a piece over the old search cap crumbles and falls (on and contained), a piece over the hard cap
## stays but creaks, edits made for a player (undo, chip, blueprint) are not map cuts under contained, a save in the middle
## of a fall keeps the pending cuts. ./gd run -- --host --map=void --port=32652 --no-ui --no-save --test=res://tests/p4_big.gd
const T := preload("res://tests/b_util.gd")
var w: World
var v: VoxelWorld
var d: DebrisSim
var stone: int

func _ready() -> void:
	get_tree().create_timer(58.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "p4_big"))
	await get_tree().process_frame
	w = Game.world; v = w.voxels; d = w.debris
	stone = Registry.block_id("stone")
	T.add_floor(w)
	for x in range(0, 60): for z in range(0, 60): v.set_block(Vector3i(x, 0, z), stone)
	await wait(0.3)
	await _hall()
	await _slab()
	await _hand()
	await _save_midfall()
	T.finish(get_tree(), "p4_big")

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

func idle(max_s := 25.0) -> void:
	var t0 := Time.get_ticks_msec()
	await wait(1.0)
	while Time.get_ticks_msec() - t0 < max_s * 1000.0 and not (d.is_idle() and w.sim.is_idle()): await wait(0.25)

## Reviewer case 1: a 14 x 8 x 14 hall (1568 blocks) on a one block foundation under `on` (1600 blocks in the air at most).
func _hall() -> void:
	Config.set_rule("debris", "on")
	fill(Vector3i(10, 1, 10), Vector3i(23, 9, 23), stone)
	await wait(0.2)
	var n0 := count(Vector3i(0, 1, 0), Vector3i(59, 40, 59))
	fill(Vector3i(10, 1, 10), Vector3i(23, 1, 23), 0)
	var n1 := n0 - 196
	await wait(1.0)
	T.ok(d.stats.pieces >= 1, "the hall is found as a piece (pieces %d, too_big %d)" % [d.stats.pieces, d.stats.too_big])
	await idle()
	T.ok(d.stats.spawned >= 2 and d.stats.too_big == 0, "it came down in %d bodies %s" % [d.stats.spawned, str(d.stats)])
	var left := count(Vector3i(0, 1, 0), Vector3i(59, 40, 59))
	T.ok(left >= n1 - 3 * 100 and left <= n1 and d.stats.landed + d.stats.broke == d.stats.spawned, "blocks: %d of %d, a crumble that finds no room may break (%s)" % [left, n1, str(d.stats)])
	T.ok(floating() == 0, "nothing hangs in the air any more (%d floating)" % floating())
	fill(Vector3i(0, 1, 0), Vector3i(59, 40, 59), 0)
	await wait(0.3)

## Solid cells in the test area that do not connect to the floor.
func floating() -> int:
	var seen := {}
	var q: Array[Vector3i] = []
	for x in 60: for z in 60:
		var c := Vector3i(x, 1, z)
		if BlockTable.solid[v.get_block(c)] == 1: seen[c] = true; q.append(c)
	while not q.is_empty():
		var c: Vector3i = q.pop_back()
		for dd in DebrisCut.DIRS:
			var n: Vector3i = c + dd
			if n.y >= 1 and n.y < 40 and n.x >= 0 and n.z >= 0 and n.x < 60 and n.z < 60 and not seen.has(n) and BlockTable.solid[v.get_block(n)] == 1: seen[n] = true; q.append(n)
	return count(Vector3i(0, 1, 0), Vector3i(59, 40, 59)) - seen.size()

## Reviewer case 2: contained, a blast under a 10 x 3 x 10 slab (300 blocks) on four posts.
func _slab() -> void:
	Config.set_rule("debris", "contained")
	d.stats.spawned = 0
	fill(Vector3i(20, 1, 20), Vector3i(29, 1, 29), stone)
	fill(Vector3i(20, 2, 20), Vector3i(29, 4, 29), stone)
	await wait(0.2)
	var n0 := count(Vector3i(0, 1, 0), Vector3i(59, 40, 59))
	fill(Vector3i(20, 1, 20), Vector3i(29, 1, 29), 0)    # by the map
	await idle()
	T.ok(d.stats.spawned >= 1, "contained: a 300 block slab came down (%d bodies)" % d.stats.spawned)
	T.ok(count(Vector3i(0, 1, 0), Vector3i(59, 40, 59)) == n0 - 100, "no block lost (%d of %d)" % [count(Vector3i(0, 1, 0), Vector3i(59, 40, 59)), n0 - 100])
	fill(Vector3i(0, 1, 0), Vector3i(59, 40, 59), 0)
	await wait(0.3)

## Minor 3: a chip's set_block, an undo, an AI edit are the player's hand: under contained a floating build stays.
func _hand() -> void:
	Config.set_rule("debris", "contained")
	d.stats.cuts = 0
	fill(Vector3i(10, 1, 10), Vector3i(12, 6, 12), stone)
	await wait(0.2)
	for x in range(10, 13): for z in range(10, 13): v.set_block_hand(Vector3i(x, 1, z), 0, 1)
	await wait(1.5)
	T.ok(d.stats.cuts == 0 and d.bodies.is_empty() and v.get_block(Vector3i(11, 4, 11)) == stone, "contained: removals made for a player leave the build floating (cuts %d)" % d.stats.cuts)
	fill(Vector3i(0, 1, 0), Vector3i(59, 40, 59), 0)
	Config.set_rule("debris", "on")
	fill(Vector3i(10, 1, 10), Vector3i(12, 6, 12), stone)
	await wait(0.2)
	for x in range(10, 13): for z in range(10, 13): v.set_block_hand(Vector3i(x, 1, z), 0, 1)
	await idle()
	T.ok(d.stats.spawned >= 1, "on: the same removal does bring it down")
	fill(Vector3i(0, 1, 0), Vector3i(59, 40, 59), 0)
	await wait(0.3)

## Minor 2: a save while a tower is up and cuts are pending drops no cut.
func _save_midfall() -> void:
	Config.set_rule("debris", "on")
	d.stats.spawned = 0
	fill(Vector3i(10, 1, 10), Vector3i(12, 8, 12), stone)
	fill(Vector3i(30, 1, 30), Vector3i(32, 8, 32), stone)
	await wait(0.2)
	fill(Vector3i(10, 1, 10), Vector3i(12, 1, 12), 0)
	await wait(0.05)
	fill(Vector3i(30, 1, 30), Vector3i(32, 1, 32), 0)    # noted this tick or next: not yet searched
	w.sim.settle()
	await idle()
	T.ok(d.stats.spawned >= 2, "both towers fell although a save settled in between (%d bodies)" % d.stats.spawned)
	T.ok(count(Vector3i(0, 1, 0), Vector3i(59, 40, 59)) == 2 * 63, "all blocks are there (%d)" % count(Vector3i(0, 1, 0), Vector3i(59, 40, 59)))
