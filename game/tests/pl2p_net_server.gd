extends Node
## Wave 8, party: the night/day vote of Heist Night over a real network (tests/pl2p_net.sh): a dedicated server on Vault Row (the night), two clients that vote for the day,
## the server that switches the session to vault_row_day and a late joiner that comes in after the switch. Prints "[pl2p-s] ok / FAIL" lines.
var fails := 0

func _check(ok: bool, what: String) -> void:
	print("[pl2p-s] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

func _until(pred: Callable, timeout: float) -> bool:
	var t := Time.get_ticks_msec()
	while not pred.call() and Time.get_ticks_msec() - t < timeout * 1000.0: await get_tree().create_timer(0.05).timeout
	return pred.call()

func _spots() -> int: return Game.world.find_children("*", "SpotLight3D", true, false).size() if Game.world != null else -1

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 100))).timeout.connect(func(): print("[pl2p-s] FAIL timeout"); get_tree().quit(1))
	_check(await _until(func(): return Game.players.values().filter(func(p): return p.ready).size() >= 2, 40.0), "two players are in")
	var m := Game.world.mode as HeistMode
	_check(Game.map_id == "vault_row" and m.id == "heist", "the default map of Heist Night is the night (%s)" % Game.map_id)
	_check(str(Game.world.map.sky().look) == "night", "and it has the night look")
	m.end_round_now("")
	_check(m.phase == GameMode.Phase.END and m.vote_options.size() >= 2, "the round ends and the vote has %d options" % m.vote_options.size())
	var day_i := -1
	for i in m.vote_options.size(): if m.vote_options[i][0] == "vault_row_day" and m.vote_options[i][1] == "heist": day_i = i
	_check(day_i == 1 and str(m.vote_options[0][0]) == "vault_row", "the rematch (night) is option 0, the same mode by day is option %d: %s" % [day_i, m.vote_options.map(func(o): return o[2])])
	_check(await _until(func(): return m.votes.size() >= 2, 20.0), "both clients voted over the network (%s)" % [m.votes])
	_check(m.vote_counts()[day_i] == 2, "and both for the day (%s)" % [m.vote_counts()])
	m._finish_vote()   # the timer of the end screen calls this
	_check(await _until(func(): return Game.map_id == "vault_row_day" and Game.world != null and Game.world.map != null and Game.world.map.id == "vault_row_day" and Game.world.mode is HeistMode, 20.0), "the server is on vault_row_day with the Heist Night rules")
	print("[pl2p-s] switched to vault_row_day")
	_check(str(Game.world.map.sky().look) == "clear_day", "with the clear day look")
	_check(await _until(func(): return Game.players.values().any(func(p): return p.ready and p.name == "P3"), 40.0), "a late joiner came in on the day map")
	var m2 := Game.world.mode as HeistMode
	var late := m2.members().filter(func(p: PlayerInfo): return p.name == "P3")
	_check(not late.is_empty() and late[0].team in [1, 2] and Game.map_id == "vault_row_day", "and has a team")
	await get_tree().create_timer(2.0).timeout
	print("[pl2p-s] RESULT ", "PASS" if fails == 0 else "FAIL", " (", fails, " failed)")
	get_tree().quit(0 if fails == 0 else 1)
