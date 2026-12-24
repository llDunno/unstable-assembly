extends Node
## The Yard's lessons board: its second button starts lesson 2, and the Yard still works as before. ./gd run -- --no-ui --host --no-save --port=31423 --map=yard --test=res://tests/l5_yard.gd
var ok := true

func _ready() -> void:
	get_tree().create_timer(30.0).timeout.connect(func() -> void: print("[l5y] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	while Game.world == null or not Game.world.has_node("LessonBoard") or not Game.world.has_node("YardGuide"): await get_tree().create_timer(0.2).timeout
	await get_tree().create_timer(1.0).timeout
	var board: LessonBoard = Game.world.get_node("LessonBoard")
	_check(board.entries.size() == 3 and board.entries[1].label == "Wiring", "the Yard has a board with one button per lesson")
	var buttons := Game.world.logic.gadgets.values().filter(func(g: Gadget) -> bool: return g.kind == "button" and g.pid in board._btn)
	_check(buttons.size() == 3, "three button gadgets stand on the board")
	var by_pid := {}
	for g: Gadget in buttons: by_pid[g.pid] = g
	Game.world.logic.press(by_pid[board._btn[1]], 0.3)
	var t := 0.0
	while Game.map_id != "lesson_wiring" and t < 6.0: await get_tree().create_timer(0.1).timeout; t += 0.1
	_check(Game.map_id == "lesson_wiring", "pressing button 2 starts the wiring lesson")
	await get_tree().create_timer(1.0).timeout
	var g := Game.world.get_node("LessonGuide") as LessonGuide
	_check(g != null and g.done == [false, false, false], "the lesson world is fresh")
	g._go("yard", "test")
	t = 0.0
	while (Game.map_id != "yard" or Game.world == null or not Game.world.has_node("YardGuide")) and t < 6.0: await get_tree().create_timer(0.1).timeout; t += 0.1
	_check(Game.map_id == "yard" and Game.world.has_node("LessonBoard"), "the board's Yard button comes back to the Yard, board and all")
	print("[l5y] ", "PASS" if ok else "FAIL"); get_tree().quit(0 if ok else 1)

func _check(c: bool, n: String) -> void:
	print("[l5y] ", "ok   " if c else "FAIL ", n); ok = ok and c
