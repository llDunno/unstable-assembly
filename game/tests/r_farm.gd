extends Node
## Farming: crops grow through four stages with water and light, stall (never die) without them, are harvested into crates that feed the mill
## and the oven, and the food can be eaten; limits, saving, the Seed Bag tool through its handler, and the model of every stage.
## ./gd run -- --host --map=flatgrass --port=32754 --no-ui --no-save --test=res://tests/r_farm.gd
const T := preload("res://tests/b_util.gd")
const G := 16
var w: World
var fm: FactoryManager
var farm: FarmManager
var me: PlayerInfo

func _ready() -> void:
	get_tree().create_timer(70.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "r_farm"))
	while Game.world == null or Game.players.is_empty(): await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	w = Game.world; fm = w.factory; farm = fm.farm
	me = T.player(1, Vector3(60.5, G, 58.5))
	T.add_floor(w)
	_growth()
	_needs()
	_harvest()
	_limits()
	_ghosts()
	_food()
	await _tool()
	_save()
	_models()
	T.finish(get_tree(), "r_farm")

## A crop ends when its soil goes, when something is built into its cell, when water lands on it.
func _ghosts() -> void:
	var stone := Registry.block_id("stone")
	var a := Vector3i(10, G, 10)
	var b := Vector3i(12, G, 10)
	var c := Vector3i(14, G, 10)
	for cell: Vector3i in [a, b, c]: T.ok(farm.plant(1, cell, "wheat") == "", "ghost test: planted at %s" % str(cell))
	w.voxels.set_block(a + Vector3i(0, -1, 0), 0, 0)
	T.ok(not farm.crops.has(BeltSim.key_of(a)) and not farm.shown.has(BeltSim.key_of(a)), "digging out the soil removes the crop")
	w.voxels.set_block(b, stone, 0)
	T.ok(not farm.crops.has(BeltSim.key_of(b)), "building into the cell removes the crop")
	w.voxels.set_block(c, Registry.block_id("water"), 0)
	T.ok(not farm.crops.has(BeltSim.key_of(c)), "water on the crop removes it")
	w.voxels.set_block(b, 0, 0); w.voxels.set_block(c, 0, 0)

func _water(c: Vector3i) -> void: w.voxels.set_block(c, Registry.block_id("water"), 0)

func _growth() -> void:
	T.ok(FarmManager.kinds == ["wheat", "potato", "carrot"], "three crops: %s" % str(FarmManager.kinds))
	_water(Vector3i(33, G - 1, 30))
	var cell := Vector3i(31, G, 30)
	T.ok(farm.plant(1, cell, "wheat") == "", "wheat is planted on grass")
	T.ok(farm.plant(1, cell, "wheat") != "", "not twice in one cell")
	w.voxels.set_block(Vector3i(40, G - 1, 40), Registry.block_id("stone"), 0)
	T.ok("grass or dirt" in farm.plant(1, Vector3i(40, G, 40), "wheat"), "not on stone")
	var key := BeltSim.key_of(cell)
	T.ok(farm.shown[key] == [0, 0], "it shows as a seed (%s)" % str(farm.shown[key]))
	fm.advance(110.0)
	T.ok(int(farm.crops[key].stage) == 1 and farm.shown[key][1] == 1, "after 110 s it sprouts (stage %d of 3)" % int(farm.crops[key].stage))
	fm.advance(120.0)
	T.ok(int(farm.crops[key].stage) == 2, "after 230 s it grows (%.0f s)" % float(farm.crops[key].p))
	fm.advance(140.0)
	T.ok(int(farm.crops[key].stage) == 3 and float(farm.crops[key].p) <= 360.0, "after 370 s it is ripe (%.0f)" % float(farm.crops[key].p))
	T.ok(farm.why_not(key) == "", "a healthy crop has nothing to complain about")

