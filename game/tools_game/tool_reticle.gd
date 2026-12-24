class_name ToolReticle
extends CanvasLayer
## OWNER B. A thin ring around the crosshair that tells what a click with the tool in hand would do (tinted by outcome,
## absent when there is nothing there) and pulses outward when you click. Drawn above the HUD, never takes the mouse.
const RADIUS := 17.0
var _canvas := Control.new()
var _outcome := -1
var _tool_color := Color.WHITE
var _fade := 0.0
var _pulses: Array = []   ## [color, age, strength]
var _cool := 0.0          ## 0 ready .. 1 just used: the punt of the gravity gun is a gap in the ring that closes again (a shape, not a colour)
var _cool_drawn := 0.0

func _init() -> void:
	layer = 12
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.draw.connect(_draw_ring)
	add_child(_canvas)

func set_hover(outcome: int, tool_color: Color) -> void:
	_outcome = outcome; _tool_color = tool_color

func set_cooldown(k: float) -> void: _cool = k

func pulse(color: Color, strength := 1.0) -> void:
	_pulses.append([color, 0.0, strength])
	if _pulses.size() > 3: _pulses.pop_front()

func _process(dt: float) -> void:
	var show := _outcome == ToolFeedback.Outcome.HIT or _outcome == ToolFeedback.Outcome.WAIT or _outcome == ToolFeedback.Outcome.DENIED or _outcome == ToolFeedback.Outcome.FAR
	_fade = move_toward(_fade, 1.0 if show else 0.0, dt * 9.0)
	for p: Array in _pulses: p[1] += dt
	_pulses = _pulses.filter(func(p: Array) -> bool: return p[1] < 0.22)
	if _fade > 0.0 or not _pulses.is_empty() or _canvas.visible or _cool != _cool_drawn: _canvas.queue_redraw()
	_cool_drawn = _cool
	_canvas.visible = _fade > 0.0 or not _pulses.is_empty() or _cool > 0.0

func _arc(c: Vector2, r: float, color: Color, width: float, start: float, count: int, gap_every := 0) -> void:
	for i in count:
		if gap_every > 0 and i % gap_every == 0: continue
		var a0 := start + TAU * float(i) / count
		_canvas.draw_arc(c, r, a0, a0 + TAU / count * 0.62, 6, color, width, true)

func _draw_ring() -> void:
	var c := _canvas.size * 0.5
	if _fade > 0.0:
		var col: Color = ToolFeedback.COLORS.get(_outcome, Color.WHITE)
		if _outcome == ToolFeedback.Outcome.HIT: col = _tool_color.lerp(Color.WHITE, 0.5)
		col.a = 0.55 * _fade
		var dark := Color(0.0, 0.03, 0.08, 0.5 * _fade)
		match _outcome:
			ToolFeedback.Outcome.DENIED:
				_arc(c, RADIUS, dark, 3.5, PI * 0.25, 4); _arc(c, RADIUS, col, 2.0, PI * 0.25, 4)
			ToolFeedback.Outcome.FAR:
				_arc(c, RADIUS + 2.0, dark, 3.5, 0.0, 12); _arc(c, RADIUS + 2.0, col, 1.5, 0.0, 12)
			_:
				_arc(c, RADIUS, dark, 3.5, -PI * 0.5, 4); _arc(c, RADIUS, col, 2.0, -PI * 0.5, 4)
	if _cool > 0.0:   # the cooldown: a ring that is open by the share still to wait, and closes while the gun gets ready again
		var r := RADIUS - 3.5
		_canvas.draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - _cool), 24, Color(0.0, 0.03, 0.08, 0.6), 5.0, true)
		_canvas.draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - _cool), 24, Color(1.0, 0.85, 0.5, 0.95), 3.0, true)
	for p: Array in _pulses:
		var k: float = p[1] / 0.22
		var color: Color = p[0]
		color.a = (1.0 - k) * 0.8 * float(p[2])
		_canvas.draw_arc(c, RADIUS + 20.0 * (1.0 - pow(1.0 - k, 2.0)) * float(p[2]), 0.0, TAU, 28, color, 2.0, true)
