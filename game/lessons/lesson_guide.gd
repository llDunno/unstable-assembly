class_name LessonGuide
extends Node
## Server side of a lesson world: runs the map's task checks every physics tick, ticks the three tasks off, sends them to
## the panel (YardPrompts, message YardGuide.YARD with a title and a hint), gives everybody the lesson's hotbar and runs the
## lobby board (restart, back to the Yard, next lesson). Tasks are completed by doing: nothing here asks a question.
var map: LessonMap
var tags := {}
var done: Array[bool] = [false, false, false]
var scratch := {}               ## per-lesson memory for the checks (latches, last values)
var world: World
var _every := 0.0
var _push_t := 0.0
var _board: LessonBoard
var _kit_wait := {}
var _finished := false
var _retext := 0.0               ## > 0: the board says "Not yet" and goes back to the task count when it runs out

func _ready() -> void:
	set_physics_process(Net.is_server())
	world = get_parent() as World
	if not Net.is_server(): return
	var entries := [
		{"label": "Restart", "act": func() -> void: _go(map.id, "Starting this lesson again.")},
		{"label": "Yard", "act": func() -> void: _go("yard", "Back to the Yard.")},
		{"label": "Next", "act": _next}]
	_board = LessonBoard.attach(world, LessonMap.BOARD_AT, entries, "0/3")

func gadget(tag: String) -> Gadget: return world.logic.gadgets.get(tags.get(tag, 0))
func prop(tag: String) -> Prop: return world.props.get_prop(tags.get(tag, 0))
func finish(i: int) -> void: done[i] = true

func _physics_process(dt: float) -> void:
	_every += dt; _push_t += dt
	var before := done.duplicate()
	map.check(self)
	if _retext > 0.0:
		_retext -= dt
		if _retext <= 0.0 and not _finished: _board.set_text("%d/3" % done.count(true))
	if before != done:
		_board.set_text("%d/3" % done.count(true))
		if not _finished and done.count(true) < 3: Net.broadcast(EMsg.SFX, ["pickup", Vector3.ZERO])   # a task ticked off: a short chime; the last one has the fanfare below
	if before != done or _push_t >= 2.0: _push_t = 0.0; _push()   # every 2 s as well, so late joiners catch up
	if not _finished and not done.has(false): _complete()
	if _every >= 0.25: _every = 0.0; _kits(0.25)

func _complete() -> void:
	_finished = true
	Game.announce("Lesson complete: %s" % str(map.lesson().title), BYTheme.GREEN, 4.0)
	Net.broadcast(EMsg.SFX, ["round_win", Vector3.ZERO])
	_board.set_text("Done!")

func _next() -> void:
	if not _finished:
		_board.set_text("Not yet")
		_retext = 1.5
		return
	var nxt := Lessons.next_after(map.lesson_id())
	_go(str(nxt.map) if not nxt.is_empty() else "meadow", "On to the next one.")

func _go(target: String, note: String) -> void:
	Game.services.system_message(note)
	Game.switch_session.call_deferred(target, "sandbox")

func hint() -> String:
	var tips: Array = map.lesson().get("tips", [])
	for i in 3: if not done[i]: return str(tips[i])
	return "Lesson complete. The board in the lobby has Next, Restart and the Yard."

func _push() -> void:
	var l := map.lesson()
	var s := JSON.stringify({"title": "Lesson %d of %d: %s" % [Lessons.index_of(map.lesson_id()) + 1, Lessons.ALL.size(), l.get("title", "")], "goals": l.get("tasks", []), "done": done, "hint": hint()})
	Net.broadcast(YardGuide.YARD, [s.to_utf8_buffer()])

## Everybody gets the lesson's hotbar a moment after they spawn (the Sandbox gives its own on the first spawn).
func _kits(dt: float) -> void:
	for p: PlayerInfo in Game.players.values():
		if not p.ready or not p.alive or p.meta.get("lesson_kit", false): continue
		_kit_wait[p.id] = float(_kit_wait.get(p.id, 0.0)) + dt
		if float(_kit_wait[p.id]) >= 1.5:
			p.meta["lesson_kit"] = true
			Game.set_loadout(p, map.kit())
