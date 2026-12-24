extends Node
## Client half of tests/l5_lesson_net.sh. --role=early: sees the panel with nothing done, then task 1 ticked. --role=late: the
## very first panel message it gets already shows task 1 ticked. Both must have the lesson hotbar a few seconds after joining.
var _msgs: Array = []
var _t := 0.0

func _ready() -> void:
	Net.on_client(YardGuide.YARD, func(d: Array) -> void: _msgs.append(JSON.parse_string((d[0] as PackedByteArray).get_string_from_utf8())))
	get_tree().create_timer(40.0).timeout.connect(func() -> void: print("[l5net] client %s FAIL timeout" % _role()); get_tree().quit(1))

func _role() -> String: return str(Config.args.get("role", "early"))

func _physics_process(dt: float) -> void:
	_t += dt
	if _msgs.is_empty() or _t < (24.0 if _role() == "early" else 8.0): return
	var first: Dictionary = _msgs[0]; var last: Dictionary = _msgs[-1]
	var ok := false
	if _role() == "early": ok = first.done == [false, false, false] and last.done == [true, false, false]
	else: ok = first.done == [true, false, false]
	ok = ok and str(last.title) == "Lesson 1 of 3: Physics tools" and Game.hotbar[0] == "tool:physgun"
	print("[l5net] client %s %s: first %s last %s hotbar %s" % [_role(), "PASS" if ok else "FAIL", first.done, last.done, Game.hotbar.slice(0, 3)])
	get_tree().quit(0 if ok else 1)
