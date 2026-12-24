class_name TlHud
extends CanvasLayer
## Team V5, Time Loop Co-op, client: the loop clock, the room, the ghosts you have and the two keys. Every part sits in a slot of the
## screen (ui/screen.gd): the room and the clock under the banner, the room's hint as a card, the two vote buttons low right (the
## keys are named from the real bindings), the cleared message and the last seconds as the screen's own announcements. Reads
## TimeLoopMode.cs (the mode state); the keys are InputMap actions, the buttons can also be tapped when the pointer is free.
var mode: TimeLoopMode
var _root: Control
var _scr: GameScreen              ## a private one when there is no interface (a headless test)
var _adopted: Array[Control] = []
var _clock_box: PanelContainer
var _room_label: Label
var _bar: Bar
var _loop_label: Label
var _skip: Button
var _clear: Button
var _btn_box: VBoxContainer
var _shown_room := -1
var _shown_hint := ""
var _mark: Control                ## the exit of the room, drawn over the world (a goal mark and the distance), so the goal is found whichever way you face
var _f: Font
var _count := -1
var marks_2d: Array[String] = []   ## the targets this hud drew an edge arrow for in the last frame ("Exit", "Plate"): a target is marked once, in 3D (TlMarks) when it is on the screen, here when it is not (a test counts them per target)
var _was_solved := false

func _ready() -> void:
	layer = 9
	_root = Control.new(); UIKit.full_rect(_root); _root.mouse_filter = Control.MOUSE_FILTER_IGNORE; _root.theme = BYTheme.build(); add_child(_root)
	_f = load(BYTheme.FONT_BODY_BOLD)
	_mark = Control.new(); UIKit.full_rect(_mark); _mark.mouse_filter = Control.MOUSE_FILTER_IGNORE; _mark.draw.connect(_draw_exit); _root.add_child(_mark)
	_scr = GameScreen.current
	if _scr == null: _scr = GameScreen.new(); _root.add_child(_scr)
	_clock_box = UIKit.panel("Hud"); _clock_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := UIKit.vbox(5); v.mouse_filter = Control.MOUSE_FILTER_IGNORE; _clock_box.add_child(v)
	_room_label = UIKit.label("", 30, BYTheme.TEXT, "Display"); _room_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _room_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar = Bar.new(); _bar.custom_minimum_size = Vector2(440, 14); _bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_loop_label = UIKit.label("", 21, BYTheme.MUTED); _loop_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _loop_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for n in [_room_label, _bar, _loop_label]: v.add_child(n)
	_put("score", _clock_box)
	_btn_box = UIKit.vbox(6); _btn_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_skip = UIKit.button("", "", func(): mode.ask("skip")); _clear = UIKit.button("", "", func(): mode.ask("clear"))
	# as wide as the right rail (22 % of the screen, 300 px at 1600 wide) and no wider: at interface size 150 % a fixed 300 px button stood off the screen
	for b in [_skip, _clear]: b.custom_minimum_size = Vector2(120, 48); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _btn_box.add_child(b)
	_put("right_low", _btn_box)

func _put(slot_name: String, c: Control) -> void:
	_scr.adopt(slot_name, c); _adopted.append(c)

func _exit_tree() -> void:
	for c in _adopted: if is_instance_valid(c): c.queue_free()
	if _scr != null and is_instance_valid(_scr): _scr.card_clear("room"); _scr.card_clear("solved")

func clock() -> float:
	var s := mode.cs
	var t := float(s.get("lt", 0.0))
	if not bool(s.get("solved", false)): t += (Time.get_ticks_msec() / 1000.0 - mode.cs_at) / maxf(float(s.get("scale", 1.0)), 0.001)
	return clampf(t, 0.0, float(s.get("len", 30.0)))

