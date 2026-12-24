class_name ToastLayer
extends CanvasLayer
## Small messages at the top of the screen (upload results, wire errors, script errors).
var _box: VBoxContainer

func _init() -> void:
	layer = 61

func _ready() -> void:
	_box = VBoxContainer.new()
	_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_box.position = Vector2(-300, 70); _box.custom_minimum_size = Vector2(600, 0)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)

func show_text(text: String, is_error: bool) -> void:
	var slot := Toasts.in_slot()   # the toast slot of the screen; this layer is the fallback when there is no screen or a menu hides it
	if slot != null:
		slot.toast(text, 4.0 if is_error else 2.5, BYTheme.RED if is_error else BYTheme.GREEN)
		return
	var l := Label.new()
	l.text = text; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", Color(1, 0.55, 0.5) if is_error else Color(0.7, 1, 0.75))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9)); l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(l)
	while _box.get_child_count() > 4: _box.get_child(0).queue_free(); _box.remove_child(_box.get_child(0))
	var tw := create_tween()
	tw.tween_interval(4.0 if is_error else 2.5)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)
