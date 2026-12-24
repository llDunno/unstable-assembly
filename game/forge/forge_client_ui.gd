class_name ForgeClientUi
extends CanvasLayer
## Client side of the Forge: a view for every model (everyone sees the bench models) and the editor window while the local
## player works at a bench.
var mgr: ForgeManager
var editor: ForgeEditor
var views := {}      ## model id -> ForgeView

func _init() -> void:
	layer = 69

func setup(m: ForgeManager) -> void:
	mgr = m
	editor = ForgeEditor.new(); editor.name = "Editor"; editor.visible = false
	add_child(editor)
	m.model_changed.connect(_on_changed)
	m.model_removed.connect(_on_removed)
	m.opened.connect(_on_opened)
	m.note.connect(func(t): if not editor.visible: _hud_note(t))
	editor.closed.connect(func(): pass)

func _on_changed(id: int) -> void:
	if views.has(id): return
	var v := ForgeView.new()
	mgr.world.add_child(v)
	v.setup(mgr, id)
	views[id] = v

func _on_removed(id: int) -> void:
	if editor.visible and editor.model_id == id: editor.close()
	if views.has(id): views[id].queue_free(); views.erase(id)

func _on_opened(id: int) -> void:
	if editor.visible and editor.model_id == id: return
	if not views.has(id): _on_changed(id)
	if editor.visible: editor.close()
	editor.open(mgr, views[id], id)
	editor.act_frame()

var _note: Label
func _hud_note(text: String) -> void:
	if DisplayServer.get_name() == "headless": return
	if _note == null:
		_note = Label.new(); _note.theme = BYTheme.build(); _note.theme_type_variation = "Outlined"; _note.add_theme_font_size_override("font_size", 20)
		_note.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP); _note.grow_horizontal = Control.GROW_DIRECTION_BOTH; _note.offset_top = 90
		add_child(_note)
	_note.text = text; _note.modulate = Color.WHITE
	var tw := create_tween(); tw.tween_interval(3.0); tw.tween_property(_note, "modulate:a", 0.0, 1.0)
