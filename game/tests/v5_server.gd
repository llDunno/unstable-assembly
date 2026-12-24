extends Node
## Team V5 server side of the real-network suites (tests/v5_net.sh): a dedicated server with real clients. --suite=timeloop | telephone | heist.
var fails := 0
var suite := ""

func _check(ok: bool, what: String) -> void:
	print("[v5] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

func _until(pred: Callable, timeout: float) -> bool:
	var t := Time.get_ticks_msec()
	while not pred.call() and Time.get_ticks_msec() - t < timeout * 1000.0: await get_tree().create_timer(0.05).timeout
	return pred.call()

func _ready() -> void:
	suite = str(Config.args.get("suite", ""))
	get_tree().create_timer(float(Config.args.get("limit", 85))).timeout.connect(func(): print("[v5] FAIL timeout"); get_tree().quit(1))
	var need := int(Config.args.get("players", 2))
	_check(await _until(func(): return Game.players.values().filter(func(p): return p.ready).size() >= need, 40.0), "%d players are in" % need)
	match suite:
		"timeloop": await _timeloop()
		"telephone": await _telephone()
		"heist": await _heist()
	print("[v5] ", suite, " RESULT ", "PASS" if fails == 0 else "FAIL", " (", fails, " failed)")
	await get_tree().create_timer(1.5).timeout
	get_tree().quit(0 if fails == 0 else 1)

func _timeloop() -> void:
	var m := Game.world.mode as TimeLoopMode
	m.force_phase(GameMode.Phase.PLAY)
	var ps := m.members()
	_check(ps.all(func(p: PlayerInfo): return TlRooms.room_at(p.position) == 0 and TlRooms.local_of(0, p.position).distance_to(TlRooms.START) < 4.0), "both players stand at the start of room 1")
	_check(await _until(func(): return m.loop_no >= 2, 20.0), "both clients asked for the next loop and it came (loop %d, %.1f s)" % [m.loop_no, m.lt])
	_check(m.ghosts.size() == 2, "two recordings, one for each player (%d)" % m.ghosts.size())
	Config.rule_scale = 0.2
	_check(await _until(func(): return m.loop_no >= 3, 20.0), "the loop clock runs on its own (loop %d)" % m.loop_no)
	_check(m.ghosts.size() == 4, "four recordings after the second loop (%d)" % m.ghosts.size())
	var st := m.state()
	_check(st.has("tl") and int(st.tl.ghosts) == 4 and int(st.tl.loop) == m.loop_no, "the state carries the loop for the HUD")
	_check(await _until(func(): return m.members().size() >= 3, 40.0), "a late joiner came in during loop %d" % m.loop_no)
	var late := m.members().filter(func(p: PlayerInfo): return p.name == "P3")
	_check(not late.is_empty() and TlRooms.room_at(late[0].position) == 0, "and stands in the current room")
	await get_tree().create_timer(2.0).timeout

func _telephone() -> void:
	var m := Game.world.mode as TelephoneMode
	Config.rule_scale = 0.2
	m.force_phase(GameMode.Phase.PLAY)
	_check(m.stage == "build" and m.order.size() == 3, "three players: build step with three chains")
	_check(await _until(func(): return m.stage == "name", 30.0), "every client finished building (or the clock did) and the naming began")
	_check(m.chains.all(func(c: Dictionary): return c.steps.size() == 1 and int(c.steps[0].blocks) >= 1), "every plot was captured with blocks that real clients placed (%s)" % str(m.chains.map(func(c): return int(c.steps[0].blocks))))
	_check(await _until(func(): return m.stage == "build" and m.step == 2, 25.0), "the names came in over the network: the second build began (step %d)" % m.step)
	var named := m.chains.map(func(c: Dictionary): return str(c.steps[1].text))
	_check(named.all(func(t: String): return t.begins_with("a sail boat")), "typed names arrived: %s" % str(named))
	_check(await _until(func(): return m.stage == "reveal", 40.0), "the reveal started")
	_check(await _until(func(): return m.members().size() >= 4, 30.0) and m.order.size() == 3, "the fourth player joined during the round and only watches (%d players, %d in the round)" % [m.members().size(), m.order.size()])
	_check(await _until(func(): return m.phase == GameMode.Phase.END, 40.0), "and ended the round: %s" % str(m.result.get("title", "")))

func _heist() -> void:
	var m := Game.world.mode as HeistMode
	m.force_phase(GameMode.Phase.BUILD)
	_check(m.members(1).size() == 1 and m.members(2).size() == 1, "two players: one on each team")
	_check(m.stage == "build" and m.members().all(func(p: PlayerInfo): return HeistLayout.point_inside(p.team, p.position)), "both start inside their own vault")
	_check(await _until(func(): return m.members().size() >= 3, 20.0), "a third player joined during the build")
	var late := m.members().filter(func(p: PlayerInfo): return p.name == "P3")
	_check(not late.is_empty() and late[0].team in [1, 2] and HeistLayout.point_inside(late[0].team, late[0].position), "and was given a team and a place in its vault")
	await get_tree().create_timer(0.5).timeout
	m.force_phase(GameMode.Phase.PLAY)
	_check(await _until(func(): return m.stage == "ready", 5.0), "the inspector is done and the first break-in is counted down")
	_check(await _until(func(): return m.stage == "attack", 12.0), "and starts")
	var att := m.members(m.attackers).filter(func(p: PlayerInfo): return p.name != "P3")[0] as PlayerInfo
	att.position = HeistLayout.core_center(m.target()) + Vector3(0, -0.9, 1.6)
	_check(await _until(func(): return float(m.times[1]) >= 0.0, 3.0), "the attacker touches the core: %.1f s" % float(m.times[1]))
	await get_tree().create_timer(1.0).timeout
	_check(m.attackers == 2 and m.stage == "ready", "the roles swapped")
	m.time_up()
	_check(await _until(func(): return m.phase == GameMode.Phase.END, 5.0), "the round ended: %s" % str(m.result.get("title", "")))
	await get_tree().create_timer(0.5).timeout