func _needs() -> void:
	var dry := Vector3i(60, G, 30)
	T.ok(farm.plant(1, dry, "potato") == "", "a potato far from water")
	fm.advance(30.0)
	var c: Dictionary = farm.crops[BeltSim.key_of(dry)]
	T.ok(float(c.p) == 0.0 and "water" in farm.why_not(BeltSim.key_of(dry)), "it does not grow: %s" % farm.why_not(BeltSim.key_of(dry)))
	_water(Vector3i(62, G - 1, 30))
	fm.advance(30.0)
	T.ok(float(c.p) >= 20.0, "with water it starts (%.0f s)" % float(c.p))
	var p1 := float(c.p)
	T.ok(c.p == p1 and fm.world.voxels.get_block(dry) == 0, "a crop is not a block")
	# a roof: no light; a lamp beside it brings it back
	for dz in range(-1, 2): for dx in range(-1, 2): w.voxels.set_block(dry + Vector3i(dx, 3, dz), Registry.block_id("stone"), 0)
	fm.advance(12.0)
	var p2 := float(c.p)
	fm.advance(20.0)
	T.ok(float(c.p) - p2 < 2.0 and "light" in farm.why_not(BeltSim.key_of(dry)), "under a roof it stops: %s" % farm.why_not(BeltSim.key_of(dry)))
	T.ok(int(c.stage) < 3 and farm.crops.has(BeltSim.key_of(dry)), "but it never dies")
	w.voxels.set_block(dry + Vector3i(2, 0, 0), Registry.block_id("lamp"), 0)
	fm.advance(12.0)
	var p3 := float(c.p)
	fm.advance(10.0)
	T.ok(float(c.p) - p3 >= 8.0, "a lamp block beside it lets it grow again (+%.0f s)" % (float(c.p) - p3))
	w.voxels.set_block(dry + Vector3i(2, 0, 0), 0, 0)

func _crates_of(item: String) -> int:
	var n := 0
	for pid: int in fm.crates: if fm.crates[pid][0] == item: n += int(fm.crates[pid][1])
	return n

func _harvest() -> void:
	var cell := Vector3i(31, G, 30)
	var key := BeltSim.key_of(cell)
	var hit := {"kind": "block", "place": cell, "cell": cell + Vector3i(0, -1, 0), "dist": 3.0}
	me = T.player(1, Vector3(31.5, G, 28.0))
	var got0 := _crates_of("wheat")
	T.ok(w.logic.on_use(me, hit), "E on a ripe crop harvests it (through the E order of the player manager)")
	T.ok(_crates_of("wheat") - got0 == 4, "four wheat in crates (%d)" % (_crates_of("wheat") - got0))
	T.ok(int(farm.crops[key].stage) == 0 and float(farm.crops[key].p) == 0.0 and farm.shown[key] == [0, 0], "the crop starts again from the seed")
	T.ok(fm.farm.on_use(me, hit) and farm.crops.has(key), "E on an unripe crop only says how it does")
	var dry := Vector3i(60, G, 30)
	T.ok(farm.harvest_or_uproot(me, dry) and not farm.crops.has(BeltSim.key_of(dry)) and not farm.shown.has(BeltSim.key_of(dry)), "an unripe crop can be pulled out")

func _limits() -> void:
	Config.args["farm_per_player"] = str(farm.crops.size() + 1)
	var n := farm.crops.size()
	T.ok(farm.plant(1, Vector3i(31, G, 32), "carrot") == "", "one more is allowed")
	T.ok(farm.plant(1, Vector3i(31, G, 33), "carrot") != "" and farm.crops.size() == n + 1, "then the limit holds (%s)" % farm.plant(1, Vector3i(31, G, 33), "carrot"))
	Config.args["farm_per_player"] = "150"
	Config.args["farm_max"] = str(farm.crops.size())
	T.ok("limit" in farm.plant(1, Vector3i(31, G, 34), "carrot"), "and the server limit")
	Config.args["farm_max"] = "600"

