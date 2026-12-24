class_name RobotPanel
extends CanvasLayer
## OWNER P3. Client: the window of a garage terminal (E on the screen of a bay): what is entered, what is wrong with the machine, the
## rules, and the buttons to enter or withdraw it. Buttons only, so it works by tap as well as by mouse.
var mode: RoundMode
var _root: Control
var _title: Label
var _body: RichTextLabel
var _submit: Button
var _withdraw: Button
var _prev_mouse := Input.MOUSE_MODE_CAPTURED

func _init() -> void:
	layer = 66; visible = false

func _ready() -> void:
	_root = Control.new(); _root.theme = BYTheme.build(); UIKit.full_rect(_root); add_child(_root)
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.4); UIKit.full_rect(dim); _root.add_child(dim)
	var pc := UIKit.panel("Card")
	pc.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pc.custom_minimum_size = Vector2(560, 0)
	pc.grow_horizontal = Control.GROW_DIRECTION_BOTH; pc.grow_vertical = Control.GROW_DIRECTION_BOTH
	_root.add_child(pc)
	var vb := UIKit.vbox(10); pc.add_child(vb)
	_title = UIKit.label("", 28, BYTheme.AMBER, "Display"); vb.add_child(_title)
	_body = RichTextLabel.new(); _body.fit_content = true; _body.bbcode_enabled = false
	_body.custom_minimum_size = Vector2(520, 260); _body.scroll_active = false
	_body.add_theme_font_size_override("normal_font_size", 18)
	vb.add_child(_body)
	var row := UIKit.hbox(10); vb.add_child(row)
	_submit = UIKit.button("Enter this machine", "Primary", func(): Net.to_server(RobotLeague.MSG_ACT, ["submit"]))
	_withdraw = UIKit.button("Withdraw", "", func(): Net.to_server(RobotLeague.MSG_ACT, ["withdraw"]))
	row.add_child(_submit); row.add_child(_withdraw); row.add_child(UIKit.spacer())
	row.add_child(UIKit.button("Close", "Ghost", close))
	for b in [_submit, _withdraw]: (b as Button).custom_minimum_size = Vector2(190, 52)

func open(d: Array) -> void:
	_title.text = str(d[1])
	_body.text = "\n".join((d[2] as Array).map(func(x: Variant) -> String: return str(x)))
	_submit.disabled = not bool(d[3]); _withdraw.visible = bool(d[4])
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
	if event is InputEventKey and event.pressed and (event.keycode == KEY_ESCAPE or event.is_action_pressed("use")): close()
	get_viewport().set_input_as_handled()
