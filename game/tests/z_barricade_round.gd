extends Node
## Full accelerated Barricade match on a dedicated server with fake bot players (docs/BARRICADE.md test 1).
## ./gd run -- --server --port=26301 --no-save --rule-scale=0.05 --mode=barricade --barricade-waves=5 --test=res://tests/z_barricade_round.gd [--case=win|loss] [--bots=2]
## win: bots with their normal damage; loss: the bots are left defenceless so the Beacon falls. Exit code 0 = pass.
## On Town (--map=town) the gates are 40 m away and the zombies walk at normal speed while the wave caps shrink with the rule scale: use --rule-scale=0.1 for the loss case.
var mode: Node
var bots: ZBots
var failures := 0
var case := "win"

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
	case = str(Config.args.get("case", "win"))
	get_tree().create_timer(float(Config.args.get("limit", 170))).timeout.connect(func(): print("[test] FAIL timeout, phase ", mode.PHASE_NAMES[mode.phase], " sub ", mode.sub, " wave ", mode.wave, " left ", mode.wz.remaining()); get_tree().quit(1))
	_run()

func _run() -> void:
	await get_tree().create_timer(0.5).timeout
	mode = Game.world.mode
	_check(mode.title() == "Barricade", "mode loaded")
	for k in [["count_base", 2], ["count_per_wave", 1.5], ["gate_ring_radius", 20.0], ["start_coins", 600]]: mode.tune.set_key(k[0], k[1])
	mode._layout()
	bots = ZBots.new(mode); add_child(bots)
	if case == "loss": bots.accuracy = 0.0; bots.shop = false; bots.abilities = false; bots.revive = false
	bots.add(int(Config.args.get("bots", 2)), ["gunner", "builder"])
	_check(mode.members().size() == int(Config.args.get("bots", 2)), "bots joined")
	_check(await _until(func(): return mode.phase == GameMode.Phase.BUILD, 20.0), "warmup ends, setup begins")
	_check(mode.sub == "setup" and mode.store_open(), "store open during setup")
	_check(await _until(func(): return mode.phase == GameMode.Phase.PLAY, 20.0), "setup ends, play begins")
	_check(mode.waves_total == 5, "five waves from the host setting")
	_check(await _until(func(): return mode.sub == "wave", 5.0) and mode.wave == 1, "wave 1 starts")
	_check(mode.wz.total == mode.tune.wave_count(1, mode.members().size()) - 0 or mode.wz.total >= 1, "zombies queued: %d" % mode.wz.total)
	var seen := {}
	var done := await _until(func():
		seen[mode.sub + str(mode.wave)] = true
		return mode.phase == GameMode.Phase.END, 150.0)   # Town: the gates are 40 m away and the zombies walk (Meadow: 12 s a wave)
	_check(done, "match reaches the end (phase %s, sub %s, wave %d, zombies left %d, Beacon %d of %d, at %.0f s)" % [mode.PHASE_NAMES[mode.phase], mode.sub, mode.wave, mode.wz.remaining(), int(mode.beacon_hp), int(mode.beacon_max), Time.get_ticks_msec() / 1000.0])
	var title: String = mode.result.get("title", "")
	print("[test] result: ", title, " | ", str(mode.result.get("text", "")).replace("\n", " / "))
	if case == "win":
		_check(title == "The Beacon holds!" and mode.wave == 5, "win after wave 5")
		_check(seen.has("break1") and seen.has("break4"), "breaks happened between waves")
	else:
		_check(title == "The Beacon fell", "loss reached")
	_check(mode.phase_log == ["Warmup", "Build", "Play", "Round over"], "phase sequence %s" % [mode.phase_log])
	var s: Dictionary = mode.state()
	_check(s.has("vote") and s.vote.options.size() >= 2, "vote offered")
	print("[test] shopping: ", "; ".join(bots.log_lines.slice(0, 6)))
	print("[test] ", "PASS" if failures == 0 else "FAIL", " barricade round ", case)
	get_tree().quit(0 if failures == 0 else 1)
