extends Node
## Review fix: the countdown card said "Solo practice" after friends had joined. The words follow who is there during the whole countdown.
##   APPDATA=<fresh folder> ./gd run -- --host --map=arena --mode=brawl --port=34438 --no-ui --no-save --test=res://tests/pl1i_warmup.gd
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[pl1i_warmup] ", "ok   " if ok else "FAIL ", what)

func _until(cond: Callable, seconds: float) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func(): print("[pl1i_warmup] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	while Game.world == null or Game.me() == null or not Game.me().ready: await get_tree().process_frame
	var mode := Game.world.mode as RoundMode
	check(await _until(func(): return mode._counting, 20.0), "the countdown starts with one player")
	check(mode.objective == "Solo practice", "alone: '%s'" % mode.objective)
	for i in maxi(2, mode.min_players()):
		var p := PlayerInfo.new()
		p.id = 3001 + i; p.name = ["Ada", "Bolt", "Cleo", "Dax"][i % 4]; p.uid = "pl1ibot%d" % i; p.alias = "pl1ialias%d" % i; p.ping = 30
		Game.players[p.id] = p; Game._enter(p)
	check(await _until(func(): return mode.objective == "Get ready", 5.0), "after the others joined during the countdown: '%s'" % mode.objective)
	check(str(mode.state().get("objective", "")) == "Get ready", "and the state that goes to the screens says it too")
	print("[pl1i_warmup] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(0 if fails == 0 else 1)
