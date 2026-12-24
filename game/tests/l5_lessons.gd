extends Node
## The three lessons end to end on a listen host: each task is done the way a player would do it (by moving props, welding,
## wiring gadgets, uploading chip code), the guide must tick exactly that task and nothing else, send the panel state, and the
## board's Next button must lead to the next lesson. ./gd run -- --no-ui --host --no-save --port=31420 --map=lesson_physics --test=res://tests/l5_lessons.gd
const LessonChip := preload("res://lessons/lesson_chip.gd")
var ok := true
var _msgs: Array = []
var _g: LessonGuide

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func() -> void: print("[l5] FAIL timeout"); get_tree().quit(1))
	Net.on_client(YardGuide.YARD, func(d: Array) -> void: _msgs.append(JSON.parse_string((d[0] as PackedByteArray).get_string_from_utf8())))
	_run.call_deferred()

func _run() -> void:
	for l: Dictionary in Lessons.ALL:   # tips name only things that exist, and no hard-coded pointer or key
		for t: String in l.tips:
			_check(not t.contains("Save") and not t.to_lower().contains("mouse button") and not t.to_lower().contains("click"), "tip has no Save button or hard-coded click: %s" % t.left(40))
		_check(str(l.get("short", "")).length() > 0 and str(l.short).length() <= 8, "%s has a short board label" % l.id)
	_check(not YardPrompts.keys("{primary} {secondary} {wheel_up} {use}").contains("{"), "tip tokens all expand")
	await _lesson("lesson_physics")
	await _physics()
	await _next("lesson_wiring")
	await _wiring()
	await _next("lesson_chip")
	await _chip()
	_check(_g._finished, "lesson 3 is complete")
	var last: Dictionary = _msgs[-1]
	_check(last.done == [true, true, true] and str(last.title).begins_with("Lesson 3 of 3") and str(last.hint).begins_with("Lesson complete"), "the last panel message: %s" % last.title)
	_g._next()
	await _wait(0.3)
	_check(Game.map_id == "meadow" or Game.map_id == "lesson_chip", "next after the last lesson leaves for the Meadow (map now %s)" % Game.map_id)
	print("[l5] ", "PASS" if ok else "FAIL"); get_tree().quit(0 if ok else 1)

func _lesson(map: String) -> void:
	var t := 0.0
	while t < 8.0 and (Game.world == null or Game.map_id != map or not Game.world.has_node("LessonGuide")):
		await _wait(0.1); t += 0.1
	_g = Game.world.get_node("LessonGuide") as LessonGuide
	_msgs.clear()
	await _wait(0.4)
	_check(_g != null and _g.done == [false, false, false], "%s starts with nothing done" % map)

func _next(map: String) -> void:
	_check(_g._finished, "%s: all three tasks done" % _g.map.id)
	_g._next()
	await _lesson(map)
	_check(Game.map_id == map, "the board's Next button leads to %s" % map)

func _physics() -> void:
	var w := Game.world
	var crate := _g.prop("crate")
	crate.global_position = Vector3(33.0, 18.7, 37.0); crate.linear_velocity = Vector3.ZERO
	await _wait(0.6)
	_check(not _g.done[0], "task 1: a crate on the platform that is not frozen does not count")
	w.props.set_user_frozen(crate, true)
	await _wait(0.3)
	_check(_g.done == [true, false, false], "task 1: crate on the platform and frozen")
	var pallet := _g.prop("pallet")
	w.constraints.add("weld", pallet.pid, _g.tags.bar_a, {}, 1)
	await _wait(0.3)
	_check(not _g.done[1], "task 2: one barrel welded is not enough")
	w.constraints.add("weld", pallet.pid, _g.tags.bar_b, {}, 1)
	await _wait(0.3)
	_check(_g.done == [true, true, false], "task 2: both barrels welded")
	var cart := _g.prop("cart")
	for pid: int in w.constraints.connected_props(cart.pid):   # carry the whole welded cart over the line
		var o := w.props.get_prop(pid); o.global_position += Vector3(19.5, 0.3, 0.0); o.linear_velocity = Vector3.ZERO
	await _wait(0.4)
	_check(not _g.done[2], "task 3: the cart over the line without a thruster does not count")
	_check(w.constraints.add("thruster", cart.pid, 0, {"pos": Vector3.ZERO, "dir": Vector3.UP, "power": 1.0}, 1) != 0, "a thruster can be fitted to the cart")
	await _wait(0.4)
	_check(_g.done == [true, true, true], "task 3: thruster on the cart, cart over the line")
	var m: Dictionary = _msgs[-1]
	_check(m.done == [true, true, true] and str(m.title) == "Lesson 1 of 3: Physics tools" and m.goals.size() == 3, "the panel message carries the title, three goals and the ticks")
	await _wait(0.2)
	_check(Game.hotbar[0] == "tool:physgun" and Game.hotbar[2] == "tool:thruster", "the lesson hotbar is given: %s" % [Game.hotbar.slice(0, 4)])

