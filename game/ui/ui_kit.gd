class_name UIKit
extends RefCounted
## Small constructors so that every screen builds its widgets the same way (and plays the same sounds).

static func label(text: String, size := 20, color := BYTheme.TEXT, variation := "") -> Label:
	var l := Label.new()
	l.text = text
	if variation == "" and size >= 30: variation = "Display"
	if variation != "": l.theme_type_variation = variation
	if size != 20: l.add_theme_font_size_override("font_size", size)
	if color != BYTheme.TEXT: l.add_theme_color_override("font_color", color)
	return l

static func heading(text: String) -> Label:
	return label(text, 36, BYTheme.TEXT)

## Small wide-tracked section label in capitals.
static func caps(text: String, color := BYTheme.MUTED) -> Label:
	var l := label(text.to_upper(), 17, color, "Caps")
	return l

static func muted(text: String, size := 17) -> Label:
	var l := label(text, size, BYTheme.MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

static func button(text: String, variation := "", on_press := Callable()) -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = variation
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_entered.connect(func(): Sfx.play("hover", null, -6.0))
	b.pressed.connect(func(): Sfx.play("click"))
	Motion.press_feel(b)   # it gives a little under the finger (not with reduced motion)
	if on_press.is_valid(): b.pressed.connect(on_press)
	return b

static func vbox(sep := 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v

static func hbox(sep := 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h

static func panel(variation := "") -> PanelContainer:
	var p := PanelContainer.new()
	if variation != "": p.theme_type_variation = variation
	return p

static func spacer(expand := true, size := 0) -> Control:
	var c := Control.new()
	if expand: c.size_flags_horizontal = Control.SIZE_EXPAND_FILL; c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.custom_minimum_size = Vector2(size, size)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

static func line_edit(placeholder := "", text := "", max_len := 0) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.text = text
	if max_len > 0: e.max_length = max_len
	e.custom_minimum_size.y = 46
	return e

static func toggle(text: String, on := false) -> CheckButton:
	var c := CheckButton.new()
	c.text = text
	c.button_pressed = on
	c.focus_mode = Control.FOCUS_NONE
	c.pressed.connect(func(): Sfx.play("toggle"))
	return c

static func option(items: Array, selected := 0) -> OptionButton:
	var o := OptionButton.new()
	for i in items.size(): o.add_item(str(items[i]), i)
	o.selected = selected
	o.focus_mode = Control.FOCUS_NONE
	o.custom_minimum_size.y = 46
	o.get_popup().add_theme_constant_override("v_separation", 8)
	o.item_selected.connect(func(_i): Sfx.play("click"))
	return o

## label + slider + value text. `fmt` formats the value, `changed(v)` is called while dragging.
static func slider_row(text: String, lo: float, hi: float, step: float, value: float, changed: Callable, fmt := "%.0f") -> HBoxContainer:
	var row := hbox(14)
	var l := label(text)
	l.custom_minimum_size.x = 210
	var s := HSlider.new()
	s.min_value = lo; s.max_value = hi; s.step = step; s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size = Vector2(220, 30)
	s.focus_mode = Control.FOCUS_NONE
	var v := label(fmt % value, 20, BYTheme.YELLOW)
	v.custom_minimum_size.x = 64
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s.value_changed.connect(func(x: float): v.text = fmt % x; changed.call(x))
	row.add_child(l); row.add_child(s); row.add_child(v)
	return row

static func full_rect(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

## A screen that has to stay whole at a large interface size or on a short window: `apply(t)` sets look number t (0 = roomy, tiers - 1 = tight, each one
## smaller than the last) and the first one whose `content` is at most `room` tall stays. Returns the tier that stayed.
static func fit_tiers(content: Control, room: float, tiers: int, apply: Callable) -> int:
	var t := 0
	while true:
		apply.call(t)
		if t >= tiers - 1 or content.get_combined_minimum_size().y <= room: break
		t += 1
	return t

static func centered(c: Control, content: Control) -> void:
	var cc := CenterContainer.new()
	full_rect(cc)
	c.add_child(cc)
	cc.add_child(content)

static func pad(child: Control, m: int) -> MarginContainer:
	var mc := MarginContainer.new()
	for s in ["left", "top", "right", "bottom"]: mc.add_theme_constant_override("margin_" + s, m)
	mc.add_child(child)
	return mc

static func time_text(seconds: float) -> String:
	var s := maxi(0, ceili(seconds))
	return "%d:%02d" % [s / 60, s % 60]

static func map_title(id: String) -> String:
	return id.capitalize() if not Registry.MAPS.has(id) else Registry.new_map(id).title()

static var _mode_titles := {}
static func mode_title(id: String) -> String:
	if not _mode_titles.has(id):
		var m := Registry.new_mode(id)
		_mode_titles[id] = m.title()
		m.free()
	return _mode_titles[id]

static var _mode_desc := {}
static func mode_description(id: String) -> String:
	if not _mode_desc.has(id):
		var m := Registry.new_mode(id)
		var d := m.description()
		if m is RoundMode and not (m as RoundMode).supports_solo() and m.min_players() > 1: d += " Needs %d players." % m.min_players()
		_mode_desc[id] = d
		m.free()
	return _mode_desc[id]

static var _swatches := {}
## Icon for any item string; blocks without a baked icon get a colour swatch. May return null.
static func item_texture(item: String) -> Texture2D:
	var t := Registry.item_icon(item)
	if t != null or not item.begins_with("block:"): return t
	if not _swatches.has(item):
		var col := Color.GRAY
		if Registry.block_ids.has(item.get_slice(":", 1)): col = Color(str(Registry.block(Registry.block_ids[item.get_slice(":", 1)]).color))
		var img := Image.create(48, 48, false, Image.FORMAT_RGBA8)
		for y in 48: for x in 48:
			var edge := mini(mini(x, 47 - x), mini(y, 47 - y))
			var c := col.lightened(0.15) if y < 6 else col
			if edge < 3: c = col.darkened(0.3)
			img.set_pixel(x, y, c)
		_swatches[item] = ImageTexture.create_from_image(img)
	return _swatches[item]