func _process(_dt: float) -> void:
	var s := mode.cs
	var on := Game.me() != null and not s.is_empty() and int(Game.mode_state.get("phase", 0)) == GameMode.Phase.PLAY
	_clock_box.visible = on; _btn_box.visible = on; _mark.visible = on
	if not on: _scr.card_clear("room"); _scr.card_clear("solved"); _shown_room = -1; _shown_hint = ""; return
	_mark.queue_redraw()
	var r := TlRooms.room(int(s.room))
	var len_s := float(s.len)
	var t := clock()
	var left := len_s - t
	_room_label.text = "ROOM %d OF %d   %s" % [int(s.room) + 1, int(s.rooms), str(r.name).to_upper()]
	_bar.t = t / maxf(len_s, 0.001); _bar.low = left <= 5.0; _bar.queue_redraw()
	var ghosts := int(s.ghosts)
	_loop_label.text = "Loop %d    %d echo%s    par %d    %d s left" % [int(s.loop), ghosts, "" if ghosts == 1 else "es", int(s.par), ceili(left)]
	# the room's hint, as a card that stays while the room does
	# (the very first loop of the first room says what to do now; every later loop says what the echoes do)
	var hint := str(r.hint)
	if int(s.loop) == 1 and r.has("hint1"): hint = str(r.hint1) % KeyNames.action("loop_skip")
	if _shown_room != int(s.room) or _shown_hint != hint: _shown_room = int(s.room); _shown_hint = hint; _scr.card("room", "", [hint])
	# the two votes: the key as the player has it, a pressed one shows as the primary button
	var need := int(s.need)
	var mine := Game.me().id
	_skip.text = "Next loop now [%s]   %d/%d" % [KeyNames.action("loop_skip"), int(s.skip), need]   # the key in brackets: a bare ";" read as a typo
	_clear.text = "Restart room [%s]   %d/%d" % [KeyNames.action("loop_clear"), int(s.clear), need]
	_style(_skip, mine in s.get("my_skip", [])); _style(_clear, mine in s.get("my_clear", []))
	# cleared: a card; the last three seconds of a loop: the number, big, and a tick
	var solved := bool(s.get("solved", false))
	if solved and not _was_solved: _scr.card("solved", "ROOM CLEARED", [], Color(0.65, 1, 0.65))
	elif not solved and _was_solved: _scr.card_clear("solved")
	_was_solved = solved
	var n := ceili(left)
	if not solved and left < 3.0 and left > 0.0 and n != _count:
		_scr.say(str(n), BYTheme.RED, 1.0, 1, "tl_count"); Sfx.play("countdown")
	_count = n if left < 3.0 else -1

## A diamond over the middle of the exit when it is in front of you, at the edge of the screen when it is not, with the distance; gone when you stand in it or the room is cleared.
## In the very first loop (the hint names "the red plate") the plate gets a ring and "Plate" the same way until you stand on it: the plate is the first thing to find.
func _draw_exit() -> void:
	var s := mode.cs
	var cam := get_viewport().get_camera_3d()
	marks_2d.clear()
	if s.is_empty() or cam == null or bool(s.get("solved", false)): return
	var i := int(s.room)
	var box := TlRooms.exit_box(i)
	var here := TlRooms.local_of(i, cam.global_position)
	if not box.has_point(here) and _mark_at(cam, TlRooms.world_pos(i, box.get_center()) + Vector3(0, TlMarks.EXIT_UP, 0), Marks.Kind.GOAL, "Exit", BYTheme.AMBER): marks_2d.append("Exit")
	var r := TlRooms.room(i)
	if int(s.loop) == 1 and r.has("hint1"):
		var plate := TlRooms.plate_rect((r.controls as Dictionary).values()[0])
		if not plate.has_point(here) and _mark_at(cam, TlRooms.world_pos(i, plate.get_center()) + Vector3(0, TlMarks.PLATE_UP, 0), Marks.Kind.USABLE, "Plate", Marks.color(Marks.Kind.USABLE)): marks_2d.append("Plate")

## true when it drew the arrow (false: the target is on the screen, where the 3D mark is the one)
func _mark_at(cam: Camera3D, at: Vector3, kind: int, word: String, col: Color) -> bool:
	var sz := _mark.size
	var u := sz.y / 1080.0
	var pos := sz * 0.5
	# on the screen the 3D mark of TlMarks (the word, through walls, fixed size) is the one mark; this one is the edge arrow and the distance for what is off screen
	if not cam.is_position_behind(at) and Rect2(Vector2.ZERO, sz).has_point(cam.unproject_position(at)): return false
	if not cam.is_position_behind(at): pos = cam.unproject_position(at)
	else: pos = Vector2(sz.x - pos.x, sz.y - 120.0 * u)
	pos = pos.clamp(Vector2(60, 300 * u), sz - Vector2(60, 120))
	Marks.draw(_mark, kind, pos, 14.0 * u)
	var t := "%s  %d m" % [word, roundi(cam.global_position.distance_to(at))]
	var fs := int(24 * u)
	var p := pos + Vector2(-_f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5, 40 * u)
	_mark.draw_string_outline(_f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(fs / 8, 3), Color(0, 0, 0, 0.8))
	_mark.draw_string(_f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	return true

func _style(b: Button, pressed: bool) -> void:
	b.theme_type_variation = "Primary" if pressed else ""

## The loop clock: fills as the loop runs, with a tick for every sixth of it; amber, red in the last five seconds.
class Bar extends Control:
	var t := 0.0
	var low := false
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.14))
		draw_rect(Rect2(Vector2.ZERO, Vector2(size.x * clampf(t, 0.0, 1.0), size.y)), BYTheme.RED if low else BYTheme.AMBER)
		for i in 5: draw_rect(Rect2(size.x * float(i + 1) / 6.0 - 1.0, 0.0, 2.0, size.y), Color(0, 0, 0, 0.5))
