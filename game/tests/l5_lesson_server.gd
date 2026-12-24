extends Node
## Server half of tests/l5_lesson_net.sh: a dedicated lesson world. When the first client is in, task 1 of lesson 1 is done
## (the crate frozen on the platform); the second client joins afterwards and must be told the state at once.
var _t := 0.0
var _done_at := -1.0
var _first_ready := -1.0
var _late_seen := false

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void: print("[l5net] server FAIL timeout"); get_tree().quit(1))

func _physics_process(dt: float) -> void:
	if Game.world == null or not Game.world.has_node("LessonGuide"): return
	var g: LessonGuide = Game.world.get_node("LessonGuide")
	_t += dt
	var ready_n := 0
	for p: PlayerInfo in Game.players.values(): if p.ready: ready_n += 1
	if _first_ready < 0.0 and ready_n >= 1: _first_ready = _t
	if _done_at < 0.0 and _first_ready > 0.0 and _t > _first_ready + 6.0:
		var crate := g.prop("crate")
		crate.global_position = Vector3(33.0, 18.7, 37.0); crate.linear_velocity = Vector3.ZERO
		Game.world.props.set_user_frozen(crate, true)
		_done_at = _t
		print("[l5net] server: task 1 done by moving the crate, done=", g.done)
	if _done_at > 0.0 and ready_n >= 2 and not _late_seen:
		_late_seen = true
		print("[l5net] server: second client in at t=%.1f, done=%s" % [_t, g.done])
	if _late_seen and _t > _done_at + 14.0:
		print("[l5net] server ", "PASS" if g.done == [true, false, false] else "FAIL", " done=", g.done)
		get_tree().quit(0 if g.done == [true, false, false] else 1)
