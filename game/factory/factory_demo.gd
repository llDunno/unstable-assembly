class_name FactoryDemo
extends RefCounted
## A small working line for /factory demo, tests and pictures: a coal drill and an iron drill on ore, a hopper that fuels the
## coal drill from a dropped crate (which fuels the iron drill in turn), belts to a smelter, the plates over belts into a bin.
## `o` is the cell of the hopper's row; the line runs east. Returns the machines' cells and the crate positions.
static func build(world: World, o: Vector3i) -> Dictionary:
	var fm := world.factory
	var v := world.voxels
	var iron := Registry.block_id("iron_ore"); var coal := Registry.block_id("coal_ore"); var stone := Registry.block_id("stone")
	for x in range(-1, 14): for z in range(-1, 4): for y in range(-5, 0):
		v.set_block(o + Vector3i(x, y, z), stone)
		v.set_block(o + Vector3i(x, 0, z), 0)
	for y in range(-4, 0):
		for dz in 2: for dx in 2: v.set_block(o + Vector3i(2 + dx, y, 1 + dz), iron)
		v.set_block(o + Vector3i(3, y, 0), coal)
	var cells := {"hopper": o + Vector3i(2, 0, 0), "coal_drill": o + Vector3i(3, 0, 0), "iron_drill": o + Vector3i(3, 0, 1),
		"smelter": o + Vector3i(8, 0, 1), "bin": o + Vector3i(12, 0, 1)}
	fm._place("f_hopper", cells.hopper, 0.0, 0)
	fm._place("f_drill", cells.iron_drill, 0.0, 0)
	fm._place("f_drill", cells.coal_drill, 0.0, 0)
	fm._place("f_smelter", cells.smelter, 0.0, 0)
	fm._place("f_bin", cells.bin, 0.0, 0)
	fm.set_belt(o + Vector3i(4, 0, 0), 2, 0)
	for i in 4: fm.set_belt(o + Vector3i(4 + i, 0, 1), 1, 0)
	for i in 3: fm.set_belt(o + Vector3i(9 + i, 0, 1), 1, 0)
	var crates: Array[Vector3] = []
	for i in 2:
		var p := fm.make_crate("coal", 20, Vector3(o) + Vector3(0.5 + i * 0.7, 1.3, -2.0), 0)
		if p != null: crates.append(p.global_position)
	return {"cells": cells, "crates": crates}
