extends Node
## Loose blocks: a 20-high sand column falls one cell in exactly 40 writes within 3 s, gravel, snow and charcoal fall
## too, a block lands on top of what was built under it, a player under it is hurt and lifted, water gives way, rights
## and the host rule are obeyed, at most 64 falls start per step.
## ./gd run -- --host --map=void --port=27101 --no-ui --no-save --test=res://tests/s_loose.gd
const T := preload("res://tests/b_util.gd")
var w: World
var v: VoxelWorld
var sim: CellSim
var stone: int
var sand: int

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "s_loose"))
	await get_tree().process_frame
	w = Game.world; v = w.voxels; sim = w.sim
	stone = Registry.block_id("stone"); sand = Registry.block_id("sand")
	T.add_floor(w)
	for x in range(0, 40): for z in range(0, 40): v.set_block(Vector3i(x, 0, z), stone)
	await _column()
	await _realtime()
	await _kinds()
	await _reserved_and_built()
	await _water_and_player()
	await _rules()
	await _cap()
	await _settle()
	T.finish(get_tree(), "s_loose")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _column() -> void:
	v.set_block(Vector3i(10, 1, 10), stone)
	for y in range(2, 22): v.set_block(Vector3i(10, y, 10), sand)
	var writes := [0]
	var count := func(c: Vector3i, _o: int, _n: int, _by: int) -> void: if c.x == 10 and c.z == 10 and c.y >= 1: writes[0] += 1
	v.block_changed.connect(count)
	v.set_block(Vector3i(10, 1, 10), 0)   # remove the base (one write, not counted below)
	writes[0] = 0
	sim.advance(3.0)
	v.block_changed.disconnect(count)
	var ok := true
	for y in range(1, 21): if v.get_block(Vector3i(10, y, 10)) != sand: ok = false
	T.ok(ok and v.get_block(Vector3i(10, 21, 10)) == 0, "all 20 sand blocks sit one cell lower after 3 s of simulation")
	T.ok(writes[0] == 40, "exactly 40 writes (20 clears, 20 landings), got %d" % writes[0])
	T.ok(sim.is_idle(), "the simulation is idle again")

func _realtime() -> void:
	v.set_block(Vector3i(14, 1, 10), stone)
	for y in range(2, 12): v.set_block(Vector3i(14, y, 10), sand)
	v.set_block(Vector3i(14, 1, 10), 0)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 3500 and v.get_block(Vector3i(14, 11, 10)) != 0: await get_tree().process_frame
	await wait(0.5)
	T.ok(v.get_block(Vector3i(14, 1, 10)) == sand and v.get_block(Vector3i(14, 10, 10)) == sand and v.get_block(Vector3i(14, 11, 10)) == 0, "in real time a 10-high column drops one cell (%d ms)" % (Time.get_ticks_msec() - t0))

func _kinds() -> void:
	for name_ in ["gravel", "snow", "charcoal"]:
		var id := Registry.block_id(name_)
		var c := Vector3i(20 + ["gravel", "snow", "charcoal"].find(name_) * 2, 6, 20)
		v.set_block(c, id)
		sim.advance(2.0)
		T.ok(v.get_block(c) == 0 and v.get_block(Vector3i(c.x, 1, c.z)) == id, "%s falls 5 cells and lands on the floor" % name_)
	var c := Vector3i(26, 1, 20)
	v.set_block(c, sand)
	sim.advance(1.0)
	T.ok(v.get_block(c) == sand, "sand on stone stays")

func _reserved_and_built() -> void:
	# a block built under the falling block before it lands: it rests on top of that instead
	var c := Vector3i(30, 8, 10)
	v.set_block(c, sand)
	sim.advance(0.3)   # clears the source, in flight
	T.ok(v.get_block(c) == 0 and sim.loose.flying_count() == 1, "the block is in flight")
	v.set_block(Vector3i(30, 1, 10), stone)
	sim.advance(2.0)
	T.ok(v.get_block(Vector3i(30, 2, 10)) == sand and v.get_block(Vector3i(30, 1, 10)) == stone, "it comes to rest on the block built under it")

