class_name WTabMovement
extends VBoxContainer
## Movement tab: the idle, walk and run clips this character uses. Only clips of the existing animation pack; nobody can add clips.
var s: WardrobeScreen
var _buttons: Array[Button] = []

func _init(screen: WardrobeScreen) -> void:
	s = screen
	add_theme_constant_override("separation", 10)
	add_child(UIKit.caps("Movement style"))
	var blurbs := ["The default walk and run.", "A quicker, more upright walk and run.", "A loose, easy stroll with a relaxed stance.", "A heavy, deliberate walk and a driving run."]
	var group := ButtonGroup.new()
	for i in Wardrobe.MOVES.size():
		var b := UIKit.button("%s\n%s" % [Wardrobe.MOVES[i], blurbs[i]], "Chip", func(): s.edit(func(o: Outfit): o.movement = i))
		b.toggle_mode = true; b.button_group = group; b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 76); b.add_theme_font_size_override("font_size", 20)
		_buttons.append(b); add_child(b)
	var row := UIKit.hbox(8)
	row.add_child(UIKit.label("Preview", 20, BYTheme.MUTED))
	var pg := ButtonGroup.new()
	for m: Array in [["Stand", 0.0], ["Walk", 3.0], ["Run", 6.5]]:
		var pb := UIKit.button(m[0], "Chip", func(): s.preview.speed = m[1])
		pb.toggle_mode = true; pb.button_group = pg; pb.custom_minimum_size = Vector2(100, 48); pb.button_pressed = m[1] == 0.0
		row.add_child(pb)
	add_child(row)
	add_child(UIKit.muted("Only how you look while moving. Your speed is the same for everyone."))

func refresh() -> void:
	for i in _buttons.size(): _buttons[i].set_pressed_no_signal(s.draft.movement == i)
