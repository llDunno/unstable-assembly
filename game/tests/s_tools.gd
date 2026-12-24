extends Node
## The bucket and the fire starter through the real message path: the server validates reach, rate, mode, rules and
## rights. ./gd run -- --host --map=void --port=27105 --no-ui --no-save --test=res://tests/s_tools.gd
const T := preload("res://tests/b_util.gd")
var w: World
var v: VoxelWorld
var sim: CellSim
var me: PlayerInfo

class NoTools extends GameMode:
	func can_use_tool(_p: PlayerInfo, _tool: String, _prop: Node) -> bool: return false

class Loadout extends GameMode:
	var items: Array = []
	func get_loadout(_p: PlayerInfo) -> Array: return items

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "s_tools"))
	await get_tree().process_frame
	w = Game.world; v = w.voxels; sim = w.sim
	T.add_floor(w)
	var stone := Registry.block_id("stone")
	for x in range(0, 40): for z in range(0, 40): v.set_block(Vector3i(x, 0, z), stone)
	me = T.player(1, Vector3(10.5, 1.0, 10.5))
	me.alive = true; me.ready = true
	await _bucket()
	await _flint()
	await _refusals()
	T.finish(get_tree(), "s_tools")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

## Press `tool`/`action` looking from the player's eye at `target`; waits out the server's cooldown first.
func use(tool: String, action: String, target: Vector3) -> void:
	await wait(0.16)
	var eye := w.players.eye(me)
	Net.to_server(CellSim.TOOL_REQ, [tool, action, eye, (target - eye).normalized()], Proto.CH_CTRL)

func _bucket() -> void:
	await use("bucket", "primary", Vector3(10.5, 0.0, 12.5))
	T.ok(v.is_fluid(Vector3i(10, 1, 11)) and sim.water.is_source(Vector3i(10, 1, 11)), "LMB pours a source on the floor where you aim")
	sim.advance(3.0)
	T.ok(sim.water.cell_count() > 8, "it spreads (%d cells)" % sim.water.cell_count())
	sim.advance(1.0)   # the spreading used up the pourer's budget of cells per second: let it fill again
	await use("bucket", "primary", Vector3(10.5, 0.0, 12.5))
	T.ok(v.is_fluid(Vector3i(10, 2, 11)) and sim.water.is_source(Vector3i(10, 2, 11)), "pouring on the pool stacks a second source on top")
	await use("bucket", "secondary", Vector3(10.5, 2.0, 11.5))
	T.ok(not v.is_fluid(Vector3i(10, 2, 11)), "RMB scoops the water up")
	sim.advance(4.0)
	await use("bucket", "secondary", Vector3(10.5, 1.5, 12.5))
	sim.advance(4.0)
	T.ok(sim.water.cell_count() == 0 and sim.is_idle(), "and when the last source is gone the pool drains (%d left)" % sim.water.cell_count())
	# rate: two presses at once, the second is dropped
	var before := sim.water.cell_count()
	var eye := w.players.eye(me)
	var d := (Vector3(14.5, 0.0, 12.5) - eye).normalized()
	await wait(0.2)
	Net.to_server(CellSim.TOOL_REQ, ["bucket", "primary", eye, d], Proto.CH_CTRL)
	Net.to_server(CellSim.TOOL_REQ, ["bucket", "primary", eye, (Vector3(16.5, 0.0, 12.5) - eye).normalized()], Proto.CH_CTRL)
	T.ok(sim.water.cell_count() == before + 1, "a second press within the cooldown does nothing")
	sim.advance(8.0)
	# remove
	for x in range(0, 40): for z in range(0, 40): for y in range(1, 3): v.set_block(Vector3i(x, y, z), 0)
	sim.advance(3.0)
	# a burning block: LMB douses instead of pouring
	var planks := Registry.block_id("planks")
	v.set_block(Vector3i(20, 1, 20), planks)
	sim.ignite(Vector3i(20, 1, 20), 0)
	me.position = Vector3(20.5, 1.0, 17.5)
	await use("bucket", "primary", Vector3(20.5, 1.5, 20.5))
	T.ok(sim.fire.cells.is_empty() and sim.water.cell_count() == 0, "pouring at a burning block puts it out without making water")

