extends Node
## A Last Stand match on the Bunker with fake bot players: rounds, doors, boards, power, crate, boosts, loss. Exit code 0 = pass.
## ./zt.sh ls 26321 z_laststand --rule-scale=0.12 --mode=laststand --map=bunker --bots=3
var mode: Node
var bots: ZBots
var failures := 0

func _check(ok: bool, msg: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", msg)
	if not ok: failures += 1

func _until(cond: Callable, seconds: float) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 105))).timeout.connect(func(): print("[test] FAIL timeout sub=", mode.sub, " round=", mode.round_no, " left=", mode.wz.remaining() if mode.wz else -1); get_tree().quit(1))
	_run()

func _run() -> void:
	await get_tree().create_timer(0.5).timeout
	mode = Game.world.mode
	_check(mode.title() == "Last Stand" and mode._ready_layout, "mode loaded on the map")
	_check(mode.lay.windows.size() == 12 and mode.lay.doors.size() >= 6, "layout: 12 windows, at least 6 doors")
	bots = ZBots.new(mode); add_child(bots)
	bots.buy_order = ["door:d_hall", "wall:w_repeater_56", "door:d_barracks", "door:r_gen", "boost:tonic", "crate"]
	if str(Config.args.get("map", "bunker")) == "farmstead": bots.buy_order = ["door:d_hall", "wall:w_repeater_56", "door:d_parlour", "door:r_silo", "boost:tonic", "crate"]
	bots.add(int(Config.args.get("bots", 3)))
	_check(mode.pd.size() == int(Config.args.get("bots", 3)), "bots joined")
	var boarded := 0
	for w: Dictionary in mode.lay.windows: if mode._missing(w) == 0: boarded += 1
	_check(boarded == 12, "all windows start fully boarded")
	_check(mode._power_now() == false and mode.power == false, "power starts off")
	_check(await _until(func(): return mode.phase == GameMode.Phase.PLAY, 25.0), "play begins")
	_check(await _until(func(): return mode.sub == "round" and mode.round_no == 1, 20.0), "round 1 starts")
	_check(await _until(func(): return mode.round_no >= 3, 80.0), "three rounds are played")
	_check(mode.doors_open.has("d_hall"), "bots bought the hall door")
	var torn := 0
	for w: Dictionary in mode.lay.windows: torn += mode._missing(w)
	print("[test] board cells missing now: ", torn, "  points: ", mode.points.values().map(func(v): return int(v)), " power ", mode.power)
	_check(mode.contrib.values().any(func(v): return v > 100.0), "points were earned")
	mode.cfg.round_hard_cap_s = 9999.0
	bots.accuracy = 0.0; bots.revive = false; bots.shop = false; bots.abilities = false
	var ended := await _until(func(): return mode.phase == GameMode.Phase.END, 70.0)
	var gone := 0
	for w: Dictionary in mode.lay.windows: gone += mode._missing(w)
	print("[test] boards missing at the end: ", gone, " zombies alive ", mode.world.npcs.count(), " bots alive ", bots.bots.filter(func(p): return p.alive).size())
	_check(ended, "the game ends when everyone is down")
	_check(str(mode.result.get("title", "")) == "Last Stand over", "result: " + str(mode.result.get("text", "")).replace("\n", " / "))
	print("[test] ", "PASS" if failures == 0 else "FAIL", " last stand")
	get_tree().quit(0 if failures == 0 else 1)
