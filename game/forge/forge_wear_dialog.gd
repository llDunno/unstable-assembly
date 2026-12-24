class_name ForgeWearDialog
extends Control
## "Wear this" in the Forge: your own character with a dot on every place an item can be worn, and the Wear panel beside it. The model
## on the bench goes in as it is; you choose the point, place, turn and scale it, say what each colour is for, name it, then wear it,
## save it or share it. It is the same panel the wardrobe uses (WWearPanel), hosted here so that the Forge needs no other screen.
signal closed(action: String)
var draft: Outfit
var preview: WardrobePreview
var panel: WWearPanel
var _status: Label
var _title: Label

func _init() -> void:
	UIKit.full_rect(self)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new(); dim.color = Color(0, 0.02, 0.06, 0.72); UIKit.full_rect(dim)
	add_child(dim)
	var box := UIKit.panel()
	box.custom_minimum_size = Vector2(1400, 820)
	UIKit.centered(self, box)
	var root := UIKit.vbox(10)
	box.add_child(root)
	var top := UIKit.hbox(12)
	_title = UIKit.label("Wear this", 38, BYTheme.TEXT, "Display")
	top.add_child(_title)
	_status = UIKit.label("", 18, BYTheme.MUTED)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	top.add_child(_status)
	root.add_child(top)
	var body := UIKit.hbox(18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	var left := UIKit.vbox(8)
	preview = WardrobePreview.new()
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.custom_minimum_size = Vector2(540, 400)
	preview.close_y = 1.5; preview.close_dist = 2.2
	left.add_child(preview)
	var row := UIKit.hbox(8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var turn_l := UIKit.button("<", "", func(): preview.turn(-0.6)); turn_l.custom_minimum_size = Vector2(56, 48)
	var full := UIKit.button("Full", "Chip", func(): preview.set_close_up(false)); full.toggle_mode = true; full.button_pressed = true
	var head := UIKit.button("Head", "Chip", func(): preview.set_close_up(true)); head.toggle_mode = true
	var group := ButtonGroup.new(); full.button_group = group; head.button_group = group
	var turn_r := UIKit.button(">", "", func(): preview.turn(0.6)); turn_r.custom_minimum_size = Vector2(56, 48)
	for b: Button in [full, head]: b.custom_minimum_size = Vector2(90, 48)
	for b: Control in [turn_l, full, head, turn_r]: row.add_child(b)
	left.add_child(row)
	body.add_child(left)
	panel = WWearPanel.new(self)
	var checks := ScrollContainer.new()
	checks.custom_minimum_size = Vector2(0, 250)
	checks.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var held := panel.take_checks()
	held.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	checks.add_child(held)
	left.add_child(checks)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size.x = 700
	panel.finished.connect(_finished)
	body.add_child(panel)

## Opens the dialog with a finished recipe (the Forge's own, features and variables). `opts` as WWearPanel.begin takes it.
func open(recipe: Dictionary, item_name: String, point: String, opts := {}) -> void:
	draft = WardrobeHub.mine().copy()
	visible = true
	say("")
	preview.show_look(draft)
	panel.begin(recipe, item_name, point, opts)

func say(text: String, warn := false) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", BYTheme.AMBER if warn else BYTheme.MUTED)

func changed() -> void:
	if draft != null: preview.show_look(draft)

func close() -> void:
	visible = false
	panel._leave()
	closed.emit("cancel")

func _finished(action: String, id: PackedByteArray) -> void:
	if action == "cancel": visible = false; closed.emit(action); return
	if action == "worn":
		var hex := Wardrobe.hex(id)
		WardrobeHub.set_item_worn(hex, true)
		visible = false
		closed.emit("worn")
		return
	say("Saved to your items. Copy the code or save the file to share it, or press Wear this to put it on.")