func _wiring() -> void:
	var w := Game.world; var lm := w.logic
	lm.press(_g.gadget("button"), 1.0)
	await _wait(0.5)
	_check(not _g.done[0], "task 1: pressing an unwired button does nothing")
	_check(lm.add_wire(_g.tags.button, "Out", _g.tags.lamp, "On") == "", "button -> lamp wire")
	lm.press(_g.gadget("button"), 1.0)
	await _wait(0.4)
	_check(_g.done == [true, false, false], "task 1: wired and pressed, the lamp lit")
	var door := _g.gadget("door")
	_check(lm.add_wire(_g.tags.toggle, "Out", _g.tags.door, "Open") == "", "toggle -> door wire")
	await _wait(0.3)
	_check(not _g.done[1], "task 2: a wired but untouched switch does not open the door")
	lm.set_out(_g.gadget("toggle"), "Out", 1.0)
	await _wait(0.4)
	_check(_g.done == [true, true, false] and float(door.ins.Open) > 0.5, "task 2: the door is open")
	_check(lm.add_wire(_g.tags.timer, "Out", _g.tags.screen, "Value") == "", "timer Out -> screen Value wire")
	await _wait(2.6)
	_check(not _g.done[2], "task 3: the timer's Out pulses never reach 2 on the screen")
	_check(lm.add_wire(_g.tags.timer, "Count", _g.tags.screen, "Value") == "", "timer Count -> screen Value replaces the first wire")
	await _wait(2.6)
	_check(_g.done == [true, true, true], "task 3: timer Count wired to the screen, the screen reached 2")

func _chip() -> void:
	var w := Game.world; var lm := w.logic
	var add0 := _g.gadget("b0_add"); var add1 := _g.gadget("b1_add"); var add2 := _g.gadget("b2_add")
	for i in 3:
		lm.press(add0, 0.2); await _wait(0.5)
		_check(i == 2 or not _g.done[0], "task 1: press %d is not enough yet" % (i + 1))
	_check(_g.done == [true, false, false], "task 1: three presses, the chip counted to 3")
	lm.press(add1, 0.2); await _wait(0.5)
	_check(not _g.done[1], "task 2: the untouched chip adds one per press")
	var step := LessonChip.CODE_STEP.replace("state.n + 1", "state.n + 2")
	_check(lm.upload_code(_g.gadget("b1_chip"), step) == "", "the edited chip compiles")
	await _wait(0.3)
	lm.press(add1, 0.2); await _wait(0.6)
	_check(_g.done == [true, true, false], "task 2: after the edit one press adds 2")
	var alarm := LessonChip.CODE_ALARM.replace("    outputs.Text = \"Count: \" .. state.n\n", "    outputs.Text = \"Count: \" .. state.n\n    if state.n >= 5 then outputs.Alarm = 1 end\n")
	_check(lm.upload_code(_g.gadget("b2_chip"), alarm) == "", "the chip with the alarm line compiles")
	await _wait(0.3)
	for i in 4:
		lm.press(add2, 0.2); await _wait(0.5)
	_check(not _g.done[2], "task 3: four presses, the alarm is still off")
	lm.press(add2, 0.2); await _wait(0.6)
	_check(_g.done == [true, true, true], "task 3: the fifth press lights the alarm lamp")

func _check(c: bool, n: String) -> void:
	print("[l5] ", "ok   " if c else "FAIL ", n); ok = ok and c
func _wait(s: float) -> void: await get_tree().create_timer(s).timeout
