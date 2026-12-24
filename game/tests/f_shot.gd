extends Node
## Takes screenshots of the gadget contraption and the code editor.
## Run: ./gd shot 60 -- --no-ui --host --map=flatgrass --port=25602 --no-save --test=res://tests/f_shot.gd [--what=world|editor|error]
var lm: LogicManager
var w: World
var cam: Camera3D

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): print("[f_shot] timeout"); get_tree().quit(1))
	if Game.me() != null and Game.me().ready: _go.call_deferred()
	else: Game.session_ready.connect(_go)

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _snap(name: String) -> void:
	await _frames(6)
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://../shot_%s.png" % name)
	print("[f_shot] saved ", name, " ", img.get_size())

func _floor() -> void:
	var m := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(60, 60); m.mesh = pm
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.36, 0.38, 0.42); m.material_override = mat
	w.add_child(m)
	m.global_position = Vector3(10, 4.99, 10)

func _go() -> void:
	w = Game.world; lm = w.logic
	var me := Game.me()
	me.position = Vector3(8, 5, 10)
	_floor()
	var what := str(Config.args.get("what", "world"))
	cam = Camera3D.new(); w.add_child(cam); cam.current = true
	var pos := {}
	var row := [["button", Vector3(3.0, 5.12, 9)], ["toggle", Vector3(4.2, 5.21, 9)], ["keypad", Vector3(5.4, 5.35, 9)], ["chip", Vector3(7.0, 5.07, 9)],
		["lamp", Vector3(8.6, 5.29, 9)], ["screen", Vector3(10.2, 5.48, 9)], ["speaker", Vector3(11.8, 5.35, 9)], ["thruster", Vector3(13.0, 5.35, 9)],
		["motor", Vector3(3.0, 5.33, 11)], ["timer", Vector3(4.2, 5.25, 11)], ["ranger", Vector3(5.4, 5.2, 11)], ["proximity", Vector3(6.6, 5.2, 11)],
		["plate", Vector3(8.2, 5.05, 11)], ["blockreader", Vector3(9.8, 5.25, 11)], ["blockwriter", Vector3(10.8, 5.25, 11)],
		["piston", Vector3(12.2, 5.6, 11)], ["door", Vector3(14.4, 6.2, 11)]]
	for r in row:
		pos[r[0]] = FFakes.spawn(w, "gadget_" + r[0], r[1], me.id)
	await _frames(3)
	var chip: Gadget = lm.gadgets[pos.chip.pid]
	var lamp: Gadget = lm.gadgets[pos.lamp.pid]
	var scr: Gadget = lm.gadgets[pos.screen.pid]
	var traffic := chip
	var e := lm.upload_code(chip, "--@inputs In\n--@outputs Out Text:string Color:vector\nfunction on_input(name, value)\n  outputs.Out = value\n  outputs.Text = 'Count: ' .. (state.n or 0)\n  state.n = (state.n or 0) + 1\n  outputs.Color = {x = 0.3, y = 1, z = 0.4}\nend")
	if e != "": print("upload failed: ", e)
	lm.add_wire(pos.toggle.pid, "Out", pos.chip.pid, "In", me.id)
	lm.add_wire(pos.chip.pid, "Out", pos.lamp.pid, "On", me.id)
	lm.add_wire(pos.chip.pid, "Color", pos.lamp.pid, "Color", me.id)
	lm.add_wire(pos.chip.pid, "Text", pos.screen.pid, "Text", me.id)
	lm.add_wire(pos.button.pid, "Out", pos.speaker.pid, "Play", me.id)
	lm.add_wire(pos.timer.pid, "Out", pos.thruster.pid, "Force", me.id)
	lm.add_wire(pos.keypad.pid, "Out", pos.door.pid, "Open", me.id)
	lm.add_wire(pos.plate.pid, "Pressed", pos.piston.pid, "Extend", me.id)
	lm.on_use(me, {"kind": "prop", "ref": pos.toggle.pid})
	for i in 4:
		lm.clock += 0.05; lm._step()
	scr.ins.Value = 42.0
	if what == "world":
		cam.fov = 70
		cam.global_position = Vector3(8.8, 7.6, 17.0)
		cam.look_at(Vector3(8.8, 5.4, 9.6))
		await _snap("world")
		cam.global_position = Vector3(7.2, 6.4, 13.0)
		cam.look_at(Vector3(7.4, 5.4, 9.0))
		await _snap("world_close")
		lm.client.tool.select("tool:wire")
		lm.client.tool.tick(0.0, {"kind": "prop", "ref": pos.chip.pid})
		await _snap("world_wire_popup")
	elif what == "panel":
		lm.on_use(me, {"kind": "prop", "ref": pos.keypad.pid})
		await get_tree().create_timer(0.3).timeout
		await _snap("keypad")
		lm.client.panel.close()
		lm.send_config(me.id, pos.timer.pid)
		await get_tree().create_timer(0.3).timeout
		await _snap("config")
	else:
		var ed := lm.client.editor
		ed.open(pos.chip.pid)
		await get_tree().create_timer(0.5).timeout
		if ed._start.visible: ed._leave_start("", true)   # a new chip opens on the start page, where Upload is off
		ed.code.text = LogicExamples.EXAMPLES["Traffic light"]
		ed.upload()
		await get_tree().create_timer(0.6).timeout
		if what == "error":
			ed.code.text = LogicExamples.EXAMPLES["Door controller"].replace("outputs.Open = 0 end", "outputs.Open = nil + 1 end") .replace("timer_stop(\"close\")", "timer_stop(\"close\"")
			ed.upload()
			await get_tree().create_timer(0.6).timeout
		await _snap("editor_" + what)
	get_tree().quit(0)
