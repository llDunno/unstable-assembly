class_name ClipOverlay
extends Control
## OWNER H. What is drawn over a clip: caption (top or bottom), watermark with the project name (bottom right, 40 %),
## and the kill feed. The same node is used by the renderer and by the editor preview, sized by the output height.
var _caption: Label
var _mark: Label
var _feed: VBoxContainer
var _h := 720.0
var _lines: Dictionary = {}

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = BYTheme.build()
	_caption = Label.new(); _caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mark = Label.new(); _mark.modulate = Color(1, 1, 1, 0.4)
	_feed = VBoxContainer.new(); _feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for n in [_caption, _mark, _feed]: add_child(n)

## size: output size in pixels (the layout is computed for it, then scaled by the viewport).
func configure(spec: Dictionary, size_: Vector2) -> void:
	_h = size_.y
	var scale_ := size_.y / 720.0 if size_.x >= size_.y else size_.x / 720.0
	var cap_size := roundi(34.0 * scale_)
	_caption.text = str(spec.get("caption", ""))
	_caption.visible = _caption.text != ""
	_caption.add_theme_font_size_override("font_size", cap_size)
	_caption.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9)); _caption.add_theme_constant_override("outline_size", roundi(8.0 * scale_))
	_caption.custom_minimum_size = Vector2(size_.x * 0.86, cap_size * 2.6); _caption.size = _caption.custom_minimum_size
	_caption.position = Vector2(size_.x * 0.07, size_.y * 0.05 if spec.get("caption_pos", "bottom") == "top" else size_.y * 0.95 - _caption.size.y)
	_mark.visible = bool(spec.get("watermark", true))
	_mark.text = BYTheme.game_name().to_upper()
	var ms := roundi(26.0 * scale_)
	_mark.add_theme_font_size_override("font_size", ms)
	_mark.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6)); _mark.add_theme_constant_override("outline_size", roundi(5.0 * scale_))
	_mark.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_mark.grow_horizontal = Control.GROW_DIRECTION_BEGIN; _mark.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_mark.position = Vector2(size_.x - 28.0 * scale_ - _mark.get_minimum_size().x, size_.y - 24.0 * scale_ - ms * 1.4)
	_feed.visible = bool(spec.get("killfeed", true))
	_feed.position = Vector2(size_.x - 28.0 * scale_ - 420.0 * scale_, 24.0 * scale_)
	_feed.custom_minimum_size = Vector2(420.0 * scale_, 0)
	_feed.set_meta("fs", roundi(24.0 * scale_))

## Shows the deaths of the last 4 clip seconds.
func update_feed(stage: ReplayStage, t: float) -> void:
	if not _feed.visible: return
	var want := []
	for k: Array in stage.kills:
		if t - float(k[0]) >= 0.0 and t - float(k[0]) < 4.0: want.append(k)
	var sig := str(want)
	if sig == str(_lines.get("sig", "")): return
	_lines["sig"] = sig
	for c in _feed.get_children(): c.queue_free()
	for k: Array in want:
		var l := Label.new(); l.text = k[1]; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.add_theme_font_size_override("font_size", int(_feed.get_meta("fs", 24)))
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9)); l.add_theme_constant_override("outline_size", 6)
		_feed.add_child(l)
