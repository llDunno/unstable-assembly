extends Node
## Polish wave 1 (m1), gate items 91 and 92: one round of one mode with the real interface on a listen host. What the player sees (the
## big message the screen really showed: GameScreen.last_text) and hears (SoundTable.bus.heard) at the countdown, the start, the last
## ten seconds and the end, and the "You win" / "You lose" chip. Writes values.rounds.<mode>.json for the gate (--out=<dir>).
##   APPDATA=<fresh folder> ./gd run -- --host --map=town --mode=hideseek --port=34360 --no-save --no-first-run --out=<dir> --test=res://tests/pl1m1_rounds.gd
## (tests/pl1m1_rounds.sh runs it for a list of modes). A mode with no round clock (Last Stand, Barricade: waves) has no last ten seconds:
## "last10_na" is 1 and its two keys are written as passed.
var ui: Node
var mode: RoundMode
var texts: Array[String] = []      ## every big message that was announced, in order
var shown: Array[String] = []      ## every big message the screen put up
var sounds: Array[String] = []
var marks := {}                    ## moment -> index into texts / sounds where it began
var fails := 0
var values := {}
var mid := ""

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[pl1m1] ", "ok   " if ok else "FAIL ", what)

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _until(cond: Callable, seconds: float) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _process(_dt: float) -> void:
	var s := GameScreen.current
	if s != null and s.last_text != "" and (shown.is_empty() or shown.back() != s.last_text): shown.append(s.last_text)

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("pl-limit", 150.0))).timeout.connect(func(): print("[pl1m1] FAIL timeout, phase ", mode.phase if mode else -1, " texts ", texts); _write(); get_tree().quit(1))
	if not "scratch" in OS.get_user_data_dir(): print("[pl1m1] FAIL not an isolated data folder, refusing to go on"); get_tree().quit(1); return
	Game.announced.connect(func(t: String, _c: Color, _s: float) -> void: texts.append(t))
	SoundTable.bus.heard.connect(func(n: String, _p: Variant, _sc: float) -> void: sounds.append(n))
	_run.call_deferred()

