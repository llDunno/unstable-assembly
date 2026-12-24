class_name WireTool
extends ItemHandler
## "tool:wire" on clients. LMB on a gadget: pick an output port, LMB on another gadget: pick its input port (wheel cycles
## the ports shown in the popup). RMB: code editor (chip) or config panel (other gadgets), or cancel. R: remove wires.
var lm: LogicManager
var cl: LogicClient
var sel := 0
var pending_pid := 0
var pending_out := ""
var aim_pid := 0
var active := false
var _layer: CanvasLayer
var _popup: PanelContainer
var _title: Label
var _rows: VBoxContainer
var _hint: Label
var _shown := ""

func setup(manager: LogicManager, client: LogicClient) -> void:
	lm = manager; cl = client
	_layer = CanvasLayer.new(); _layer.layer = 40
	add_child(_layer)
	_popup = PanelContainer.new()
	_popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_popup.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_popup.position += Vector2(70, -40)
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.06, 0.08, 0.12, 0.88); sb.set_corner_radius_all(6); sb.set_content_margin_all(10)
	sb.border_color = Color(0.3, 0.8, 1.0, 0.8); sb.set_border_width_all(1)
	_popup.add_theme_stylebox_override("panel", sb)
	var vb := VBoxContainer.new(); vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title = Label.new(); _title.add_theme_font_size_override("font_size", 16)
	_rows = VBoxContainer.new(); _rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint = Label.new(); _hint.add_theme_font_size_override("font_size", 12); _hint.modulate = Color(1, 1, 1, 0.6)
	vb.add_child(_title); vb.add_child(_rows); vb.add_child(_hint)
	_popup.add_child(vb)
	_layer.add_child(_popup)
	_popup.visible = false

func handles(item: String) -> bool: return item == "tool:wire"
func select(_item: String) -> void:
	active = true
	if lm.world.tools.feedback: lm.world.tools.feedback.wire_select(true)
func deselect() -> void:
	active = false; _popup.visible = false; pending_pid = 0; cl.wire_view.pending_from = 0
	if lm.world.tools.feedback: lm.world.tools.feedback.wire_select(false)

## Immediate answer to a click (hand model, sound, crosshair): see tools_game/tool_feedback.gd. The first call for a
## press wins: _input answers in the frame of the click, the physics tick that acts on it only if that did not.
var _cued := {}
func _cue(action: String, outcome: int, instant := false) -> void:
	var fb := lm.world.tools.feedback
	if fb == null: return
	var frame := Engine.get_process_frames()
	if not instant and frame - int(_cued.get(action, -1000)) <= 3:
		_cued.erase(action); return
	if instant: _cued[action] = frame
	fb.wire_cue(action, outcome, {})

func _outcome(action: String) -> int:
	var O := ToolFeedback.Outcome
	match action:
		"primary":
			if aim_pid == 0: return O.NONE
			if _ports().is_empty(): return O.DENIED
			return O.WAIT if pending_pid == 0 else O.HIT
		"secondary": return O.HIT if pending_pid != 0 or aim_pid != 0 else O.NONE
	return O.HIT if aim_pid != 0 or pending_pid != 0 else O.NONE

func _input(ev: InputEvent) -> void:
	if not active or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or ev.is_echo() or not ev.is_pressed(): return
	for a in ["primary", "secondary", "reload"]:
		if ev.is_action_pressed(a): _cue(a, _outcome(a), true); return

func _ports() -> Array:
	return lm.ports_of(aim_pid, pending_pid == 0)

func tick(dt: float, aim: Dictionary) -> void:
	if not active: return
	aim_pid = int(aim.get("ref", 0)) if aim.get("kind", "") == "prop" and lm.is_gadget(int(aim.get("ref", 0))) else 0
	if pending_pid != 0:
		cl.wire_view.pending_from = pending_pid
		cl.wire_view.pending_to = aim.get("pos", Vector3.ZERO) if not aim.is_empty() else lm.world.get_viewport().get_camera_3d().global_position + Vector3.ZERO
	else: cl.wire_view.pending_from = 0
	var ports := _ports() if aim_pid != 0 else []
	if not ports.is_empty(): sel = clampi(sel, 0, ports.size() - 1)
	_update_popup(ports)
	if lm.world.tools.feedback:
		lm.world.tools.feedback.wire_tick(aim, ToolFeedback.Outcome.HIT if aim_pid != 0 and not ports.is_empty() else (ToolFeedback.Outcome.DENIED if aim_pid != 0 else ToolFeedback.Outcome.NONE), pending_pid != 0, dt)

