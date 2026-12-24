class_name FactoryBuildHud
extends CanvasLayer
## Buttons shown while the belt tool is in hand, so every action of the tool works by tap: turn, slope, remove mode, and the direction shown.
var handler: FactoryHandler
var _slope: Button
var _erase: Button
var _label: Label

func _init() -> void:
	layer = 12

func _ready() -> void:
	var root := Control.new(); root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = BYTheme.build(); add_child(root)
	var box := VBoxContainer.new(); box.add_theme_constant_override("separation", 6)
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT); box.position += Vector2(-150, 60); root.add_child(box)
	_label = UIKit.label("Belt", 18, BYTheme.TEXT); box.add_child(_label)
	box.add_child(UIKit.button("Turn", "", func() -> void: handler.rotate_tool()))
	_slope = UIKit.button("Flat", "", func() -> void: handler.cycle_slope()); box.add_child(_slope)
	_erase = UIKit.button("Remove: off", "", _toggle_erase); box.add_child(_erase)
	box.add_child(UIKit.button("Lay", "", func() -> void: handler.primary(true); handler.primary(false)))

func _toggle_erase() -> void:
	handler.secondary(not handler._erase)

func _process(_dt: float) -> void:
	if handler == null: return
	_slope.text = ["Slope: down", "Slope: flat", "Slope: up"][handler.slope + 1]
	_erase.text = "Remove: on" if handler._erase else "Remove: off"
	_label.text = "Belt facing " + ["north", "east", "south", "west"][handler.dir]
