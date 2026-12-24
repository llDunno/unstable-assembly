extends Node
## Client half of the network test, block edition. Builds the chip's program with the block editor only (start page,
## block list, fields, PORTS plus and minus), uploads it through the in-game editor, wires button -> chip -> lamp with the
## wire tool, then waits for the lamp to light and go out again. With --late the client joins after everything
## exists and only checks that wires, statuses and lamp state were synchronised.
## Run: ./gd run -- --no-ui --connect=127.0.0.1:25611 --name=Bot --test=res://tests/f_net_client_blocks.gd
const CODE := "--@inputs In\n--@outputs Out\nfunction on_input(name, value)\n  print('got', value)\n  outputs.Out = value\nend\n"
var lm: LogicManager
var _checks: Array = []

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): _done(false, "timeout"))
	Game.session_ready.connect(_go)
	Game.session_ended.connect(func(r): _done(false, "session ended: " + r))

func _spawn_props() -> void:
	var w := Game.world
	var me := Net.my_id()
	for def in [["button", Vector3(10, 5, 10)], ["lamp", Vector3(12, 5, 10)], ["chip", Vector3(11, 5, 12)], ["screen", Vector3(14, 5, 10)]]:
		FFakes.spawn(w, "gadget_" + def[0], def[1], me)

func _wait(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call(): return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return false

func _go() -> void:
	lm = Game.world.logic
	_spawn_props()
	if Config.args.has("late"): await _late(); return
	await get_tree().create_timer(0.5).timeout
	var ed := lm.client.editor
	ed.open(3)
	if not await _wait(func(): return ed.visible and ed.code.text != "-- loading...", 5.0): _done(false, "editor never received the code"); return
	_check("editor can edit own chip", ed.can_edit)
	_check("a new chip shows the start page", ed._start.visible)
	ed._leave_start("", false)
	_check("start page left, blocks shown", not ed._start.visible and ed.view.visible and ed.code.text == "")
	ed._on_palette_chosen("ports_in")
	ed._on_palette_chosen("ports_out")
	_check("ports lines made", ed.code.text.begins_with("--@inputs A B\n--@outputs Out"), ed.code.text)
	_check("port B taken away with the minus", ed._act("ports_remove", ed._row_of_word("PORTS IN")) == "")
	_check("port A renamed In", ed._act("field", [ed._row_of_word("PORTS IN"), 1], "In") == "")
	_check("output renamed Out (it already is)", ed._act("field", [ed._row_of_word("PORTS OUT"), 1], "Out") == "")
	ed.view.select_row(ed._row_of_word("PORTS OUT"))
	ed._on_palette_chosen("ev_input")
	ed._on_palette_chosen("print")
	_check("print inside the event", ed._act("field", [ed._row_of_word("PRINT"), 1], "'got', value") == "")
	ed._on_palette_chosen("set_out")
	_check("set output value", ed._act("field", [ed._row_of_word("SET OUTPUT"), 3], "value") == "")
	_check("the blocks give the program of the plain test", ed.code.text == CODE, ed.code.text.c_escape())
	_check("unsent changes are known", ed.dirty())
	ed.upload()
	if not await _wait(func(): return ed._result.text.begins_with("Uploaded"), 5.0): _done(false, "upload not confirmed: " + ed._result.text); return
	_check("the next step is told", ed._result.text.contains("Now use the wire tool to connect In and Out"), ed._result.text)
	_check("not dirty after the server accepted it", not ed.dirty())
	_check("upload confirmed", true)
	if not await _wait(func(): return lm.statuses.has(3) and lm.statuses[3].state == Gadget.S_RUN, 3.0): _done(false, "chip status not replicated"); return
	_check("chip ports replicated", lm.ports_of(3, false) == [["In", "number"]] and lm.ports_of(3, true) == [["Out", "number"]])
	ed.close()
	var tool := lm.client.tool
	tool.select("tool:wire")
	_wire(tool, 1, 3)
	_wire(tool, 3, 2)
	if not await _wait(func(): return lm.wires.size() == 2, 5.0): _done(false, "wires not replicated: %s" % [lm.wires]); return
	_check("wires replicated", lm.wires[0] == [1, "Out", 3, "In"] and lm.wires[1] == [3, "Out", 2, "On"], str(lm.wires))
	if not await _wait(func(): return lm.vis.has(2) and lm.vis[2][0] == 1.0, 8.0): _done(false, "lamp never lit"); return
	_check("lamp lit by the button through the chip", true)
	if not await _wait(func(): return lm.vis[2][0] == 0.0, 5.0): _done(false, "lamp never went out"); return
	_check("lamp went out after the press", true)
	# late joiner will need to see this; keep the session a little so the server can observe it
	await get_tree().create_timer(0.3).timeout
	_check("wire view exists", lm.client.wire_view != null and lm.client.wire_view.get_parent() == Game.world)
	_check("gadget view on lamp", lm.client.views.has(2))
	_done(not _checks.has(false), "all checks: %s" % [_checks])

func _wire(tool: WireTool, src: int, dst: int) -> void:
	tool.tick(0.0, {"kind": "prop", "ref": src})
	tool.primary(true)
	tool.tick(0.0, {"kind": "prop", "ref": dst})
	tool.primary(true)

func _late() -> void:
	var ok := await _wait(func(): return lm.wires.size() == 2 and lm.statuses.has(3) and lm.vis.has(2), 6.0)
	_check("late joiner got wires, chip status and lamp state", ok, "wires=%d statuses=%s vis=%s" % [lm.wires.size(), lm.statuses.keys(), lm.vis.keys()])
	_check("late joiner sees chip ports", lm.ports_of(3, true) == [["Out", "number"]])
	_done(not _checks.has(false), "late join")

func _check(name: String, cond: bool, extra := "") -> void:
	_checks.append(cond)
	if not cond: print("[net_client] FAIL ", name, " ", extra)

func _done(ok: bool, why: String) -> void:
	print("[net_client] ", "PASS " if ok else "FAIL ", why)
	get_tree().quit(0 if ok else 1)
