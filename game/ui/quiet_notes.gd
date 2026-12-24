class_name QuietNotes
extends VBoxContainer
## Quiet notes in the world: the graphics level that was picked, safe graphics, "saved as ...". They stack in the lower left slot of
## the GameScreen, above the health bar, so they never sit over the mode banner at the top or the help in the middle; at most MAX at
## once, each fades after a while.
const MAX := 3
var _box: VBoxContainer = self

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	alignment = BoxContainer.ALIGNMENT_END
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

## `key` names a kind of note that says one thing at a time: a new note of the kind takes the place of the one on screen (the graphics level that was
## picked, then, 30 s later, "went down to Medium": one line, not two that contradict each other).
func add(text: String, seconds := 9.0, key := "") -> void:
	if text == "": return
	for c in _box.get_children(): if c.name == text.md5_text(): return
	if key != "":
		for c in _box.get_children(): if str(c.get_meta("key", "")) == key: _box.remove_child(c); c.queue_free()
	while _box.get_child_count() >= MAX: var o := _box.get_child(0); _box.remove_child(o); o.queue_free()
	var p := UIKit.panel("Hud")
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UIKit.label(text, 19, BYTheme.MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var scr := _screen()
	l.custom_minimum_size.x = minf(330.0, maxf(120.0, scr.size.x * GameScreen.RAIL - 28.0)) if scr != null else 330.0   # stays inside the left rail
	p.add_child(l)
	p.name = text.md5_text()
	p.set_meta("key", key)
	p.modulate.a = 0.0
	_box.add_child(p)
	var gs := _screen()
	if gs != null and not gs.level_changed.is_connected(_fit_level): gs.level_changed.connect(_fit_level)
	_fit_level()
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.3)
	tw.tween_interval(seconds)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)

## The screen this column sits in (the one of the interface), or the current one.
func _screen() -> GameScreen:
	var n: Node = get_parent()
	while n != null and not n is GameScreen: n = n.get_parent()
	return n as GameScreen if n != null else GameScreen.current

## A short window (interface size 150 %, the checklist and notes up) gives way: from level 1 only the newest note stays, from level 3 none, so the
## hotbar row keeps its place. A note that fades is not lost: it is only not drawn while the window is short.
func _fit_level(_l := 0) -> void:
	var gs := _screen()
	var lv := gs.level if gs != null else 0
	var kids := _box.get_children().filter(func(c: Node) -> bool: return not c.is_queued_for_deletion())
	for i in kids.size(): (kids[i] as Control).visible = lv < 1 or (lv < 3 and i == kids.size() - 1)

## Texts now on screen (tests).
func texts() -> Array:
	var out := []
	for c in _box.get_children(): if not c.is_queued_for_deletion(): out.append((c.get_child(0) as Label).text)
	return out
