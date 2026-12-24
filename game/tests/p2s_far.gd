extends Node
## Wave 8 (slip): the session-end line of Slipstream names the runner who got furthest (the stage reached), not the one with most gate events.
## A retries stage 1 five times (5 gate events, one stage); B goes on to stage 4 (three gates). Server side only, no clients, no pictures.
## ./gd run -- --host --map=surf_light --mode=slipstream --port=34486 --no-ui --no-save --test=res://tests/p2s_far.gd
const T := preload("res://tests/b_util.gd")

func _ready() -> void:
	get_tree().create_timer(40.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "p2s_far"))
	await get_tree().process_frame
	await get_tree().create_timer(0.5).timeout
	var m = Game.world.mode
	var a: PlayerInfo = Game.players[1]; a.name = "Ada"
	var b := PlayerInfo.new(); b.id = 50; b.name = "Bo"; b.ready = true; b.alive = true; Game.players[50] = b
	var g: int = m.course.stages.size()
	T.ok(m != null and g >= 4, "Slipstream on %s with %d stages, two runners" % [m.course.name, g])
	for i in 5:   # Ada: the first gate, then the whole map again, five times
		_gate(m, a, 0)
		m.call("_sv_event", 1, [SurfMsg.E_RESTART_MAP, 1, -1, a.position])
	for st in 3: _gate(m, b, st)
	T.ok(a.score == 5 and b.score == 3, "the score counts gate events: Ada %d, Bo %d (unchanged: it is the scoreboard)" % [a.score, b.score])
	m.time_up()
	var text := str(m.result.get("text", ""))
	T.ok(text.contains("Furthest: Bo, 3 gates"), "the session line names the runner who got furthest: '%s'" % text)
	T.finish(get_tree(), "p2s_far")

func _gate(m: RoundMode, p: PlayerInfo, stage: int) -> void:
	p.position = m.course.stages[stage].gate.p
	m.call("_sv_event", p.id, [SurfMsg.E_GATE, stage, -1, p.position])
