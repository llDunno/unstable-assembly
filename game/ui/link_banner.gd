class_name LinkBanner
extends Control
## "Connection lost?" within two seconds of the server going quiet (gate item 86). The server pulses every
## Proto.PULSE_EVERY seconds (Proto.PULSE); this shows up when nothing at all came for AFTER seconds and goes when something does.
## ENet itself gives up after 30 seconds and the game returns to the menu with its own message (ui/join_error.gd).
const AFTER := 1.4
var shown := false
var _box: PanelContainer
var _label: Label

func _init() -> void:
	UIKit.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_box = UIKit.panel("Hud")
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 70)
	_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(_box)
	_label = UIKit.label("", 26, BYTheme.ORANGE)
	_box.add_child(_label)

func _process(_dt: float) -> void:
	var s := Net.silence()
	shown = s >= AFTER
	visible = shown
	if shown: _label.text = "Connection lost?  Nothing from the server for %d s. Waiting..." % int(s)
