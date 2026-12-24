extends Node
## Water: one source fills one layer of a 5 x 5 basin and stops without a single collision rebuild, falls down pits and
## spreads at most 6 cells, drains 2 s after its source is scooped, fire evaporates flowing water, a source on a pool
## makes it deeper, map water wakes up when something next to it is dug, the host rule and the rights are obeyed.
## ./gd run -- --host --map=void --port=27102 --no-ui --no-save --test=res://tests/s_water.gd
const T := preload("res://tests/b_util.gd")
var w: World
var v: VoxelWorld
var sim: CellSim
var stone: int
var water: int

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "s_water"))
	await get_tree().process_frame
	w = Game.world; v = w.voxels; sim = w.sim
	stone = Registry.block_id("stone"); water = Registry.block_id("water")
	T.add_floor(w)
	v.set_block(Vector3i(0, 0, 0), stone)
	for x in range(0, 60): for z in range(0, 60): v.set_block(Vector3i(x, 0, z), stone)
	await _idle()
	await _basin()
	await _pit()
	await _drain()
	await _deeper()
	await _map_water()
	await _fire()
	await _rules()
	T.finish(get_tree(), "s_water")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _idle() -> void:
	for i in 300:
		if v.is_idle(): break
		await get_tree().process_frame
	await get_tree().physics_frame

func _count(lo: Vector3i, hi: Vector3i) -> int:
	var n := 0
	for x in range(lo.x, hi.x + 1): for y in range(lo.y, hi.y + 1): for z in range(lo.z, hi.z + 1):
		if v.get_block(Vector3i(x, y, z)) == water: n += 1
	return n

func _bodies() -> Array:
	var out := []
	for ch in v._chunks: out.append([ch.body, (ch.body.get_child(0) as CollisionShape3D).shape if ch.body != null else null])
	return out

func _basin() -> void:
	for x in range(9, 16): for z in range(9, 16):
		if x == 9 or x == 15 or z == 9 or z == 15:
			for y in range(1, 3): v.set_block(Vector3i(x, y, z), stone)
	await _idle()
	var before := _bodies()
	T.ok(sim.pour(Vector3i(12, 1, 12), 0), "a source can be poured into the basin")
	sim.advance(5.0)
	T.ok(_count(Vector3i(10, 1, 10), Vector3i(14, 1, 14)) == 25, "one source fills the 5 x 5 layer (%d)" % _count(Vector3i(10, 1, 10), Vector3i(14, 1, 14)))
	T.ok(_count(Vector3i(8, 0, 8), Vector3i(16, 4, 16)) == 25 and sim.water.cell_count() == 25, "and stops: no water outside, above or below")
	T.ok(sim.is_idle(), "nothing is left to do")
	await _idle()
	var after := _bodies()
	var same := true
	for i in before.size(): if before[i][0] != after[i][0] or before[i][1] != after[i][1]: same = false
	T.ok(same, "zero collision rebuilds while the water flowed")
	T.ok(not v.is_solid(Vector3i(12, 1, 12)) and v.is_fluid(Vector3i(12, 1, 12)), "water is not solid")

func _pit() -> void:
	# a 3-deep, 1-wide pit in the floor next to the source: water falls in and spreads on the bottom
	for y in range(1, 4): v.set_block(Vector3i(30, y, 30), stone)   # a pillar to pour from
	v.set_block(Vector3i(30, 4, 30), 0)
	sim.pour(Vector3i(30, 4, 30), 0)
	sim.advance(8.0)
	var floor_cells := _count(Vector3i(20, 0, 20), Vector3i(40, 0, 40))
	var maxd := 0
	for x in range(20, 41): for z in range(20, 41): if v.get_block(Vector3i(x, 4, z)) == water: maxd = maxi(maxd, absi(x - 30) + absi(z - 30))
	T.ok(floor_cells == 0 and _count(Vector3i(20, 1, 20), Vector3i(40, 1, 40)) > 20, "a source on a pillar falls over the edge and spreads on the floor")
	var far := 0
	for x in range(20, 41): for z in range(20, 41):
		if v.get_block(Vector3i(x, 1, z)) == water: far = maxi(far, absi(x - 30) + absi(z - 30))
	T.ok(far == 7, "it falls over the edge (1 cell) and spreads 6 cells from where it fell (%d)" % far)

func _drain() -> void:
	sim.water.scoop(Vector3i(30, 4, 30), 0)
	sim.advance(1.5)
	T.ok(_count(Vector3i(20, 1, 20), Vector3i(40, 4, 40)) > 10, "after 1.5 s the water is still there")
	sim.advance(2.5)
	T.ok(_count(Vector3i(20, 1, 20), Vector3i(40, 4, 40)) == 0, "2 s after the source went, the rest drained (%d left)" % _count(Vector3i(20, 1, 20), Vector3i(40, 4, 40)))
	T.ok(sim.water.cell_count() == 25 and sim.is_idle(), "only the basin water is tracked")

func _deeper() -> void:
	# a source poured on top of the basin water: a second layer within 6 cells
	sim.pour(Vector3i(12, 2, 12), 0)
	sim.advance(3.0)
	var l2 := _count(Vector3i(8, 2, 8), Vector3i(16, 2, 16))
	T.ok(l2 == 25, "a source on the pool makes it deeper over the whole 5 x 5 inside the walls (%d)" % l2)
	sim.water.scoop(Vector3i(12, 2, 12), 0)
	sim.advance(4.0)
	T.ok(_count(Vector3i(8, 2, 8), Vector3i(16, 2, 16)) == 0, "and that layer drains again")

