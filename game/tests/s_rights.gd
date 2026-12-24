extends Node
## Rights: fire started by a player in Fort Wars never crosses x = 64 (their half), sand they cause to fall obeys the same
## rule, water too; the same fire started by the map crosses. Needs the Fort Wars mode on any map.
## ./gd run -- --host --map=void --mode=fortwars --port=27104 --no-ui --no-save --test=res://tests/s_rights.gd
const T := preload("res://tests/b_util.gd")
var w: World
var v: VoxelWorld
var sim: CellSim
var planks: int

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "s_rights"))
	await get_tree().process_frame
	w = Game.world; v = w.voxels; sim = w.sim
	planks = Registry.block_id("planks")
	T.ok(w.mode.id == "fortwars", "the mode is Fort Wars")
	var me := T.player(1, Vector3(30, 1, 30))
	me.alive = true; me.ready = true; me.team = 1
	for x in range(0, 128): v.set_block(Vector3i(x, 0, 60), Registry.block_id("stone"))
	for x in range(40, 90): v.set_block(Vector3i(x, 1, 60), planks)
	T.ok(w.mode.can_edit_block(me, Vector3i(60, 1, 60), 0) and not w.mode.can_edit_block(me, Vector3i(70, 1, 60), 0), "team 1 may edit x < 64 only")
	T.ok(sim.ignite(Vector3i(50, 1, 60), 1), "team 1 lights a plank at x = 50")
	T.ok(not sim.ignite(Vector3i(70, 1, 60), 1), "but not one at x = 70")
	sim.advance(400.0)
	var lo := 999; var hi := -1
	for x in range(40, 90): if v.get_block(Vector3i(x, 1, 60)) != planks: lo = mini(lo, x); hi = maxi(hi, x)
	T.ok(hi >= 55 and hi < 64, "the fire burned out the red half up to x = %d and never reached x = 64" % hi)
	T.ok(v.get_block(Vector3i(64, 1, 60)) == planks and v.get_block(Vector3i(80, 1, 60)) == planks, "x = 64 and everything beyond is untouched")
	# the map itself may cross
	for x in range(40, 90): v.set_block(Vector3i(x, 1, 60), planks)
	sim.ignite(Vector3i(60, 1, 60), 0)
	sim.advance(600.0)
	var hi2 := -1
	for x in range(40, 90): if v.get_block(Vector3i(x, 1, 60)) != planks: hi2 = maxi(hi2, x)
	T.ok(hi2 >= 70, "a fire the map started crosses x = 64 (reached x = %d)" % hi2)
	await _leaver()
	T.finish(get_tree(), "s_rights")

## The arsonist leaves while the fire burns: the fire keeps the rights of their team and still stops at x = 64.
func _leaver() -> void:
	var me: PlayerInfo = Game.players.get(1)
	for x in range(40, 90): v.set_block(Vector3i(x, 1, 60), planks)
	sim.fire.extinguish_all()
	sim.rng.seed = 1   # the spread is chance: a fixed seed keeps the case reproducible
	T.ok(sim.ignite(Vector3i(60, 1, 60), 1), "team 1 lights x = 60 again")
	sim.advance(3.0)
	var saved: PlayerInfo = me
	sim.player_left(1)
	Game.players.erase(1)
	T.ok(sim.instigator(1) == 1, "after the arsonist left, their effects still have an instigator")
	sim.advance(600.0)
	var hi := -1
	for x in range(40, 90): if v.get_block(Vector3i(x, 1, 60)) != planks: hi = maxi(hi, x)
	T.ok(hi >= 62 and hi < 64, "the fire the departed player lit stopped at x = %d (team 1 limit is 63)" % hi)
	T.ok(v.get_block(Vector3i(70, 1, 60)) == planks, "the other half is untouched")
	sim.step(); sim.advance(1.1)
	T.ok(sim.instigator(1) == 0 and sim._ghosts.is_empty(), "once the simulation is idle the departed player is forgotten")
	Game.players[1] = saved
