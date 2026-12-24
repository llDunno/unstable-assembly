extends Node
## L1 regression: the Game Master seat in a team mode (Fort Wars). Giving the seat away must hand the player a team again, and a
## player who leaves does not leave a stale vote on the rule ballot (tests/l1_team.sh).
var fails := 0

func _check(ok: bool, what: String) -> void:
	print("[l1] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

func _until(pred: Callable, timeout: float) -> bool:
	var t := Time.get_ticks_msec()
	while not pred.call() and Time.get_ticks_msec() - t < timeout * 1000.0: await get_tree().create_timer(0.05).timeout
	return pred.call()

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 50))).timeout.connect(func(): print("[l1] FAIL timeout"); get_tree().quit(1))
	_check(await _until(func(): return Game.players.values().filter(func(p): return p.ready).size() >= 2 and Game.world != null, 40.0), "two players are in")
	await get_tree().create_timer(1.0).timeout
	var mode := Game.world.mode as RoundMode
	var mx := mode.mx
	var boss: PlayerInfo
	for p: PlayerInfo in Game.players.values(): if p.name == "Boss": boss = p
	_check(boss != null and boss.team in [1, 2], "Boss starts on a team (%d)" % boss.team)
	mx.gm.assign(boss)
	_check(boss.team == 0, "the Game Master is on no team")
	mx.gm.assign(null)
	_check(boss.team in [1, 2], "after the seat is taken away Boss is on a team again (%d)" % boss.team)
	mx.ballot.votes[777] = 0
	var ghost := PlayerInfo.new(); ghost.id = 777; ghost.name = "Ghost"
	mode.on_player_leave(ghost)
	_check(not mx.ballot.votes.has(777), "a player who leaves takes the ballot vote with them")
	print("[l1] ", "PASS" if fails == 0 else "FAIL", " l1_team_server")
	get_tree().quit(0 if fails == 0 else 1)
