extends Node
## Electricity (docs/DEPTH.md 231 to 233): a Spark makes a line of metal blocks live, a plank cuts it, water touching a raw net
## becomes live and shocks, a plank under the feet insulates, an oversized net trips and resets after TRIP_HOLD, a safe source
## trips when wet, supply and demand give a brown-out, a Breaker prop cuts and joins a line, cables bridge a gap, lamps light on
## a live net, the host rule off and contained are obeyed, /freeze keeps the state.
## ./gd run -- --host --map=void --port=32500 --no-ui --no-save --test=res://tests/p1_electric.gd
const T := preload("res://tests/b_util.gd")
var w: World
var v: VoxelWorld
var sim: CellSim
var el: SimElectric
var me: PlayerInfo
var metal: int
var stone: int
var planks: int
var water: int
var spark0: Prop
var probe0: Prop

func _ready() -> void:
	get_tree().create_timer(58.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "p1_electric"))
	await get_tree().process_frame
	w = Game.world; v = w.voxels; sim = w.sim; el = sim.electric
	metal = Registry.block_id("metal"); stone = Registry.block_id("stone"); planks = Registry.block_id("planks"); water = Registry.block_id("water")
	T.add_floor(w)
	me = T.player(1, Vector3(60, 5, 60))
	me.ready = true
	Config.set_rule("electric", "on")
	Config.args["sandbox_damage"] = true   # the sandbox lets players hurt each other only when the host says so
	await _line()
	await _shock()
	await _trip()
	await _wet_safe()
	await _brown_out()
	await _bridge()
	await _rules()
	await _stories()
	await _insulators_and_npcs()
	T.finish(get_tree(), "p1_electric")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _row(x0: int, x1: int, y: int, z: int, id: int) -> void:
	for x in range(x0, x1 + 1): v.set_block(Vector3i(x, y, z), id)

func _spawn(def: String, pos: Vector3, yaw := 0.0) -> Prop:
	return w.props.spawn(def, Transform3D(Basis(Vector3.UP, yaw), pos), 1, true)

func _out(p: Prop, port: String) -> float: return float(w.logic.gadgets[p.pid].outs.get(port, -1.0))

func _lives(x0: int, x1: int, y: int, z: int) -> int:
	var n := 0
	for x in range(x0, x1 + 1): if el.live.has(Vector3i(x, y, z)): n += 1
	return n

## A line of 20 metal blocks with a Spark on the first and a Probe on the last.
func _line() -> void:
	T.ok(Rules.INACTIVE.is_empty() and Rules.KEYS.has("electric"), "the host rule electric is active")
	_row(0, 19, 0, 0, metal)
	spark0 = _spawn("gadget_spark", Vector3(0.5, 1.31, 0.5))
	probe0 = _spawn("gadget_probe", Vector3(19.5, 1.26, 0.5))
	var spark := spark0
	var probe := probe0
	sim.advance(1.0)
	T.ok(_lives(0, 19, 0, 0) == 20, "a Spark makes the 20 metal blocks it touches live (%d)" % _lives(0, 19, 0, 0))
	T.ok(el.is_live(spark.pid) and el.is_live(probe.pid), "the Spark and the Probe read as live")
	T.ok(_out(probe, "Live") == 1.0 and _out(probe, "Power") == 300.0 and _out(probe, "Cells") >= 20.0 and _out(probe, "Tripped") == 0.0,
		"the Probe reads live, 300 W, %d cells" % int(_out(probe, "Cells")))
	T.ok(_out(spark, "Live") == 1.0, "the Spark's own Live output is 1")
	v.set_block(Vector3i(10, 0, 0), planks)
	sim.advance(1.0)
	T.ok(_lives(0, 9, 0, 0) == 10 and _lives(11, 19, 0, 0) == 0, "a plank cuts the line: wood insulates")
	T.ok(_out(probe, "Live") == 0.0 and not el.is_live(probe.pid), "and the Probe behind it reads dead")
	v.set_block(Vector3i(10, 0, 0), metal)
	sim.advance(1.0)
	T.ok(_lives(0, 19, 0, 0) == 20 and _out(probe, "Live") == 1.0, "metal back in: live again")
	var g: Gadget = w.logic.gadgets[spark.pid]
	g.ins["Enable"] = 0.0
	sim.advance(1.0)
	T.ok(el.live.is_empty() and _out(probe, "Live") == 0.0, "Enable 0 switches the Spark off: nothing is live")
	g.ins["Enable"] = 1.0
	sim.advance(1.0)
	T.ok(el.live.size() == 20, "Enable 1: live again")

