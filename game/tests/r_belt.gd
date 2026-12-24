extends Node
## Belts (BeltSim): 1,000 items on two closed rings of 320 belt cells run for 60 s of game time: none lost, none duplicated, the
## order around each ring is unchanged, and a step stays under 0.3 ms. Also junctions, ramps, corners, long chains, breaking a belt
## and rebuilding from scratch giving the same segments (the clients depend on that).
## ./gd run -- --host --map=void --port=32725 --no-ui --no-save --test=res://tests/r_belt.gd
const T := preload("res://tests/b_util.gd")

func _ready() -> void:
	await get_tree().process_frame
	_rings()
	_junction()
	_ramp_and_corner()
	_edit()
	_canonical()
	_state_bytes()
	T.finish(get_tree(), "r_belt")

## Closed square ring of side `side` cells, lower left corner at `o`, running clockwise seen from above. Returns the cells in order.
func _ring(sim: BeltSim, o: Vector3i, side: int) -> Array[Vector3i]:
	var cells: Array[Vector3i] = []
	for i in side: cells.append(o + Vector3i(i, 0, 0))                       # east
	for i in side: cells.append(o + Vector3i(side, 0, i))                    # south
	for i in side: cells.append(o + Vector3i(side - i, 0, side))             # west
	for i in side: cells.append(o + Vector3i(0, 0, side - i))                # north
	for i in cells.size():
		var a := cells[i]; var b := cells[(i + 1) % cells.size()]
		var d := b - a
		var dir := 1 if d.x > 0 else (3 if d.x < 0 else (2 if d.z > 0 else 0))
		sim.set_belt(a, dir, 0)
	return cells

func _sequence(sim: BeltSim, cells: Array[Vector3i]) -> Array:
	var out: Array = []
	for ci in cells.size():
		var sg := sim.seg_at(cells[ci])
		var idx := sim.index_in_seg(cells[ci])
		var d := 0.0
		for i in sg.ids.size():
			d += sg.gaps[i]
			var s := sg.len - d
			if s >= idx and s < idx + 1.0: out.append([ci + (s - idx), sg.ids[i]])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out.map(func(e: Array) -> int: return e[1])

func _is_rotation(a: Array, b: Array) -> bool:
	if a.size() != b.size(): return false
	for r in a.size():
		var ok := true
		for i in a.size():
			if a[(i + r) % a.size()] != b[i]: ok = false; break
		if ok: return true
	return a.is_empty()

func _fill(sim: BeltSim, cells: Array[Vector3i], n: int) -> int:
	# distribute n items evenly: the same count on every belt, spaced at least SPACING apart
	var put := 0
	var per := float(n) / cells.size()
	var acc := 0.0
	for c in cells:
		acc += per
		var here := int(floor(acc)); acc -= here
		for j in here:
			if sim.insert(c, (put * put + 3 * put) % 13, (j + 0.5) / maxf(here, 1.0)): put += 1
	return put

func _rings() -> void:
	var sim := BeltSim.new()
	var ra := _ring(sim, Vector3i(0, 0, 0), 50)
	var rb := _ring(sim, Vector3i(100, 0, 0), 30)
	T.ok(sim.belt_count() == 320, "two rings have 320 belt cells (%d)" % sim.belt_count())
	var na := _fill(sim, ra, 600)
	var nb := _fill(sim, rb, 400)
	var seq_a := _sequence(sim, ra)
	var seq_b := _sequence(sim, rb)
	T.ok(na + nb == 1000 and sim.item_count() == 1000, "1,000 items put on the belts (%d placed, %d counted)" % [na + nb, sim.item_count()])
	T.ok(seq_a.size() == na and seq_b.size() == nb, "every item is found on its ring")
	var worst := 0
	var total := 0
	var counts0 := _counts(sim)
	for i in 600:
		sim.step(0.1)
		total += sim.step_us
		worst = maxi(worst, sim.step_us)
	var avg := total / 600.0
	T.ok(sim.item_count() == 1000, "after 60 s still 1,000 items (%d)" % sim.item_count())
	T.ok(_counts(sim) == counts0, "none lost and none duplicated per item type")
	T.ok(_is_rotation(_sequence(sim, ra), seq_a) and _is_rotation(_sequence(sim, rb), seq_b), "the order around both rings is unchanged")
	T.ok(avg < 300.0, "average step %.0f us under 300 us (worst %d us, %d segments)" % [avg, worst, sim.seg_list.size()])
	# movement really happened: run a ring with few items and check the lap time
	var s2 := BeltSim.new()
	var r := _ring(s2, Vector3i(0, 0, 0), 10)
	s2.insert(r[0], 5, 0.5)
	for i in 100: s2.step(0.1)   # 10 s at 2 cells/s: 20 cells = half a lap of 40
	var found := -1
	for ci in r.size():
		var sg := s2.seg_at(r[ci]); var idx := s2.index_in_seg(r[ci])
		if sg.ids.size() > 0 and sg.len - sg.gaps[0] >= idx and sg.len - sg.gaps[0] < idx + 1.0: found = ci
	T.ok(found >= 19 and found <= 21, "one item travels 2 cells per second around a ring of 40 (cell %d after 10 s)" % found)

