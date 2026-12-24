extends Node
## The factory on the world's electric nets (agent/P1: world.sim.electric). Skips itself while that branch is not merged. A generator touching an
## assembler is one net; the assembler works on the world's share; a second pair of assemblers brings a brown-out; water on the net trips it.
## ./gd run -- --host --map=void --port=32845 --no-ui --no-save --test=res://tests/r_power_p1.gd
const T := preload("res://tests/b_util.gd")
var w: World
var fm: FactoryManager

func _ready() -> void:
	get_tree().create_timer(70.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "r_power_p1"))
	await get_tree().process_frame
	w = Game.world; fm = w.factory
	if not ("electric" in w.sim) or w.sim.get("electric") == null:
		print("[b] SKIP the world has no electric nets (agent/P1 is not merged)")
		T.finish(get_tree(), "r_power_p1")
		return
	T.add_floor(w)
	await _run()
	T.finish(get_tree(), "r_power_p1")

func put(kind: String, c: Vector3i, dir := 0) -> FMachine:
	var p := fm._place("f_" + kind, c, float((4 - dir) % 4) * PI * 0.5, 1)
	return fm.machine_of_pid(p.pid)

func secs(s: float) -> void: await get_tree().create_timer(s).timeout

func _run() -> void:
	var el: Object = w.sim.get("electric")
	var gen := put("generator", Vector3i(20, 9, 20))
	var asm := put("assembler", Vector3i(21, 9, 20), 1)
	(w.logic.gadgets[asm.pid] as Gadget).ins["Recipe"] = "gear"
	asm.inbuf["iron_plate"] = 40
	for i in 4: gen.accept("coal")
	await secs(7.0)
	T.ok(fm.power.electric() == el, "the factory uses the world's electric nets")
	T.ok(el.call("net_of", asm.pid) != 0 and el.call("net_of", asm.pid) == el.call("net_of", gen.pid), "a generator touching an assembler is one net")
	T.ok(asm.working or asm.stock("gear") > 0, "the assembler works on the world's share (%.2f, %d gears)" % [asm.power, asm.stock("gear")])
	var info := fm.power.info_of(asm.pid)
	T.ok(bool(info.get("ext", false)) and float(info.supply) == 100.0, "its net offers 100 kW: %s" % str(info))
	# a brown-out: more demand on the same net
	var crowd: Array[FMachine] = []
	for i in 4:
		var a := put("assembler", Vector3i(22 + i, 9, 20), 1)
		a.inbuf["iron_plate"] = 40
		(w.logic.gadgets[a.pid] as Gadget).ins["Recipe"] = "gear"
		crowd.append(a)
	await secs(6.0)
	var inf := fm.power.info_of(asm.pid)
	T.ok(float(inf.demand) >= 140.0 and float(inf.share) < 0.8 and asm.power < 0.8, "five assemblers ask 150 kW of 100: share %.2f (asm %.2f)" % [float(inf.get("share", 0)), asm.power])
	for a in crowd: w.props.remove(a.pid)
	await secs(3.0)
	# water on the net: a safe source trips it
	w.voxels.set_block(Vector3i(21, 8, 20), Registry.block_id("water"))
	await secs(4.0)
	var tripped: bool = el.call("is_tripped", asm.pid)
	print("[b] info   water below the assembler: tripped %s, power %.2f" % [str(tripped), asm.power])
	T.ok(tripped and asm.power == 0.0 and asm.problem == FMachine.P_POWER, "water on the net trips it and stops the machine (power %.2f, %s)" % [asm.power, asm.problem_text()])
	await _pylon(el)

## A pylon links machines that do not touch, on the world's nets too (SimElectric.set_links).
func _pylon(el: Object) -> void:
	var gen := put("generator", Vector3i(40, 9, 40))
	var asm := put("assembler", Vector3i(40, 9, 46), 1)
	var pyl := put("pylon", Vector3i(40, 9, 43))
	(w.logic.gadgets[asm.pid] as Gadget).ins["Recipe"] = "gear"
	asm.inbuf["iron_plate"] = 20
	for i in 4: gen.accept("coal")
	await secs(7.0)
	T.ok(el.call("net_of", asm.pid) != 0 and el.call("net_of", asm.pid) == el.call("net_of", gen.pid), "a pylon links a generator and an assembler that do not touch (net %d)" % int(el.call("net_of", asm.pid)))
	T.ok(asm.working or asm.stock("gear") > 0, "the linked assembler works (%.2f, %d gears)" % [asm.power, asm.stock("gear")])
	w.props.remove(pyl.pid)
	await secs(5.0)
	T.ok(el.call("net_of", asm.pid) != el.call("net_of", gen.pid) or el.call("net_of", asm.pid) == 0, "without the pylon the link is gone")
