class_name Motion
extends RefCounted
## Interface motion in one place: panels open and close with a short fade (and a small rise for a panel that is not the whole
## screen), buttons give when pressed, numbers ease toward their value. Everything that moves asks Comfort.reduced_motion():
## then there is no rise, no growing and no easing, only a quick fade (a fade is not motion).
const OPEN := 0.14      ## seconds a panel takes to appear (the range for a panel transition is 60 to 200 ms)
const CLOSE := 0.10
const PRESS := 0.05
const RISE := 10.0      ## pixels a small panel rises when it opens

static var force := false   ## tests: run the transitions even without a window (a headless run has nothing to see, so panels there change at once)

static func calm() -> bool: return Comfort.reduced_motion()

static func _instant() -> bool: return DisplayServer.get_name() == "headless" and not force

## Shows `c` with a fade-in. `rise`: a panel that does not fill the screen also slides up a little (not with reduced motion).
static func open(c: Control, rise := false) -> void:
	if c == null: return
	if not c.is_inside_tree() or _instant():
		c.visible = true; c.modulate.a = 1.0
		return
	_stop(c)
	c.visible = true
	c.modulate.a = 0.0
	var tw := c.create_tween()
	c.set_meta("motion", tw)
	tw.set_parallel(true)
	tw.tween_property(c, "modulate:a", 1.0, OPEN if not calm() else 0.08)
	if rise and not calm() and not (c.get_parent() is Container):
		var y := c.position.y
		c.position.y = y + RISE
		tw.tween_property(c, "position:y", y, OPEN).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

## Hides `c` after a short fade. A second `open` before it ends wins.
static func close(c: Control) -> void:
	if c == null or not c.visible: return
	if not c.is_inside_tree() or _instant(): c.visible = false; return
	_stop(c)
	var tw := c.create_tween()
	c.set_meta("motion", tw)
	tw.tween_property(c, "modulate:a", 0.0, CLOSE if not calm() else 0.06)
	tw.tween_callback(func() -> void: c.visible = false; c.modulate.a = 1.0)

## open or close by a flag; the one call ui_root uses for its panels.
static func set_open(c: Control, on: bool, rise := false) -> void:
	if on and not c.visible: open(c, rise)
	elif not on and c.visible: close(c)
	elif on: _stop(c); c.modulate.a = 1.0   # already up (or fading out): back to fully shown

## Panels that other code shows with `visible = true` get the fade-in too.
static func watch(c: Control, rise := false) -> void:
	c.visibility_changed.connect(func() -> void:
		if c.visible and c.is_inside_tree() and not c.has_meta("motion_busy"):
			c.set_meta("motion_busy", true)
			open(c, rise)
			c.remove_meta("motion_busy"))

static func _stop(c: Control) -> void:
	var old: Variant = c.get_meta("motion") if c.has_meta("motion") else null
	if old is Tween and (old as Tween).is_valid(): (old as Tween).kill()

## A button that gives a little when pressed: it shrinks for 50 ms and springs back. Not with reduced motion (the style change stays).
static func press_feel(b: BaseButton) -> void:
	b.resized.connect(func() -> void: b.pivot_offset = b.size / 2.0)
	b.button_down.connect(func() -> void:
		if calm(): return
		b.pivot_offset = b.size / 2.0
		_stop(b)
		var tw := b.create_tween(); b.set_meta("motion", tw)
		tw.tween_property(b, "scale", Vector2(0.96, 0.96), PRESS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT))
	b.button_up.connect(func() -> void:
		if calm(): b.scale = Vector2.ONE; return
		_stop(b)
		var tw := b.create_tween(); b.set_meta("motion", tw)
		tw.tween_property(b, "scale", Vector2.ONE, 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))

## One step of an eased number: moves `shown` toward `target` so that it covers about 90 % of the gap in `t90` seconds whatever the
## frame rate. With reduced motion it jumps.
static func ease_to(shown: float, target: float, dt: float, t90 := 0.25) -> float:
	if calm() or t90 <= 0.0: return target
	var k := 1.0 - pow(0.1, dt / t90)
	var v := lerpf(shown, target, k)
	return target if absf(v - target) < 0.02 else v