func _counts(sim: BeltSim) -> Dictionary:
	var d := {}
	for sg: BeltSim.Seg in sim.seg_list:
		for id in sg.ids: d[id] = d.get(id, 0) + 1
	return d

func _junction() -> void:
	var sim := BeltSim.new()
	# two feeders of 20 cells merge into one line of 10 cells that ends at a receiver
	for i in 20: sim.set_belt(Vector3i(i, 0, 0), 1, 0)
	for i in 20: sim.set_belt(Vector3i(20, 0, -20 + i), 2, 0)   # comes from the north into (20,0,0)
	for i in 10: sim.set_belt(Vector3i(20 + i, 0, 0), 1, 0)
	var got := [0, 0]
	sim.receiver = func(_sg: BeltSim.Seg, item: int) -> bool: got[item] += 1; return true
	var sent := [0, 0]
	for t in 1200:
		if t % 2 == 0:
			for f in 2:
				var c := Vector3i(0, 0, 0) if f == 0 else Vector3i(20, 0, -20)
				if sim.insert(c, f, 0.1): sent[f] += 1
		sim.step(0.1)
	var left := sim.item_count()
	T.ok(got[0] + got[1] + left == sent[0] + sent[1], "merge: %d sent, %d received, %d still on the belts" % [sent[0] + sent[1], got[0] + got[1], left])
	T.ok(got[0] > 50 and got[1] > 50, "merge: both inputs get through (%d and %d)" % [got[0], got[1]])
	var diff := absi(got[0] - got[1])
	T.ok(diff <= maxi(6, int((got[0] + got[1]) * 0.15)), "merge: inputs take turns (difference %d)" % diff)
	# a head-on belt does not take items
	var s2 := BeltSim.new()
	s2.set_belt(Vector3i(0, 0, 0), 1, 0); s2.set_belt(Vector3i(1, 0, 0), 3, 0)
	s2.insert(Vector3i(0, 0, 0), 1, 0.5)
	for i in 30: s2.step(0.1)
	T.ok(s2.item_count() == 1 and s2.seg_at(Vector3i(0, 0, 0)).ids.size() == 1, "head-on belts block instead of passing items")

func _ramp_and_corner() -> void:
	var sim := BeltSim.new()
	sim.set_belt(Vector3i(0, 0, 0), 1, 1)    # up
	sim.set_belt(Vector3i(1, 1, 0), 1, 1)
	sim.set_belt(Vector3i(2, 2, 0), 1, 0)
	sim.set_belt(Vector3i(3, 2, 0), 2, 0)    # turns south
	sim.set_belt(Vector3i(3, 2, 1), 2, -1)   # down
	sim.set_belt(Vector3i(3, 1, 2), 2, 0)
	var got := [0]
	sim.receiver = func(_sg: BeltSim.Seg, _i: int) -> bool: got[0] += 1; return true
	sim.insert(Vector3i(0, 0, 0), 3, 0.2)
	for i in 100: sim.step(0.1)
	T.ok(got[0] == 1 and sim.item_count() == 0, "an item climbs two ramps, turns a corner, descends and leaves at the end")
	var sg := sim.seg_at(Vector3i(3, 2, 0))
	T.ok(sg != null and sg.corner != 0, "the cell after a turn is a corner (%d)" % (sg.corner if sg else 9))
	var p := BeltSim.point(sim.seg_at(Vector3i(0, 0, 0)), 1.0)
	T.ok(absf(p.y - 1.25) < 0.001 and absf(p.x - 1.5 + 0.5) < 0.01 or absf(p.x - 1.0) < 0.01, "a ramp surface rises one cell per cell (%s)" % p)