func _food() -> void:
	# wheat to flour in the mill, flour to bread in the oven; potato and carrot to stew
	var mill := fm.machine_of_pid(fm._place("f_mill", Vector3i(50, G, 50), 0.0, 0).pid)
	var oven := fm.machine_of_pid(fm._place("f_oven", Vector3i(52, G, 50), 0.0, 0).pid)
	for i in 8: mill.accept("wheat")
	T.ok(mill.can_accept("wheat") and not mill.can_accept("iron_plate"), "the mill takes wheat only")
	fm.advance(14.0)
	T.ok(mill.stock("flour") == 4, "8 wheat make 4 flour (%s)" % str(mill.outbuf))
	for i in 4: oven.accept("flour")
	for i in 3: oven.accept("coal")
	fm.advance(30.0)
	T.ok(oven.stock("bread") == 2, "4 flour make 2 bread in the oven (%s)" % str(oven.outbuf))
	oven.accept("potato"); oven.accept("carrot")
	fm.advance(20.0)
	T.ok(oven.stock("stew") == 1, "a potato and a carrot make a stew")
	# eating a crate of bread gives one portion
	var crate := fm.make_crate("bread", 20, Vector3(56.5, G + 1.0, 56.5), 1)
	T.ok(w.verbs.food_heal("crate_bread") == 25 and w.verbs.food_heal("crate_stew") == 40 and w.verbs.food_heal("crate_coal") == UseData.NOT_FOOD, "bread heals 25, stew 40, coal is not food")
	me.health = 50
	w.verbs._eat(me, crate)
	T.ok(me.health == 75 and fm.crates[crate.pid][1] == 19, "one bread eaten: %d HP, %d left in the crate" % [me.health, fm.crates[crate.pid][1]])
	T.ok(w.verbs.food_heal("heap_bread") == UseData.NOT_FOOD, "a heap of bread is not eaten")

func _tool() -> void:
	var h: FarmHandler = null
	for hd in w.handlers: if hd is FarmHandler: h = hd
	T.ok(h != null and h.handles("tool:seeds") and "tool:seeds" != "", "the Seed Bag has a handler")
	if h == null: return
	h.select("tool:seeds")
	h.set_kind(1)
	T.ok(h.kind() == "potato", "the crop is chosen")
	h.reload(true)
	T.ok(h.kind() == "carrot", "R chooses the next crop")
	h.set_kind(0)
	me = T.player(1, Vector3(36.5, G, 34.0))
	var target := Vector3i(36, G, 36)
	w.voxels.set_block(Vector3i(40, G - 1, 36), Registry.block_id("grass"), 0)
	h.aim_override = {"from": Vector3(target.x + 0.5, G + 2.5, target.z + 0.5), "dir": Vector3.DOWN}
	h.tick(0.1, {})
	T.ok(h._valid and h._cell == target, "the ghost sits on the soil you aim at")
	h.primary(true); h.primary(false)
	for i in 6: await get_tree().process_frame
	T.ok(farm.crops.has(BeltSim.key_of(target)), "LMB plants through the real request")
	h.tick(0.3, {})
	T.ok(not h._valid, "an occupied cell is shown red")
	h.secondary(true)
	for i in 6: await get_tree().process_frame
	T.ok(not farm.crops.has(BeltSim.key_of(target)), "RMB pulls out an unripe crop")
	T.ok(farm.view != null and farm.view._nodes.size() == farm.shown.size(), "every crop is drawn (%d)" % farm.view._nodes.size())
	h.deselect()

func _save() -> void:
	var d := farm.save_part()
	var n := farm.crops.size()
	var key := BeltSim.key_of(Vector3i(31, G, 32))
	var p := float(farm.crops[key].p)
	farm.crops.clear(); farm.shown.clear()
	farm.load_part(d)
	T.ok(farm.crops.size() == n and farm.shown.size() == n and absf(float(farm.crops[key].p) - p) < 0.2, "crops survive a save (%d)" % n)

func _models() -> void:
	var seen := {}
	for k in FarmManager.kinds:
		for st in 4:
			var m := FarmView.mesh(k, st)
			seen[m.get_rid()] = true
			T.ok(m.get_surface_count() == 1 and m.surface_get_array_len(0) > 20, "%s stage %d has a model (%d vertices)" % [k, st, m.surface_get_array_len(0)])
	T.ok(seen.size() == 12, "twelve different models")
