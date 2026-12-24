class_name G2Line
extends RefCounted
## Group 2 helper: the production line beside the Millrace river (C1, C2, C3, C4, E1 share it). Built with the real factory manager:
## a drill on iron ore (fuelled by a hopper with coal), belts, a smelter, a foundry, a bin; every machine is a real FMachine, the plates are real belt items.
const Z0 := 86                   ## the line runs west along this z, the river is south of it
const X_DRILL := 96
var w: World
var fm: FactoryManager
var gy := 21
var cells := {}
var pids := {}

static func flat(world: World, x0: int, x1: int, z0: int, z1: int, y: int, pad_z0 := 1, pad_z1 := 0) -> void:
	var v := world.voxels
	var grass := Registry.block_id("grass"); var dirt := Registry.block_id("dirt"); var stone := Registry.block_id("stone"); var conc := Registry.block_id("concrete")
	for x in range(x0, x1 + 1):
		for z in range(z0, z1 + 1):
			for yy in range(y - 6, y + 9):
				var id := 0
				if yy == y - 1: id = conc if (z >= pad_z0 and z <= pad_z1) else grass
				elif yy < y - 1: id = dirt if yy >= y - 3 else stone
				v.set_block(Vector3i(x, yy, z), id, 0)

func fuel(pid: int, n := 10) -> void:
	var m := fm.machine_of_pid(pid)
	for i in n: m.accept("coal")

func build(world: World, ground_y: int) -> void:
	w = world; fm = world.factory; gy = ground_y
	var v := w.voxels
	flat(w, 62, 102, Z0 - 12, Z0 + 4, gy, Z0 - 1, Z0 + 1)
	var iron := Registry.block_id("iron_ore")
	# five drills south of the belt (between belt and river), each over its own ore column and fuelled with coal
	for dx in [95, 93, 91, 89, 87]:
		for y in range(gy - 6, gy): v.set_block(Vector3i(dx, y, Z0 + 1), iron, 0)
		var dr := fm._place("f_drill", Vector3i(dx, gy, Z0 + 1), 0.0, 0)
		pids["drill%d" % dx] = dr.pid
	# the belt runs west: 11 cells, smelter, 6 cells, foundry, 6 cells, bin
	var x := 96
	for i in 11: fm.set_belt(Vector3i(x - i, gy, Z0), 3, 0)
	x -= 11
	var sm := fm._place("f_smelter", Vector3i(x, gy, Z0), 0.0, 0); pids.smelter = sm.pid; cells.smelter = x
	x -= 1
	for i in 6: fm.set_belt(Vector3i(x - i, gy, Z0), 3, 0)
	x -= 6
	var fo := fm._place("f_foundry", Vector3i(x, gy, Z0), 0.0, 0); pids.foundry = fo.pid; cells.foundry = x
	x -= 1
	for i in 6: fm.set_belt(Vector3i(x - i, gy, Z0), 3, 0)
	x -= 6
	var bn := fm._place("f_bin", Vector3i(x, gy, Z0), 0.0, 0); pids.bin = bn.pid; cells.bin = x
	# the power: two coal generators and three pylons along the south edge (the machines are electric here, so their lamps, glow and drills run)
	for gx in [96, 98]:
		var g := fm._place("f_generator", Vector3i(gx, gy, Z0 + 4), 0.0, 0)
		fuel(g.pid, 20)
	for px in [92, 86, 79]: fm._place("f_pylon", Vector3i(px, gy, Z0 + 4), 0.0, 0)

## Delivers the Lighthouse phases through the real order code (what the board does): stock the depot with exactly the goods asked for and call
## deliver_phase. Three phases unlock tier 4 (the press), five light the lamp.
static func finish_phases(world: World, n: int) -> void:
	var m: Variant = world.mode
	var guard := 0
	while (m.depots() as Array).is_empty() and guard < 600:
		await world.get_tree().process_frame; guard += 1
	var me: PlayerInfo = Game.me()
	for i in n:
		var dep: FMachine = m.depots()[0]
		var g: Dictionary = m.goods()
		dep.outbuf.clear()
		for k: String in g: dep.outbuf[k] = int(g[k])
		m.deliver_phase(me)
		dep.outbuf.clear()
