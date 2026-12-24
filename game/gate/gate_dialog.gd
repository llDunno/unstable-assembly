class_name GateDialog
extends CanvasLayer
## Team V6. The question a Linked Server Gate asks before anything happens: where it leads (worked out from the code, never
## from the label), what leaving means, and the choice. Opened by GateHub; nothing here connects until "Go there" is pressed.
## The gate's owner also gets the fields to change the gate. Buttons are plain Buttons, so tapping works.
signal go(target: Dictionary)
signal stay
signal save(code: String, label: String)

var _root: Control
var _title: Label
var _label: Label
var _addr: Label
var _what: Label
var _notes: Label
var _go: Button
var _stay: Button
var _edit_box: VBoxContainer
var _code_edit: LineEdit
var _label_edit: LineEdit
var _msg: Label
var _target := {}
var _prev_mouse := Input.MOUSE_MODE_CAPTURED
var back_mode := false

func _init() -> void:
	layer = 66; visible = false

func _ready() -> void:
	_root = Control.new(); UIKit.full_rect(_root); _root.theme = BYTheme.build(); add_child(_root)
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.6); UIKit.full_rect(dim); _root.add_child(dim)
	var p := UIKit.panel(); p.custom_minimum_size = Vector2(620, 0); UIKit.centered(_root, p)
	var v := UIKit.vbox(10); p.add_child(v)
	_title = UIKit.label("", 34, BYTheme.TEXT); _title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(_title)
	_label = UIKit.label("", 20, BYTheme.MUTED); _label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(_label)
	var box := UIKit.panel(); v.add_child(box)
	var bv := UIKit.vbox(4); box.add_child(bv)
	bv.add_child(UIKit.caps("This gate leads to"))
	_addr = UIKit.label("", 30, BYTheme.AMBER); _addr.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY; bv.add_child(_addr)
	_what = UIKit.label("", 18, BYTheme.TEXT); _what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; bv.add_child(_what)
	_notes = UIKit.label("", 17, BYTheme.MUTED); _notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; v.add_child(_notes)
	_msg = UIKit.label("", 18, BYTheme.RED); _msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _msg.visible = false; v.add_child(_msg)
	_edit_box = UIKit.vbox(6); v.add_child(_edit_box)
	_edit_box.add_child(UIKit.caps("Owner: change this gate"))
	_code_edit = UIKit.line_edit("Join code or address of the other server", "", GateTarget.MAX_TEXT); _edit_box.add_child(_code_edit)
	_label_edit = UIKit.line_edit("Name shown over the gate", "", 24); _edit_box.add_child(_label_edit)
	var save_btn := UIKit.button("Save gate", "", func() -> void: save.emit(_code_edit.text, _label_edit.text))
	save_btn.custom_minimum_size.y = 48; _edit_box.add_child(save_btn)
	var row := UIKit.hbox(12); row.alignment = BoxContainer.ALIGNMENT_CENTER; v.add_child(row)
	_stay = UIKit.button("Stay here", "", func() -> void: close(); stay.emit())
	_go = UIKit.button("Go there", "Primary", func() -> void: close(); go.emit(_target))
	for b: Button in [_stay, _go]: b.custom_minimum_size = Vector2(200, 56)
	_stay.focus_mode = Control.FOCUS_ALL
	row.add_child(_stay); row.add_child(_go)

## Shows a gate. `dest` is the stored text; `label` what the gate's owner wrote; `may_edit` shows the owner fields.
func open_gate(dest: String, label: String, may_edit: bool, is_host: bool, back := false) -> void:
	back_mode = back
	_target = GateTarget.parse(dest)
	_title.text = "Go back?" if back else "Leave this server?"
	_label.text = "" if label == "" else "The gate is named \"%s\". That name was written by the person who built it." % label
	_label.visible = label != ""
	_edit_box.visible = may_edit and not back
	_code_edit.text = dest; _label_edit.text = label
	_msg.visible = false
	var ok := not _target.is_empty()
	_go.disabled = not ok or is_host
	if not ok:
		_addr.text = "(nothing set)"
		_what.text = "This gate has no destination yet." + (" Type a join code below." if may_edit else " Its owner has to set one.")
		_notes.text = ""
	else:
		_addr.text = _target.line
		_what.text = "That is %s" % _target.where
		_notes.text = _notes_text(is_host)
	if is_host:
		_msg.text = "You are hosting this game. Leaving would close it for everyone in it, so the gate stays shut for you."; _msg.visible = true
	_show()

func _notes_text(is_host: bool) -> String:
	if is_host: return ""
	var back_line := "A button and the %s key bring you back here." % KeyNames.key(int(Config.setting("bind_gate_back", ExtraInput.KEYS.gate_back))) if GateTravel.here_text() != "" \
		else "This server has no code you could return with, so write its address down if you want to come back."
	return "You will leave this server and join the one above. Nothing from here goes with you: not this server's password, not any sign-in. Like on every server, the new one learns your player name and look. Only go if you trust where it leads. %s" % back_line

func show_error(text: String) -> void:
	_msg.text = text; _msg.visible = true

func _show() -> void:
	if not visible:
		_prev_mouse = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Engine.set_meta("ui_modal", true)
	visible = true
	_stay.grab_focus()    # the safe answer has the focus: Enter does not leave

func _exit_tree() -> void:     # the world can go (kick, disconnect, rebuild) while this is open: do not leave the game modal
	if visible:
		Engine.set_meta("ui_modal", false)
		if _prev_mouse == Input.MOUSE_MODE_CAPTURED: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func close() -> void:
	if not visible: return
	visible = false
	Engine.set_meta("ui_modal", false)
	if _prev_mouse == Input.MOUSE_MODE_CAPTURED: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func is_open() -> bool: return visible

func _unhandled_input(e: InputEvent) -> void:
	if not visible: return
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		close(); stay.emit()
	get_viewport().set_input_as_handled()
