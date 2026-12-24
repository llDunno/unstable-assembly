class_name OthersMenu
extends Control
## "Play with others": the way in to joining a friend and hosting for friends, and the mode front row (the showcase modes of
## ModeRules.FRONT, each with its one-line rule). Every other mode is one step further, in "Host a game".
## It looks tighter, step by step, on a short screen (150 percent interface size), so that Back and the last line are always on it.
signal join
signal host
signal host_mode(mode_id: String)   ## one of the showcase modes was picked: the host screen opens with it chosen
signal back

## height of Join and Host, height of a mode button, space between the rows, whether the two quiet lines show
const TIERS := [[60, 44, 12, true], [48, 38, 8, true], [42, 32, 5, false], [38, 28, 3, false]]
var tier := 0
var _fitted_for := 0.0
var _panel: PanelContainer
var _v: VBoxContainer
var _big: Array[Button] = []
var _modes: Array[Button] = []
var _quiet: Array[Label] = []

func _init() -> void:
	UIKit.full_rect(self)
	visible = false
	var p := UIKit.panel()
	p.custom_minimum_size = Vector2(560, 0)
	UIKit.centered(self, p)
	_panel = p
	var v := UIKit.vbox(12)
	_v = v
	p.add_child(v)
	v.add_child(UIKit.heading("Play with others"))
	var intro := UIKit.muted("Join a friend with the code or address they give you, or host a game and give them yours.", 19)
	intro.custom_minimum_size.x = 510   # an autowrap label measures its height at its own width: without this the content counted as 3000 px tall
	_quiet.append(intro)
	v.add_child(intro)
	var j := UIKit.button("Join a friend", "Primary", func(): join.emit())
	var h := UIKit.button("Host a game", "", func(): host.emit())
	_big.append(j); _big.append(h)
	v.add_child(j); v.add_child(h)
	v.add_child(UIKit.caps("Host one of these"))
	for id: String in ModeRules.FRONT:
		var b := UIKit.button(UIKit.mode_title(id), "", func(): host_mode.emit(id))
		b.tooltip_text = ModeRules.line(id)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_modes.append(b)
		v.add_child(b)
	var more := UIKit.muted("More modes are in Host a game.", 17)
	more.custom_minimum_size.x = 510
	_quiet.append(more)
	v.add_child(more)
	v.add_child(UIKit.button("Back", "Ghost", func(): back.emit()))
	_apply_tier(0)
	resized.connect(_fit_height)

## A hidden screen gets its new size only when it is shown, so the look is also checked while it is on screen.
func _process(_dt: float) -> void:
	if visible and not is_equal_approx(size.y, _fitted_for): _fit_height()

func _fit_height() -> void:
	if size.y < 100.0: return
	_fitted_for = size.y
	tier = UIKit.fit_tiers(_v, size.y - 2.0 * _panel_margin() - 16.0, TIERS.size(), _apply_tier)

## What the panel adds around its content (its own frame), so that the panel and not only the rows fit.
func _panel_margin() -> float:
	return maxf((_panel.get_combined_minimum_size().y - _v.get_combined_minimum_size().y) * 0.5, 0.0)

func _apply_tier(t: int) -> void:
	var s: Array = TIERS[t]
	for b in _big: b.custom_minimum_size.y = float(s[0])
	for b in _modes: b.custom_minimum_size.y = float(s[1])
	_v.add_theme_constant_override("separation", int(s[2]))
	for l in _quiet: l.visible = bool(s[3])
