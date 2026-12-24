class_name Toasts
extends VBoxContainer
## Stack of small messages that fade out. Call toast(text, seconds, color).
const MAX := 5
var _show := 0   ## how many of the newest toasts may show (0 = all): a short window shows one

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 8)

func toast(text: String, seconds := 5.0, color := BYTheme.YELLOW) -> void:
	for c in get_children(): if c.name == text.md5_text(): return   # the same hint is shown only once at a time
	while get_child_count() >= MAX: get_child(0).queue_free(); remove_child(get_child(0))
	var p := UIKit.panel("Hud")
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UIKit.label(text, 22, color)
	p.add_child(l)
	var scr := GameScreen.current   # the left rail is 22 % of the screen: long text wraps inside it
	if scr != null:
		var w := ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 4.0
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = minf(w, maxf(120.0, scr.size.x * GameScreen.RAIL - 28.0))
	p.name = text.md5_text()
	p.modulate.a = 0.0
	add_child(p)
	_apply_limit()
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.14)
	tw.tween_interval(seconds)
	tw.tween_property(p, "modulate:a", 0.0, 0.5)
	tw.tween_callback(p.queue_free)

## A short window (the screen gave way, see GameScreen.level) shows only the newest toast; the others come back with room.
func limit(n: int) -> void:
	_show = n
	_apply_limit()

func _apply_limit() -> void:
	var cs := get_children()
	for i in cs.size(): (cs[i] as Control).visible = _show <= 0 or i >= cs.size() - _show

## The Toasts of the screen's toast slot: where messages that used to have layers of their own (script and upload results, share messages) now
## go. Null when there is no screen yet, or while a menu hides the HUD (the pause menu, settings, a dialog): the caller then draws the message itself.
static func in_slot() -> Toasts:
	var scr := GameScreen.current
	if scr == null or not scr.is_inside_tree(): return null
	var h := scr.get_parent() as Hud
	if h != null and h.dim: return null
	for c in scr.slot("toast").get_children():
		if c is Toasts: return c
	return null
