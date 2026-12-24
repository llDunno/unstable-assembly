class_name ModeUi
extends RefCounted
## OWNER m2 (polish wave 1, the modes' panels). What the mode HUDs share when they sit in the slots of the screen (ui/screen.gd)
## instead of anchoring themselves: a panel in a slot that goes away with its mode, labels in the house style, one line of key
## hints built from the real bindings, and the cues every timed round gives (the last ten seconds).

## The GameScreen of the interface, null when nothing is drawn (a headless test with --no-ui): panels are then built but not shown.
static func screen() -> GameScreen: return GameScreen.current

## A Hud panel with a column inside, placed in `slot_name`. The panel is freed when `owner` leaves the tree (a mode lives as long as
## its round), so nothing stays on the screen of the next mode. Returns the column; the panel is its parent.
static func box(owner: Node, slot_name: String, sep := 2) -> VBoxContainer:
	var p := UIKit.panel("Hud"); p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := UIKit.vbox(sep); v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var scr := GameScreen.current
	if scr != null:
		scr.adopt(slot_name, p)
		p.size_flags_horizontal = Control.SIZE_SHRINK_END if slot_name.begins_with("right") else Control.SIZE_SHRINK_BEGIN if slot_name in ["left", "left_low", "toast"] else Control.SIZE_SHRINK_CENTER
	owner.tree_exiting.connect(func() -> void: if is_instance_valid(p): p.queue_free())
	return v

## Puts a Control a mode already built into a slot (it is freed with `owner`). False when there is no screen: the caller keeps it where it was.
static func place(owner: Node, slot_name: String, c: Control) -> bool:
	var scr := GameScreen.current
	if scr == null: return false
	scr.adopt(slot_name, c)
	owner.tree_exiting.connect(func() -> void: if is_instance_valid(c): c.queue_free())
	return true

## A label that never takes the mouse. `size` 20 is body text, 34 and up is display type.
static func label(parent: Control, text := "", size := 20, color := BYTheme.TEXT, variation := "") -> Label:
	var l := UIKit.label(text, size, color, variation)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

## `text` for the player's own keys: "{surf_restart}" becomes the key bound to that action ("R", or what it was rebound to).
static func keys(text: String) -> String: return KeyNames.apply(text)

## "R stage   P practice": pairs of [action, what it does] written with the keys the player really has. A pair with an empty action
## is plain text.
static func hint_line(pairs: Array) -> String:
	var out: PackedStringArray = []
	for p: Array in pairs: out.append("%s %s" % [KeyNames.action(str(p[0])), p[1]] if str(p[0]) != "" else str(p[1]))
	return "    ".join(out)

## Hides a panel (and keeps the layout calm) when there is nothing to say.
static func show(c: Control, on: bool) -> void:
	if c != null and c.visible != on: c.visible = on

## The panel around a column made by box().
static func panel_of(column: Control) -> Control: return column.get_parent()

## A short line for something that just happened (a lap, a split, a refusal): the warning slot, marked as a goal reached or a
## thing to know. Same key, same line: a new lap replaces the old lap line instead of stacking up.
static func note(key: String, text: String, col := BYTheme.AMBER, seconds := 3.5, kind := Marks.Kind.GOAL) -> void:
	var scr := GameScreen.current
	if scr != null: scr.warn(key, text, seconds, col, kind)

static func note_clear(key: String) -> void:
	var scr := GameScreen.current
	if scr != null: scr.warn_clear(key)

## A card for a step of the mode (the rule of this phase), one per key.
static func card(key: String, head: String, lines: Array = [], col := BYTheme.AMBER, seconds := 0.0) -> void:
	var scr := GameScreen.current
	if scr != null: scr.card(key, head, lines, col, seconds)

static func card_clear(key: String) -> void:
	var scr := GameScreen.current
	if scr != null: scr.card_clear(key)