func _run() -> void:
	ui = get_tree().get_first_node_in_group("ui_root")
	while Game.world == null or Game.me() == null or not Game.me().ready or Game.world.players.local == null or ui == null or ui.state != "game": await get_tree().process_frame
	mode = Game.world.mode as RoundMode
	var id := mode.id; mid = id
	check(mode != null and mode.has_rounds(), "%s has rounds" % id)
	await get_tree().create_timer(1.0).timeout
	var names := ["Ada", "Bolt", "Cleo", "Dax"]
	var want := maxi(3, mode.min_players())
	for i in want - Game.players.size():
		var p := PlayerInfo.new()
		p.id = 3001 + i; p.name = names[i % 4]; p.uid = "pl1m1bot%d" % i; p.alias = "pl1m1alias%d" % i; p.ping = 30
		Game.players[p.id] = p; Game._enter(p)
	var fake: int = 3001
	# --- countdown and start
	check(await _until(func(): return mode.phase == GameMode.Phase.WARMUP and mode.time_left > 0.0, 30.0), "the warmup counts down")
	marks["count"] = texts.size()
	var sm := sounds.size()
	check(await _until(func(): return mode.phase != GameMode.Phase.WARMUP, 30.0), "the warmup ends")
	var digits := texts.filter(func(t: String) -> bool: return t in ["10", "5", "3", "2", "1"])
	values["count_sight"] = 1 if not digits.is_empty() and shown.any(func(t: String) -> bool: return t in digits) else 0
	values["count_sound"] = 1 if sounds.has("countdown") else 0
	check(values.count_sight == 1, "the countdown numbers were announced and shown: %s" % [digits])
	check(values.count_sound == 1, "a tick sounded in the countdown")
	var go := mode.go_text_for(Game.me())   # Hide and Seek, Prop Hunt: the seekers hear "Get ready", the hiders "Hide!"
	if mode.split_go():
		var sk := PlayerInfo.new(); sk.team = 2
		var hd := PlayerInfo.new(); hd.team = 1
		check(mode.go_text_for(sk) != mode.go_text_for(hd) and mode.go_text_for(sk) != "Hide!", "seekers and hiders hear different start words ('%s' / '%s')" % [mode.go_text_for(sk), mode.go_text_for(hd)])
	await _until(func(): return shown.has(go), 6.0)   # the screen shows one message at a time: the start word follows the last number
	values["start_sight"] = 1 if texts.has(go) and shown.has(go) else 0
	values["start_sound"] = 1 if sounds.has("round_start") else 0
	check(values.start_sight == 1, "the start word '%s' was announced and shown (texts %s)" % [go, texts])
	check(values.start_sound == 1, "the start sound")
	check(not (texts.has("GO!") and texts.has("Fight!")), "not both GO! and Fight!")
	# --- a build phase ends with its own word
	if mode.phase == GameMode.Phase.BUILD:
		mode.time_left = 0.4; mode.push_state()
		check(await _until(func(): return mode.phase == GameMode.Phase.PLAY, 15.0), "the build phase ends")
		var bt := mode.build_end_text()
		await _until(func(): return shown.has(bt), 8.0)
		check(texts.has(bt) and shown.has(bt), "the end of building says '%s'" % bt)
		values["start_sight"] = 1 if values.start_sight == 1 and texts.has(bt) and shown.has(bt) else 0
	# --- the last ten seconds
	await _until(func(): return mode.phase == GameMode.Phase.PLAY, 10.0)
	var timed := mode.time_left >= 0.0 and mode.play_seconds() >= 25.0
	values["last10_na"] = 0 if timed else 1
	if timed:
		mode.mx.ballot.done = true   # the rule ballot opens at a share of the round: jumping the clock to the end would open it now, over the cue
		var t0 := texts.size(); var s0 := sounds.size()
		mode.time_left = 10.6 * Config.rule_scale; mode.push_state()
		await _until(func(): return mode.time_left <= 0.3 * Config.rule_scale or mode.phase != GameMode.Phase.PLAY, 16.0)
		await _until(func(): return shown.has("10 seconds left") and (shown.has("3") or shown.has("2") or shown.has("1")), 6.0)
		var late := texts.slice(t0)
		values["last10_sight"] = 1 if late.has("10 seconds left") and shown.has("10 seconds left") and (shown.has("3") or shown.has("2") or shown.has("1")) else 0   # a number may be crowded out by a rule ballot
		values["last10_sound"] = 1 if sounds.slice(s0).count("countdown") >= 5 else 0
		check(values.last10_sight == 1, "'10 seconds left' and the numbers: %s" % [late])
		check(values.last10_sound == 1, "a tick for the last seconds (%d)" % sounds.slice(s0).count("countdown"))
	else:
		values["last10_sight"] = 1; values["last10_sound"] = 1
		print("[pl1m1] no round clock in ", id, ": the last ten seconds do not apply")
	# --- the end: the mode's own, or ours with the fake player as the winner (the local player loses)
	if mode.phase != GameMode.Phase.END:
		var res := {"title": "Test round", "text": "", "winners": [fake]}
		mode.end_round(res)
	check(await _until(func(): return mode.phase == GameMode.Phase.END, 5.0), "the round ends")
	await _frames(30)
	var heard_end := sounds.has("round_lose") or sounds.has("round_win")
	values["end_sound"] = 1 if heard_end else 0
	var panel_up := false
	for n in ui.find_children("*", "RoundPanel", true, false): if (n as Control).visible: panel_up = true
	values["end_sight"] = 1 if panel_up else 0
	check(heard_end, "a win or lose sound at the end")
	check(panel_up, "the result panel is up")
	# --- You win / You lose: a round with winners and losers shows one of them; the other way round by hand
	var me := Game.me().id
	var res_now: Dictionary = mode.result
	if not (res_now.get("winners", []) as Array).is_empty():
		var win_now: bool = me in res_now.winners
		values["chip"] = 1 if RoundResult.shown() == ("You win" if win_now else "You lose") else 0
		check(values.chip == 1, "the chip says '%s'" % RoundResult.shown())
	else:
		values["chip"] = 1
		print("[pl1m1] the round had no winners: no chip, as designed")
	RoundResult.clear()
	mode._result_chip({"phase": GameMode.Phase.END, "result": {"winners": [me]}})
	check(RoundResult.shown() == "You win", "winners that include me: 'You win' (%s)" % RoundResult.shown())
	mode._result_chip({"phase": GameMode.Phase.END, "result": {"winners": [fake]}})
	check(RoundResult.shown() == "You lose", "winners without me: 'You lose' (%s)" % RoundResult.shown())
	values["win_lose_chip"] = 1 if RoundResult.shown() == "You lose" else 0
	RoundResult.clear()
	mode._result_chip({"phase": GameMode.Phase.END, "result": {"winners": [fake]}, "took_part": [fake]})
	check(RoundResult.shown() == "", "not in the round (a late joiner): no chip (%s)" % RoundResult.shown())
	mode._result_chip({"phase": GameMode.Phase.END, "result": {"winners": [me], "quiet": true}, "took_part": [me]})
	check(RoundResult.shown() == "", "a quiet result (survival that ends, a draw): no chip (%s)" % RoundResult.shown())
	mode._result_chip({"phase": GameMode.Phase.END, "result": {"winners": [fake]}, "took_part": [me, fake]})
	check(RoundResult.shown() == "You lose", "in the round: the chip (%s)" % RoundResult.shown())
	RoundResult.clear()
	mode._result_chip({"phase": GameMode.Phase.END, "result": {"winners": [], "lost": true}, "took_part": [me]})
	check(RoundResult.shown() == "You lose", "a co-op loss (no winners, lost): the chip 'You lose' (%s)" % RoundResult.shown())
	RoundResult.clear()
	mode._result_chip({"phase": GameMode.Phase.END, "result": {"winners": []}, "took_part": [me]})
	check(RoundResult.shown() == "", "no winners and not lost (a draw): no chip (%s)" % RoundResult.shown())
	mode._result_chip({"phase": GameMode.Phase.END, "result": {"winners": [], "lost": true}, "took_part": [fake]})
	check(RoundResult.shown() == "", "a co-op loss for somebody who was not in the round: no chip (%s)" % RoundResult.shown())
	mode._result_chip({"phase": GameMode.Phase.END, "result": {"winners": [fake]}, "took_part": [me, fake]})
	# the real path: state() carries who was in the round, and a late joiner (not in it) gets no chip from it
	var st := mode.state()
	check(st.get("took_part", []).has(me), "the END state lists me as in the round: %s" % [st.get("took_part")])
	# --- the real signal path, then more states in the same END (votes, ticks): the chip stays, and is gone with the next session
	RoundResult.clear()
	mode.push_state()   # Game.mode_state_changed -> _result_chip, as in a real round
	await _frames(5)
	var chip_now := RoundResult.shown()
	var want_chip := "" if ((mode.result.get("winners", []) as Array).is_empty() and not bool(mode.result.get("lost", false))) or bool(mode.result.get("quiet", false)) else ("You win" if me in mode.result.winners else "You lose")
	check(chip_now == want_chip, "the chip comes from the real state push: '%s' (wanted '%s')" % [chip_now, want_chip])
	for i in 3: mode.push_state(); await _frames(3)
	values["chip_stays"] = 1 if RoundResult.shown() == chip_now else 0
	check(values.chip_stays == 1, "the chip stays through more END states ('%s')" % RoundResult.shown())
	# --- the next session: the chip must be gone with the old round, whatever states came in between
	mode.time_left = 0.3
	var old := mode
	check(await _until(func(): return not is_instance_valid(old) or old.phase != GameMode.Phase.END or not old.is_inside_tree(), 60.0), "the next round comes")
	await _frames(20)
	values["chip_gone"] = 1 if RoundResult.shown() == "" else 0
	check(values.chip_gone == 1, "no chip left in the next session ('%s')" % RoundResult.shown())
	_write()
	print("[pl1m1] ", "PASS" if fails == 0 else "FAIL (%d)" % fails, " ", id)
	get_tree().quit(1 if fails else 0)

func _write() -> void:
	var out := str(Config.args.get("out", ""))
	if out == "" or mid == "": return
	var flat := {}
	for k: String in values: flat["rounds.%s.%s" % [mid, k]] = values[k]
	var f := FileAccess.open(out.path_join("values.rounds.%s.json" % mid), FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(flat, " "))
