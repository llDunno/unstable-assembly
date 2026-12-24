class_name TextPanel
extends CanvasLayer
## The panel of a book, menu, plaque or gravestone (docs/DEPTH.md item 242): the text, and when you may write on it a box to change it
## (at most `limit` characters). Esc or Close leaves; Save sends the text to the server, which checks everything again.
var world: World
var text: PropText
var pid := 0
var _root: Control
var _title: Label
var _edit: TextEdit
var _count: Label
var _note: Label
var _save: Button
var _limit := 120
var _can := false

func _init() -> void:
	layer = 11
	visible = false

func _ready() -> void:
	_root = Control.new()
	_root.theme = BYTheme.build()
	UIKit.full_rect(_root)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	UIKit.full_rect(dim); dim.color = Color(0, 0, 0, 0.42); dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(e: InputEvent): if e is InputEventMouseButton and e.pressed: close())
	_root.add_child(dim)
	var panel := UIKit.panel()
	panel.custom_minimum_size = Vector2(560, 0)
	UIKit.centered(_root, panel)
	var v := UIKit.vbox(10)
	panel.add_child(v)
	var head := UIKit.hbox(12)
	_title = UIKit.heading("Note")
	head.add_child(_title)
	head.add_child(UIKit.spacer())
	head.add_child(UIKit.button("Close", "Danger", close))
	v.add_child(head)
	_edit = TextEdit.new()
	_edit.custom_minimum_size = Vector2(520, 150)
	_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_edit.add_theme_font_size_override("font_size", 22)
	_edit.text_changed.connect(_changed)
	v.add_child(_edit)
	var foot := UIKit.hbox(12)
	_count = UIKit.label("", 18, BYTheme.MUTED)
	foot.add_child(_count)
	_note = UIKit.label("", 18, BYTheme.AMBER)
	foot.add_child(_note)
	foot.add_child(UIKit.spacer())
	_save = UIKit.button("Save", "Primary", _send)
	foot.add_child(_save)
	v.add_child(foot)

func show_text(p: int, current: String, can_write: bool, limit: int, label: String) -> void:
	pid = p; _limit = limit; _can = can_write
	_title.text = label
	_edit.text = current
	_edit.editable = can_write
	_save.visible = can_write
	_note.text = "" if can_write else "Read only"
	if not can_write and current == "": _edit.placeholder_text = "Nothing written here."
	else: _edit.placeholder_text = "Write something..."
	_changed()
	if not visible:
		visible = true
		Engine.set_meta("ui_modal", true)
		Sfx.play("toggle")
	if can_write: _edit.grab_focus()

func _changed() -> void:
	if _edit.text.length() > _limit:
		var col := _edit.get_caret_column()
		_edit.text = _edit.text.substr(0, _limit)
		_edit.set_caret_column(mini(col, _limit))
	_count.text = "%d / %d" % [_edit.text.length(), _limit]

func _send() -> void:
	if not _can: return
	Net.to_server(PropText.SET, [pid, _edit.text])
	close()

func close() -> void:
	if not visible: return
	visible = false
	Engine.set_meta("ui_modal", false)
	pid = 0

func _exit_tree() -> void:
	if visible: Engine.set_meta("ui_modal", false)

func _input(e: InputEvent) -> void:
	if visible and e.is_action_pressed("menu"):
		close(); get_viewport().set_input_as_handled()
