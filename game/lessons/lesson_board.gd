class_name LessonBoard
extends Node
## A table with a screen and a few labelled buttons, built from the game's own gadgets: pressing a button runs its action on the
## server. The Yard uses one to list the lessons; every lesson world uses one for restart, back to the Yard and next lesson.
## The screen is small, so its text must be short (a screen label is about 8 letters wide). The words in front of the buttons are
## Label3D nodes made by `labels()` in the map's build_decor (clients only).
const SPACING := 0.9
var entries: Array = []        ## [{"label": String, "act": Callable}] left to right as seen from the south
var _world: World
var _at := Vector3.ZERO
var _screen := 0
var _btn: Array[int] = []
var _was: Array[float] = []

## Server only. `at` stands on the floor; the table stands there, the screen behind it.
static func attach(world: World, at: Vector3, p_entries: Array, text: String) -> LessonBoard:
	var b := LessonBoard.new(); b.name = "LessonBoard"
	b.entries = p_entries; b._world = world; b._at = at
	world.add_child(b)
	b._build(text)
	return b

func _build(text: String) -> void:
	var w := _world
	var table := w.props.spawn("furniture_table_medium_long", MapUtil.prop_xf("furniture_table_medium_long", _at), 0, true)
	var scr := w.props.spawn("gadget_screen", MapUtil.prop_xf("gadget_screen", _at + Vector3(0, 0.75, -0.4)), 0, true)
	if table == null or scr == null: push_error("lesson board: could not spawn"); return
	_screen = scr.pid
	for i in entries.size():
		var x := (i - (entries.size() - 1) * 0.5) * SPACING
		var btn := w.props.spawn("gadget_button", MapUtil.prop_xf("gadget_button", _at + Vector3(x, 0.75, 0.15)), 0, true)
		if btn == null: continue
		_btn.append(btn.pid); _was.append(0.0)
		var g: Gadget = w.logic.gadgets.get(btn.pid)
		if g != null: g.cfg["duration"] = 0.3
	set_text(text)

func set_text(text: String) -> void:
	var g: Gadget = _world.logic.gadgets.get(_screen)
	if g != null: _world.logic.deliver(g, "Text", text, "string", 0)

func _physics_process(_dt: float) -> void:
	if not Net.is_server(): return
	for i in _btn.size():
		var g: Gadget = _world.logic.gadgets.get(_btn[i])
		if g == null: continue
		var v := float(g.outs.get("Out", 0.0))
		if v > 0.5 and _was[i] <= 0.5: (entries[i].act as Callable).call()
		_was[i] = v

## Client side: the words over the buttons, and a heading over the screen.
static func labels(parent: Node3D, at: Vector3, texts: Array, heading: String) -> void:
	if Net.is_dedicated(): return
	for i in texts.size():
		var l := Label3D.new()
		l.text = str(texts[i]); l.font_size = 40; l.pixel_size = 0.0042; l.modulate = Color(1.0, 0.97, 0.88)
		l.outline_size = 8; l.outline_modulate = Color(0.1, 0.07, 0.05); l.shaded = false; l.double_sided = false
		l.position = at + Vector3((i - (texts.size() - 1) * 0.5) * SPACING, 0.93, 0.66)
		parent.add_child(l)
	var h := Label3D.new()
	h.text = heading; h.font_size = 52; h.pixel_size = 0.0055; h.modulate = Color(1.0, 0.82, 0.38)
	h.outline_size = 8; h.outline_modulate = Color(0.1, 0.07, 0.05); h.shaded = false; h.double_sided = false
	h.position = at + Vector3(0, 2.0, -0.4)
	parent.add_child(h)

## The board of the Yard: starts one of the lessons.
static func start_lessons(world: World, at: Vector3) -> LessonBoard:
	var entries := []
	for l: Dictionary in Lessons.ALL:
		var map: String = l.map
		entries.append({"label": l.get("short", l.title), "act": func() -> void: LessonBoard._go(map)})
	return attach(world, at, entries, "Lessons")

static func _go(map: String) -> void:
	Game.services.system_message("Starting the lesson: %s" % UIKit.map_title(map))
	Game.switch_session.call_deferred(map, "sandbox")
