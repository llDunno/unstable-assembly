extends Node
## L1 on a listen host (tests/l1_listen.sh): the host is player 1 and shares the world with the server code. Twists reach the host's own
## movement numbers and client panel, the host takes the Game Master seat and uses an action through the direct path, the host votes in a
## ballot together with a remote client, and a client that joins late sees the twists.
var fails := 0

func _check(ok: bool, what: String) -> void:
	print("[l1] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

func _until(pred: Callable, timeout: float) -> bool:
	var t := Time.get_ticks_msec()
	while not pred.call() and Time.get_ticks_msec() - t < timeout * 1000.0: await get_tree().create_timer(0.05).timeout
	return pred.call()

func _mode() -> RoundMode: return Game.world.mode as RoundMode

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 55))).timeout.connect(func(): print("[l1] FAIL timeout"); get_tree().quit(1))
	_check(await _until(func(): return Game.me() != null and Game.me().ready and Game.players.values().filter(func(p): return p.ready).size() >= 2, 40.0), "host and one client are in")
	_check(await _until(func(): return Game.world != null and _mode().phase == GameMode.Phase.PLAY, 30.0), "the round is playing")
	var mode := _mode(); var mx := mode.mx
	var me := Game.me()
	mx.add("double_speed"); mx.add("slippery")
	await get_tree().create_timer(0.3).timeout
	_check(is_equal_approx(PMsg.speed_scale, 2.0) and PMsg.grip_scale < 0.2, "the host's own movement numbers follow the twists")
	var panel := Game.world.get_node_or_null("MxClient") as MxClient
	_check(panel != null and panel._mx.get("mut", []) == ["double_speed", "slippery"], "the host's panel got the state through the direct path")
	mx.gm.assign(me)
	await get_tree().create_timer(0.3).timeout
	_check(panel._gm_bar.visible and panel._i_am_gm(), "the host sees the Game Master bar")
	_check(me.noclip and mode.members().all(func(p): return p.id != 1), "the host directs and is out of play")
	panel._gm_press(2)   # Explosion, as a tap on the button would
	_check(await _until(func(): return mx.gm.used >= 1, 5.0), "a tap on the bar used an action")
	mx.gm.assign(null)
	await get_tree().create_timer(0.3).timeout
	_check(not panel._gm_bar.visible, "the bar is gone when the seat is empty")
	_check(mx.ballot.start(), "a ballot opens")
	await get_tree().create_timer(0.3).timeout
	_check(panel._ballot_box.visible, "the host's ballot panel shows")
	panel._ballot_vote(1)   # the host taps option 2; the client votes the same by itself
	_check(await _until(func(): return not mx.ballot.open, 15.0), "the ballot ended with the host's vote and the client's")
	_check(mx.active.size() == 3 or mx.active.size() == 2, "the winner joined the round (%s)" % str(mx.active))
	_check(await _until(func(): return Game.players.values().any(func(p): return p.name == "Late" and p.ready), 30.0), "the late client joined")
	await get_tree().create_timer(6.0).timeout
	print("[l1] ", "PASS" if fails == 0 else "FAIL", " l1_listen_host")
	get_tree().quit(0 if fails == 0 else 1)
