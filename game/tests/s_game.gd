extends Node
## Slipstream integration test, run by tests/s_run.sh: a dedicated server (--server --map=surf_light --mode=slipstream) and bots.
##   scn=full:      bot "Runner" completes the map, records are verified, late joiner "Late" receives records and ghosts.
##   scn=anticheat: "Legit" rides a stage at surf speed unharmed; "Speedy", "Tele" and "Flyer" are corrected.
##   scn=forge:     "Forger" submits an edited log and must be refused.
##   scn=practice:  "Practicer" saves/loads positions and jumps stages in practice (no records), "Watcher" spectates "Racer".
##   scn=lab:       Sandbox ramp editor: "Builder" sends a course, the server and a late joiner "Viewer" end up with it.
var scn := ""
var role := ""
var t := 0.0
var dedicated := false
var _done := false
var _phase := 0
var _phase_t := 0.0
var _kicked := ""
var _corr0 := -1
var _top_speed := 0.0
var _reported := false
var _verdict := []                 ## [ok, why] decided, reported when the server closes the session
var _corr_seen := {}
var _auto: SAuto
var _saved := Vector3.ZERO

func _ready() -> void:
	scn = Config.args.get("scn", "full"); role = Config.args.get("role", "")
	dedicated = Config.is_dedicated()
	get_tree().create_timer(float(Config.args.get("limit", 58.0))).timeout.connect(func(): _finish(false, "timeout in phase %d" % _phase))
	if not dedicated: Game.session_ended.connect(func(r: String): _kicked = r)

## Bots in the anticheat scenario keep their verdict until the server is done, so nobody drops out while it still talks.
func _decide(ok: bool, why: String) -> void:
	if _verdict.is_empty(): _verdict = [ok, why]

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	print("[test] ", "PASS " if ok else "FAIL ", ("server " if dedicated else "bot " + role + " "), why)
	get_tree().quit(0 if ok else 1)

func _info(n: String) -> PlayerInfo:
	for p: PlayerInfo in Game.players.values(): if p.name == n: return p
	return null

func _physics_process(dt: float) -> void:
	if _done: return
	if dedicated or (Game.me() != null and Game.me().ready and _local() != null): t += dt
	_phase_t += dt
	if dedicated: _server()
	else:
		if not _verdict.is_empty() and (_kicked != "" or t > 16.0): _finish(_verdict[0], _verdict[1]); return
		_bot()

# ============================================================== server
func _mode() -> Node: return Game.world.mode if Game.world else null

func _server() -> void:
	var m = _mode()
	if m == null: return
	match scn:
		"full": _srv_full(m)
		"anticheat": _srv_anticheat()
		"forge": _srv_forge(m)
		"lab": _srv_lab()
		"practice": _srv_practice(m)

func _srv_full(m) -> void:
	var n: int = m.course.stage_count()
	var top: Array = m.records.top(m.course.name, n)
	var stages_ok := true
	for i in n: if m.records.record(m.course.name, n, 1, i) == null: stages_ok = false
	if not top.is_empty() and stages_ok and _info("Late") != null and _phase == 0:
		_phase = 1; _phase_t = 0.0
	if _phase == 1 and _phase_t > 6.0:   # let the late joiner report
		_finish(true, "map record by %s %d ticks, %d stage records verified" % [top[0].name, top[0].ticks, n])

func _srv_anticheat() -> void:
	var pm: PlayerManager = Game.world.players
	for n in ["Legit", "Speedy", "Tele", "Flyer"]:
		var p := _info(n)
		if p != null and pm.server_player(p.id) != null: _corr_seen[n] = pm.server_player(p.id).corr_id
	if _corr_seen.size() < 4: return
	if _phase == 0: _phase = 1; _phase_t = 0.0
	if _phase_t < 9.0: return
	var cl: int = _corr_seen.Legit; var cs: int = _corr_seen.Speedy; var ct: int = _corr_seen.Tele; var cf: int = _corr_seen.Flyer
	print("[test] corrections: legit %d speedy %d tele %d flyer %d" % [cl, cs, ct, cf])
	_finish(cl <= 3 and cs > 1 and ct > 1 and cf > 1, "legit surf speed accepted (corr %d), speed/teleport/fly cheats corrected (%d/%d/%d)" % [cl, cs, ct, cf])

func _srv_practice(m) -> void:
	var pr := _info("Practicer")
	if pr == null: return
	var pm: PlayerManager = Game.world.players
	if pm.server_player(pr.id) != null: _corr_seen["Practicer"] = pm.server_player(pr.id).corr_id
	if _phase == 0 and _info("Watcher") != null and _info("Racer") != null: _phase = 1; _phase_t = 0.0
	if _phase == 1 and _phase_t > 11.0:
		var st: Dictionary = pr.meta.get("surf", {})
		var n: int = m.course.stage_count()
		var empty: bool = m.records.top(m.course.name, n).is_empty()
		var near: bool = pr.position.distance_to(m.course.start_xf(2).origin) < 20.0
		print("[test] practicer corr %d stage %s near stage 2 start %s, record book empty %s" % [_corr_seen.Practicer, st.get("stage"), near, empty])
		_finish(near and int(st.get("stage", -1)) == 2 and empty and _corr_seen.Practicer >= 3, "practice teleports accepted, stage jump followed, no record from practice")

