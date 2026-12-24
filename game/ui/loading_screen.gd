class_name LoadingScreen
extends Control
## Connecting / loading overlay: a progress bar fed by Game.loading_progress (the chunks that really arrived), a tip, and when the
## world is ready the screen fades away over it instead of cutting. Building a world on the host freezes the frame, so there the bar
## only moves as an honest "working" sweep and says no percentage.
signal cancel
## Short tips; {action} is the key the player has bound (YardPrompts.keys). One at random per load, never the same twice in a row.
const TIPS := [
	"{spawn_menu} opens the spawn menu: props, tools and machines.",
	"Hold {reload} while you carry something to turn it. Shift snaps the turn.",
	"{undo} takes back your last build.",
	"Right-click with the Physgun freezes a prop where it is.",
	"Tab shows who is here, and lets you mute a player.",
	"{chat} opens the chat. Escape closes it.",
	"The Weld tool joins two props; the Rope tool ties them loosely.",
	"Esc opens the menu: settings, the outfit screen and leaving.",
	"A quick tap on {spawn_menu} keeps the menu open; holding it closes it when you let go.",
	"Press {scoreboard} to see the score; tap it once to keep it open.",
]
const FADE := 0.45
var _title: Label
var _status: Label
var _tip: Label
var _bar: ProgressBar
var _back: ColorRect
var _panel: PanelContainer
var _progress := -1.0
var _t := 0.0
var _last_tip := -1
var _fade: Tween

func _init() -> void:
	UIKit.full_rect(self)
	visible = false
	_back = ColorRect.new()
	_back.color = Color(BYTheme.BG, 0.94)
	UIKit.full_rect(_back)
	add_child(_back)
	_panel = UIKit.panel()
	_panel.custom_minimum_size = Vector2(640, 0)
	UIKit.centered(self, _panel)
	var v := UIKit.vbox(14)
	_panel.add_child(v)
	_title = UIKit.label("Loading", 44, BYTheme.TEXT)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bar = ProgressBar.new()
	_bar.custom_minimum_size.y = 34; _bar.max_value = 1.0; _bar.show_percentage = false
	_status = UIKit.muted("")
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip = UIKit.label("", 20, BYTheme.TEXT)
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip.custom_minimum_size.y = 56
	var c := UIKit.button("Cancel", "Danger", func(): cancel.emit())
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for n in [_title, _bar, _status, UIKit.caps("Tip", BYTheme.AMBER), _tip, c]: v.add_child(n)
	(v.get_child(3) as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Game.loading_progress.connect(func(f: float): _progress = f)

func begin(title: String, status: String) -> void:
	if _fade: _fade.kill()
	modulate.a = 1.0
	_title.text = title; _status.text = status; _progress = -1.0; _bar.value = 0.0
	_tip.text = YardPrompts.keys(next_tip())
	visible = true

## A tip other than the last one shown.
func next_tip() -> String:
	var i := randi() % TIPS.size()
	if i == _last_tip: i = (i + 1) % TIPS.size()
	_last_tip = i
	return TIPS[i]

func set_status(s: String) -> void: _status.text = s

## The world is ready: the loading screen fades away over it (shorter with reduced motion) and then goes.
func finish() -> void:
	if not visible or modulate.a < 0.99 and _fade != null and _fade.is_valid(): return
	if _fade: _fade.kill()
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", 0.0, FADE if not Motion.calm() else 0.15)
	_fade.tween_callback(func() -> void: visible = false; modulate.a = 1.0)

## True while the screen is fading out over the world (tests).
func fading() -> bool: return visible and modulate.a < 0.99

func _process(dt: float) -> void:
	Game.loading_up = visible
	if not visible: return
	_t += dt
	if _progress >= 0.0: _status.text = "Receiving the world... %d%%" % int(_progress * 100.0)
	var want := _progress if _progress >= 0.0 else 0.5 + 0.45 * sin(_t * 2.0)
	_bar.value = lerpf(_bar.value, want, 0.2) if not Motion.calm() or _progress < 0.0 else want