func _map_water() -> void:
	# water the map placed (no events): a hole dug beside it makes it flow, nothing flows before
	for x in range(40, 47): for z in range(40, 47): v.set_block(Vector3i(x, 1, z), stone)
	for x in range(41, 46): for z in range(41, 46): v.set_block(Vector3i(x, 1, z), water)
	var tracked := sim.water.cell_count()
	sim.advance(2.0)
	T.ok(sim.water.cell_count() == tracked and _count(Vector3i(39, 1, 39), Vector3i(47, 1, 47)) == 25, "map water stays put while nothing changes next to it")
	for x in range(40, 47): for z in range(40, 47): v.set_block(Vector3i(x, 2, z), stone) if (x == 40 or x == 46 or z == 40 or z == 46) else null
	v.set_block(Vector3i(46, 1, 43), 0)    # dig the rim
	v.set_block(Vector3i(46, 2, 43), 0)
	sim.advance(3.0)
	T.ok(v.get_block(Vector3i(46, 1, 43)) == water or v.get_block(Vector3i(47, 1, 43)) == water, "digging beside map water lets it flow out through the hole")
	T.ok(_count(Vector3i(46, 0, 40), Vector3i(54, 1, 46)) > 3, "and onto the floor outside")
	sim.advance(4.0)
	var n := _count(Vector3i(40, 1, 38), Vector3i(54, 1, 48))
	sim.advance(2.0)
	T.ok(_count(Vector3i(40, 1, 38), Vector3i(54, 1, 48)) == n and sim.is_idle(), "it comes to rest (%d cells)" % n)

func _fire() -> void:
	# fire next to flowing water: the flowing cell evaporates and the fire goes out
	var planks := Registry.block_id("planks")
	v.set_block(Vector3i(54, 1, 54), planks)
	sim.pour(Vector3i(50, 1, 54), 0)
	sim.advance(2.0)
	var flows := _count(Vector3i(50, 1, 54), Vector3i(56, 1, 54))
	T.ok(v.get_block(Vector3i(53, 1, 54)) == water and v.get_block(Vector3i(54, 1, 54)) == planks, "water reaches the plank block (%d cells)" % flows)
	T.ok(not sim.ignite(Vector3i(54, 1, 54), 0), "a block beside water does not light")
	sim.water.scoop(Vector3i(50, 1, 54), 0)
	sim.advance(4.0)
	T.ok(_count(Vector3i(48, 1, 52), Vector3i(58, 1, 56)) == 0, "the flow drained")
	T.ok(sim.ignite(Vector3i(54, 1, 54), 0), "now it lights")
	sim.pour(Vector3i(50, 1, 54), 0)
	sim.advance(2.0)
	T.ok(sim.fire.cells.is_empty() and v.get_block(Vector3i(54, 1, 54)) == planks, "water arriving puts the fire out and the block survives")
	sim.water.scoop(Vector3i(50, 1, 54), 0)
	sim.advance(4.0)

func _rules() -> void:
	Config.set_rule("water", "off")
	T.ok(not sim.pour(Vector3i(20, 1, 50), 0), "rule water=off: no source")
	Config.reset_rule("water")
	Config.set_rule("water", "contained")
	T.ok(sim.pour(Vector3i(20, 1, 50), 0), "contained: a source can be poured")
	sim.advance(10.0)
	var far := 0
	for x in range(8, 34): for z in range(44, 57):
		if v.get_block(Vector3i(x, 1, z)) == water: far = maxi(far, absi(x - 20) + absi(z - 50))
	T.ok(far <= 6, "water spreads six cells at most on flat ground (%d)" % far)
	await _settle()
	sim.water.scoop(Vector3i(20, 1, 50), 0)
	sim.advance(4.0)
	Config.reset_rule("water")
	var strict := StrictMode.new(); strict.world = w
	var orig := w.mode
	w.mode = strict
	var me := T.player(1, Vector3(5, 1, 5))
	T.ok(me != null and not sim.pour(Vector3i(25, 1, 50), 1), "a player who may not edit the cell cannot pour water there")
	w.mode = orig

class StrictMode extends GameMode:
	func can_edit_block(_p: PlayerInfo, _cell: Vector3i, _id: int) -> bool: return false

## A world saved right after a source was scooped has no orphaned flow: settle() finishes the drain.
func _settle() -> void:
	var src := Vector3i(50, 1, 10)
	var base := sim.water.cell_count()
	T.ok(sim.pour(src, 0), "a source on the floor")
	sim.advance(2.0)
	var wet := sim.water.cell_count() - base
	T.ok(wet > 3, "it flows (%d cells)" % wet)
	sim.water.scoop(src, 0)
	sim.advance(0.5)
	T.ok(sim.water.cell_count() > base, "the flow still hangs in the world half a second after the scoop")
	sim.settle()
	var left := 0
	for x in range(40, 60): for z in range(0, 20): if v.get_block(Vector3i(x, 1, z)) == water: left += 1
	T.ok(left == 0 and sim.water.cell_count() == base, "settle() finished the drain: %d water cells left" % left)
