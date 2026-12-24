class_name HoloPanel
extends CanvasLayer
## Team V6 (Tabletop Replay Hologram). The window E opens at a replay table: put the last seconds of what you saw on the table, start it
## over, pause it, slow it down, clear it. Plain buttons, so it works with a tap.
var hub: HoloHub
var _root: Control
var _status: Label
var _note: Label
var _names: CheckButton
var _pid := 0
var _has := false
var _prev_mouse := Input.MOUSE_MODE_CAPTURED
var _pause_btn: Button
var _put_btns: Array[Button] = []
var _clear_btn: Button

func _init() -> void:
	layer = 65; visible = false

func setup(h: HoloHub) -> void:
	hub = h
	_root = Control.new(); UIKit.full_rect(_root); _root.theme = BYTheme.build(); add_child(_root)
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.45); UIKit.full_rect(dim); _root.add_child(dim)
	var p := UIKit.panel(); p.custom_minimum_size = Vector2(480, 0); UIKit.centered(_root, p)
	var v := UIKit.vbox(10); p.add_child(v)
	var title := UIKit.label("Replay table", 32, BYTheme.TEXT); title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(title)
	_status = UIKit.label("", 19, BYTheme.MUTED); _status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(_status)
	v.add_child(UIKit.caps("Show on the table"))
	for secs in [15.0, 6.0]:
		var s: float = secs
		var b := UIKit.button("My last %d seconds" % int(s), "Primary" if s > 10.0 else "", func() -> void: _put(s))
		b.custom_minimum_size.y = 52; v.add_child(b); _put_btns.append(b)
	_names = UIKit.toggle("Show names over the figures", false); v.add_child(_names)
	v.add_child(UIKit.caps("Everyone at the table"))
	var row := UIKit.hbox(8); v.add_child(row)
	for spec in [["Restart", "restart", 0.0], ["Pause / play", "pause", 0.0], ["1/2 speed", "speed", 0.5], ["Full speed", "speed", 1.0]]:
		var b := UIKit.button(str(spec[0]), "", func() -> void: hub.control(_pid, str(spec[1]), float(spec[2])))
		b.custom_minimum_size.y = 46; b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(b)
	var clear := UIKit.button("Clear the table", "", func() -> void: hub.control(_pid, "clear"); close())
	clear.custom_minimum_size.y = 46; v.add_child(clear); _clear_btn = clear
	_note = UIKit.label("", 17, BYTheme.AMBER); _note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(_note)
	var done := UIKit.button("Close", "", close); done.custom_minimum_size.y = 46; v.add_child(done)

func open_table(pid: int, has_clip: bool, by: String, may := true) -> void:
	_pid = pid; _has = has_clip
	for b in _put_btns: b.disabled = not may
	_clear_btn.disabled = not has_clip or not may
	_status.text = ("Showing a recording%s." % (" by %s" % by if by != "" else "")) if has_clip else "The table is empty. Put the last seconds of what you saw on it: everybody here can walk around the small model."
	_note.text = "" if may else "Somebody else's recording is on this table. Its owner, the one who put it there or an admin can clear it."
	var hidden := ReplayRecorder.hide_names_default()
	_names.disabled = hidden
	_names.text = "Show names over the figures" if not hidden else "Names stay hidden on public servers"
	if hidden: _names.button_pressed = false
	if not visible:
		_prev_mouse = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Engine.set_meta("ui_modal", true)
	visible = true

func say(text: String) -> void:
	if _note != null: _note.text = text

func _put(seconds: float) -> void:
	hub.put_from_recorder(_pid, seconds, _names.button_pressed)
	_note.text = "Putting it on the table..."

func _exit_tree() -> void:     # the world can go (kick, disconnect, rebuild) while this is open: do not leave the game modal
	if visible:
		Engine.set_meta("ui_modal", false)
		if _prev_mouse == Input.MOUSE_MODE_CAPTURED: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func close() -> void:
	if not visible: return
	visible = false
	Engine.set_meta("ui_modal", false)
	if _prev_mouse == Input.MOUSE_MODE_CAPTURED: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(e: InputEvent) -> void:
	if not visible: return
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE: close()
	get_viewport().set_input_as_handled()
