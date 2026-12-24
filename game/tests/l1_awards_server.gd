extends Node
## L1 contraption awards on a dedicated Sandbox with three real clients (tests/l1_awards.sh): a block tower, a welded stack, a car in the air and a
## collapse are built by different players, /awards names the five winners, writes them to the server records, and the best-build vote counts one
## vote each and none for yourself.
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
	get_tree().create_timer(float(Config.args.get("limit", 60))).timeout.connect(func(): print("[l1] FAIL timeout"); get_tree().quit(1))
	_check(await _until(func(): return Game.players.values().filter(func(p): return p.ready).size() >= 3, 40.0), "three players are in")
	_check(await _until(func(): return Game.world != null and Game.mode_id == "sandbox" and _mode().phase == GameMode.Phase.PLAY, 30.0), "the sandbox runs")
	var w := Game.world
	var mode := _mode()
	var a := _named("Anna"); var b := _named("Ben"); var c := _named("Cyd")
	var admin := PlayerInfo.new(); admin.id = 9999; admin.name = "Host"; admin.admin = true
	_check(mode.mx.awards.on, "awards are tracked in the sandbox")
	_check(mode.mx.awards.start() == "" and mode.mx.awards.state().lines.size() == 1, "with nothing built the awards say so")
	mode.mx.awards.lines = []; mode.mx.awards.voting = false
	var stone := Registry.block_id("stone")
	# A: a tower of 10 blocks, and a welded stack of crates
	var sp: Vector3 = w.map.spawns(0)[0].origin
	var base := Vector3i(floori(sp.x) + 6, int(w.voxels.height_at(floori(sp.x) + 6, floori(sp.z))), floori(sp.z))
	for i in 10: w.voxels.set_block(base + Vector3i(0, i, 0), stone, a.id)
	var crates := []
	for i in 3:
		var pr := w.props.spawn("kitchen_crate", Transform3D(Basis(), Vector3(sp.x - 6, sp.y + 0.5 + i * 0.6, sp.z)), a.id, false)
		if pr != null: crates.append(pr)
	await get_tree().create_timer(1.0).timeout
	for i in crates.size() - 1: w.constraints.add("weld", crates[i].pid, crates[i + 1].pid, {}, a.id)
	# C: builds a tower of 8 and takes most of it down
	var cbase := base + Vector3i(4, 0, 0)
	cbase.y = int(w.voxels.height_at(cbase.x, cbase.z))
	for i in 8: w.voxels.set_block(cbase + Vector3i(0, i, 0), stone, c.id)
	# B: a car, thrown through the air with B driving
	var car := w.props.spawn("vehicle_car_hatchback", Transform3D(Basis(), b.position + Vector3(1.5, 1.0, 0)), b.id, false)
	_check(car != null and w.vehicles.enter(b, car), "B sits in a car")
	await get_tree().create_timer(1.0).timeout
	car.linear_velocity = Vector3(14, 0, 0)   # fast on the ground first: only ground speed counts
	await get_tree().create_timer(0.5).timeout
	car.global_position += Vector3(0, 9.0, 0)
	car.linear_velocity = Vector3(30, 0, 0)
	# A crate frozen in the air is not a structure
	var floater := w.props.spawn("kitchen_crate", Transform3D(Basis(), Vector3(sp.x - 12, sp.y + 14.0, sp.z + 6)), c.id, false)
	if floater != null: floater.freeze = true
	await get_tree().create_timer(1.2).timeout
	for i in range(2, 8): w.voxels.set_block(cbase + Vector3i(0, i, 0), 0, c.id)
	await get_tree().create_timer(2.5).timeout
	var aw := mode.mx.awards
	_check(float(aw.height.get(a.id, 0.0)) >= 9.0, "A's tower counts %.1f m" % float(aw.height.get(a.id, 0.0)))
	_check(float(aw.speed.get(b.id, 0.0)) >= 10.0, "B's car reached %.0f m/s" % float(aw.speed.get(b.id, 0.0)))
	_check(float(aw.height.get(c.id, 0.0)) < 9.0, "a crate frozen in mid-air is not a tower (%.1f m)" % float(aw.height.get(c.id, 0.0)))
	_check(float(aw.speed.get(b.id, 0.0)) < 25.0, "the speed is the ground speed, not the fall (%.0f m/s)" % float(aw.speed.get(b.id, 0.0)))
	_check(float(aw.air.get(b.id, 0.0)) >= 0.5, "B's car was in the air %.1f s" % float(aw.air.get(b.id, 0.0)))
	_check(int(aw.welds.get(a.id, 0)) >= 2, "A's stack has %d welds" % int(aw.welds.get(a.id, 0)))
	_check(float(aw.collapse.get(c.id, 0.0)) >= 4.0, "C's tower fell %.1f m" % float(aw.collapse.get(c.id, 0.0)))
	Game.services._command(9999, admin, "/awards")
	var st: Dictionary = mode.state().mx.awards
	_check(st.lines.size() == 5 and st.voting, "five awards, and the vote is open (%s)" % str(st.lines))
	_check(str(st.lines[0]).contains("Anna") and str(st.lines[1]).contains("Ben") and str(st.lines[4]).contains("Cyd"), "the right builders won")
	var rec: Dictionary = Game.services.records.server
	_check(rec.has("%s|sandbox|award_height" % Game.map_id) and rec["%s|sandbox|award_height" % Game.map_id].name == "Anna", "the winners are in the server records")
	_check(rec.size() >= 5, "all five records were written (%d)" % rec.size())
	aw.vote(a.id, a.id)
	_check(aw.votes.is_empty(), "nobody can vote for themselves")
	_check(aw.voting, "the vote is open for the clients")
	_check(await _until(func(): return not aw.voting, 15.0), "the vote ends when all three clients have voted from their own processes")
	_check(str(aw.lines.back()).begins_with("Best build: Anna (2 votes)"), "A is the best build (%s)" % aw.lines.back())
	_check(rec.has("%s|sandbox|award_votes" % Game.map_id), "the best build is a server record")
	await get_tree().create_timer(1.5).timeout   # the clients read the result lines
	print("[l1] ", "PASS" if fails == 0 else "FAIL", " l1_awards_server")
	get_tree().quit(0 if fails == 0 else 1)
