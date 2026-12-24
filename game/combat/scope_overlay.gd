class_name ScopeOverlay
extends Control
## The Longshot's scope: a black mask around a round view with a fine crosshair, drawn while aiming down the sights.
## `k` is the aiming blend (0..1); nothing is drawn below 0.55, where the gun model is still visible.
var k := 0.0:
	set(v):
		k = v
		visible = v > 0.55
		queue_redraw()

func _init() -> void:
	UIKit.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

func _draw() -> void:
	var vp := size
	var c := vp * 0.5
	var r := minf(vp.x, vp.y) * 0.44
	var a := clampf((k - 0.55) / 0.45, 0.0, 1.0)
	var far := maxf(vp.x, vp.y)
	draw_arc(c, r + far * 0.5, 0.0, TAU, 128, Color(0, 0, 0, a), far)
	draw_arc(c, r, 0.0, TAU, 128, Color(0, 0, 0, a), 3.0, true)
	var line := Color(0, 0, 0, 0.85 * a)
	draw_line(c - Vector2(r, 0), c - Vector2(14, 0), line, 2.0)
	draw_line(c + Vector2(14, 0), c + Vector2(r, 0), line, 2.0)
	draw_line(c - Vector2(0, r), c - Vector2(0, 14), line, 2.0)
	draw_line(c + Vector2(0, 14), c + Vector2(0, r), line, 2.0)
	draw_circle(c, 2.0, Color(1, 0.2, 0.15, a))
