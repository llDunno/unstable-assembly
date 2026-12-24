extends Node
## L1 challenge night on a dedicated server with two real clients (tests/l1_night.sh): /night builds a playlist of six rounds, every round has
## a twist, the first four of each round get 5/3/2/1 points, the end screen of a night shows what is next, the last one becomes a podium with
## the three best highlights, the server goes back to where it was and its Sandbox carries the plaque.
var fails := 0

func _check(ok: bool, what: String) -> void:
	print("[l1] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

func _until(pred: Callable, timeout: float) -> bool:
	var t := Time.get_ticks_msec()
	while not pred.call() and Time.get_ticks_msec() - t < timeout * 1000.0: await get_tree().create_timer(0.05).timeout
	return pred.call()

func _mode() -> RoundMode: return Game.world.mode as RoundMode
func _named(n: String) -> PlayerInfo:
	for p: PlayerInfo in Game.players.values(): if p.name == n: return p
	return null

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 85))).timeout.connect(func(): print("[l1] FAIL timeout"); get_tree().quit(1))
	MxNight.reset()
	_check(await _until(func(): return Game.players.values().filter(func(p): return p.ready).size() >= 2, 40.0), "two players are in")
	_check(await _until(func(): return Game.world != null and Game.mode_id == "sandbox" and _mode().phase == GameMode.Phase.PLAY, 30.0), "the sandbox runs")
	var admin := PlayerInfo.new(); admin.id = 9999; admin.name = "Host"; admin.admin = true
	var elig := MxNight.eligible(2)
	_check(elig.size() >= 5 and not elig.has("sandbox") and not elig.has("slipstream") and not elig.has("barricade") and not elig.has("traitor"), "eligible modes for two players: %s" % str(elig))
	Config.rule_scale = 0.04
	Game.services._command(9999, admin, "/night")
	_check(MxNight.active and MxNight.playlist.size() == 6, "/night builds six rounds")
	_check(MxNight.playlist.all(func(e): return e[1] in elig and Registry.maps_for(e[1]).has(e[0])), "every entry is a mode on a map that suits it")
	var p1 := _named("P1"); var p2 := _named("P2")
	var last_decider := 0
	for i in 6:
		_check(await _until(func(): return Game.mode_id == MxNight.playlist[i][1] and Game.world != null and _mode().phase in [GameMode.Phase.BUILD, GameMode.Phase.PLAY], 40.0), "round %d (%s) is running" % [i + 1, Game.mode_id])
		var mode := _mode()
		_check(mode.mx.active.size() == 1, "round %d has a twist (%s)" % [i + 1, str(mode.mx.active)])
		_check(mode.state().mx.night.round == i + 1 and mode.state().mx.night.of == 6, "the state says round %d of 6" % (i + 1))
		var kinds := ["explosion", "multikill", "collapse", "punt_kill", "airtime", "explosion"]
		ReplayServer.report(Game.world, kinds[i], Vector3(60, 10, 60), [p1.id], "Round %d moment" % (i + 1))
		await get_tree().create_timer(0.2).timeout
		var s0 := Game.session_number()
		p1.score = 9; p2.score = 4
		if i == 5: Config.rule_scale = 0.4
		mode.end_round({"title": "P1 wins", "text": "", "winners": [p1.id]})
		var st: Dictionary = mode.state()
		_check(MxNight.points.size() == 2, "round %d is scored" % (i + 1))
		if i < 5:
			_check(st.vote.options.size() == 1 and str(st.vote.options[0][2]).begins_with("Next: ") and not st.vote.has("mutators"), "the end screen of round %d shows what is next, no vote" % (i + 1))
		else:
			_check(st.mx.night.get("final", false) and st.mx.night.standings.size() == 2, "the last end screen is the podium")
			var rows: Array = st.mx.night.standings
			_check(rows[0][0] == "P1" and rows[0][1] == 30 and rows[1][0] == "P2" and rows[1][1] == 18, "P1 30 points, P2 18 points (%s)" % str(rows))
			_check(st.mx.night.best.size() == 3, "three highlights are listed (%s)" % str(st.mx.night.best))
			_check(MxNight.plaque_text.begins_with("CHALLENGE NIGHT") and "P1  30" in MxNight.plaque_text, "the plaque text is ready")
			_check(mode.time_left > 8.0, "the podium stays long (%.1f s)" % mode.time_left)
		if i < 5: _check(await _until(func(): return Game.session_number() != s0, 30.0), "round %d is over" % (i + 1))
	_check(await _until(func(): return Game.mode_id == "sandbox" and Game.world != null and _mode().phase == GameMode.Phase.PLAY and not MxNight.active, 40.0), "the server is back in the sandbox")
	var plaques := Game.world.props.props.values().filter(func(p: Prop): return p.def_id == "gadget_screen")
	_check(plaques.size() == 1, "the sandbox carries one plaque")
	var g: Gadget = Game.world.logic.gadgets.get(plaques[0].pid) if not plaques.is_empty() else null
	_check(g != null and str(g.ins.get("Text", "")).begins_with("CHALLENGE NIGHT") and "P1  30" in str(g.ins.Text), "the plaque shows the night")
	_check(MxNight.state(_mode()).is_empty(), "no night in the state any more")
	Config.rule_scale = 1.0
	print("[l1] ", "PASS" if fails == 0 else "FAIL", " l1_night_server")
	get_tree().quit(0 if fails == 0 else 1)
