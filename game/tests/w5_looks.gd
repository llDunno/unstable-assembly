extends Node
## Wave 5, item 5: machines read as machines at work. The press drives its ram down and up, the mill turns its wheel, the assembler swings its arm, all
## only while the machine works and with an ease in and out; the conveyor's sides are matt painted steel, not a mirror.
## ./gd run -- --host --map=millrace --mode=millrace --port=34272 --no-ui --no-save --test=res://tests/w5_looks.gd
const T := preload("res://tests/b_util.gd")
var w: World
var fm: FactoryManager

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready() -> void:
	get_tree().create_timer(70.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "w5_looks"))
	while Game.world == null or Game.players.is_empty(): await get_tree().process_frame
	await wait(1.5)
	w = Game.world; fm = w.factory
	Config.args["factory_power"] = "off"
	fm.recipe_gate = Callable()   # Millrace locks recipes by tier; the looks do not care
	_belt()
	_stroke()
	await _machines()
	T.finish(get_tree(), "w5_looks")

func _belt() -> void:
	for kind in ["flat", "up", "corner_r"]:
		var m := FactoryModels.belt_tile(kind).surface_get_material(1) as StandardMaterial3D
		T.ok(m.metallic <= 0.2 and m.roughness >= 0.85 and m.roughness_texture == null and m.metallic_texture == null and m.metallic_specular <= 0.3, "the %s belt's sides are matt: no rough or metal map to make them glossy again (metallic %.2f, roughness %.2f, specular %.2f)" % [kind, m.metallic, m.roughness, m.metallic_specular])

func _stroke() -> void:
	T.ok(MachineView.stroke(0.0) == 0.0 and MachineView.stroke(MachineView.STROKE_HIT) == 1.0 and MachineView.stroke(0.2) == 1.0 and MachineView.stroke(0.9) == 0.0, "the stroke rests, hits, holds and lifts")
	var mono := true; var prev := 0.0
	for i in 100:   # down, then up, never back and forth
		var p := float(i) / 100.0
		var s := MachineView.stroke(p)
		if p < MachineView.STROKE_HIT and s < prev: mono = false
		if p > 0.22 and p < 0.62 and s > prev: mono = false
		prev = s
	T.ok(mono, "one fall and one lift in a cycle")

## The press, the mill and the assembler fed so that they work: the parts move while working and are still when idle.
func _machines() -> void:
	var sv: Vector3 = w.map.points("starter_vein")[0]
	var base := Vector3i(int(sv.x) + 10, int(sv.y) + 3, int(sv.z) - 12)
	for dx in range(-1, 12): for dz in range(-1, 4): for y in range(0, 4):
		w.voxels.set_block(Vector3i(base.x + dx, base.y + y, base.z + dz), 0 if y > 0 else Registry.block_id("stone"), 0)
	var press := fm._place("f_press", base + Vector3i(0, 1, 0), 0.0, 0)
	var mill := fm._place("f_mill", base + Vector3i(4, 1, 0), 0.0, 0)
	var asm := fm._place("f_assembler", base + Vector3i(8, 1, 0), 0.0, 0)
	T.ok(press != null and mill != null and asm != null, "a press, a mill and an assembler are placed")
	var gen := fm._place("f_generator", base + Vector3i(2, 1, 0), 0.0, 0)
	var sorter := fm._place("f_sorter", base + Vector3i(6, 1, 0), 0.0, 0)
	T.ok(gen != null and sorter != null, "a generator and a sorter are placed")
	await wait(0.6)
	T.ok(GadgetDefs.outs_of("f_generator").back()[0] == "Working", "machines have a Working port, last")
	var views := {}
	for p: Prop in [press, mill, asm]:
		for c in p.get_children(): if c is MachineView: views[p.def_id] = c
	T.ok(views.size() == 3, "each has its view (%d)" % views.size())
	var ram: Node3D = press.find_child("ram", true, false)
	var wheel: Node3D = mill.find_child("wheel", true, false)
	var arm: Node3D = asm.find_child("arm", true, false)
	var fan: Node3D = gen.find_child("fan", true, false)
	var flap: Node3D = sorter.find_child("flap", true, false)
	T.ok(ram != null and wheel != null and arm != null and fan != null and flap != null, "the models have a ram, a wheel, an arm, a fan and a pointer to move")
	# idle: nothing moves
	var y0 := ram.position.y; var r0 := wheel.rotation.x; var a0 := arm.rotation.y; var f0 := fan.rotation.z; var p0 := flap.rotation.y
	await wait(1.0)
	T.ok(ram.position.y == y0 and wheel.rotation.x == r0 and arm.rotation.y == a0 and fan.rotation.z == f0 and flap.rotation.y == p0, "idle machines stand still")
	var fuel := ""
	for id: String in FactoryItems.ids(): if fuel == "" and FactoryItems.fuel_of(id) > 0.0: fuel = id
	for i in 6: fm.machine_of_pid(gen.pid).accept(fuel)
	for i in 4: fm.machine_of_pid(press.pid).accept("steel")
	fm.machine_of_pid(press.pid).accept("gear")
	for i in 4: fm.machine_of_pid(mill.pid).accept("wheat")
	for i in 6: fm.machine_of_pid(asm.pid).accept("iron_plate")
	var lo := 0.0; var hi := -9.0; var spin := 0.0; var arm_lo := 9.0; var arm_hi := -9.0
	var last := wheel.rotation.x
	var fan_last := fan.rotation.z; var fan_spin := 0.0; var flap_lo := 9.0; var flap_hi := -9.0; var fed := 0.0
	var t_end := Time.get_ticks_msec() + 6000   # the machines show what they do once a second: watch six seconds, a frame at a time
	while Time.get_ticks_msec() < t_end:
		await get_tree().process_frame
		lo = minf(lo, ram.position.y); hi = maxf(hi, ram.position.y)
		spin += absf(wrapf(wheel.rotation.x - last, -PI, PI)); last = wheel.rotation.x
		arm_lo = minf(arm_lo, arm.rotation.y); arm_hi = maxf(arm_hi, arm.rotation.y)
		fan_spin += absf(wrapf(fan.rotation.z - fan_last, -PI, PI)); fan_last = fan.rotation.z
		flap_lo = minf(flap_lo, flap.rotation.y); flap_hi = maxf(flap_hi, flap.rotation.y)
		fed += get_process_delta_time()
		if fed > 0.5:   # a sorter is only "working" while an item passes: say so now and then, as the machine's own tick would
			fed = 0.0
			var sm := fm.machine_of_pid(sorter.pid); sm.working = true
			fm._publish(sm, w.logic.gadgets[sorter.pid])
	T.ok(lo < -MachineView.STROKE_DEPTH * 0.9 and hi > -0.01, "the press ram goes down %.2f m and comes back up" % -lo)
	T.ok(spin > 3.0, "the mill wheel turns (%.1f rad in six seconds)" % spin)
	T.ok(arm_hi - arm_lo > 0.8, "the assembler arm swings through %.2f rad" % (arm_hi - arm_lo))
	T.ok(fan_spin > 6.0, "the generator's fan turns while it runs on fuel (%.1f rad in six seconds)" % fan_spin)
	T.ok(flap_hi - flap_lo > 0.5, "the sorter's pointer sweeps through %.2f rad while it sorts" % (flap_hi - flap_lo))