## Water on a raw net is live and shocks a swimmer, metal under the feet shocks, a plank under the feet insulates.
func _shock() -> void:
	# a stone basin of three water cells above the line at x = 5 to 7
	_row(4, 8, 1, 1, stone); _row(4, 8, 1, -1, stone)
	v.set_block(Vector3i(4, 1, 0), stone); v.set_block(Vector3i(8, 1, 0), stone)
	_row(5, 7, 1, 0, water)
	sim.advance(1.0)
	T.ok(el.live.has(Vector3i(6, 1, 0)) and el.live.has(Vector3i(5, 1, 0)), "water touching the net is live")
	me.health = 100; Game.push_info(me)
	me.position = Vector3(6.5, 1.0, 0.5)
	sim.advance(1.2)
	T.ok(me.health <= 90 and me.health >= 85, "standing in live water: 10 damage a second (%d left after 1.2 s)" % me.health)
	me.health = 100
	me.position = Vector3(2.5, 1.0, 0.5)   # on live metal
	sim.advance(1.2)
	T.ok(me.health <= 90, "standing on live metal shocks (%d)" % me.health)
	v.set_block(Vector3i(14, 1, 0), planks)
	me.health = 100
	me.position = Vector3(14.5, 2.0, 0.5)
	sim.advance(1.6)
	T.ok(me.health == 100, "standing on a plank over live metal does not (%d)" % me.health)
	me.health = 100
	me.position = Vector3(40, 1, 40)
	sim.advance(1.2)
	T.ok(me.health == 100, "away from the net nothing happens")
	for c in [Vector3i(5, 1, 0), Vector3i(6, 1, 0), Vector3i(7, 1, 0)]: v.set_block(c, 0)
	sim.advance(1.0)
	T.ok(not el.live.has(Vector3i(6, 1, 0)), "water gone: no longer live")

## A net of 400 blocks trips, and resets three seconds after it was cut down.
func _trip() -> void:
	for x in range(0, 20): for z in range(5, 25): v.set_block(Vector3i(x, 0, z), metal)
	for z in range(1, 5): v.set_block(Vector3i(0, 0, z), metal)   # joins the plate to the line at x = 0
	sim.advance(1.0)
	T.ok(_out(probe0, "Tripped") == 1.0 and el.live.is_empty(), "a net of 400 blocks trips: nothing is live, Probe Tripped = 1")
	T.ok(_out(probe0, "Cells") > float(SimElectric.CELL_CAP), "and says how big it is (%d)" % int(_out(probe0, "Cells")))
	v.set_block(Vector3i(0, 0, 4), 0)
	sim.advance(1.0)
	T.ok(_out(probe0, "Tripped") == 1.0 and el.live.is_empty(), "cut down it stays off while the breaker holds")
	sim.advance(3.5)
	T.ok(_out(probe0, "Tripped") == 0.0 and _out(probe0, "Live") == 1.0 and _lives(0, 19, 0, 0) == 20, "then the line switches itself on again")
	for x in range(0, 20): for z in range(1, 25): v.set_block(Vector3i(x, 0, z), 0)
	sim.advance(1.0)

## A safe source (a machine's generator) trips when water touches its net and resets when it dried.
func _wet_safe() -> void:
	_row(30, 39, 0, 30, metal)
	var cable := _spawn("cable_2", Vector3(30.5, 1.075, 30.5), PI / 2.0)
	var probe := _spawn("gadget_probe", Vector3(39.5, 1.26, 30.5))
	el.set_supply(cable.pid, 500.0, true)
	sim.advance(1.0)
	T.ok(_out(probe, "Live") == 1.0 and _out(probe, "Power") == 500.0, "a source set through the API powers the line (500 W)")
	for c in [Vector3i(33, 1, 30), Vector3i(35, 1, 30), Vector3i(34, 1, 29), Vector3i(34, 1, 31)]: v.set_block(c, stone)   # a ring around one water cell
	v.set_block(Vector3i(34, 1, 30), water)
	sim.advance(1.0)
	var key := el.net_of(probe.pid)
	T.ok(_out(probe, "Tripped") == 1.0 and _out(probe, "Wet") == 1.0 and el.net_stats(key).get("reason", "") == "wet",
		"water touching a safe net trips it (reason: %s)" % el.net_stats(key).get("reason", "?"))
	T.ok(_lives(30, 39, 0, 30) == 0, "and none of its blocks is live while it is tripped")
	v.set_block(Vector3i(34, 1, 30), 0)
	sim.advance(1.5)
	T.ok(_out(probe, "Tripped") == 1.0, "dried, it still waits out the hold")
	sim.advance(3.0)
	T.ok(_out(probe, "Live") == 1.0 and _out(probe, "Tripped") == 0.0, "then it switches itself on again")
	el.set_supply(cable.pid, 0.0)
	sim.advance(1.0)
	T.ok(_out(probe, "Live") == 0.0, "no source: dead")
	for x in range(30, 40): v.set_block(Vector3i(x, 0, 30), 0)

