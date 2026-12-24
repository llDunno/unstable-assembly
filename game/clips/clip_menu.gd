class_name ClipMenu
extends Control
## OWNER H. The clip list, reachable from the pause menu and the main menu: every saved clip with Edit, Show in folder
## and Delete. Opens the editor on a clip.
signal closed
var hub: ReplayHub
var _list: VBoxContainer
var _editor: ClipEditor
var _note: Label
var _body: Control

func _ready() -> void:
	UIKit.full_rect(self)
	var dim := ColorRect.new(); dim.color = Color(0.02, 0.03, 0.05, 0.94); UIKit.full_rect(dim); add_child(dim)
	_body = Control.new(); UIKit.full_rect(_body); add_child(_body)
	var p := UIKit.panel(); p.custom_minimum_size = Vector2(980, 0); UIKit.centered(_body, p)
	var v := UIKit.vbox(12); p.add_child(v)
	var h := UIKit.hbox(12); v.add_child(h)
	h.add_child(UIKit.label("Clips", 44, BYTheme.TEXT, "Display"))
	h.add_child(UIKit.spacer())
	h.add_child(UIKit.button("Close", "", func() -> void: closed.emit()))
	var key := KeyNames.key(int(Config.setting("bind_clip", KEY_F9)))
	v.add_child(UIKit.muted("%s saves the last 30 seconds while you play. Clips stay on this computer until you share them." % key, 18))
	_note = UIKit.muted("", 17); v.add_child(_note)
	var sc := ScrollContainer.new(); sc.custom_minimum_size = Vector2(0, 420); sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	_list = UIKit.vbox(8); _list.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sc.add_child(_list)
	refresh()

func editor_open() -> bool: return _editor != null

func refresh() -> void:
	if _list == null: return
	for c in _list.get_children(): c.queue_free()
	var clips := ClipStore.list()
	var notes := PackedStringArray()
	if not Ffmpeg.available(): notes.append("FFmpeg was not found: videos stay AVI files.")
	if hub != null and Net.active and not hub.allowed: notes.append("This server does not allow recording, so new clips cannot be saved here.")
	_note.text = " ".join(notes)
	if clips.is_empty():
		_list.add_child(UIKit.muted("No clips yet. Press %s in a game to keep the last 30 seconds." % KeyNames.key(int(Config.setting("bind_clip", KEY_F9))), 20))
		return
	for c: Dictionary in clips: _list.add_child(_row(c))

func _row(c: Dictionary) -> Control:
	var r := UIKit.panel("Row"); var h := UIKit.hbox(12); r.add_child(h)
	var stamp := str(c.id)
	if stamp.length() > 19 and stamp[4] == "-" and stamp[10] == "_": stamp = "%s   %s" % [stamp.substr(0, 10), stamp.substr(11, 8).replace("-", ":")]
	var v := UIKit.vbox(2); v.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(v)
	v.add_child(UIKit.label(stamp, 22))
	var out := str(c.get("output", ""))
	var state := "video ready" if out != "" and FileAccess.file_exists(out) else "not rendered yet"
	v.add_child(UIKit.muted("%s  -  %s  -  %.0f s  -  %s" % [UIKit.map_title(str(c.get("map", ""))), UIKit.mode_title(str(c.get("mode", ""))), float(c.get("seconds", 0.0)), state], 17))
	h.add_child(UIKit.button("Edit", "Primary", func() -> void: _edit(str(c.id))))
	if out != "" and FileAccess.file_exists(out): h.add_child(UIKit.button("Show video", "", func() -> void: ClipShare.show_in_folder(out)))
	h.add_child(UIKit.button("Delete", "Danger", func() -> void: ClipStore.delete(str(c.id)); refresh()))
	return r

func _edit(id: String) -> void:
	_editor = ClipEditor.new()
	add_child(_editor)
	if not _editor.open(id, hub):
		_editor.queue_free(); _editor = null; _note.text = "That clip could not be read."; return
	_body.visible = false
	_editor.closed.connect(func() -> void: _editor.queue_free(); _editor = null; _body.visible = true; refresh())

func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE and _editor == null:
		closed.emit(); get_viewport().set_input_as_handled()
