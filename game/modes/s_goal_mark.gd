class_name GoalMark
extends Control
## Wave 8 (slip). The goal of a race or a stage on the screen: the Goal mark (a diamond, amber: shape and colour) over the thing to reach,
## its name and the distance beneath, and at the edge of the screen pointing the way when it is behind you. Always on top of the world
## (a gate behind a ramp is still found), small when it is close, quiet when it is not wanted. The owner sets `target` and `word` every
## frame and `on`; the owner puts this in a CanvasLayer under the panels.
var target := Vector3.INF
var word := "Gate"
var on := false
var _f: Font

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_f = load("res://assets/fonts/Barlow-SemiBold.ttf")

func _process(_dt: float) -> void:
	visible = on and target.is_finite()
	if visible: queue_redraw()

## The lowest edge of what the screen holds at the top of the middle column (banner, clock, card, the big word of a start): a goal far above is kept under it, not behind it.
func _top_floor() -> float:
	var scr := GameScreen.current
	if scr == null: return 0.0
	var y := 0.0
	for n in ["banner", "score", "card", "announce"]:
		for c: Node in scr.slot(n).get_children():
			if c is Control and (c as Control).is_visible_in_tree(): y = maxf(y, (c as Control).get_global_rect().end.y)
	return y

## Where the mark of `tgt` stands on the screen, kept in the middle column; [spot, whether the goal really is there].
func spot(cam: Camera3D, tgt: Vector3) -> Array:
	var u := size.y / 1080.0
	var pos := size * 0.5
	var behind := cam.is_position_behind(tgt)
	if not behind: pos = cam.unproject_position(tgt)
	else: pos = Vector2(size.x - pos.x, size.y - 380.0 * u)   # behind: the same side, low
	var lo := Vector2(size.x * 0.235, maxf(150.0 * u, _top_floor() + 14.0 * u + 22.0 * u))     # the centre column: the side rails (standings, records, splits) are panels and would hide the mark
	var hi := size - Vector2(size.x * 0.235, 380.0 * u)   # and not over the speed readout at the foot of the middle
	lo.y = minf(lo.y, hi.y - 60.0 * u)   # a short window: never turn the band upside down
	var inside := not behind and Rect2(lo, hi - lo).has_point(pos)
	return [pos.clamp(lo, hi), inside]

func _draw() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or not target.is_finite(): return
	var u := size.y / 1080.0
	var dist := cam.global_position.distance_to(target)
	var behind := cam.is_position_behind(target)
	var sp := spot(cam, target)
	var pos: Vector2 = sp[0]
	var inside: bool = sp[1]
	var r := clampf(18.0 * u * (1.0 + 6.0 / maxf(dist, 6.0)), 11.0 * u, 22.0 * u)
	var a := 1.0 if dist > 12.0 else clampf((dist - 3.0) / 9.0, 0.25, 1.0)   # fades out on top of the gate
	Marks.draw(self, Marks.Kind.GOAL, pos, r)
	if not inside:   # off to a side: a small chevron on the edge side says which way to turn
		var d := (pos - size * 0.5).normalized() if not behind else Vector2(0, 1)
		var tip := pos + d * (r + 9.0 * u)
		var n := Vector2(-d.y, d.x)
		draw_colored_polygon(PackedVector2Array([tip, tip - d * 10.0 * u + n * 7.0 * u, tip - d * 10.0 * u - n * 7.0 * u]), Marks.color(Marks.Kind.GOAL))
	var txt := "%s  %d m" % [word, roundi(dist)]
	var fs := int(22.0 * u)
	var tw := _f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var p := pos + Vector2(-tw * 0.5, r + 26.0 * u)
	draw_string_outline(_f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(fs / 7, 3), Color(0, 0, 0, 0.75 * a))
	draw_string(_f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(Marks.color(Marks.Kind.GOAL), a))