## Demand twice the supply: every terminal runs at 50%, a lamp lights on the net and goes out with it.
func _brown_out() -> void:
	_row(50, 59, 0, 50, metal)
	var spark := _spawn("gadget_spark", Vector3(50.5, 1.31, 50.5))
	var lamp := _spawn("furniture_lamp_standing", Vector3(55.5, 0.95 + 1.0, 50.5))
	var probe := _spawn("gadget_probe", Vector3(59.5, 1.26, 50.5))
	var glamp := _spawn("gadget_lamp", Vector3(52.5, 1.29, 50.5))
	sim.advance(1.0)
	T.ok(el.is_live(glamp.pid) and _out(probe, "Load") == 22.0, "the lamp gadget on the net is live and asks 10 W (load %d W)" % int(_out(probe, "Load")))
	T.ok(w.matter.is_lit(lamp), "a lamp standing on a live net lights")
	T.ok(is_equal_approx(el.supplied(lamp.pid), 1.0) and is_equal_approx(el.dim(lamp.pid), 1.0), "and gets all it asks for (%d W)" % int(SimElectric.watts_of("furniture_lamp_standing")))
	var ask := 300.0 * 2.0 - SimElectric.watts_of("furniture_lamp_standing") - SimElectric.watts_of("gadget_lamp")
	el.set_demand(probe.pid, ask)
	sim.advance(1.0)
	T.ok(is_equal_approx(el.supplied(lamp.pid), 0.5) and is_equal_approx(el.supplied(probe.pid), 0.5), "demand twice the supply: everything gets 50%% (%.2f)" % el.supplied(lamp.pid))
	T.ok(_out(probe, "Load") == 600.0 and _out(probe, "Power") == 300.0, "the Probe reads the load of 600 W against 300 W")
	T.ok(is_equal_approx(el.dim(lamp.pid), 0.5), "the lamp dims to half")
	el.set_demand(probe.pid, 0.0)
	sim.advance(1.0)
	T.ok(is_equal_approx(el.supplied(lamp.pid), 1.0), "the load goes: full power again")
	w.logic.gadgets[spark.pid].ins["Enable"] = 0.0
	sim.advance(1.0)
	T.ok(not w.matter.is_lit(lamp) and el.supplied(lamp.pid) == 0.0, "power gone: the lamp goes out")
	w.logic.gadgets[spark.pid].ins["Enable"] = 1.0
	sim.advance(1.0)
	T.ok(w.matter.is_lit(lamp), "power back: it lights again")
	for x in range(50, 60): v.set_block(Vector3i(x, 0, 50), 0)
	sim.advance(1.0)

## Cables bridge a gap, a Breaker in the chain cuts and joins the far side.
func _bridge() -> void:
	_row(0, 3, 0, 70, metal); _row(7, 10, 0, 70, metal)
	_spawn("gadget_spark", Vector3(0.5, 1.31, 70.5))
	var probe := _spawn("gadget_probe", Vector3(10.5, 1.26, 70.5))
	sim.advance(1.0)
	T.ok(_out(probe, "Live") == 0.0 and _lives(0, 3, 0, 70) == 4 and _lives(7, 10, 0, 70) == 0, "a gap of three cells is not crossed")
	_spawn("cable_1", Vector3(4.5, 1.075, 70.5), PI / 2.0)
	var br := _spawn("gadget_breaker", Vector3(5.4, 1.22, 70.5))
	_spawn("cable_2", Vector3(6.8, 1.075, 70.5), PI / 2.0)
	sim.advance(1.0)
	T.ok(_out(probe, "Live") == 1.0 and _lives(7, 10, 0, 70) == 4, "cable, Breaker and cable bridge it: the far side is live")
	w.logic.gadgets[br.pid].ins["Closed"] = 0.0
	sim.advance(1.0)
	T.ok(_out(probe, "Live") == 0.0 and _lives(0, 3, 0, 70) == 4, "Closed 0 opens the Breaker: only the near side stays live")
	w.logic.gadgets[br.pid].ins["Closed"] = 1.0
	sim.advance(1.0)
	T.ok(_out(probe, "Live") == 1.0, "Closed 1 closes it again")

