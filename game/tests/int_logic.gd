extends Node
## Whole-game scripting check: a wired button -> chip -> lamp/screen on a real map survives save and load.
## ./gd shot 40 -- --host --port=25021 --no-save --map=flatgrass --test=res://tests/int_logic.gd
const CODE := "--@inputs Press\n--@outputs Light Count\n-- Counts button presses and lights the lamp on odd ones.\nstate.n = state.n or 0\n\nlocal function show()\n  outputs.Count = state.n\n  outputs.Light = state.n % 2\nend\n\nfunction on_input(name, value)\n  if value > 0 then\n    state.n = state.n + 1\n    show()\n  end\nend\n\nshow()\n"
var ok := true

func _ready() -> void:
	get_tree().create_timer(35.0).timeout.connect(func(): print("[int] FAIL timeout"); get_tree().quit(1))
	await _wait(4.0)
	var w := Game.world; var lm := w.logic
	var o: Vector3 = w.players.eye(Game.me()); var f: Vector3 = w.players.look(Game.me()); f.y = 0; f = f.normalized()
	var s := f.cross(Vector3.UP)
	var ids := []
	for g in [["gadget_button", -1.6], ["gadget_chip", -0.5], ["gadget_lamp", 0.6], ["gadget_screen", 1.8]]:
		ids.append(w.props.spawn(g[0], Transform3D(Basis(Vector3.UP, atan2(-f.x, -f.z)), o + f * 3.2 + s * g[1] - Vector3.UP * 0.6), 1, true).pid)
	await _wait(0.5)
	lm._sv_code_part(1, [ids[1], 0, 1, CODE.to_utf8_buffer()])
	var chip: Gadget = lm.gadgets[ids[1]]
	_check(chip.state == Gadget.S_RUN and chip.trusted, "chip runs, host is trusted: " + chip.err)
	for wire in [[ids[0], "Out", ids[1], "Press"], [ids[1], "Light", ids[2], "On"], [ids[1], "Count", ids[3], lm.ports_of(ids[3], false)[0][0]]]:
		var e := lm.add_wire(wire[0], wire[1], wire[2], wire[3])
		_check(e == "", "wire %s %s" % [wire, e])
	for i in 3:
		_check(lm.on_use(Game.me(), {"kind": "prop", "ref": ids[0]}), "button press")
		await _wait(0.8)
	_check(chip.outs.Count == 3.0 and lm.gadgets[ids[2]].ins.On == 1.0, "three presses: count %s lamp %s" % [chip.outs.Count, lm.gadgets[ids[2]].ins.On])
	await _snap("world")
	var base: String = Game.services.save_dir().path_join("int_own")
	_check(Game.services.save_world("int_own") == OK and FileAccess.file_exists(base + ".sig"), "a save writes a signature next to it")
	for id in ids: w.props.remove(id)
	await _wait(0.3)
	_check(lm.wires.is_empty(), "wires go with their gadgets")
	Game.services.apply_props_file(base)
	await _wait(0.5)
	var c2: Gadget = null
	for g: Gadget in lm.gadgets.values(): if g.kind == "chip": c2 = g
	_check(c2 != null and c2.state == Gadget.S_RUN and c2.outs.Count == 3.0 and lm.wires.size() == 3 and c2.trusted and lm.pending_chips.is_empty(), "own save: chip, state, trust and wires survive and keep running")
	# the same save without its signature is a save made elsewhere: chips wait for approval and never get game access
	for q in w.props.props.keys(): w.props.remove(q)
	await _wait(0.3)
	DirAccess.remove_absolute(base + ".sig")
	Game.services.apply_props_file(base); await _wait(0.5)
	c2 = null
	for g: Gadget in lm.gadgets.values(): if g.kind == "chip": c2 = g
	_check(c2 != null and c2.state == Gadget.S_STOPPED and c2.pending_approval and lm.pending_chips.size() == 1 and lm.wires.size() == 3, "foreign save: chip stopped, wires and ports kept")
	_check(c2 != null and c2.out_ports.size() == 2 and lm.pending_lines().size() == 1, "foreign save: ports known, one line for the prompt")
	await _snap("approval")
	_check(not c2.trusted and c2.author_uid == "", "foreign save: author id is not believed")
	lm._sv_chip_ctl(1, [c2.pid, "start"])
	await _wait(0.4)
	_check(c2.state == Gadget.S_RUN and c2.outs.Count == 3.0 and not c2.trusted and not c2.vm.globals.has("game") and lm.pending_chips.is_empty(), "approved chip runs with its saved state but without game access")
	var dlg := _dialog()
	if dlg: dlg.visible = false
	if lm.client and c2:
		lm.client.editor.open(c2.pid)
		await _wait(1.0); await _snap("editor")
		_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "mouse stays free in the editor")
	print("[int] ", "PASS" if ok else "FAIL"); get_tree().quit(0 if ok else 1)

func _dialog() -> Dialog:
	for n in get_tree().root.get_children():
		for k in n.get_children():
			if k.get("dialog") is Dialog: return k.dialog
	return null

func _check(c: bool, n: String) -> void:
	print("[int] ", "ok   " if c else "FAIL ", n); ok = ok and c
func _wait(s: float) -> void: await get_tree().create_timer(s).timeout
func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shots/logic_%s.png" % n)
