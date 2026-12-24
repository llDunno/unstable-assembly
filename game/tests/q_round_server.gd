extends Node
## Q 0.5: measures, at normal speed, how long a round takes to start (two players in) and how long it is from the end of a
## round until the next one is playing, map load included. Untouched vote = rematch.
## ./gd run -- --server --port=26050 --no-save --mode=brawl --map=arena --test=res://tests/q_round_server.gd   (+ two idle clients)
var _fails := 0

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _until(pred: Callable, timeout: float) -> bool:
	var t := Time.get_ticks_msec()
	while not pred.call() and Time.get_ticks_msec() - t < timeout * 1000.0: await get_tree().create_timer(0.05).timeout
	return pred.call()

func _mode() -> RoundMode: return Game.world.mode as RoundMode

func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func(): print("[test] FAIL timeout"); get_tree().quit(1))
	_check(await _until(func(): return Game.players.values().filter(func(p): return p.ready).size() >= 2, 40.0), "two players are in")
	var t_in := Time.get_ticks_msec()
	_check(await _until(func(): return _mode().phase == GameMode.Phase.PLAY, 30.0), "the first round starts")
	var warm := (Time.get_ticks_msec() - t_in) / 1000.0
	print("[q] both in -> playing: %.1f s" % warm)
	_check(warm < 9.0, "warm-up with players already in is short (%.1f s, was 15)" % warm)
	await get_tree().create_timer(1.0).timeout
	var s0 := Game.session_number(); var map0 := Game.map_id; var mode0 := Game.mode_id
	var t0 := Time.get_ticks_msec()
	_mode().end_round_now("measure")
	var vote: Dictionary = _mode().state().get("vote", {})
	_check(not vote.is_empty() and str(vote.options[0][2]).begins_with("Rematch") and vote.options[0][1] == mode0 and vote.options[0][0] == map0, "the vote lists the Rematch first (%s)" % str(vote.options[0]))
	_check(vote.counts[0] == 2, "everybody is pre-selected for it (%s)" % str(vote.counts))
	_check(await _until(func(): return Game.session_number() == s0 + 1 and Game.world != null and _mode().phase == GameMode.Phase.PLAY, 45.0), "the next round is playing")
	var gap := (Time.get_ticks_msec() - t0) / 1000.0
	print("[q] round end -> playing again: %.1f s" % gap)
	_check(gap <= 25.0, "round end to playing again took %.1f s (limit 25)" % gap)
	_check(Game.map_id == map0 and Game.mode_id == mode0, "an untouched vote restarts the same mode on the same map")
	print("[test] ", "PASS" if _fails == 0 else "FAIL", " q_round")
	get_tree().quit(1 if _fails else 0)
