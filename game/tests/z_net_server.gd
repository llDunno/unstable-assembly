extends Node
## Server half of the real-client test. ./zt.sh net_s 26601 z_net_server --mode=barricade --rule-scale=0.1 &  then z_net_client with --connect
var failures := 0
func _check(ok: bool, msg: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", msg)
	if not ok: failures += 1
func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func(): print("[test] FAIL server timeout"); get_tree().quit(1))
	_run()
func _run() -> void:
	var mode: Node
	while true:
		await get_tree().create_timer(0.3).timeout
		mode = Game.world.mode if Game.world else null
		if mode != null and mode.pd.size() == 1: break
	var peer: int = mode.pd.keys()[0]
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 25000 and not (mode.pd[peer].role == "medic" and mode.world.items.count_of(Game.players[peer], "ammo:light") > 60 and mode.len_votes.has(peer)):
		await get_tree().create_timer(0.3).timeout
	_check(mode.pd[peer].role == "medic", "the client's role request arrived")
	_check(mode.world.items.count_of(Game.players[peer], "ammo:light") > 60, "the client bought ammo over the network")
	_check(mode.len_votes.get(peer, 0) == 5, "the client voted for 5 waves")
	_check(mode.eco.coins(peer) < 300, "the wallet was charged (%d)" % mode.eco.coins(peer))
	t0 = Time.get_ticks_msec()
	while Game.players.has(peer) and Time.get_ticks_msec() - t0 < 20000: await get_tree().create_timer(0.3).timeout
	_check(not Game.players.has(peer) and not mode.pd.has(peer), "the client left and was cleaned up")
	print("[test] ", "PASS" if failures == 0 else "FAIL", " net server")
	get_tree().quit(0 if failures == 0 else 1)
