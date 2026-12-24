class_name FarmHud
extends CanvasLayer
## Buttons shown while the Seed Bag is in hand: one per crop, Plant and Harvest, so the tool works by tap too.
var handler: FarmHandler
var _buttons: Array[Button] = []

func _init() -> void:
	layer = 12

func _ready() -> void:
	var root := Control.new(); root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = BYTheme.build(); add_child(root)
	var box := VBoxContainer.new(); box.add_theme_constant_override("separation", 6)
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT); box.position += Vector2(-150, 60); root.add_child(box)
	box.add_child(UIKit.label("Seed Bag", 18, BYTheme.TEXT))
	for i in FarmManager.kinds.size():
		var b := UIKit.button(str((FarmManager.defs[FarmManager.kinds[i]] as Dictionary).name), "Chip", func() -> void: handler.set_kind(i))
		b.toggle_mode = true
		_buttons.append(b); box.add_child(b)
	box.add_child(UIKit.button("Plant", "", func() -> void: handler.primary(true); handler.primary(false)))
	box.add_child(UIKit.button("Harvest", "", func() -> void: handler.secondary(true)))

func _process(_dt: float) -> void:
	if handler == null: return
	for i in _buttons.size(): _buttons[i].set_pressed_no_signal(i == handler.kind_i)
