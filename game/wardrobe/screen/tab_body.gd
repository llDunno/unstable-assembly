class_name WTabBody
extends ScrollContainer
## Body tab: the body to wear (classic characters, the new builds when the build has them) and the five proportion sliders.
var s: WardrobeScreen
var _body_buttons: Array[Button] = []
var _sliders: Array[HSlider] = []
var _vals: Array[Label] = []
var _busy := false

func _init(screen: WardrobeScreen) -> void:
	s = screen
	var v := UIKit.vbox(12)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(v)
	v.add_child(UIKit.caps("Body"))
	var grid := GridContainer.new(); grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8); grid.add_theme_constant_override("v_separation", 8)
	var group := ButtonGroup.new()
	for i in Wardrobe.BODY_NAMES.size():
		var avail := WardrobeSource.body_available(i)
		var b := UIKit.button(Wardrobe.BODY_NAMES[i] + ("" if avail else " (soon)"), "Chip", func(): s.edit(func(o: Outfit): o.set_body(i)))
		b.toggle_mode = true; b.button_group = group; b.disabled = not avail
		b.custom_minimum_size = Vector2(220, 52); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(b); _body_buttons.append(b)
	v.add_child(grid)
	v.add_child(UIKit.muted("Build A and Build B are adult bodies with clothes, hair and faces to pick. The classic characters keep their own clothes and colours; accessories work on every body."))
	v.add_child(UIKit.caps("Proportions (looks only: your hit box, speed and camera never change)"))
	var titles := ["Height", "Width", "Head size", "Shoulders", "Leg length"]
	for i in 5:
		var row := UIKit.hbox(12)
		var l := UIKit.label(titles[i], 20); l.custom_minimum_size.x = 150
		var sl := HSlider.new(); sl.min_value = 0; sl.max_value = 15; sl.step = 1
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sl.custom_minimum_size = Vector2(300, 48); sl.focus_mode = Control.FOCUS_NONE
		var val := UIKit.label("100%", 20, BYTheme.AMBER); val.custom_minimum_size.x = 70
		sl.value_changed.connect(func(x: float): if not _busy: s.edit(func(o: Outfit): o.sliders[i] = int(x)))
		row.add_child(l); row.add_child(sl); row.add_child(val)
		_sliders.append(sl); _vals.append(val)
		v.add_child(row)
	v.add_child(UIKit.button("Reset proportions", "", func(): s.edit(func(o: Outfit): o.sliders = [8, 8, 8, 8, 8])))

func refresh() -> void:
	_busy = true
	for i in _body_buttons.size(): _body_buttons[i].set_pressed_no_signal(s.draft.body == i)
	for i in 5:
		_sliders[i].value = s.draft.sliders[i]
		_vals[i].text = "%d%%" % roundi(Wardrobe.slider_value(i, s.draft.sliders[i]) * 100.0)
	_busy = false
