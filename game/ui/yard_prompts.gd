class_name YardPrompts
extends PanelContainer
## The three one-sentence goals of the Yard (maps/yard_guide.gd sends them), ticked off as they are done by doing.
## Hidden everywhere else. Sits in the left slot of the GameScreen, below the toast stack. A goal is a diamond (the mark of a goal):
## hollow while it is open, filled and green when done, so the tick is a shape and not only a colour.
signal goal_done(text: String)
var _lines: VBoxContainer
var _done: Array = [false, false, false]
var _hint: Label
var _title: Label
var _seen := false   ## the first state of a visit is taken as it is: a job already done (a shed blown open in a kept world) is no news, so no "Done" toast

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	theme_type_variation = "Hud"
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var v := UIKit.vbox(4)
	add_child(v)
	_title = UIKit.caps("Try these in the Yard", BYTheme.AMBER)
	v.add_child(_title)
	_lines = UIKit.vbox(2)
	v.add_child(_lines)
	_hint = UIKit.muted("", 17)
	v.add_child(_hint)
	Net.on_client(YardGuide.YARD, _on_state)
	Game.session_ended.connect(func(_r): visible = false; _done = [false, false, false]; _seen = false)
	Game.session_started.connect(func(): visible = false; _seen = false)

## Width a line may take: the left rail of the GameScreen.
func _width() -> float:
	var s := GameScreen.current
	return clampf(s.size.x * GameScreen.RAIL - 28.0, 130.0, 400.0) if s != null else 400.0

## "{use}" or "{thrust}" in a text becomes the key this player has bound to that action (lessons/lessons.gd writes its tips that way);
## LMB, RMB and MMB follow the pointer bindings the same way. All of it is ui/key_names.gd.
static func keys(text: String) -> String:
	return KeyNames.apply(text)

func _on_state(d: Array) -> void:
	var v: Variant = JSON.parse_string((d[0] as PackedByteArray).get_string_from_utf8())
	if not v is Dictionary: return
	_title.text = str(v.get("title", "Try these in the Yard")).to_upper()
	var goals: Array = v.get("goals", [])
	var done: Array = v.get("done", [])
	for i in goals.size():
		if _seen and i < done.size() and bool(done[i]) and not bool(_done[i]) and visible: goal_done.emit(str(goals[i]))
	_done = done.duplicate(); _seen = true
	for c in _lines.get_children(): c.queue_free()
	var w := _width()
	for i in goals.size():
		var ok: bool = i < done.size() and bool(done[i])
		var row := UIKit.hbox(8)
		row.add_child(Marks.icon(Marks.Kind.GOAL, 20, ok, true))
		var l := UIKit.label(keys(str(goals[i])), 20, BYTheme.GREEN if ok else BYTheme.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size.x = w - 30.0
		row.add_child(l)
		_lines.add_child(row)
	var n := done.count(true)
	var hint := keys(str(v.get("hint", "")))
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _hint.custom_minimum_size.x = w
	_hint.text = hint if hint != "" else ("Nicely done. Open the spawn menu ({spawn_menu}) and build your own machine." if n == goals.size() else "%d of %d  -  look for the signs" % [n, goals.size()])
	_hint.text = keys(_hint.text)
	visible = true
