class_name RecIcon
extends Control
## OWNER H. Small camera icon for the scoreboard: shown while the server allows recording and this client is recording.
func _init() -> void:
	custom_minimum_size = Vector2(30, 22); size = Vector2(30, 22)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 4)
	tooltip_text = "This server allows recording clips (F9)"

func _process(_dt: float) -> void:
	var on := ReplayHub.recording_allowed()
	if on != visible: visible = on
	if on: queue_redraw()

func _draw() -> void:
	var c := BYTheme.MUTED
	draw_rect(Rect2(1, 5, 20, 14), c, false, 2.0)
	draw_colored_polygon(PackedVector2Array([Vector2(21, 10), Vector2(29, 5), Vector2(29, 19), Vector2(21, 14)]), c)
	draw_circle(Vector2(8, 12), 3.0, Color(BYTheme.RED, 0.55 + 0.45 * sin(Time.get_ticks_msec() / 400.0)))
