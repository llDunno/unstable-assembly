class_name ChatBox
extends Control
## Chat history (fades after a few seconds) and the input line. open() frees the keyboard for typing.
signal closed
const MAX_LINES := 60
const FADE_AFTER := 9.0
var typing := false
var _log: RichTextLabel
var _input: LineEdit
var _hist: Array[String] = []
var _last_line := -100.0
var _hist_pos := 0
var _sent: Array[String] = []

func _init() -> void:
	UIKit.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := UIKit.vbox(6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 24)
	v.grow_vertical = Control.GROW_DIRECTION_BEGIN
	v.offset_bottom -= 78   # above the health bar
	v.offset_top -= 78
	add_child(v)
	var panel := UIKit.panel("Hud")
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true; _log.scroll_active = false; _log.scroll_following = true
	_log.fit_content = true
	_log.custom_minimum_size = Vector2(400, 0)
	_log.add_theme_font_size_override("normal_font_size", 20)
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_log)
	v.add_child(panel)
	_input = UIKit.line_edit("Say something...  (/help for commands)", "", Services.MAX_CHAT)
	_input.custom_minimum_size.x = 400
	_input.visible = false
	_input.text_submitted.connect(_submit)
	_input.gui_input.connect(_key)
	v.add_child(_input)
	Game.services.chat_received.connect(add_line)
	_panel_node = panel
	panel.modulate.a = 0.0

var _panel_node: Control

func add_line(from: String, text: String, color: Color) -> void:
	var t := text.replace("[", "[lb]")
	var line: String
	if from == "": line = "[color=#%s]%s[/color]" % [color.to_html(false), t]
	else: line = "[color=#%s]%s[/color][color=#ffffff]: %s[/color]" % [color.to_html(false), from.replace("[", "[lb]"), t]
	_hist.append(line)
	if _hist.size() > MAX_LINES: _hist.pop_front()
	_log.text = "\n".join(_hist.slice(-7))
	_last_line = Time.get_ticks_msec() / 1000.0
	if from != "": Sfx.play("chat", null, -6.0)

func open(prefill := "") -> void:
	typing = true
	_input.visible = true; _input.text = prefill
	_input.grab_focus(); _input.caret_column = prefill.length()
	_hist_pos = _sent.size()

func close() -> void:
	typing = false
	_input.visible = false; _input.release_focus()
	closed.emit()

func _submit(text: String) -> void:
	var t := text.strip_edges()
	if t != "":
		Game.services.say(t)
		_sent.append(t)
		if _sent.size() > 30: _sent.pop_front()
	close()

func _key(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed): return
	if e.is_action_pressed("menu"): close(); accept_event()
	elif e.is_action_pressed("ui_up") and _hist_pos > 0:
		_hist_pos -= 1; _input.text = _sent[_hist_pos]; _input.caret_column = _input.text.length(); accept_event()
	elif e.is_action_pressed("ui_down") and _hist_pos < _sent.size():
		_hist_pos += 1; _input.text = _sent[_hist_pos] if _hist_pos < _sent.size() else ""; accept_event()

func _process(_dt: float) -> void:
	var age := Time.get_ticks_msec() / 1000.0 - _last_line
	var a := 1.0 if typing else clampf((FADE_AFTER + 1.5 - age) / 1.5, 0.0, 1.0)
	_panel_node.modulate.a = lerpf(_panel_node.modulate.a, a, 0.25)
