class_name ShareCard
extends PanelContainer
## One item as a card: picture, name, maker, place and size. The same card is used in every store list. Tap selects it.
signal pressed(id: String)
const W := 188
var id := ""
var _thumb: TextureRect
var _selected := false

static func place_text(point: String) -> String: return point.replace("_", " ")

## `e` = {id, name, point, tris, maker_name, tag, tag_color, signed, source, pinned, have, hidden}; `tex` may be null.
func _init(e: Dictionary, tex: Texture2D, selected: bool) -> void:
	id = e.id
	custom_minimum_size = Vector2(W, 196)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var v := UIKit.vbox(4)
	add_child(v)
	_thumb = TextureRect.new()
	_thumb.custom_minimum_size = Vector2(W - 28, 100)
	_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_thumb.texture = tex
	v.add_child(_thumb)
	if tex == null:
		var l := UIKit.label(str(e.name).substr(0, 1).to_upper(), 44, BYTheme.MUTED)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_thumb.add_child(l)
	var n := UIKit.label(e.name, 20, BYTheme.TEXT)
	n.clip_text = true; n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(n)
	var by := UIKit.hbox(6)
	by.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if e.signed:
		var who := UIKit.label(e.maker_name, 15, BYTheme.MUTED)
		who.clip_text = true; who.custom_minimum_size.x = 80; who.size_flags_horizontal = Control.SIZE_EXPAND_FILL; who.mouse_filter = Control.MOUSE_FILTER_IGNORE
		by.add_child(who); by.add_child(tag_chip(e.tag, e.tag_color))
	else:
		var who2 := UIKit.label("Unsigned" if e.source != "builtin" else "Built in", 15, BYTheme.MUTED)
		who2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		by.add_child(who2)
	v.add_child(by)
	var m := UIKit.label("%s  ·  %s tris" % [place_text(e.point), str(e.tris) if e.tris > 0 else "?"], 15, BYTheme.MUTED)
	m.clip_text = true; m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(m)
	if e.get("pinned", false):
		var pin := UIKit.label("ON THE SHELF", 13, BYTheme.AMBER, "Caps")
		pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(pin)
	set_selected(selected)

func set_texture(tex: Texture2D) -> void:
	if _thumb != null and tex != null:
		_thumb.texture = tex
		for c in _thumb.get_children(): c.queue_free()

func set_selected(on: bool) -> void:
	_selected = on
	add_theme_stylebox_override("panel", BYTheme.box(Color("1e2126") if not on else Color("2a2620"), 3, 2 if on else 1, BYTheme.AMBER if on else BYTheme.EDGE, Vector4(14, 12, 14, 10)))

static func tag_chip(tag: String, color: Color) -> Label:
	var t := UIKit.label(tag, 14, Color(0.07, 0.08, 0.1), "Caps")
	t.add_theme_stylebox_override("normal", BYTheme.box(color, 3, 0, Color.TRANSPARENT, Vector4(6, 0, 6, 0)))
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed: pressed.emit(id)
