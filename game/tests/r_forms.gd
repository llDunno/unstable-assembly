extends Node
## The three forms of an item (docs/FACTORY.md section 2): breaking a full belt spills at most 12 crates for its owner and keeps the rest
## in heaps, the total count unchanged; crates are swallowed by hoppers and belts; a belt end drops crates; at the loose cap it stalls.
## ./gd run -- --host --map=void --port=32727 --no-ui --no-save --test=res://tests/r_forms.gd
const T := preload("res://tests/b_util.gd")
var w: World
var fm: FactoryManager

func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "r_forms"))
	await get_tree().process_frame
	w = Game.world; fm = w.factory
	T.add_floor(w)
	_break_full_belt()
	await _hopper_and_belt()
	await _end_and_cap()
	_heap()
	await _falling_sand()
	T.finish(get_tree(), "r_forms")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _contents() -> Dictionary:
	var d := {"crates": 0, "heaps": 0, "items": 0, "max_crate": 0}
	for pid: int in fm.crates:
		var n: int = fm.crates[pid][1]
		d.items += n
		if fm.heaps.has(pid): d.heaps += 1
		else: d.crates += 1; d.max_crate = maxi(d.max_crate, n)
	return d

func _break_full_belt() -> void:
	var cells: Array[Vector3i] = []
	for i in 100: cells.append(Vector3i(i, 0, 0))
	for c in cells: fm.set_belt(c, 1, 0, 1)
	var put := 0
	for c in cells:
		for f in [0.1, 0.35, 0.6, 0.85]: if fm.sim.insert(c, FactoryItems.idx("iron_plate"), f): put += 1
	T.ok(put == 400 and fm.sim.item_count() == 400, "a full belt of 100 cells carries 400 items (%d)" % put)
	var before := _contents()
	for c in cells: fm._remove_belt(c, 1)
	var after := _contents()
	T.ok(fm.sim.item_count() == 0 and fm.sim.belt_count() == 0, "the belt is gone")
	T.ok(after.crates <= 12 and fm.loose_of(1) <= 12, "at most 12 crates appear for the owner (%d crates, %d of them owned)" % [after.crates, fm.loose_of(1)])
	T.ok(after.heaps >= 1, "the rest lies in a heap (%d heap(s))" % after.heaps)
	T.ok(after.items - before.items == 400, "total count unchanged: %d items in crates and heaps" % (after.items - before.items))
	T.ok(after.max_crate <= FactoryItems.crate_size, "no crate holds more than %d" % FactoryItems.crate_size)
	# a crate is as heavy as what it holds
	for pid: int in fm.crates:
		if not fm.heaps.has(pid):
			var p := w.props.get_prop(pid)
			T.ok(absf(p.mass - FactoryItems.mass_of("iron_plate") * fm.crates[pid][1]) < 0.01, "a crate weighs what its plates weigh (%.1f kg)" % p.mass)
			break
	_clear_crates()

func _clear_crates() -> void:
	for pid: int in fm.crates.keys(): w.props.remove(pid)

func _hopper_and_belt() -> void:
	var hop := fm.machine_of_pid(fm._place("f_hopper", Vector3i(20, 0, 20), 0.0, 0).pid)
	var bin := fm.machine_of_pid(fm._place("f_bin", Vector3i(21, 0, 20), 0.0, 0).pid)
	fm.make_crate("iron_ore", 20, Vector3(20.5, 3.0, 20.5), 0)
	await wait(3.0)
	T.ok(fm.loose_crates() == 0, "a crate dropped into a hopper is swallowed")
	await wait(1.5)
	T.ok(bin.stock("iron_ore") == 20, "and its 20 items come out into the bin next to it (%d)" % bin.stock("iron_ore"))
	for i in 5: fm.set_belt(Vector3i(30 + i, 0, 30), 1, 0, 0)
	fm.make_crate("coal", 12, Vector3(30.5, 2.0, 30.5), 0)
	await wait(3.5)
	var on := 0
	for sg: BeltSim.Seg in fm.sim.seg_list: on += sg.ids.size()
	T.ok(fm.loose_crates() == 0 and on > 0, "a crate on a belt feeds it, one item at a time (%d items travelling)" % on)
	var n := fm.sim.item_count() + fm.drops.size()
	await wait(4.0)
	T.ok(fm.loose_crates() >= 1 or fm.drops.size() > 0, "the belt end with nothing behind it makes crates again")

