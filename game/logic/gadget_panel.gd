class_name GadgetPanel
extends CanvasLayer
## Small windows opened by gadgets: the keypad and the config panel (RMB with the wire tool).
var lm: LogicManager
var pid := 0
var _root: Control
var _title: Label
var _display: LineEdit
var _body: VBoxContainer
var _fields := {}
var _prev_mouse := Input.MOUSE_MODE_CAPTURED
var _mode := ""

func _init() -> void:
	layer = 65; visible = false

func setup(manager: LogicManager) -> void:
	lm = manager
	_root = Control.new(); _root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _root.theme = BYTheme.build(); add_child(_root)
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.35); dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _root.add_child(dim)
	var pc := PanelContainer.new()
	pc.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pc.custom_minimum_size = Vector2(300, 0)
	pc.grow_horizontal = Control.GROW_DIRECTION_BOTH; pc.grow_vertical = Control.GROW_DIRECTION_BOTH
	var sb := StyleBoxFlat.new(); sb.bg_color = BYTheme.PANEL; sb.set_corner_radius_all(BYTheme.R); sb.set_content_margin_all(14)
	sb.border_color = BYTheme.EDGE; sb.set_border_width_all(1)
	pc.add_theme_stylebox_override("panel", sb)
	_root.add_child(pc)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 8); pc.add_child(vb)
	_title = Label.new(); _title.add_theme_font_size_override("font_size", 20); vb.add_child(_title)
	_body = VBoxContainer.new(); _body.add_theme_constant_override("separation", 6); vb.add_child(_body)

func _show(title: String, mode: String) -> void:
	_mode = mode
	_title.text = title
	for ch in _body.get_children(): ch.queue_free()
	_fields.clear()
	if not visible:
		_prev_mouse = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Engine.set_meta("ui_modal", true)
	visible = true

func close() -> void:
	if not visible: return
	visible = false
	Engine.set_meta("ui_modal", false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _prev_mouse == Input.MOUSE_MODE_CAPTURED else Input.mouse_mode

func _unhandled_input(event: InputEvent) -> void:
	if not visible: return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE: close()
	get_viewport().set_input_as_handled()

func open_keypad(gadget_pid: int) -> void:
	pid = gadget_pid
	_show("Keypad", "keypad")
	_display = LineEdit.new(); _display.alignment = HORIZONTAL_ALIGNMENT_CENTER; _display.max_length = 10
	_display.add_theme_font_size_override("font_size", 26); _display.placeholder_text = ""
	_display.text_submitted.connect(func(_t): _submit())
	_body.add_child(_display)
	var grid := GridContainer.new(); grid.columns = 3; _body.add_child(grid)
	for k in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "C", "0", "OK"]:
		var b := Button.new(); b.text = k; b.custom_minimum_size = Vector2(88, 52); b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 22)
		b.pressed.connect(_key.bind(k))
		grid.add_child(b)
	_display.grab_focus()

func _key(k: String) -> void:
	match k:
		"C": _display.text = ""
		"OK": _submit()
		_: if _display.text.length() < 10: _display.text += k

func _submit() -> void:
	Net.to_server(LogicManager.INPUT, [pid, "code", _display.text])
	close()

func open_config(gadget_pid: int, cfg: Dictionary) -> void:
	pid = gadget_pid
	var p := lm.world.props.get_prop(pid)
	var kind := lm.kind_of_prop(p)
	_show("%s settings" % GadgetDefs.kind_name(kind), "config")
	var desc := Label.new(); desc.text = KeyNames.apply(str(GadgetDefs.def_of(kind).get("desc", ""))); desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.modulate = Color(1, 1, 1, 0.7); desc.custom_minimum_size = Vector2(280, 0); _body.add_child(desc)
	var ports := Label.new()
	ports.text = "Inputs: %s\nOutputs: %s" % [", ".join(lm.ports_of(pid, false).map(func(x): return x[0])), ", ".join(lm.ports_of(pid, true).map(func(x): return x[0]))]
	ports.modulate = Color(0.7, 0.9, 1.0); _body.add_child(ports)
	for f in GadgetDefs.cfg_of(kind):
		var row := HBoxContainer.new(); _body.add_child(row)
		var l := Label.new(); l.text = f[3]; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(l)
		var e := LineEdit.new(); e.custom_minimum_size = Vector2(110, 0)
		var v: Variant = cfg.get(f[0], f[2])
		e.text = BLVm.fmt_num(float(v)) if typeof(v) == TYPE_FLOAT else str(v)
		row.add_child(e)
		_fields[f[0]] = e
	var row := HBoxContainer.new(); _body.add_child(row)
	var apply := Button.new(); apply.text = "Apply"; apply.pressed.connect(_apply); row.add_child(apply)
	var cancel := Button.new(); cancel.text = "Close"; cancel.pressed.connect(close); row.add_child(cancel)

func _apply() -> void:
	for k in _fields: Net.to_server(LogicManager.CFG_SET, [pid, k, (_fields[k] as LineEdit).text])
	close()
