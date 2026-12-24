class_name ExhibitPanel
extends CanvasLayer
## Team V1. The panel of an exhibit stand (ExhibitHub): one row for every input of the shown chip, big enough to tap, and a read-out of its outputs.
## A number input has Press (held 0.4 s), a stepper and 0 / 1; a text input has a field. The panel only sends what the visitor does; the server
## decides. Esc, the Close button or walking away closes it.
var hub: ExhibitHub
var pid := 0
var _root: Control
var _title: Label
var _sub: Label
var _rows: VBoxContainer
var _outs: Label
var _fields := {}        ## port -> LineEdit
var _in_names: Array = []
var _out_names: Array = []
var _prev_mouse := Input.MOUSE_MODE_CAPTURED

func _init() -> void:
	layer = 66; visible = false

func _exit_tree() -> void:
	if visible: Engine.set_meta("ui_modal", false)

func setup(h: ExhibitHub) -> void:
	hub = h
	_root = Control.new(); _root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _root.theme = BYTheme.build(); add_child(_root)
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.4); dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _root.add_child(dim)
	var pc := PanelContainer.new()
	pc.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pc.custom_minimum_size = Vector2(340, 0)
	pc.grow_horizontal = Control.GROW_DIRECTION_BOTH; pc.grow_vertical = Control.GROW_DIRECTION_BOTH
	var sb := StyleBoxFlat.new(); sb.bg_color = BYTheme.PANEL; sb.set_corner_radius_all(BYTheme.R); sb.set_content_margin_all(16)
	sb.border_color = BYTheme.AMBER; sb.set_border_width_all(1)
	pc.add_theme_stylebox_override("panel", sb)
	_root.add_child(pc)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 10); pc.add_child(vb)
	_title = Label.new(); _title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _title.add_theme_font_size_override("font_size", 22); _title.add_theme_color_override("font_color", BYTheme.AMBER); vb.add_child(_title)
	_sub = Label.new(); _sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _sub.add_theme_color_override("font_color", BYTheme.MUTED); vb.add_child(_sub)
	_rows = VBoxContainer.new(); _rows.add_theme_constant_override("separation", 8); vb.add_child(_rows)
	_outs = Label.new(); _outs.add_theme_color_override("font_color", BYTheme.MUTED); _outs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; vb.add_child(_outs)
	var close := Button.new(); close.text = "Close"; close.custom_minimum_size = Vector2(0, 48); close.pressed.connect(close_panel); vb.add_child(close)

func _btn(text: String, cb: Callable, w := 56.0) -> Button:
	var b := Button.new(); b.text = text; b.custom_minimum_size = Vector2(w, 48); b.pressed.connect(cb); return b

func show_stand(stand: int, title: String, chip_name: String, state: String, ins: Array, outs: Array) -> void:
	pid = stand
	_title.text = title if title != "" else chip_name
	_sub.text = "%s (%s). Everything here is live: other visitors see what you do." % [chip_name, state]
	for ch in _rows.get_children(): ch.queue_free()
	_fields.clear(); _in_names.clear(); _out_names.clear()
	if ins.is_empty(): 
		var l := Label.new(); l.text = "This machine has no inputs to operate. Watch it work."; l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _rows.add_child(l)
	for r: Array in ins:
		var name: String = r[0]
		_in_names.append(name)
		var box := VBoxContainer.new(); box.add_theme_constant_override("separation", 4); _rows.add_child(box)
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 6); box.add_child(row)
		var lab := Label.new(); lab.text = name; lab.custom_minimum_size = Vector2(90, 0); lab.size_flags_vertical = Control.SIZE_SHRINK_CENTER; row.add_child(lab)
		var field := LineEdit.new(); field.custom_minimum_size = Vector2(80, 48); field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field.text = _show(r[2]); field.alignment = HORIZONTAL_ALIGNMENT_CENTER; row.add_child(field); _fields[name] = field
		if r[1] == "number":
			row.add_child(_btn("-", func(): _step(name, -1.0), 48))
			row.add_child(_btn("+", func(): _step(name, 1.0), 48))
			# a second line so the panel fits a portrait phone: the three quick buttons share its width
			var row2 := HBoxContainer.new(); row2.add_theme_constant_override("separation", 6); box.add_child(row2)
			for spec: Array in [["Press", func(): hub.send_set(pid, name, "1", true)], ["0", func(): hub.send_set(pid, name, "0", false)], ["1", func(): hub.send_set(pid, name, "1", false)]]:
				var qb := _btn(spec[0], spec[1], 48); qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row2.add_child(qb)
			field.text_submitted.connect(func(t: String): hub.send_set(pid, name, t, false))
		else:
			row.add_child(_btn("Send", func(): hub.send_set(pid, name, field.text, false), 76))
			field.text_submitted.connect(func(t: String): hub.send_set(pid, name, t, false))
	for r: Array in outs: _out_names.append(r[0])
	_outs.text = _outs_text(outs.map(func(r: Array) -> Variant: return r[2]))
	if not visible:
		_prev_mouse = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Engine.set_meta("ui_modal", true)
	visible = true

func _show(v: Variant) -> String:
	return BLVm.fmt_num(float(v)) if (v is float or v is int) else str(v)

func _step(name: String, d: float) -> void:
	var f: LineEdit = _fields.get(name)
	if f == null: return
	var n: Variant = BLVm.str_to_num(f.text.strip_edges())
	var cur := float(n) if n != null else 0.0
	f.text = BLVm.fmt_num(snappedf(cur + d * step_for(cur, d), 0.001))
	hub.send_set(pid, name, f.text, false)

## Size of one - or + press: 0.1 inside 0..1 (a 0..1 input like a lift's Height gets a fine control), 1 beyond it.
static func step_for(cur: float, d: float) -> float:
	var mag := absf(cur) if cur * d >= 0.0 else absf(cur) - 0.000001
	return 0.1 if mag < 1.0 else 1.0

func _outs_text(vals: Array) -> String:
	if _out_names.is_empty(): return ""
	var parts: PackedStringArray = []
	for i in mini(_out_names.size(), vals.size()): parts.append("%s %s" % [_out_names[i], _show(vals[i])])
	return "Outputs: " + "   ".join(parts)

## Live values from the server: refresh the read-out, and the fields that nobody is typing in.
func update_values(stand: int, ins: Array, outs: Array) -> void:
	if not visible or stand != pid: return
	_outs.text = _outs_text(outs)
	for i in mini(_in_names.size(), ins.size()):
		var f: LineEdit = _fields.get(_in_names[i])
		if f != null and not f.has_focus(): f.text = _show(ins[i])

func close_for(stand: int) -> void:
	if stand == pid: _hide()

func close_panel() -> void:
	if not visible: return
	hub.send_close(pid)
	_hide()

func _hide() -> void:
	if not visible: return
	visible = false
	Engine.set_meta("ui_modal", false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _prev_mouse == Input.MOUSE_MODE_CAPTURED else Input.mouse_mode

func _unhandled_input(event: InputEvent) -> void:
	if not visible: return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE: close_panel()
	get_viewport().set_input_as_handled()
