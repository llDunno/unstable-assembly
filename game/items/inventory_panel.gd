class_name InventoryPanel
extends CanvasLayer
## OWNER N. The inventory window (key I, or ItemManager.toggle_inventory() from a touch button): one row per stack
## with Use, Drop and Split (drops half). Every control is a plain button, nothing needs hover or a right click.
var items: ItemManager
var _root: Control
var _list: VBoxContainer
var _title: Label
var _prev_mouse := Input.MOUSE_MODE_CAPTURED

func _init() -> void:
	layer = 66; visible = false

func _ready() -> void:
	_root = Control.new(); _root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _root.theme = BYTheme.build(); add_child(_root)
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.4); dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _root.add_child(dim)
	var pc := PanelContainer.new()
	pc.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pc.custom_minimum_size = Vector2(520, 0)
	pc.grow_horizontal = Control.GROW_DIRECTION_BOTH; pc.grow_vertical = Control.GROW_DIRECTION_BOTH
	pc.add_theme_stylebox_override("panel", BYTheme.box(BYTheme.PANEL, BYTheme.R, 1, BYTheme.EDGE, Vector4(16, 14, 16, 14)))
	_root.add_child(pc)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 8); pc.add_child(vb)
	var head := HBoxContainer.new(); vb.add_child(head)
	_title = Label.new(); _title.theme_type_variation = "Display"; _title.add_theme_font_size_override("font_size", 30)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL; head.add_child(_title)
	var close := Button.new(); close.text = "Close"; close.focus_mode = Control.FOCUS_NONE; close.custom_minimum_size = Vector2(90, 40)
	close.pressed.connect(close_panel); head.add_child(close)
	_list = VBoxContainer.new(); _list.add_theme_constant_override("separation", 4); vb.add_child(_list)
	items.inventory_changed.connect(func(): if visible: _rebuild())

func toggle() -> void:
	if visible: close_panel()
	else: open_panel()

func open_panel() -> void:
	if visible: return
	_prev_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Engine.set_meta("ui_modal", true)
	visible = true
	_rebuild()

func close_panel() -> void:
	if not visible: return
	visible = false
	Engine.set_meta("ui_modal", false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _prev_mouse == Input.MOUSE_MODE_CAPTURED else Input.mouse_mode

func _exit_tree() -> void:
	if visible: Engine.set_meta("ui_modal", false)

func _unhandled_input(e: InputEvent) -> void:
	if not visible: return
	if e.is_action_pressed("inventory") or (e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE): close_panel()
	get_viewport().set_input_as_handled()

func _rebuild() -> void:
	for c in _list.get_children(): c.queue_free()
	var inv := items.my_inventory()
	var me := Game.me()
	_title.text = "Inventory   %d / %d stacks" % [inv.size(), ItemDefs.STACKS]
	var info := Label.new(); info.theme_type_variation = "Muted"
	info.text = "Health %d    Armor %d" % [me.health if me else 0, items.my_armor()]
	_list.add_child(info)
	if inv.is_empty():
		var l := Label.new(); l.theme_type_variation = "Muted"; l.text = KeyNames.apply("Nothing here yet. Pick things up with {use}."); _list.add_child(l)
		return
	for item: String in inv:
		_list.add_child(_row(item, inv[item]))

func _row(item: String, count: int) -> Control:
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 8)
	var icon := TextureRect.new(); icon.texture = ItemDefs.icon(item); icon.custom_minimum_size = Vector2(44, 44)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(icon)
	var name_l := Label.new(); name_l.text = ItemDefs.display_name(item); name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.add_theme_font_size_override("font_size", 22); row.add_child(name_l)
	var cnt := Label.new(); cnt.text = "x%d" % count; cnt.custom_minimum_size = Vector2(54, 0); cnt.add_theme_color_override("font_color", BYTheme.AMBER)
	row.add_child(cnt)
	if ItemDefs.usable(item): row.add_child(_button("Use", func(): items.use_item(item); close_panel()))
	row.add_child(_button("Drop", func(): items.drop_item(item, 1 if ItemDefs.kind(item) != "weapon" else count)))
	if count > 1: row.add_child(_button("Split", func(): items.drop_item(item, count / 2)))
	return row

func _button(text: String, fn: Callable) -> Button:
	var b := Button.new(); b.text = text; b.custom_minimum_size = Vector2(76, 44); b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(fn)
	return b
