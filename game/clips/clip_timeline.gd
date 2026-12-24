class_name ClipTimeline
extends Control
## OWNER H. Timeline of the clip editor: the whole recording as a bar, trim handles (3 to 30 s), the slow-motion
## section, highlight markers, camera keyframes and the playhead. Drag a handle to trim, click or drag elsewhere to scrub.
signal scrubbed(t: float)
signal trimmed(t_in: float, t_out: float)
const H := 78.0
const PAD := 18.0
var t0 := 0.0
var t1 := 1.0
var t_in := 0.0
var t_out := 1.0
var head := 0.0
var slow: Dictionary = {"on": false, "t0": 0.0, "t1": 0.0}
var marks: Array = []        ## [[t, label]]
var keys: Array = []         ## [t] clip times of free camera keyframes
var _drag := ""
var _hover := ""

func _init() -> void:
	custom_minimum_size = Vector2(0, H)
	mouse_filter = Control.MOUSE_FILTER_STOP

func _x(t: float) -> float: return PAD + (size.x - 2.0 * PAD) * clampf((t - t0) / maxf(t1 - t0, 0.001), 0.0, 1.0)
func _t(x: float) -> float: return t0 + clampf((x - PAD) / maxf(size.x - 2.0 * PAD, 1.0), 0.0, 1.0) * (t1 - t0)

func _draw() -> void:
	var y0 := 22.0; var h := 30.0
	var bar := Rect2(PAD, y0, size.x - 2.0 * PAD, h)
	draw_rect(bar, BYTheme.PANEL_LIGHT)
	var sel := Rect2(_x(t_in), y0, _x(t_out) - _x(t_in), h)
	draw_rect(sel, Color(BYTheme.AMBER, 0.28))
	draw_rect(Rect2(sel.position, Vector2(sel.size.x, 2)), BYTheme.AMBER)
	draw_rect(Rect2(sel.position + Vector2(0, h - 2), Vector2(sel.size.x, 2)), BYTheme.AMBER)
	if bool(slow.on):
		var s := Rect2(_x(float(slow.t0)), y0 + 6.0, _x(float(slow.t1)) - _x(float(slow.t0)), h - 12.0)
		draw_rect(s, Color(0.35, 0.65, 1.0, 0.65))
		draw_string(ThemeDB.fallback_font, s.position + Vector2(6, h - 15), "slow", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.05, 0.1, 0.2))
	for m: Array in marks:
		var x := _x(float(m[0]))
		draw_colored_polygon(PackedVector2Array([Vector2(x - 6, y0 - 4), Vector2(x + 6, y0 - 4), Vector2(x, y0 + 6)]), BYTheme.GOOD)
	for k in keys:
		var x := _x(float(k))
		draw_colored_polygon(PackedVector2Array([Vector2(x, y0 + h + 4), Vector2(x + 6, y0 + h + 10), Vector2(x, y0 + h + 16), Vector2(x - 6, y0 + h + 10)]), Color(0.9, 0.5, 0.9))
	for edge in [["in", t_in], ["out", t_out]]:
		var x := _x(float(edge[1]))
		var col := BYTheme.AMBER if _hover != edge[0] and _drag != edge[0] else Color.WHITE
		draw_rect(Rect2(x - 4, y0 - 6, 8, h + 12), col)
	var hx := _x(head)
	draw_line(Vector2(hx, 8), Vector2(hx, y0 + h + 6), BYTheme.TEXT, 2.0)
	draw_circle(Vector2(hx, 8), 5.0, BYTheme.TEXT)
	var f := ThemeDB.fallback_font
	draw_string(f, Vector2(PAD, H - 4), "%.1f s" % (t_in - t0), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, BYTheme.MUTED)
	draw_string(f, Vector2(size.x - PAD - 80, H - 4), "%.1f s" % (t1 - t0), HORIZONTAL_ALIGNMENT_RIGHT, 80, 15, BYTheme.MUTED)
	draw_string(f, Vector2(size.x * 0.5 - 60, H - 4), "kept %.1f s" % (t_out - t_in), HORIZONTAL_ALIGNMENT_CENTER, 120, 15, BYTheme.AMBER)

func _handle_at(x: float) -> String:
	if absf(x - _x(t_in)) < 9.0: return "in"
	if absf(x - _x(t_out)) < 9.0: return "out"
	return ""

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		if _drag == "": 
			var h := _handle_at(e.position.x)
			if h != _hover: _hover = h; queue_redraw()
		else: _move(e.position.x)
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_drag = _handle_at(e.position.x)
			if _drag == "": _drag = "head"
			_move(e.position.x)
		else: _drag = ""; queue_redraw()

func _move(x: float) -> void:
	var t := _t(x)
	match _drag:
		"in":
			t_in = clampf(t, maxf(t0, t_out - ReplayMsg.MAX_CLIP), t_out - ReplayMsg.MIN_CLIP)
			trimmed.emit(t_in, t_out)
		"out":
			t_out = clampf(t, t_in + ReplayMsg.MIN_CLIP, minf(t1, t_in + ReplayMsg.MAX_CLIP))
			trimmed.emit(t_in, t_out)
		"head":
			head = clampf(t, t_in, t_out); scrubbed.emit(head)
	queue_redraw()
