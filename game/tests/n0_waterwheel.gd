extends Node
## Integration (N0): a water wheel on the world's electric nets. No water: no power. The sea of a flood: it turns and the assembler beside it works
## and the net is not tripped by the water around its own wheel. Still water in a pool does not turn it, a stream does. A fuel generator in the same
## water trips its net (the machine setting), the wheel does not.
## ./gd run -- --host --map=void --port=32880 --no-ui --no-save --test=res://tests/n0_waterwheel.gd
const T := preload("res://tests/b_util.gd")
var w: World
var fm: FactoryManager

func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "n0_waterwheel"))
	await get_tree().process_frame
	w = Game.world; fm = w.factory
	T.add_floor(w)
	await _run()
	T.finish(get_tree(), "n0_waterwheel")

func put(kind: String, c: Vector3i, dir := 0) -> FMachine:
	var p := fm._place("f_" + kind, c, float((4 - dir) % 4) * PI * 0.5, 1)
	return fm.machine_of_pid(p.pid)

func secs(s: float) -> void: await get_tree().create_timer(s).timeout

func _run() -> void:
	var el: Object = w.sim.get("electric")
	T.ok(Recipes.machine("waterwheel").get("water", false) and Registry.prop("f_waterwheel").get("factory", false), "the water wheel is a factory machine with a prop")
	var wheel := put("waterwheel", Vector3i(60, 3, 60))
	var asm := put("assembler", Vector3i(62, 8, 61), 1)
	var pyl := put("pylon", Vector3i(60, 8, 61))
	(w.logic.gadgets[asm.pid] as Gadget).ins["Recipe"] = "gear"
	asm.inbuf["iron_plate"] = 30
	await secs(4.0)
	T.ok(pyl != null and wheel.supply_kw == 0.0 and wheel.problem == FMachine.P_WATER and asm.problem == FMachine.P_POWER, "dry: no supply (%s), the assembler waits (%s)" % [wheel.problem_text(), asm.problem_text()])
	# the sea of a flood
	w.voxels.sea = 6
	await secs(5.0)
	var inf := fm.power.info_of(asm.pid)
	T.ok(wheel.supply_kw == 40.0, "in the sea of a flood the wheel gives 40 kW (%.1f)" % wheel.supply_kw)
	T.ok(float(inf.get("supply", 0.0)) == 40.0 and asm.power > 0.0, "the assembler gets a share of it (%.2f): %s" % [asm.power, str(inf)])
	T.ok(not bool(el.call("is_tripped", asm.pid)), "water around the wheel does not trip its net (the machines stand dry above it, a pylon links them)")
	T.ok(asm.working or asm.stock("gear") > 0, "the assembler works under water (%d gears)" % asm.stock("gear"))
	# a fuel generator in the same flood trips its net
	var gen := put("generator", Vector3i(66, 3, 60))
	var asm2 := put("assembler", Vector3i(67, 3, 60), 1)
	for i in 3: gen.accept("coal")
	await secs(5.0)
	T.ok(bool(el.call("is_tripped", asm2.pid)) or asm2.power == 0.0, "a fuel generator in the flood trips its net (power %.2f)" % asm2.power)
	w.props.remove(gen.pid); w.props.remove(asm2.pid)
	# the water goes down: the wheel stops
	w.voxels.sea = 0
	await secs(4.0)
	T.ok(wheel.supply_kw == 0.0 and asm.power <= 0.0, "when the water is gone the wheel stops (%.1f kW)" % wheel.supply_kw)
	# a stream
	w.sim.water.place_source(Vector3i(60, 7, 60), 1)
	await secs(5.0)
	T.ok(wheel.supply_kw > 0.0, "a stream that falls past the wheel turns it (%.1f kW)" % wheel.supply_kw)