func _srv_lab() -> void:
	var lab: SurfLab = Game.world.get_node_or_null("SurfLab")
	if lab == null: return
	if (lab.program.items as Array).size() >= 8 and _phase == 0: _phase = 1; _phase_t = 0.0
	if _phase == 1 and _phase_t > 9.0:
		_finish(lab.root != null and lab.playable() != null, "lab program of %d items, %d stage(s) playable, server draws it" % [lab.program.items.size(), lab.playable().stage_count()])

func _srv_forge(m) -> void:
	if _phase_t < 18.0: return
	var n: int = m.course.stage_count()
	var top: Array = m.records.top(m.course.name, n)
	_finish(top.is_empty(), "forged log refused, record book empty")

# ============================================================== bot
func _local() -> LocalController:
	return Game.world.players.local if Game.world else null

func _client() -> SClient:
	var m = _mode()
	return m.client if m != null else null

func _bot() -> void:
	if scn == "lab": _bot_lab(); return
	if scn == "practice": _bot_practice(); return
	var c := _local(); var cl := _client()
	if c == null or cl == null or not c.alive or cl.driver == null or _kicked != "": return
	var d := cl.driver
	var yaw := cl.course.start_xf(d.sim.stage).basis.get_euler().y
	match scn:
		"full": _bot_full(c, cl, d, yaw)
		"anticheat": _bot_anticheat(c, cl, d, yaw)
		"forge": _bot_forge(c, cl, d, yaw)

func _autopilot(c: LocalController, d: SurfDriver, yaw: float) -> void:
	c.bot = {"move": Vector2(0, -1) if d.sim.in_zone and d.sim.attempt_ticks > 30 else Vector2.ZERO, "yaw": yaw}

func _bot_full(c: LocalController, cl: SClient, d: SurfDriver, yaw: float) -> void:
	if role == "runner":
		_autopilot(c, d, yaw)
		match _phase:
			0:
				if d.sim.finished:
					print("[test] runner finished in %.2f s of run clock, falls %d" % [d.sim.map_ticks / 60.0, 0])
					_phase = 1; _phase_t = 0.0
			1:
				c.bot = {"yaw": yaw}
				if cl.verified >= cl.course.stage_count() + 1:
					_phase = 2; _phase_t = 0.0
					c.bot = {"yaw": yaw, "restart_map": true}
				elif _phase_t > 20.0: _finish(false, "only %d verifications, %d rejected (%s)" % [cl.verified, cl.rejected, cl.last_result])
			2:
				if _phase_t > 0.5 and d.sim.stage == 0 and not d.sim.finished and d.sim.map_ticks == 0:
					_finish(true, "finished the map, %d runs verified by the server, restart works" % cl.verified)
				elif _phase_t > 6.0: _finish(false, "restart did not reset the run")
	else:   # late joiner
		c.bot = {"yaw": yaw}
		var n := cl.course.stage_count()
		var got_rec := cl.rec.size() >= n and int(cl.info.get("wr_map", [0, ""])[0]) > 0
		if got_rec and cl.ghosts._ghosts.size() > 0:
			_finish(true, "late join: map record %s and %d stage ghosts received, %d ghost(s) on stage 1" % [SHud.fmt(cl.info.wr_map[0]), cl.rec.size(), cl.ghosts._ghosts.size()])
		elif t > 40.0: _finish(false, "late joiner got %d stage records, ghosts %d" % [cl.rec.size(), cl.ghosts._ghosts.size()])

func _bot_anticheat(c: LocalController, cl: SClient, d: SurfDriver, yaw: float) -> void:
	_top_speed = maxf(_top_speed, d.speed())
	if _corr0 < 0: _corr0 = c.corr_echo
	match role:
		"legit":
			_autopilot(c, d, yaw)
			if t > 6.5:
				_decide(_top_speed > 14.0 and c.corr_echo - _corr0 <= 3, "rode at up to %.1f m/s, corrections %d" % [_top_speed, c.corr_echo - _corr0])
		"speedy":
			_autopilot(c, d, yaw)
			if t > 2.0 and t < 5.0: d.sim.st.pos += Vector3(0, 0, -0.6)
			if t > 6.5: _decide(c.corr_echo - _corr0 >= 1, "corrected %d times" % (c.corr_echo - _corr0))
		"tele":
			c.bot = {"yaw": yaw}
			if t > 3.0 and not _reported: _reported = true; d.sim.st.pos += Vector3(30, 0, 0)
			if t > 6.5: _decide(c.corr_echo - _corr0 >= 1, "corrected %d times, back at %s" % [c.corr_echo - _corr0, d.sim.st.pos])
		"flyer":
			c.bot = {"yaw": yaw}
			if t > 3.0 and t < 5.5: d.sim.st.pos += Vector3(0, 0.4, 0)
			if t > 6.5: _decide(c.corr_echo - _corr0 >= 1, "corrected %d times" % (c.corr_echo - _corr0))