func _water_and_player() -> void:
	var water := Registry.block_id("water")
	v.set_block(Vector3i(5, 1, 30), water)
	v.set_block(Vector3i(5, 4, 30), sand)
	sim.advance(2.0)
	T.ok(v.get_block(Vector3i(5, 1, 30)) == sand and v.get_block(Vector3i(5, 4, 30)) == 0, "sand sinks into water and replaces it")
	var me := T.player(1, Vector3(8.5, 1.0, 30.5))
	me.health = 100
	me.alive = true; me.ready = true
	var before := me.health
	v.set_block(Vector3i(8, 6, 30), sand)
	sim.advance(2.0)
	T.ok(v.get_block(Vector3i(8, 1, 30)) == sand and me.position.y >= 1.9, "a player in the landing cell is lifted on top (y %.2f)" % me.position.y)
	T.ok(me.health < before or not w.mode.can_damage(null, me), "damage 10 x height unless the mode forbids it (%d -> %d)" % [before, me.health])

func _rules() -> void:
	Config.set_rule("loose", "off")
	v.set_block(Vector3i(34, 5, 34), sand)
	sim.advance(2.0)
	T.ok(v.get_block(Vector3i(34, 5, 34)) == sand, "rule loose=off: it stays where it is")
	Config.reset_rule("loose")
	sim.advance(1.0)
	v.set_block(Vector3i(34, 5, 34), 0)
	# an instigator who may not edit that block starts nothing (Sandbox allows everything, so use a fake mode check)
	var orig := w.mode
	var strict := StrictMode.new(); strict.world = w
	w.mode = strict
	v.set_block(Vector3i(36, 5, 34), sand, 1)
	sim.advance(2.0)
	T.ok(v.get_block(Vector3i(36, 5, 34)) == sand, "an instigator without rights cannot make blocks fall")
	w.mode = orig
	v.set_block(Vector3i(36, 5, 34), 0)

class StrictMode extends GameMode:
	func can_edit_block(_p: PlayerInfo, _cell: Vector3i, _id: int) -> bool: return false

func _cap() -> void:
	# 100 loose blocks hanging over air: no more than 64 start per step
	for i in 100:
		v.set_block(Vector3i(i % 10, 9, 22 + i / 10), sand)
	var peak := 0
	for i in 60:
		sim.step()
		peak = maxi(peak, sim.loose.started)
	T.ok(peak <= CellSim.FALL_CAP and peak > 0, "at most %d falls start per step (peak %d)" % [CellSim.FALL_CAP, peak])
	sim.advance(3.0)
	var down := 0
	for i in 100: if v.get_block(Vector3i(i % 10, 1, 22 + i / 10)) == sand: down += 1
	T.ok(down == 100 and sim.is_idle(), "all 100 landed (%d)" % down)

## A world saved while blocks fall (autosave is every 120 s): settle() lands them all, none is lost.
func _settle() -> void:
	for y in range(20, 30): v.set_block(Vector3i(35, y, 35), sand)
	v.set_block(Vector3i(36, 12, 35), sand)
	sim.advance(0.3)
	T.ok(sim.loose.flying_count() > 0, "blocks are in the air (%d)" % sim.loose.flying_count())
	sim.settle()
	var n := 0
	for y in range(0, 40):
		if v.get_block(Vector3i(35, y, 35)) == sand: n += 1
		if v.get_block(Vector3i(36, y, 35)) == sand: n += 1
	T.ok(n == 11 and sim.loose.flying_count() == 0, "after settle() all 11 sand blocks are in the world and none flies (%d)" % n)
	T.ok(v.get_block(Vector3i(35, 1, 35)) == sand and v.get_block(Vector3i(35, 10, 35)) == sand and v.get_block(Vector3i(36, 1, 35)) == sand, "stacked on the ground")
	sim.advance(3.0)
	T.ok(sim.is_idle(), "and the simulation is idle")