func _end_and_cap() -> void:
	_clear_crates()
	for k: int in fm.sim.belts.keys(): fm._remove_belt(BeltSim.cell_of(k), 0)
	_clear_crates()
	fm.drops.clear()
	for i in 3: fm.set_belt(Vector3i(40 + i, 0, 40), 1, 0, 0)
	var made := 0
	for i in 40:
		if fm.sim.insert(Vector3i(40, 0, 40), FactoryItems.idx("sand"), 0.5): made += 1
		fm.advance(0.3)
	fm.advance(8.0)
	var d := _contents()
	T.ok(d.items + fm.sim.item_count() + _drops_n() == 40, "40 sand sent over a belt end become crates: %d crates hold %d, %d still on the belt" % [d.crates, d.items, fm.sim.item_count()])
	T.ok(d.crates == 2 and d.max_crate == 20, "two full crates (%d)" % d.crates)
	_clear_crates()
	# at the cap the belt end stalls instead of spilling
	for i in 96: fm.make_crate("stone", 20, Vector3(60 + (i % 10), 1.0 + (i / 10) * 0.5, 60 + (i % 7)), 0)
	T.ok(fm.loose_crates() == 96, "96 loose crates exist (%d)" % fm.loose_crates())
	for i in 10: fm.sim.insert(Vector3i(40, 0, 40), FactoryItems.idx("sand"), 0.1 + 0.08 * i)
	fm.advance(15.0)
	T.ok(fm.sim.item_count() >= 1 and fm.loose_crates() == 96, "at the cap the belt end stalls: %d items wait, still 96 crates" % fm.sim.item_count())
	_clear_crates()
	fm.advance(5.0)
	T.ok(fm.sim.item_count() == 0 or fm.loose_crates() > 0 or _drops_n() > 0, "with room again the items leave")

func _drops_n() -> int:
	var n := 0
	for k: int in fm.drops:
		for item: String in fm.drops[k]: if item != "t": n += int(fm.drops[k][item])
	return n

func _heap() -> void:
	_clear_crates()
	var p: Dictionary = fm.spill({"log": 400}, Vector3(80, 1, 80), 5)
	T.ok(p.crates <= 12 and p.heaps >= 1, "spill: %d crates and %d heap" % [p.crates, p.heaps])
	var heap := -1
	for pid: int in fm.heaps: heap = pid
	var held: int = fm.crates[heap][1]
	T.ok(fm.take_from_crate(heap, 20) == 20 and fm.crates[heap][1] == held - 20, "20 items can be taken from a heap")
	var total := 0
	for pid: int in fm.crates: total += fm.crates[pid][1]
	T.ok(total == 380, "the rest is still there (%d)" % total)

func _falling_sand() -> void:
	_clear_crates()
	var hop := fm.machine_of_pid(fm._place("f_hopper", Vector3i(90, 4, 90), 0.0, 0).pid)
	var sand := Registry.block_id("sand")
	w.voxels.set_block(Vector3i(90, 20, 90), sand)
	w.voxels.set_block(Vector3i(90, 21, 90), sand)
	w.sim.advance(4.0)
	T.ok(hop.stock("sand") == 40 and w.voxels.get_block(Vector3i(90, 20, 90)) == 0 and w.voxels.get_block(Vector3i(90, 21, 90)) == 0, "two sand blocks dropped above a hopper become 40 sand in it (%d)" % hop.stock("sand"))
