class_name KitPrompt
extends PanelContainer
## Bottom-centre prompt when the host offers the team a kit for this round: one press accepts or declines.
var _text: Label

func _init() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 90)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	var h := UIKit.hbox(14)
	add_child(h)
	_text = UIKit.label("", 22)
	h.add_child(_text)
	var yes := UIKit.button("Wear it", "Primary", func(): _answer(true))
	var no := UIKit.button("No thanks", "", func(): _answer(false))
	for b: Button in [yes, no]: b.custom_minimum_size = Vector2(150, 52); h.add_child(b)
	WardrobeHub.kit_offered.connect(func(from: String): _text.text = "%s offers your team a kit for this round" % from; visible = true)
	Game.session_ended.connect(func(_r: String): visible = false)

func _answer(accept: bool) -> void:
	visible = false
	WardrobeHub.answer_kit(accept)