## The host rule: off puts everything out, contained stops 32 cells from the source, /freeze keeps the state.
func _rules() -> void:
	_row(0, 79, 0, 90, metal)
	_spawn("gadget_spark", Vector3(0.5, 1.31, 90.5))
	sim.advance(1.0)
	T.ok(_lives(0, 79, 0, 90) == 80, "rule on: all 80 blocks live")
	Config.set_rule("electric", "off")
	sim.advance(1.0)
	T.ok(el.live.is_empty(), "rule off: nothing is live")
	Config.set_rule("electric", "contained")
	sim.advance(1.0)
	var n := _lives(0, 79, 0, 90)
	T.ok(n >= 32 and n <= 34 and _lives(40, 79, 0, 90) == 0, "rule contained: live only within %d cells of the Spark (%d)" % [Rules.CONTAIN_RADIUS, n])
	Config.set_rule("electric", "on")
	sim.advance(1.0)
	sim.set_frozen(true, "p1")
	var before := el.live.size()
	v.set_block(Vector3i(5, 0, 90), planks)
	await wait(1.2)
	T.ok(el.live.size() == before, "/freeze keeps the state")
	sim.set_frozen(false, "p1")
	await wait(1.2)
	T.ok(el.live.size() < before, "and thawing lets the plank cut the line (%d to %d)" % [before, el.live.size()])

## DEPTH.md stories 12 and 13: an electric fence, and a metal thing tipped from the fence into the moat makes the moat live.
func _stories() -> void:
	_row(0, 5, 0, 120, metal)
	_row(6, 9, 0, 120, stone)
	_spawn("gadget_spark", Vector3(0.5, 1.31, 120.5))
	for c in [Vector3i(7, 1, 119), Vector3i(7, 1, 121), Vector3i(6, 1, 120), Vector3i(8, 1, 120)]: v.set_block(c, stone)
	v.set_block(Vector3i(7, 1, 120), water)
	sim.advance(1.0)
	T.ok(_lives(0, 5, 0, 120) == 6 and not el.live.has(Vector3i(7, 1, 120)), "the fence is live, the moat three cells away is not")
	var fridge := _spawn("kitchen_fridge_a", Vector3(6.5, 1.0 + 0.75, 120.5))
	sim.advance(1.0)
	T.ok(el.live.has(Vector3i(7, 1, 120)) and el.is_live(fridge.pid), "a fridge tipped across the gap carries the current into the moat")
	var hp := 100
	me.health = hp
	_at_sim(Vector3(7.5, 1.0, 120.5))
	sim.advance(1.2)
	T.ok(me.health < hp, "and the swimmer in it is shocked (%d)" % me.health)
	w.props.remove(fridge.pid)
	sim.advance(1.0)
	T.ok(not el.live.has(Vector3i(7, 1, 120)), "take the fridge away and the moat is safe again")
	_at_sim(Vector3(60, 5, 60))
	var planks_on_fence := Vector3i(3, 1, 120)
	v.set_block(planks_on_fence, planks)
	me.health = 100
	_at_sim(Vector3(3.5, 2.0, 120.5))
	sim.advance(1.2)
	T.ok(me.health == 100, "a plank laid on the fence lets an attacker cross it unharmed (%d)" % me.health)

## Review fixes: a thin rug insulates, a zombie on a live floor is hurt, a shock that cannot hurt does not throw either.
func _insulators_and_npcs() -> void:
	for x in range(20, 32): for z in range(95, 107): v.set_block(Vector3i(x, 0, z), metal)
	_spawn("gadget_spark", Vector3(20.5, 1.31, 95.5))
	sim.advance(1.0)
	me.health = 100; me.position = Vector3(26.5, 1.0, 101.5)
	sim.advance(1.2)
	T.ok(me.health < 100, "bare live floor shocks (%d)" % me.health)
	var rug := _spawn("furniture_rug_oval_a", Vector3(26.5, 1.04, 101.5))
	me.health = 100; me.position = Vector3(26.5, 1.08, 101.5)
	sim.advance(1.6)
	T.ok(me.health == 100, "a thin rug under the feet insulates (%d)" % me.health)
	w.props.remove(rug.pid)
	me.health = 100; me.position = Vector3(26.5, 1.0, 101.5)
	sim.advance(1.2)
	T.ok(me.health < 100, "rug gone: shocked again (%d)" % me.health)
	me.position = Vector3(60, 5, 60)
	var z := w.npcs.spawn("walker", Vector3(26.5, 1.0, 103.5), {"idle": true})
	T.ok(z != null, "a walker spawned")
	if z != null:
		var hp0 := z.hp
		sim.advance(1.2)
		T.ok(z.hp < hp0, "a zombie on live metal is hurt (%d to %d)" % [int(hp0), int(z.hp)])
		w.npcs._remove(z, false)
	Config.args["sandbox_damage"] = false
	me.health = 100; me.position = Vector3(26.5, 1.0, 101.5)
	sim.advance(1.2)
	T.ok(me.health == 100, "no damage rule: no shock")
	Config.args["sandbox_damage"] = true
	me.position = Vector3(60, 5, 60)

func _at_sim(pos: Vector3) -> void: me.position = pos