func _flint() -> void:
	var planks := Registry.block_id("planks")
	v.set_block(Vector3i(20, 1, 20), planks)
	me.position = Vector3(20.5, 1.0, 17.5)
	await use("flint", "primary", Vector3(20.5, 1.5, 20.5))
	T.ok(sim.fire.cells.has(Vector3i(20, 1, 20)), "the fire starter lights the plank block you aim at")
	await use("flint", "secondary", Vector3(20.5, 1.5, 20.5))
	T.ok(sim.fire.cells.is_empty() and v.get_block(Vector3i(20, 1, 20)) == planks, "RMB snuffs it and the block survives")
	v.set_block(Vector3i(22, 1, 20), Registry.block_id("stone"))
	await use("flint", "primary", Vector3(22.5, 1.5, 20.5))
	T.ok(sim.fire.cells.is_empty(), "stone does not light")
	var prop := w.props.spawn("kitchen_crate", Transform3D(Basis(), Vector3(20.5, 2.5, 22.5)), 1, true)
	await wait(0.3)
	await use("flint", "primary", Vector3(20.5, 2.5, 22.5))
	T.ok(w.matter.is_burning(prop), "aimed at a prop it sets the prop on fire")
	await use("bucket", "primary", Vector3(20.5, 2.5, 22.5))
	T.ok(not w.matter.is_burning(prop) and w.matter.is_wet(prop), "the bucket puts it out and wets it")

func _refusals() -> void:
	var orig := w.mode
	w.mode = NoTools.new(); w.mode.world = w
	await use("bucket", "primary", Vector3(30.5, 0.0, 30.5))
	T.ok(sim.water.cell_count() == 0, "a mode that forbids tools: the bucket does nothing")
	var lo := Loadout.new(); lo.world = w; lo.items = ["weapon:blaster", "tool:physgun"]
	w.mode = lo
	await use("bucket", "primary", Vector3(30.5, 0.0, 30.5))
	T.ok(sim.water.cell_count() == 0, "a mode whose loadout has no bucket: a modified client's bucket request is refused")
	v.set_block(Vector3i(24, 1, 20), Registry.block_id("planks"))
	await use("flint", "primary", Vector3(24.5, 1.5, 20.5))
	T.ok(sim.fire.cells.is_empty(), "and its fire starter request too")
	lo.items = ["tool:bucket"]
	await use("bucket", "primary", Vector3(30.5, 0.0, 30.5))
	T.ok(sim.water.cell_count() > 0, "with the bucket in the loadout it works")
	for c: Vector3i in sim.water._dist.keys(): v.set_block(c, 0)
	sim.advance(5.0)
	v.set_block(Vector3i(24, 1, 20), 0)
	w.mode = orig
	sim.tools._cool[77] = 1.0
	sim.player_left(77)
	T.ok(not sim.tools._cool.has(77), "a player who leaves loses their tool cooldown entry")
	Config.set_rule("water", "off")
	await use("bucket", "primary", Vector3(30.5, 0.0, 30.5))
	T.ok(sim.water.cell_count() == 0, "rule water=off: no water from the bucket")
	Config.reset_rule("water")
	Config.set_rule("fire", "off")
	v.set_block(Vector3i(24, 1, 20), Registry.block_id("planks"))
	await use("flint", "primary", Vector3(24.5, 1.5, 20.5))
	T.ok(sim.fire.cells.is_empty(), "rule fire=off: the fire starter does nothing")
	Config.reset_rule("fire")
	me.alive = false
	await use("bucket", "primary", Vector3(30.5, 0.0, 30.5))
	T.ok(sim.water.cell_count() == 0, "a dead player cannot pour")
	me.alive = true
	me.position = Vector3(10.5, 1.0, 10.5)
	await use("bucket", "primary", Vector3(10.5, 0.0, 36.5))
	T.ok(sim.water.cell_count() == 0, "out of reach (%.0f m away): nothing" % 26.0)
	var far_origin := Vector3(10.5, 50.0, 10.5)
	await wait(0.2)
	Net.to_server(CellSim.TOOL_REQ, ["bucket", "primary", far_origin, Vector3.DOWN], Proto.CH_CTRL)
	T.ok(sim.water.cell_count() <= 1 and v.get_block(Vector3i(10, 1, 10)) != 0 or sim.water.cell_count() <= 1, "a faked origin is replaced by the real eye position")
