class_name AmmoView
extends PanelContainer
## The ammo in the bottom right corner: the magazine large, the reserve small behind it. Things that are used up (grenades, bandages) show one number.
## Low is told by the danger mark as well as by the colour; a thin bar runs under the numbers while the gun reloads. Nothing to count (tools, blocks,
## a mode with endless ammo): no panel. What is counted comes from ItemHandler.stock() of the item in hand.
const LOW := 0.25              ## share of the magazine that counts as low
var forced := {}               ## tests: shown in place of the item in hand
var _now := UIKit.label("", 44, BYTheme.TEXT, "Display")
var _rest := UIKit.label("", 24, BYTheme.MUTED, "Display")
var _mark := Marks.icon(Marks.Kind.DANGER, 22)
var _reload := -1.0
var _shown := -1               ## the number on screen
var _pop := 0.0

func _init() -> void:
	theme_type_variation = "Hud"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_END
	var row := UIKit.hbox(8); row.mouse_filter = Control.MOUSE_FILTER_IGNORE; row.alignment = BoxContainer.ALIGNMENT_END
	_mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_now.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; _now.custom_minimum_size.x = 48.0   # 9 and 10 take the same room: the panel does not twitch
	_rest.size_flags_vertical = Control.SIZE_SHRINK_END
	for c: Control in [_mark, _now, _rest]: c.mouse_filter = Control.MOUSE_FILTER_IGNORE; row.add_child(c)
	add_child(row)
	visible = false

## `s`: {now, reserve (-1 = none), full (-1 = unknown), reload (0 to 1, -1 = not reloading)}; empty = nothing to count.
func put(s: Dictionary, dt: float) -> void:
	if not forced.is_empty(): s = forced
	visible = not s.is_empty() and int(s.now) >= 0
	if not visible: _shown = -1; _reload = -1.0; return
	var n := int(s.now); var rest := int(s.get("reserve", -1)); var full := int(s.get("full", -1))
	if n != _shown:
		if _shown >= 0 and n < _shown and not Motion.calm(): _pop = 1.0
		_shown = n
		_now.text = str(n)
	_rest.text = "/ %d" % rest if rest >= 0 else ""
	_rest.visible = rest >= 0
	var low := n == 0 or (full > 0 and rest >= 0 and n <= ceili(full * LOW))
	_mark.visible = low
	_now.add_theme_color_override("font_color", BYTheme.RED if n == 0 else (BYTheme.AMBER if low else BYTheme.TEXT))
	_rest.add_theme_color_override("font_color", BYTheme.RED if rest == 0 else BYTheme.MUTED)
	_pop = maxf(0.0, _pop - dt * 8.0)
	_now.pivot_offset = _now.size * 0.5; _now.scale = Vector2.ONE * (1.0 + 0.1 * _pop)
	var r := float(s.get("reload", -1.0))
	if r != _reload: _reload = r; queue_redraw()

func _draw() -> void:
	if _reload < 0.0: return
	draw_rect(Rect2(4.0, size.y - 5.0, size.x - 8.0, 3.0), Color(1, 1, 1, 0.15))
	draw_rect(Rect2(4.0, size.y - 5.0, (size.x - 8.0) * clampf(_reload, 0.0, 1.0), 3.0), BYTheme.AMBER)