func _update_popup(ports: Array) -> void:
	if aim_pid == 0 and pending_pid == 0:
		_popup.visible = false; return
	var p := lm.world.props.get_prop(aim_pid)
	var name_text := GadgetDefs.kind_name(lm.kind_of_prop(p)) if p else "Wire"
	var key := "%d|%d|%s|%s" % [aim_pid, sel, pending_pid, str(ports)]
	_popup.visible = true
	if key == _shown: return
	_shown = key
	for ch in _rows.get_children(): ch.queue_free()
	var mode_in := pending_pid != 0
	if aim_pid == 0:
		_title.text = "Wiring from %s: aim at a gadget" % pending_out
		_hint.text = ToolKeys.words("RMB cancel")
		return
	_title.text = "%s: pick %s" % [name_text, "INPUT for " + pending_out if mode_in else "OUTPUT"]
	_hint.text = ToolKeys.words("LMB select   Wheel change")
	if ports.is_empty():
		var l := Label.new(); l.text = "(no %s ports)" % ("input" if mode_in else "output"); l.modulate = Color(1, 1, 1, 0.5); _rows.add_child(l)
	for i in ports.size():
		var l := Label.new()
		l.text = "%s %s   %s" % [">" if i == sel else " ", ports[i][0], ports[i][1]]
		l.add_theme_color_override("font_color", WireView.COLORS.get(ports[i][1], Color.WHITE) if i == sel else Color(0.8, 0.8, 0.8))
		l.add_theme_font_size_override("font_size", 16)
		_rows.add_child(l)

func wheel(dir: int) -> bool:
	if not active or aim_pid == 0: return false
	var n := _ports().size()
	if n == 0: return false
	sel = posmod(sel + dir, n)
	return true

func primary(pressed: bool) -> void:
	if not pressed or not active: return
	if aim_pid == 0: _cue("primary", ToolFeedback.Outcome.NONE); return
	var ports := _ports()
	if ports.is_empty():
		_cue("primary", ToolFeedback.Outcome.DENIED)
		cl.toast.show_text("That gadget has no %s ports" % ("input" if pending_pid != 0 else "output"), true); return
	sel = clampi(sel, 0, ports.size() - 1)
	if pending_pid == 0:
		_cue("primary", ToolFeedback.Outcome.WAIT)
		pending_pid = aim_pid; pending_out = ports[sel][0]; sel = 0
	else:
		_cue("primary", ToolFeedback.Outcome.HIT)
		Net.to_server(LogicManager.WIRE_ADD, [pending_pid, pending_out, aim_pid, ports[sel][0]])
		pending_pid = 0; pending_out = ""; sel = 0
	_shown = ""

func secondary(pressed: bool) -> void:
	if not pressed or not active: return
	if pending_pid != 0:
		_cue("secondary", ToolFeedback.Outcome.HIT)
		pending_pid = 0; pending_out = ""; _shown = ""; return
	_cue("secondary", ToolFeedback.Outcome.HIT if aim_pid != 0 else ToolFeedback.Outcome.NONE)
	if aim_pid != 0: cl.editor.open(aim_pid)

func reload(pressed: bool) -> void:
	if not pressed or not active: return
	_cue("reload", ToolFeedback.Outcome.HIT if aim_pid != 0 or pending_pid != 0 else ToolFeedback.Outcome.NONE)
	if aim_pid != 0:
		Net.to_server(LogicManager.WIRE_CLEAR, [aim_pid])
		cl.toast.show_text("Wires removed", false)
	else:
		pending_pid = 0; pending_out = ""; _shown = ""
