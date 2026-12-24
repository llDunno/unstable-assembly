extends Node
## Polish wave 1 (m2), gate items 91 and 92: every round of a mode gives start, end, win and lose a sight and a sound, and the last ten seconds
## of a timed play phase a cue. One mode per run, on a real host with fast phases:
##   APPDATA=<fresh folder> ./gd run -- --host --map=<map> --mode=<mode> --port=<p> --no-ui --no-save --no-first-run --rule-scale=0.04 --out=<dir> --test=res://tests/pl1m_cues.gd
## (tests/pl1m_cues.sh runs the modes of this team). Writes <dir>/values.cues.<mode>.json: the keys are cues.<mode>.<name>, 1 or 0.
##   start_sound    "round_start" was sent when play (or build) began        start_sight   a start word (not a countdown digit) was announced after it
##   one_word       at most one of GO / Fight / Go! was said at the start    last_ten_sound  at least two ticks in the last ten seconds (n/a: -1)
##   last_ten_sight a number or a line was announced in the last ten seconds  end_sound   "round_win" or "round_lose" was sent to the players
##   end_sight      the result (title) is in the mode state at the end: what the result panel shows
##   win_lose_ok    every winner was sent "round_win" and every other player "round_lose"
var mode: RoundMode
var values := {}
var announced: Array[String] = []
var announced_at: Array[int] = []   # how many sounds the round had sent when each line was announced (tells what came after "round_start")
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[pl1m] ", "ok   " if ok else "FAIL ", what)

func _ready() -> void:
	get_tree().create_timer(110.0).timeout.connect(func() -> void: print("[pl1m] FAIL timeout in phase ", mode.phase if mode else -1); get_tree().quit(1))
	if not "scratch" in OS.get_user_data_dir(): print("[pl1m] FAIL not an isolated data folder, refusing to go on"); get_tree().quit(1); return
	_run()

func _until(cond: Callable, seconds: float) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _fake_players(n: int) -> void:
	var names := ["Ada", "Bolt", "Cleo", "Dax", "Eli", "Fay"]
	for i in n:
		var p := PlayerInfo.new()
		p.id = 3001 + i; p.name = names[i % names.size()]; p.uid = "m2bot%d" % i; p.alias = "m2alias%d" % i; p.ping = 20
		Game.players[p.id] = p
		Game._enter(p)

