extends Node
## Team P2 tool: the outlines of a quick spawn series (SpawnAnswer). Each arriving prop takes the oldest outline that fits it (the others keep waiting for their own props),
## a refusal about a spawn crosses the oldest one only, and a refusal about another tool crosses none.
##   ./gd run -- --host --map=meadow --port=P --no-save --no-ui --test=res://tests/pl2_spawn_answer.gd
var w: World
var fails := 0

func check(name: String, ok: bool, detail := "") -> void:
	if ok: print("[pl2s] ok   ", name, "  ", detail)
	else: fails += 1; print("[pl2s] FAIL ", name, "  ", detail)

func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func() -> void: print("[pl2s] FAIL timeout"); get_tree().quit(2))
	_run.call_deferred()

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _waiting() -> int:
	var n := 0
	for o: SpawnAnswer in SpawnAnswer._live: if is_instance_valid(o) and not o.is_queued_for_deletion() and o._gone < 0.0: n += 1
	return n

func _crossed() -> int:
	var n := 0
	for o: SpawnAnswer in SpawnAnswer._live: if is_instance_valid(o) and o._gone >= 0.0: n += 1
	return n

func _run() -> void:
	while Game.world == null or Game.me() == null or not Game.me().ready or Game.world.players == null or Game.world.players.local == null: await get_tree().process_frame
	w = Game.world
	await _wait(2.0)
	var at := w.players.local.global_position + Vector3(0, 0.6, -3.0)
	var xf := Transform3D(Basis(), at)
	# a series of three outlines at one place: each prop that arrives takes one, in order
	for i in 3: SpawnAnswer.start(w, "proto_box_a", xf, false)
	await get_tree().process_frame
	check("three outlines waiting", _waiting() == 3, str(_waiting()))
	for k in 3:
		w.props.request_spawn("proto_box_a", at + Vector3(0.3 * k, 0, 0), 0.0, true)
		await _wait(0.3)
		check("after prop %d: %d outlines still wait" % [k + 1, 2 - k], _waiting() == 2 - k, str(_waiting()))
	# another tool's refusal does not cross an outline; a spawn refusal does, the oldest only
	for i in 2: SpawnAnswer.start(w, "proto_box_a", xf, false)
	await get_tree().process_frame
	w.ping.local_notice("That prop is gone")
	w.ping.local_notice("Someone else is holding that")
	await get_tree().process_frame
	check("a refusal of another tool crosses none", _crossed() == 0, str(_crossed()))
	w.ping.local_notice("Too far away to place that")
	await get_tree().process_frame
	check("a spawn refusal crosses the oldest only", _crossed() == 1 and _waiting() == 1, "crossed %d waiting %d" % [_crossed(), _waiting()])
	await _wait(0.6)
	check("the crossed outline is gone, the other waits", SpawnAnswer._live.size() == 1 and _waiting() == 1, str(SpawnAnswer._live.size()))
	await _wait(1.6)
	check("an outline nobody answers fades by itself", SpawnAnswer._live.is_empty(), str(SpawnAnswer._live.size()))
	print("[pl2s] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(0 if fails == 0 else 1)
