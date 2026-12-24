class_name RoundResult
extends RefCounted
## What the local player gets to see when a round ends for them, next to the win or lose sound: a chip "You win" / "You lose" in the
## score slot (a diamond or a triangle as well as green or red). The end panel names the winning side, which says nothing to the
## player who was on the other one, and cards and the big message give way while it is up. Gone with the next phase or session (RoundMode._exit_tree).
static var _chip: Control
static var _watcher: Callable   ## kept (not one-shot): votes and ticks push more END states, only another phase takes the chip down

static func show_chip(win: bool) -> void:
	clear()
	var scr := GameScreen.current
	if scr == null: return
	var col := BYTheme.GREEN if win else BYTheme.RED
	var p := UIKit.panel("Hud"); p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := UIKit.hbox(10); h.mouse_filter = Control.MOUSE_FILTER_IGNORE; p.add_child(h)
	h.add_child(Marks.icon(Marks.Kind.GOAL if win else Marks.Kind.DANGER, 30))
	h.add_child(UIKit.label("You win" if win else "You lose", 34, GameScreen.legible(col), "Display"))
	scr.adopt("score", p)
	Motion.open(p, true)
	_chip = p
	_watcher = func(s: Dictionary) -> void: if int(s.get("phase", 0)) != GameMode.Phase.END: clear()
	Game.mode_state_changed.connect(_watcher)

static func clear() -> void:
	if _watcher.is_valid() and Game.mode_state_changed.is_connected(_watcher): Game.mode_state_changed.disconnect(_watcher)
	_watcher = Callable()
	if _chip != null and is_instance_valid(_chip):
		if _chip.get_parent() != null: _chip.get_parent().remove_child(_chip)
		_chip.queue_free()
	_chip = null

## True while a chip is up (tests).
static func shown() -> String:
	if _chip == null or not is_instance_valid(_chip): return ""
	return ((_chip.get_child(0) as HBoxContainer).get_child(1) as Label).text