func _run() -> void:
	await _until(func() -> bool: return Game.world != null and Game.world.mode != null and Game.me() != null and Game.me().ready, 30.0)
	mode = Game.world.mode as RoundMode
	var id := mode.id
	check(mode != null and mode.has_rounds(), "%s has rounds" % id)
	var key := "cues.%s." % id
	Game.announced.connect(func(t: String, _c: Color, _s: float) -> void: announced.append(t); announced_at.append(mode.sfx_log.size()))
	_fake_players(maxi(2, mode.min_players()) - Game.players.size() + 1)
	# the start
	var ok := await _until(func() -> bool: return mode.phase == GameMode.Phase.PLAY or mode.phase == GameMode.Phase.BUILD, 40.0)
	check(ok, "the round starts (phase %d)" % mode.phase)
	await get_tree().create_timer(0.3).timeout
	# the start words: said after the round_start sound, and not the warm-up digits (5, 3, 2, 1)
	var rs := mode.sfx_log.find("round_start")
	var starts: Array[String] = []
	for i in announced.size():
		if rs >= 0 and announced_at[i] > rs and not announced[i].strip_edges().is_valid_int(): starts.append(announced[i])
	# a mode that says its first step itself (start_text "") must say this word
	var own := {"telephone": "Build!", "robots": "Build your robot!"}
	var wants: Array[String] = []   # the word announced at the end of the warm-up (go_text; start_text is its default), or the one each role hears
	if mode.go_text() != "": wants.append(mode.go_text())
	if mode.split_go(): wants.append(mode.go_text_for(Game.me()))
	if wants.is_empty() and str(own.get(id, "")) != "": wants.append(str(own.get(id, "")))
	var want: String = " / ".join(wants)
	var words := announced.filter(func(t: String) -> bool: return t.to_lower() in ["go!", "fight!"])
	values[key + "start_sound"] = 1 if "round_start" in mode.sfx_log else 0
	values[key + "start_sight"] = 1 if (wants.any(func(w: String) -> bool: return w in starts) if not wants.is_empty() else not starts.is_empty()) else 0
	values[key + "one_word"] = 1 if words.size() <= 1 else 0
	check(values[key + "start_sound"] == 1, "start sound (%s)" % str(mode.sfx_log))
	check(values[key + "start_sight"] == 1, "start sight: %s (said after the start sound: %s)" % [want if want != "" else "any word", str(starts)])
	check(values[key + "one_word"] == 1, "never GO and Fight together (%s)" % str(words))
	# the last ten seconds of the play phase
	ok = await _until(func() -> bool: return mode.phase == GameMode.Phase.PLAY, 60.0)
	check(ok, "play phase reached")
	await get_tree().create_timer(2.0).timeout   # a mode may set its own timer when play begins (Heist: the inspector first)
	if mode.phase == GameMode.Phase.PLAY and mode._phase_len >= 25.0 and mode.time_left > 0.0:
		mode.sfx_log.clear(); announced.clear()
		mode.time_left = 10.6 * Config.rule_scale; mode.push_state()
		await _until(func() -> bool: return mode.phase != GameMode.Phase.PLAY or mode.time_left <= 0.2 * Config.rule_scale, 12.0)
		var ticks := mode.sfx_log.count("countdown")
		values[key + "last_ten_sound"] = 1 if ticks >= 2 else 0
		values[key + "last_ten_sight"] = 1 if not announced.is_empty() or mode.last_ten_text() == "" and ticks >= 2 else 0
		check(ticks >= 2, "last ten seconds: %d ticks" % ticks)
		check(values[key + "last_ten_sight"] == 1, "last ten seconds: seen (%s)" % str(announced))
	else:
		values[key + "last_ten_sound"] = -1; values[key + "last_ten_sight"] = -1   # a play phase under 25 s has no cue
		print("[pl1m] play phase of %.0f s: no last-ten cue" % mode._phase_len)
	# the end: the local player wins, the fake players lose; each gets its own sound
	var me: PlayerInfo = Game.me()
	if mode.phase != GameMode.Phase.END:   # (a mode that already ended on its own, like Heist, keeps the sounds it sent)
		mode.sfx_log.clear()
		mode.end_round({"title": "Cue test", "text": "", "winners": [me.id]})
	await get_tree().create_timer(0.3).timeout
	var winners: Array = mode.result.get("winners", [])
	var members := mode.members()
	var n_win := mode.sfx_log.count("round_win"); var n_lose := mode.sfx_log.count("round_lose")
	values[key + "end_sound"] = 1 if n_win + n_lose > 0 else 0
	# every winner was sent the win sound and every other player the lose sound (a round with no winner: all lose)
	values[key + "win_lose_ok"] = 1 if n_win == winners.size() and n_lose == members.size() - winners.size() else 0
	var st := mode.state()
	values[key + "end_sight"] = 1 if mode.phase == GameMode.Phase.END and str((st.get("result", {}) as Dictionary).get("title", "")) != "" else 0
	check(values[key + "end_sound"] == 1, "end sound (%s)" % str(mode.sfx_log))
	check(values[key + "win_lose_ok"] == 1, "%d winner(s) heard the win sound, %d others the lose sound (%d players)" % [n_win, n_lose, members.size()])
	check(values[key + "end_sight"] == 1, "end sight: the result is in the state (%s)" % str(st.get("result", {})))
	_write()
	print("[pl1m] ", "PASS" if fails == 0 else "FAIL (%d)" % fails, " ", id)
	get_tree().quit(1 if fails else 0)

func _write() -> void:
	var out := str(Config.args.get("out", ""))
	if out == "": return
	DirAccess.make_dir_recursive_absolute(out)
	var f := FileAccess.open(out.path_join("values.cues.%s.json" % mode.id), FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(values, " "))