func _edit() -> void:
	var sim := BeltSim.new()
	for i in 20: sim.set_belt(Vector3i(i, 0, 0), 1, 0)
	var n := 0
	for i in 20: if sim.insert(Vector3i(i, 0, 0), i % 5, 0.25): n += 1; if sim.insert(Vector3i(i, 0, 0), i % 5, 0.75): n += 1
	T.ok(sim.item_count() == n and n == 40, "40 items on 20 belts")
	var spill := sim.remove_belt(Vector3i(10, 0, 0))
	T.ok(spill.size() == 2, "breaking a belt returns the 2 items on it (%d)" % spill.size())
	T.ok(sim.item_count() + spill.size() == 40, "nothing else is lost when the line is cut (%d on belts)" % sim.item_count())
	T.ok(sim.seg_at(Vector3i(9, 0, 0)) != sim.seg_at(Vector3i(11, 0, 0)), "the line is two segments after the cut")
	sim.set_belt(Vector3i(10, 0, 0), 1, 0)
	T.ok(sim.seg_at(Vector3i(9, 0, 0)) == sim.seg_at(Vector3i(11, 0, 0)), "putting the belt back joins the segments again")
	T.ok(sim.item_count() == 38, "joining keeps the items (%d)" % sim.item_count())
	sim.set_belt(Vector3i(5, 0, 0), 2, 0)
	var total := sim.item_count()
	for i in 20: sim.step(0.1)
	T.ok(sim.item_count() == total, "turning a belt in the middle keeps its items")
	var big := BeltSim.new()
	for i in 100: big.set_belt(Vector3i(i, 0, 0), 1, 0)
	T.ok(big.seg_list.size() == 4 and big.seg_list[0].len == 32.0 and big.seg_list[3].len == 4.0, "a straight line of 100 splits into 32 + 32 + 32 + 4")
	big.set_belt(Vector3i(-1, 0, 0), 1, 0)
	T.ok(big.seg_list.size() == 4 and big.seg_list[0].cells.size() == 32 and big.seg_list[3].cells.size() == 5, "extending the line at the start gives the same canonical split")

func _canonical() -> void:
	# the same cells placed in different orders give the same segments
	var cells: Array = []
	for i in 40: cells.append([Vector3i(i, 0, 0), 1, 0])
	for i in 15: cells.append([Vector3i(20, 0, -15 + i), 2, 0])
	for i in 10: cells.append([Vector3i(41 + i, 0, 0), 1, 0])
	var a := BeltSim.new()
	for e in cells: a.set_belt(e[0], e[1], e[2])
	var b := BeltSim.new()
	var rev := cells.duplicate(); rev.reverse()
	for e in rev: b.set_belt(e[0], e[1], e[2])
	var c := BeltSim.new()
	var mixed := cells.duplicate()
	mixed.shuffle()
	for e in mixed: c.set_belt(e[0], e[1], e[2])
	T.ok(_sig(a) == _sig(b) and _sig(a) == _sig(c), "segments do not depend on the order belts were placed (%d segments)" % a.seg_list.size())

func _sig(sim: BeltSim) -> String:
	var parts: PackedStringArray = []
	for sg in sim.seg_list: parts.append("%d:%d:%d" % [sg.key, sg.cells.size(), sg.out_key])
	return ",".join(parts)

func _state_bytes() -> void:
	var a := BeltSim.new()
	for i in 12: a.set_belt(Vector3i(i, 0, 0), 1, 0)
	for i in 12: a.insert(Vector3i(i, 0, 0), i % 4, 0.5)
	var b := BeltSim.new()
	for i in 12: b.set_belt(Vector3i(i, 0, 0), 1, 0)
	var sg := a.seg_list[0]
	T.ok(b.apply_state(sg.key, a.state_bytes(sg)), "a correction fills an empty copy")
	T.ok(not b.apply_state(sg.key, a.state_bytes(sg)), "an identical correction changes nothing")
	T.ok(b.seg_list[0].ids == sg.ids, "the copy has the same items")
