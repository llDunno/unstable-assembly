class_name Dialog
extends Control
## Modal message box and password prompt.
signal submitted(text: String)
signal dismissed
signal chose(yes: bool)   ## ask_choice: true = the main button
var _choice := false
var _title: Label
var _text: Label
var _edit: LineEdit
var _ok: Button
var _cancel: Button

func _init() -> void:
	UIKit.full_rect(self)
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	UIKit.full_rect(dim)
	add_child(dim)
	var p := UIKit.panel()
	p.custom_minimum_size = Vector2(560, 0)
	UIKit.centered(self, p)
	var v := UIKit.vbox(14)
	p.add_child(v)
	_title = UIKit.label("", 38, BYTheme.TEXT)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text = UIKit.label("", 22)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_edit = UIKit.line_edit("Password", "", 24)
	_edit.secret = true
	_edit.text_submitted.connect(func(t): _accept(t))
	var row := UIKit.hbox(12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_cancel = UIKit.button("Cancel", "", _close)
	_ok = UIKit.button("OK", "Primary", func(): _accept(_edit.text))
	_cancel.pressed.connect(func(): if _choice: _choice = false; chose.emit(false))
	_ok.custom_minimum_size.x = 160
	row.add_child(_cancel); row.add_child(_ok)
	for n in [_title, _text, _edit, row]: v.add_child(n)

func show_message(title: String, text: String) -> void:
	_title.text = title; _text.text = text; _choice = false
	_edit.visible = false; _cancel.visible = false; _ok.text = "OK"
	visible = true

## Two-button question; `chose` fires once with the answer.
func ask_choice(title: String, text: String, yes_text: String, no_text: String) -> void:
	_title.text = title; _text.text = text; _choice = true
	_edit.visible = false; _cancel.visible = true; _cancel.text = no_text; _ok.text = yes_text
	visible = true

func ask_password(title: String, text: String) -> void:
	_title.text = title; _text.text = text; _choice = false; _cancel.text = "Cancel"
	_edit.visible = true; _edit.text = ""; _cancel.visible = true; _ok.text = "Join"
	visible = true
	_edit.grab_focus()

func _accept(t: String) -> void:
	var was_prompt := _edit.visible
	var was_choice := _choice
	_choice = false
	_close()
	if was_prompt: submitted.emit(t)
	if was_choice: chose.emit(true)

func _close() -> void:
	visible = false
	_edit.release_focus()
	dismissed.emit()
