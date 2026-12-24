extends Node
## Integration (N0): a water wheel in the rising water of a flood, a pylon and an assembler on dry ground. Writes shot_n0_wheel_*.png in the work folder.
## ./gd shot 90 -- --host --map=flatgrass --port=32887 --no-save --no-ui --test=res://tests/n0_wheel_shot.gd
var w: World
var cam: Camera3D

func _ready() -> void:
	await get_tree().create_timer(2.5).timeout
	w = Game.world
	cam = Camera3D.new(); cam.fov = 62.0; cam.current = true
	w.add_child(cam)
	await _scene()
	get_tree().quit(0)

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	get_tree().root.get_viewport().get_texture().get_image().save_png("res://../shot_%s.png" % name_)

func look(from: Vector3, at: Vector3) -> void:
	cam.global_position = from
	cam.look_at(at, Vector3.UP)

func _put(kind: String, c: Vector3i, yaw := 0.0) -> FMachine:
	var p := w.factory._place("f_" + kind, c, yaw, 1)
	return w.factory.machine_of_pid(p.pid)

func _scene() -> void:
	var g := int(w.map.surface_y(60, 60))
	var v := w.voxels
	var stone := Registry.block_id("stone")
	# a basin of stone beside a dry platform
	for x in range(52, 72): for z in range(52, 72):
		for y in range(g - 2, g + 1): v.set_block(Vector3i(x, y, z), stone, 0)
	for x in range(52, 72): for z in range(52, 72):
		if x < 58 or x > 66 or z < 56 or z > 62:
			for y in range(g + 1, g + 3): v.set_block(Vector3i(x, y, z), stone, 0)
	for x in range(53, 58): for z in range(56, 63):
		for y in range(g + 3, g + 5): v.set_block(Vector3i(x, y, z), stone, 0)   # a dry dais for the machines
	var wheel := _put("waterwheel", Vector3i(60, g + 1, 59), PI * 0.5)
	_put("pylon", Vector3i(57, g + 5, 59))
	var asm := _put("assembler", Vector3i(55, g + 5, 60), PI * 0.5)
	(w.logic.gadgets[asm.pid] as Gadget).ins["Recipe"] = "gear"
	asm.inbuf["iron_plate"] = 30
	await wait(1.5)
	look(Vector3(67.5, g + 4.2, 63.5), Vector3(57.5, g + 2.6, 59.5))
	await snap("n0_wheel_dry")
	for i in 6:
		w.sim.pour(Vector3i(59 + (i % 3), g + 2, 58), 0)
		await wait(0.7)
	await wait(7.0)
	look(Vector3(67.5, g + 4.2, 63.5), Vector3(57.5, g + 2.6, 59.5))
	await snap("n0_wheel_flood")
	var el: Object = w.sim.electric
	print("[n0] wheel %.0f kW, assembler power %.2f, gears %d, nets wheel %d asm %d, tripped %s, info %s" % [wheel.supply_kw, asm.power, asm.stock("gear"), el.net_of(wheel.pid), el.net_of(asm.pid), str(el.is_tripped(asm.pid)), str(w.factory.power.info_of(asm.pid))])
