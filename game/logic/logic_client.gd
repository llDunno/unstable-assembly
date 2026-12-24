class_name LogicClient
extends Node
## Client side of the logic system: message handlers, gadget views, wires, wire tool, editor and panels.
var lm: LogicManager
var wire_view: WireView
var tool: WireTool
var editor: CodeEditor
var panel: GadgetPanel
var toast: ToastLayer
var views := {}
var _code_parts := {}

func setup(manager: LogicManager) -> void:
	lm = manager
	Net.on_client(LogicManager.WIRES, _on_wires)
	Net.on_client(LogicManager.WIRE_DELTA, _on_wire_delta)
	Net.on_client(LogicManager.VALUES, _on_values)
	Net.on_client(LogicManager.STATUS, _on_status)
	Net.on_client(LogicManager.CODE_DATA, _on_code)
	Net.on_client(LogicManager.RESULT, _on_result)
	Net.on_client(LogicManager.CONSOLE, _on_console)
	Net.on_client(LogicManager.NOTIFY, _on_notify)
	Net.on_client(LogicManager.SFX, _on_sfx)
	Net.on_client(LogicManager.OPEN_UI, _on_open_ui)
	wire_view = WireView.new(); wire_view.name = "Wires"
	lm.world.add_child(wire_view); wire_view.setup(lm)
	toast = ToastLayer.new(); toast.name = "Toasts"; add_child(toast)
	editor = CodeEditor.new(); editor.name = "Editor"; add_child(editor); editor.setup(lm)
	panel = GadgetPanel.new(); panel.name = "Panel"; add_child(panel); panel.setup(lm)
	tool = WireTool.new(); tool.name = "WireTool"
	lm.world.add_handler(tool)
	lm.world.handlers.erase(tool); lm.world.handlers.push_front(tool)   # before the generic "tool:" handler
	tool.setup(lm, self)
	if Game.session_synced: _request_sync()
	else: Game.session_ready.connect(_request_sync, CONNECT_ONE_SHOT)

func _request_sync() -> void:
	if not Net.is_server(): Net.to_server(LogicManager.SYNC_REQ)

func prop_added(p: Prop, kind: String) -> void:
	var v := GadgetView.new(); v.name = "GadgetView"
	p.add_child(v); v.setup(lm, p, kind)
	views[p.pid] = v

func prop_removed(p: Prop) -> void:
	views.erase(p.pid)
	if lm.vis.has(p.pid) and not Net.is_server(): lm.vis.erase(p.pid)

func _on_wires(d: Array) -> void:
	if Net.is_server(): return
	lm._apply_wires(d[0])

func _on_wire_delta(d: Array) -> void:
	if Net.is_server(): return
	var w: Array = [d[1], d[2], d[3], d[4]]
	if d[0]:
		for i in lm.wires.size():
			if lm.wires[i] == w: return
		lm.wires.append(w)
	else:
		lm.wires.erase(w)
	lm._index_wires()
	lm.wires_changed.emit()

func _on_values(d: Array) -> void:
	if Net.is_server(): return
	for e in d[0]:
		lm.vis[e[0]] = e[1]
		lm.vis_changed.emit(e[0])

func _on_status(d: Array) -> void:
	if not Net.is_server():
		if d[1] < 0: lm.statuses.erase(d[0])
		else: lm.statuses[d[0]] = {"state": d[1], "text": d[2], "ops": d[3], "entries": d[4], "ports": d[5]}
		lm.status_changed.emit(d[0])
	editor.on_status(d[0])

func _on_code(d: Array) -> void:
	var parts: Dictionary = _code_parts.get(d[0], {})
	if d[1] == 0: parts = {}
	parts[d[1]] = d[3]
	_code_parts[d[0]] = parts
	if parts.size() < d[2]: return
	var bytes := PackedByteArray()
	for i in d[2]: bytes.append_array(parts.get(i, PackedByteArray()))
	_code_parts.erase(d[0])
	editor.on_code(d[0], bytes.get_string_from_utf8())

func _on_result(d: Array) -> void: editor.on_result(d[0], d[1], d[2])
func _on_console(d: Array) -> void: editor.on_console(d[0], d[1])
func _on_notify(d: Array) -> void: toast.show_text(d[0], d[1])

func _on_sfx(d: Array) -> void:
	var p := lm.world.props.get_prop(d[0])
	if p == null: return
	if Sfx.has_method("play"): Sfx.play(d[1], p.global_position, linear_to_db(clampf(d[2], 0.01, 2.0)))

func _on_open_ui(d: Array) -> void:
	match d[1]:
		"keypad": panel.open_keypad(d[0])
		"config": panel.open_config(d[0], d[2])

## True while one of our windows has the keyboard (gameplay code may check this).
func ui_open() -> bool: return editor.visible or panel.visible
