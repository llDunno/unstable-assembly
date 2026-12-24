extends Node
## Limits and neighbours of falling debris: twenty towers cut in one frame never make more bodies than the rule allows and
## all end up on the ground, a sand column and a slab on it fall each by their own rule (no sand body), the total of
## blocks never changes by a fall.
## ./gd run -- --host --map=void --port=32658 --no-ui --no-save --test=res://tests/p4_limits.gd
const T := preload("res://tests/b_util.gd")
var w: World
var v: VoxelWorld
var d: DebrisSim
var stone: int

func _ready() -> void:
	get_tree().create_timer(58.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "p4_limits"))
	await get_tree().process_frame
	w = Game.world; v = w.voxels; d = w.debris
	stone = Registry.block_id("stone")
	T.add_floor(w)
	for x in range(0, 80): for z in range(0, 40): v.set_block(Vector3i(x, 0, z), stone)
	Config.set_rule("debris", "contained")
	await wait(0.3)
	await _many()
	await _sand()
	await _blast()
	T.finish(get_tree(), "p4_limits")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func fill(lo: Vector3i, hi: Vector3i, id: int) -> void:
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1): v.set_block(Vector3i(x, y, z), id)

func total() -> int:
	var n := 0
	for x in range(0, 80): for y in range(0, 30): for z in range(0, 40): if v.get_block(Vector3i(x, y, z)) != 0: n += 1
	return n

func _many() -> void:
	for i in 20:
		var x := 2 + (i % 10) * 7
		var z := 4 + (i / 10) * 12
		fill(Vector3i(x, 1, z), Vector3i(x + 2, 6, z + 2), stone)
	await wait(0.3)
	var n0 := total()
	var lim: Dictionary = DebrisSim.LIMITS["contained"]
	for i in 20:
		var x := 2 + (i % 10) * 7
		var z := 4 + (i / 10) * 12
		fill(Vector3i(x, 1, z), Vector3i(x + 2, 1, z + 2), 0)
	var peak := 0
	var peak_cells := 0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 30000:
		peak = maxi(peak, d.bodies.size()); peak_cells = maxi(peak_cells, d.cells_live)
		if d.is_idle() and Time.get_ticks_msec() - t0 > 2500: break
		await get_tree().physics_frame
	T.ok(peak > 0 and peak <= int(lim.bodies), "at most %d bodies at once under contained (peak %d)" % [lim.bodies, peak])
	T.ok(peak_cells <= int(lim.cells), "at most %d blocks in bodies (peak %d)" % [lim.cells, peak_cells])
	T.ok(d.stats.landed + d.stats.broke == d.stats.spawned and d.stats.dropped == 0, "every body ended: %s" % str(d.stats))
	T.ok(total() == n0 - 20 * 9, "no block was lost or made: %d of %d" % [total(), n0 - 20 * 9])
	fill(Vector3i(0, 1, 0), Vector3i(79, 29, 39), 0)
	await wait(0.3)

func _sand() -> void:
	d.stats.spawned = 0
	var sand := Registry.block_id("sand")
	fill(Vector3i(10, 1, 10), Vector3i(12, 1, 12), stone)      # a foot
	fill(Vector3i(10, 2, 10), Vector3i(12, 5, 12), sand)       # 4 layers of sand
	fill(Vector3i(9, 6, 9), Vector3i(13, 6, 13), stone)        # a slab on the sand
	await wait(0.3)
	var n0 := total()
	fill(Vector3i(10, 1, 10), Vector3i(12, 1, 12), 0)
	await wait(0.3)
	var t0 := Time.get_ticks_msec()
	var sand_body := false
	while Time.get_ticks_msec() - t0 < 14000:
		for b: DebrisBody in d.bodies.values():
			for id in b.ids: if id == sand: sand_body = true
		if d.is_idle() and w.sim.is_idle() and Time.get_ticks_msec() - t0 > 3000: break
		await get_tree().physics_frame
	T.ok(not sand_body, "the sand fell by itself (SimLoose), never as a body")
	T.ok(total() == n0 - 9, "sand and slab are all there: %d of %d" % [total(), n0 - 9])
	var lowest_stone := 99
	for y in range(1, 12): for x in range(5, 17): for z in range(5, 17): if v.get_block(Vector3i(x, y, z)) == stone: lowest_stone = mini(lowest_stone, y)
	T.ok(lowest_stone <= 6, "the slab came down (lowest stone layer %d)" % lowest_stone)

## A blast under a tall tower: many removed cells in one cut, the tower above crumbles, nothing is lost or made.
func _blast() -> void:
	Config.set_rule("debris", "on")
	fill(Vector3i(0, 1, 0), Vector3i(79, 29, 39), 0)
	await wait(0.3)
	d.stats.spawned = 0; d.stats.landed = 0; d.stats.broke = 0
	fill(Vector3i(30, 1, 15), Vector3i(34, 18, 19), stone)    # 5 x 18 x 5 = 450 blocks
	await wait(0.3)
	w.combat.explode(Vector3(32.5, 2.5, 17.5), 6.0, 40.0, 0)
	var after := total()    # the floor included: the crater may take cells of it
	T.ok(after < 3200 + 450 and after > 3200 + 100, "the blast took the foot (%d blocks left standing)" % after)
	var peak := 0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 30000:
		peak = maxi(peak, d.bodies.size())
		if d.is_idle() and Time.get_ticks_msec() - t0 > 2500: break
		await get_tree().physics_frame
	T.ok(d.stats.spawned >= 4 and d.stats.spawned <= 32, "the tower came down in %d bodies (peak %d at once)" % [d.stats.spawned, peak])
	T.ok(total() == after and d.stats.broke == 0, "all %d blocks are back as blocks (%d, broke %d, crumbled %d)" % [after, total(), d.stats.broke, d.stats.crumbled])
