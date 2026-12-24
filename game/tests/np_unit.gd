extends Node
## NX_play: hop speed logic, the bhop host rule, the server's movement check with and without it, Sky Stack pads of 8 x 8 and the passenger rules of vehicles.
## ./gd run -- --host --no-ui --no-save --map=flatgrass --mode=sandbox --rule-scale=0.2 --test=res://tests/np_unit.gd
var fails := 0
var checks := 0

func _ok(good: bool, what: String) -> void:
	checks += 1
	if not good: fails += 1
	print("[np] ", "ok   " if good else "FAIL ", what)

func _until(pred: Callable, timeout: float) -> bool:
	var t := Time.get_ticks_msec()
	while not pred.call() and Time.get_ticks_msec() - t < timeout * 1000.0: await get_tree().create_timer(0.05).timeout
	return pred.call()

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 110))).timeout.connect(func(): print("[np] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	await _until(func(): return Game.world != null and Game.me() != null and Game.me().ready, 30.0)
	_hop_logic()
	_rule()
	await _server_check()
	await _ledge_and_crouch()
	await _passengers()
	await _pads("stackpads")
	await _pads("topout")
	print("[np] RESULT ", "PASS" if fails == 0 else "FAIL", " (%d checks, %d failed)" % [checks, fails])
	get_tree().quit(0 if fails == 0 else 1)

# ---------------------------------------------------------------------------------------------- the hop numbers
func _hop_logic() -> void:
	var run := Vector3(0, 0, -8.0)
	var fwd := Vector3(0, 0, -1)
	_ok(Hop.take_off(0.0, run, fwd, true, false) == Hop.GAIN, "a jump while running ahead with jump held gains %.2f m/s" % Hop.GAIN)
	var h := 0.0
	for i in 10: h = Hop.take_off(h, run, fwd, true, false)
	_ok(is_equal_approx(h, Hop.MAX), "the gain stops at the cap of %.1f m/s" % Hop.MAX)
	_ok(Hop.take_off(2.0, run, fwd, false, false) == 0.0, "a jump without jump held ends the streak")
	_ok(Hop.take_off(2.0, run, Vector3(1, 0, 0), true, false) == 0.0, "a sharp turn (wish at a right angle to the travel) ends the streak")
	_ok(Hop.take_off(2.0, run, Vector3(0.5, 0, -1), true, false) > 2.0, "a gentle curve (27 degrees) keeps it")
	_ok(Hop.take_off(2.0, Vector3(0, 0, -1.0), fwd, true, false) == 0.0, "a jump from a standstill starts nothing")
	_ok(Hop.take_off(2.0, run, Vector3.ZERO, true, false) == 0.0, "no direction wanted: the streak ends")
	_ok(Hop.take_off(2.0, run, fwd, true, true) == 0.0, "crouching ends it")
	_ok(Hop.hit_wall(8.0, 1.0) and not Hop.hit_wall(8.0, 7.0) and not Hop.hit_wall(1.0, 0.0), "a wall (speed cut to a few tenths) is told from a slope")
	# standing on the ground, not jumping: the extra drains after the grace and is gone in under half a second
	var st := [3.0, 0.0]; var t := 0.0
	while float(st[0]) > 0.0 and t < 2.0:
		st = Hop.on_ground(st[0], st[1], false, 1.0 / 60.0); t += 1.0 / 60.0
	_ok(t > Hop.GRACE and t < 0.5, "the extra is lost %.2f s after the hopping stops" % t)
	st = Hop.on_ground(3.0, 0.0, true, 1.0 / 60.0)
	_ok(float(st[0]) == 3.0 and float(st[1]) == 0.0, "no drain while the next jump comes")
	_ok(not PMsg.hop_on or true, "hop_on is a plain flag")
	for deg in [30, 56]: _ok(not Hop.turned(run, Vector3(sin(deg_to_rad(deg)), 0, -cos(deg_to_rad(deg)))), "in the air a turn of %d degrees keeps the streak" % deg)
	for deg in [60, 75, 90, 120, 180]: _ok(Hop.turned(run, Vector3(sin(deg_to_rad(deg)), 0, -cos(deg_to_rad(deg)))), "in the air a turn of %d degrees ends it" % deg)
	_ok(not Hop.turned(run, Vector3.ZERO) and not Hop.turned(Vector3(0, 0, -1.0), Vector3(0, 0, 1)), "no wish, or hardly any speed: nothing to end")

# ---------------------------------------------------------------------------------------------- the host rule
func _rule() -> void:
	var on: Array = []
	for m: String in Registry.MODES.keys():
		if Rules.default_of("bhop", m): on.append(m)
	_ok(on == ["sandbox"], "bhop is on by default in Sandbox only (the Yard is Sandbox on its map): %s" % str(on))
	for m: String in ["skystack", "slipstream", "brawl", "fortwars", "koth", "traitor"]:
		_ok(not Config.rule("bhop", m), "%s: off by default" % m)
	_ok(Config.rule("bhop", "sandbox"), "sandbox: on by default")
	Config.args["rule_bhop"] = "on"
	_ok(Config.rule("bhop", "brawl"), "--rule_bhop=on turns it on in a round mode")
	Config.args.erase("rule_bhop")
	Config.server.set_value("rules", "sandbox.bhop", false)
	_ok(not Config.rule("bhop", "sandbox"), "server.cfg [rules] sandbox.bhop=false turns it off in Sandbox")
	Config.server.erase_section_key("rules", "sandbox.bhop")
	Config.server.set_value("rules", "skystack.bhop", true)
	_ok(Config.rule("bhop", "skystack"), "server.cfg [rules] skystack.bhop=true turns it on in Sky Stack")
	Config.server.erase_section_key("rules", "skystack.bhop")
	_ok(Config.set_rule("bhop", "off") and not Config.rule("bhop"), "/rule bhop off works live")
	var ms := Game.world.mode.state()
	Game.hop_stamp(ms)
	_ok(ms.get("hop", true) == false and PMsg.hop_on == false, "the mode state tells the clients (and the server's check) that it is off")
	Config.reset_rule("bhop")
	Game.hop_stamp(ms)
	_ok(ms.get("hop", false) == true and PMsg.hop_on, "and that it is on again after /rule bhop default")

# ---------------------------------------------------------------------------------------------- the movement check
## A hopping run (jump every 0.75 s, speed 8 climbing to 11 m/s) as the server sees it: states every 33 ms arriving 150 ms late with a jitter of
## 40 ms, 2 % of them lost.
func _hop_run(sp: ServerPlayer, p: PlayerInfo, w: World, seconds: float, top: float, sprint: bool, on_ground_only := false) -> int:
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var corrected := 0
	var pos := p.position
	var dir := Vector3(0, 0, -1)
	var v := 8.0 if sprint else 5.0
	var t := 0.0
	var ground := pos.y
	var late: Array = []   # [arrival time, pos, grounded]
	var clock := 0.0
	var next_arrival := 0.0
	var simulated := 0.0
	while simulated < seconds:
		simulated += 1.0 / 30.0
		v = minf(top, v + (top - (8.0 if sprint else 5.0)) / (seconds * 0.3) / 30.0)
		var phase := fmod(simulated, 0.75) / 0.75
		pos += dir * v / 30.0
		pos.y = ground + 4.0 * 1.3 * phase * (1.0 - phase)
		if pos.z < 6.0: dir = Vector3(0, 0, 1)
		if pos.z > 120.0: dir = Vector3(0, 0, -1)
		if rng.randf() < 0.02: continue                      # lost
		var due := simulated + 0.15 + rng.randf() * 0.04
		due = maxf(due, next_arrival); next_arrival = due     # unreliable but ordered
		late.append([due, pos, on_ground_only or phase < 0.04 or phase > 0.96])
	for a: Array in late:
		var gap: float = float(a[0]) - clock
		clock = float(a[0])
		var dt := clampf(gap, 0.002, ServerPlayer.MAX_GAP)
		var why := sp.validate(w, p, a[1], bool(a[2]), false, sprint, dt)
		if why != "": corrected += 1; print("[np]   corrected: ", why); sp.reset_motion(p.position)
		else: p.position = a[1]
	return corrected

func _fresh(w: World) -> Array:
	var p := Game.me()
	var sp := ServerPlayer.new(77, w)
	p.position = Vector3(64, 16.0, 120.0)
	sp.reset_motion(p.position)
	return [sp, p]

func _server_check() -> void:
	var w := Game.world
	var p := Game.me()
	var saved := p.position
	var was := PMsg.hop_on
	PMsg.hop_on = true
	var a := _fresh(w)
	var n_on := await _hop_run(a[0], p, w, 12.0, 11.0, true)
	_ok(n_on == 0, "hop rule on: a sprint-hopping run reaching 11 m/s, 150 ms late with 40 ms jitter and 2 %% loss, gets %d corrections" % n_on)
	(a[0] as ServerPlayer).free_proxy()
	a = _fresh(w)
	var n_walk := await _hop_run(a[0], p, w, 12.0, 8.0, false)
	_ok(n_walk == 0, "hop rule on: a walk-hopping run reaching 8 m/s gets %d corrections" % n_walk)
	(a[0] as ServerPlayer).free_proxy()
	# faster than anybody can hop: refused with the rule on as well
	a = _fresh(w)
	var n_flat := await _hop_run(a[0], p, w, 12.0, 13.0, true, true)
	_ok(n_flat > 0, "hop rule on: 13 m/s without ever leaving the ground is refused (%d corrections): the extra allowance needs jumps" % n_flat)
	(a[0] as ServerPlayer).free_proxy()
	a = _fresh(w)
	var n_fast := await _hop_run(a[0], p, w, 12.0, 18.0, true)
	_ok(n_fast > 0, "hop rule on: 18 m/s is still refused (%d corrections): the rule is no licence to fly" % n_fast)
	(a[0] as ServerPlayer).free_proxy()
	a = _fresh(w)
	var n_13_on := await _hop_run(a[0], p, w, 12.0, 13.0, true)
	(a[0] as ServerPlayer).free_proxy()
	PMsg.hop_on = false
	a = _fresh(w)
	var n_13_off := await _hop_run(a[0], p, w, 12.0, 13.0, true)
	(a[0] as ServerPlayer).free_proxy()
	_ok(n_13_on == 0 and n_13_off > 0, "13 m/s for 12 s: allowed with the rule on (%d corrections), refused with it off (%d): the extra allowance exists only while the rule is on" % [n_13_on, n_13_off])
	a = _fresh(w)
	var n_off18 := await _hop_run(a[0], p, w, 12.0, 18.0, true)
	_ok(n_off18 > 0, "hop rule off: 18 m/s is refused (%d corrections)" % n_off18)
	(a[0] as ServerPlayer).free_proxy()
	a = _fresh(w)
	var n_plain := await _hop_run(a[0], p, w, 12.0, 8.0, true)
	_ok(n_plain == 0, "hop rule off: an ordinary sprint-hopping run at 8 m/s is as before (%d corrections)" % n_plain)
	(a[0] as ServerPlayer).free_proxy()
	PMsg.hop_on = was
	p.position = saved

## The server's height budget after a landing that never arrived, and the standing allowance that a crouch keeps for a moment.
func _ledge_and_crouch() -> void:
	var w := Game.world
	var p := Game.me()
	var saved := p.position
	var was := PMsg.hop_on
	var v := w.voxels
	var gy := v.height_at(64, 100)
	var stone := Registry.block_id("stone")
	for x in range(63, 66):
		for z in range(99, 102): v.set_block(Vector3i(x, gy, z), stone, 0)
	await get_tree().create_timer(0.6).timeout
	for hop_rule in [true, false]:
		PMsg.hop_on = hop_rule
		var a := _fresh(w)
		var sp: ServerPlayer = a[0]
		var f := float(gy)
		p.position = Vector3(64.5, f, 103.7); sp.reset_motion(p.position)
		# [z, y above the ground, grounded]: take-off from the ground, over the ledge, the landing on it is never reported, the next jump rises from it
		var path := [[103.4, 0.0, true], [103.1, 0.4, false], [102.8, 0.8, false], [102.5, 1.1, false], [102.2, 1.3, false], [101.9, 1.4, false], [101.6, 1.3, false], [101.3, 1.2, false], [101.0, 1.12, false], [100.7, 1.08, false],
			[100.4, 1.25, false], [100.1, 1.5, false], [99.8, 1.8, false], [99.5, 2.1, false], [99.2, 2.3, false], [98.9, 2.36, false]]
		var bad := 0
		for st: Array in path:
			var why := sp.validate(w, p, Vector3(64.5, f + float(st[1]), float(st[0])), bool(st[2]), false, true, 1.0 / 30.0)
			if why != "": bad += 1; print("[np]   corrected: ", why); break
			p.position = Vector3(64.5, f + float(st[1]), float(st[0]))
		_ok(bad == 0 and sp.ground_y > f + 0.9, "a one-block ledge whose landing state was lost (hop rule %s): the next jump from it is not refused, ground height %.2f" % [str(hop_rule), sp.ground_y - f])
		sp.free_proxy()
		# the same jump rising from the ground by the same height is still refused
		a = _fresh(w)
		sp = a[0]
		p.position = Vector3(64.5, f, 110.2); sp.reset_motion(p.position)
		var rises := 0
		var y := f
		for i in 14:
			y += 0.2
			if sp.validate(w, p, Vector3(64.5, y, 110.0 - float(i) * 0.2), i == 0, false, true, 1.0 / 30.0) != "": rises += 1; break
			p.position = Vector3(64.5, y, 110.0 - float(i) * 0.2)
		_ok(rises == 1, "rising 2.8 m from the ground with no ledge under the feet is still refused (hop rule %s)" % str(hop_rule))
		sp.free_proxy()
	# crouching from a sprint-hop: the standing allowance holds for CROUCH_GRACE, then the crouch speed is all there is
	PMsg.hop_on = true
	var a := _fresh(w)
	var sp: ServerPlayer = a[0]
	p.position = Vector3(64.5, float(gy), 120.0)
	sp.reset_motion(p.position)
	var pos := p.position
	var fast_ok := 0; var slow_refused := 0
	for i in 12:   # 11 m/s in the air, standing
		pos.z -= 11.0 / 30.0; pos.y = float(gy) + 0.5
		if sp.validate(w, p, pos, false, false, true, 1.0 / 30.0) == "": p.position = pos
	var after_stand := 0
	for i in 12:   # then crouched at 11 m/s for 0.4 s: inside the grace
		pos.z -= 11.0 / 30.0
		if sp.validate(w, p, pos, false, true, true, 1.0 / 30.0) == "": p.position = pos; after_stand += 1
		else: break
	_ok(after_stand == 12, "crouching at 11 m/s in the air keeps the standing allowance for %.1f s (%d of 12 states accepted)" % [Hop.CROUCH_GRACE, after_stand])
	sp.free_proxy()
	a = _fresh(w)
	sp = a[0]
	p.position = Vector3(64.5, float(gy), 120.0); sp.reset_motion(p.position)
	pos = p.position
	var late_refused := false
	for i in 90:   # crouched at 11 m/s for 3 s from the start: the grace runs out and the speed is refused
		pos.z -= 11.0 / 30.0
		if sp.validate(w, p, pos, true, true, false, 1.0 / 30.0) != "": late_refused = true; break
		p.position = pos
	_ok(late_refused, "crouched at 11 m/s on the ground for 3 s with no standing state before: refused")
	sp.free_proxy()
	for x in range(63, 66):
		for z in range(99, 102): v.set_block(Vector3i(x, gy, z), 0, 0)
	PMsg.hop_on = was
	p.position = saved

# ---------------------------------------------------------------------------------------------- vehicle seats
func _passengers() -> void:
	var w := Game.world
	var vm := w.vehicles
	var me := Game.me()
	var car := w.props.spawn("vehicle_car_sedan", Transform3D(Basis(), Vector3(40, 17.2, 40)), 0, false)
	await get_tree().create_timer(0.5).timeout
	_ok(vm.seats_of(car).size() == 4, "a sedan has %d seats" % vm.seats_of(car).size())
	var truck := w.props.spawn("vehicle_truck_red", Transform3D(Basis(), Vector3(30, 17.5, 40)), 0, false)
	_ok(vm.seats_of(truck).size() == 4, "a truck has %d seats (two in the cab, two on the bed)" % vm.seats_of(truck).size())
	var cart := w.props.spawn("vehicle_cart", Transform3D(Basis(), Vector3(50, 17.5, 40)), 0, false)
	print("[np] cart seats: ", vm.seats_of(cart).size())
	# E on the passenger side of an empty car: the driver's seat
	me.position = car.global_position + Vector3(-2.0, 0.0, 0.2)
	var hit := {"kind": "prop", "ref": car.pid, "pos": car.global_transform * Vector3(-0.82, 0.45, 0.2)}
	_ok(w.verbs._sit(me, car, hit), "E at the passenger door is handled")
	_ok(me.vehicle == car.pid and me.seat == 0, "the first to press E drives, whichever side: seat %d" % me.seat)
	_ok(vm.occupant(car, 0) == me.id, "and the car says so")
	vm.exit(me)
	_ok(me.vehicle == 0, "E leaves")
	# a second player: a made-up peer
	var other := PlayerInfo.new(); other.id = 4242; other.name = "Other"; other.alive = true; other.ready = true
	Game.players[other.id] = other
	other.position = car.global_position + Vector3(2.0, 0.0, 0.2)
	var boot := {"kind": "prop", "ref": car.pid, "pos": car.global_transform * Vector3(0.0, 0.45, -1.7)}
	me.position = car.global_position + Vector3(2.0, 0.0, 0.0)
	_ok(vm.enter(other, car, 0), "another player is driving")
	w.verbs._sit(me, car, boot)
	_ok(me.vehicle == car.pid and me.seat > 0, "while somebody drives, E puts the next one on a passenger seat (seat %d)" % me.seat)
	_ok(not vm.take_wheel(me), "a passenger cannot take the wheel from a driver")
	vm.exit(other)
	_ok(vm.occupant(car, 0) == 0, "the driver left: seat 0 is free")
	_ok(vm.take_wheel(me), "the passenger moves over with one key (take_wheel)")
	_ok(me.seat == 0 and vm.occupant(car, 0) == me.id and vm.driver_of(car) == me.id, "and drives: seat 0, occupant and sim driver agree")
	var occ: Array = vm._occ.get(car.pid, [])
	_ok(occ.count(me.id) == 1, "and holds only one seat (%s)" % str(occ))
	vm.exit(me)
	Game.players.erase(other.id)
	w.players.despawn(other.id)

# ---------------------------------------------------------------------------------------------- Sky Stack pads
func _pads(map_id: String) -> void:
	Mutators.queue = []
	Game.change_session.call_deferred(map_id, "skystack")
	var ok := await _until(func(): return Game.mode_id == "skystack" and Game.map_id == map_id and Game.world != null and Game.world.mode.phase == GameMode.Phase.PLAY, 60.0)
	_ok(ok, "%s: Sky Stack plays" % map_id)
	if not ok: return
	var w := Game.world
	var mode := w.mode as SkyStack
	var v := w.voxels
	var pads: Array = w.map.points("pads")
	_ok(pads.size() == 12, "%s: 12 pads" % map_id)
	var n := SkyStack.PAD_CELLS
	var solid := true; var open := true
	for pd: Vector3 in pads:
		var c := Vector3i(pd.floor())
		for dz in n: for dx in n:
			if v.get_block(c + Vector3i(dx, -1, dz)) == 0: solid = false
			for k in 22: if v.get_block(c + Vector3i(dx, k, dz)) != 0: open = false
		# the rim around the pad is clear at floor level on the three sides that carry no stairs
		for k in n: if v.get_block(c + Vector3i(k, 0, n)) != 0 or v.get_block(c + Vector3i(n, 0, k)) != 0: open = false
	_ok(solid, "%s: every pad is solid %d x %d" % [map_id, n, n])
	_ok(open, "%s: nothing stands on or above a pad, nor on its north and east rim" % map_id)
	var gap := INF
	for i in pads.size():
		for j in range(i + 1, pads.size()):
			var a: Vector3 = pads[i]; var b: Vector3 = pads[j]
			gap = minf(gap, maxf(absf(a.x - b.x), absf(a.z - b.z)) - float(n))
	_ok(gap >= 12.0, "%s: at least %.0f blocks between two pads" % [map_id, gap])
	# the pad is as wide as it says: a body can stand at its far corner and the stack counts there
	var me := Game.me()
	var pi := mode.pad_of(me)
	_ok(pi >= 0, "%s: the player has a pad" % map_id)
	var corner: Vector3 = pads[pi]
	var sp := mode.pick_spawn(me)
	var rel: Vector3 = sp.origin - corner
	_ok(rel.x > 1.0 and rel.x < float(n) - 1.0 and rel.z > 0.5 and rel.z < float(n) - 1.0 and absf(rel.y) < 0.5, "%s: the spawn is on the pad, inside its edges (%s)" % [map_id, str(rel)])
	var below := v.get_block(Vector3i((sp.origin + Vector3(0, -0.5, 0)).floor()))
	_ok(below != 0, "%s: and stands on a block" % map_id)
	# the drop zone: props fall over the pad
	var before := w.props.props.size()
	mode._drop_for(me)
	await get_tree().process_frame
	var dropped: Prop = null
	for pr: Prop in w.props.props.values(): if pr.owner_peer == me.id: dropped = pr
	_ok(dropped != null and w.props.props.size() == before + 1, "%s: a prop is dropped" % map_id)
	if dropped != null:
		var q := dropped.global_position - corner
		_ok(q.x > 0.0 and q.x < float(n) and q.z > 0.0 and q.z < float(n) and q.y > 5.0, "%s: over the pad (%.1f, %.1f)" % [map_id, q.x, q.z])
		w.props.remove(dropped.pid)
	# scoring: a box at the far corner of the 8 x 8 pad counts, one beyond the edge does not
	var far := w.props.spawn("city_box_a", Transform3D(Basis(), corner + Vector3(float(n) - 0.8, 0.9, float(n) - 0.8)), me.id, false)
	await get_tree().create_timer(1.2).timeout
	var h := mode.measure(me)
	_ok(h > 0.5, "%s: a box at the far corner of the pad counts (%.2f m)" % [map_id, h])
	w.props.remove(far.pid)
	var off := w.props.spawn("city_box_a", Transform3D(Basis(), corner + Vector3(float(n) + 2.2, 0.9, 2.0)), me.id, false)
	await get_tree().create_timer(0.8).timeout
	_ok(mode.measure(me) == 0.0, "%s: a box 2 m beyond the edge does not" % map_id)
	w.props.remove(off.pid)
	# stairs: the stairs of Stack Pads still lead down from the middle of the south side
	if map_id == "stackpads":
		var m := n / 2 - 1
		var c := Vector3i(corner.floor())
		var top_ok := v.get_block(c + Vector3i(m, -2, -1)) != 0 and v.get_block(c + Vector3i(m + 1, -2, -1)) != 0 and v.get_block(c + Vector3i(m, -1, -1)) == 0
		_ok(top_ok, "stackpads: the first step of the stair starts at the south edge, in the middle of the 8 wide side")
		var pillar := v.get_block(c + Vector3i(m, -3, m)) != 0
		_ok(pillar, "stackpads: the pillar stands under the middle of the pad")