func _bot_forge(c: LocalController, cl: SClient, d: SurfDriver, yaw: float) -> void:
	c.bot = {"yaw": yaw}
	if _phase == 0 and t > 2.0:
		_phase = 1
		# a log that claims the first stage in 5 seconds without ever leaving the pad
		var lg := PackedByteArray()
		for i in 300: SLog.push(lg, 0, SLog.quant_yaw(yaw))
		cl._submit(1, 0, 300, d.sim.st.pos, lg)
		var lg2 := PackedByteArray()
		for i in 600: SLog.push(lg2, SLog.FWD if i > 40 else 0, SLog.quant_yaw(yaw))
		cl._submit(0, 0, 600, Vector3(0, 0, 0), lg2)
	if _phase == 1 and cl.rejected >= 2 and cl.verified == 0:
		_finish(true, "forged logs refused: %s" % cl.last_result)
	elif t > 14.0: _finish(false, "rejected %d, verified %d" % [cl.rejected, cl.verified])

func _bot_lab() -> void:
	var c := _local()
	var lab: SurfLab = Game.world.get_node_or_null("SurfLab") if Game.world else null
	if c == null or lab == null or not c.alive: return
	if role == "builder":
		if t > 2.0 and _phase == 0:
			_phase = 1
			lab.request(SLab.demo())
		if t > 6.0 and _phase == 1 and (lab.program.items as Array).size() >= 8: _decide(true, "program of %d items synced back, drawn: %s" % [lab.program.items.size(), lab.root != null])
		elif t > 12.0 and _phase == 1: _decide(false, "never got the program back")
	else:
		if (lab.program.items as Array).size() >= 8 and lab.root != null: _decide(true, "late joiner got the course: %d items, drawn" % lab.program.items.size())
		elif t > 12.0: _decide(false, "late joiner got %d items" % lab.program.items.size())

func _bot_practice() -> void:
	var c := _local(); var cl := _client()
	if c == null or cl == null or not c.alive or cl.driver == null or _kicked != "": return
	var d := cl.driver
	var yaw := cl.course.start_xf(d.sim.stage).basis.get_euler().y
	match role:
		"racer":
			if _auto == null: _auto = SAuto.new(cl.course)
			var inp := _auto.inputs(d.sim)
			c.bot = {"move": inp.move, "yaw": inp.yaw}
			if t > 9.0: _decide(true, "raced on")
		"watcher":
			c.bot = {"yaw": yaw}
			var r := Game.world.players.node_of(_info("Racer").id) if _info("Racer") != null else null
			if t > 2.5 and not cl.spectating() and _phase == 0 and r != null: cl.spectate(_info("Racer").id); _phase = 1
			if _phase == 1 and t > 5.0 and cl.spectating() and r != null:
				var dist := c.cam.global_position.distance_to((r as RemotePlayer).pos + Vector3(0, 1.6, 0))
				if dist < 9.0 and d.hold: _phase = 2; print("[test] spectator camera %.1f m from the runner" % dist)
			if _phase == 2 and t > 7.0:
				cl._stop_spectate()
				_decide(not d.hold and not cl.spectating(), "spectated the racer and came back")
			elif t > 12.0 and _phase < 2: _decide(false, "spectating failed (phase %d, spectating %s)" % [_phase, cl.spectating()])
		"practicer":
			c.bot = {"yaw": yaw}
			if _phase == 0 and t > 1.5: cl.set_practice(c, true); _phase = 1; _phase_t = 0.0
			elif _phase == 1 and _phase_t > 0.5:
				d.save_spot(c); _saved = d.sim.st.pos; _phase = 2; _phase_t = 0.0
				c.bot = {"yaw": yaw, "move": Vector2(0, -1)}
			elif _phase == 2:
				if _auto == null: _auto = SAuto.new(cl.course)
				var inp2 := _auto.inputs(d.sim)
				c.bot = {"move": inp2.move, "yaw": inp2.yaw}
				if _phase_t > 2.0: cl.load_spot(c); _phase = 3; _phase_t = 0.0
			elif _phase == 3 and _phase_t > 0.5:
				if d.sim.st.pos.distance_to(_saved) > 3.0 and d.sim.stage == 0: _decide(false, "load did not return to the saved spot")
				else:
					cl.jump_stage(c, 2); _phase = 4; _phase_t = 0.0
			elif _phase == 4 and _phase_t > 1.0:
				_decide(d.sim.stage == 2 and not d.tainted and cl.verified == 0, "saved, loaded and jumped to stage %d without a correction (tainted %s)" % [d.sim.stage + 1, d.tainted])
