extends Node
## NX_play: hop speed over a real connection. The real LocalController of a client holds forward, sprint and jump along a wide curve for 20 s while the server
## sees every movement state 150 ms late (jitter up to 40 ms, kept in order) and 2 % of them are lost. Run through tests/np_hop.sh with the server rule on
## (Sandbox default) and off (--rule_bhop=off): with it on the speed climbs past the sprint speed and the server never corrects the player; with it off the
## speed stays at the sprint speed and the jump height is the same.
const SETUP := 9200          ## C->S [pos, yaw]: the server builds six one-block ledges ahead of pos and puts the sender at pos
const LAG := 0.15
const JITTER := 0.04
const LOSS := 0.02
var role := ""
var test_case := "run"
var expect_on := true
var fails := 0
var checks := 0
var corrections := 0
var _last_corr := 0
var max_speed := 0.0
var max_rise := 0.0
var _ground_y := 0.0
var _t := 0.0
var _running := false
var _speeds: Array = []
var _due := 0.0
var _rng := RandomNumberGenerator.new()
var _lost := 0
var _sent := 0

func _ok(good: bool, what: String) -> void:
	checks += 1
	if not good: fails += 1
	print("[np_hop] ", "ok   " if good else "FAIL ", what)

func _ready() -> void:
	role = "server" if Config.is_dedicated() else "client"
	expect_on = str(Config.args.get("expect", "on")) == "on"
	test_case = str(Config.args.get("case", "run"))
	_rng.seed = 11
	if role == "server":
		Net.on_server(SETUP, _sv_setup, [Proto.V3, Proto.F], 5.0)
		var h: Array = Net._server_h[PMsg.STATE]
		var orig: Callable = h[0]
		h[0] = func(peer: int, d: Array) -> void:
			_sent += 1
			if _rng.randf() < LOSS: _lost += 1; return
			var now := Time.get_ticks_msec() / 1000.0
			var due := maxf(now + LAG + _rng.randf() * JITTER, _due)   # unreliable but ordered: a late one holds back the ones behind it
			_due = due
			await get_tree().create_timer(due - now).timeout
			if orig.is_valid(): orig.call(peer, d)
	else:
		get_tree().create_timer(200.0).timeout.connect(func(): _ok(false, "deadline"); _finish())
		Game.session_ready.connect(func(): _go.call_deferred(), CONNECT_ONE_SHOT)

func _finish() -> void:
	print("[np_hop] RESULT ", "PASS" if fails == 0 else "FAIL", " (%d checks, %d failed)" % [checks, fails])
	get_tree().quit(0 if fails == 0 else 1)

func _sv_setup(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null: return
	var v := Game.world.voxels
	var start: Vector3 = d[0]
	var stone := Registry.block_id("stone")
	var gy := v.height_at(int(start.x), int(start.z))
	for i in 6:
		var z0 := int(start.z) - 14 - 12 * i
		for x in range(int(start.x) - 5, int(start.x) + 6):
			for z in range(z0, z0 + 3): v.set_block(Vector3i(x, gy, z), stone, 0)
	print("[np_hop] server built six ledges from ", start, " ground block row ", gy)
	Game.world.players.teleport(p, Transform3D(Basis(Vector3.UP, d[1]), start))

func _go() -> void:
	await get_tree().create_timer(2.0).timeout
	var l := Game.world.players.local
	var on := PMsg.hop_on
	_ok(on == expect_on, "the server tells the client: hop %s (expected %s)" % [str(on), str(expect_on)])
	match test_case:
		"ledges": await _ledges(l)
		"crouch": await _crouch(l)
		"crouchjump": await _crouch_jump(l)
		"turn": await _turns(l)
		_: await _run(l)

## Hop and sprint over six one-block ledges 12 m apart: every landing is judged by the server at the new height.
func _ledges(l: LocalController) -> void:
	var start := Vector3(64.5, float(Game.world.voxels.height_at(64, 120)), 120.5)
	var top := 0.0
	var landings := 0; var was_air := false
	var worst_z := 0.0
	for pass_no in 3:
		Net.to_server(SETUP, [start, 0.0])
		l.bot = {"move": Vector2.ZERO}
		await get_tree().create_timer(2.0).timeout
		_last_corr = l.corr_echo
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 25000:   # a busy machine runs slower than the clock: the pass ends at the last ledge, not at a time
			await get_tree().physics_frame
			l.bot = {"move": Vector2(0, -1), "sprint": true, "jump": true, "yaw": 0.0}
			if l.corr_echo != _last_corr: corrections += 1; _last_corr = l.corr_echo; print("[np_hop]   pass %d corrected at z %.1f" % [pass_no, l.global_position.z])
			top = maxf(top, l.global_position.y)
			if l.is_on_floor() and was_air: landings += 1
			was_air = not l.is_on_floor()
			if l.global_position.z < 30.0: break
		worst_z = maxf(worst_z, l.global_position.z)
	l.bot = {"move": Vector2.ZERO}
	print("[np_hop] ledges: three passes, slowest ended at z %.1f, highest y %.2f, %d landings, %d corrections" % [worst_z, top, landings, corrections])
	_ok(worst_z < 44.0, "the player got over all six ledges in every pass (z %.1f)" % worst_z)
	_ok(top > start.y + 1.5, "and stood on them (highest %.2f from %.2f)" % [top, start.y])
	_ok(corrections == 0, "the server corrected the player %d times on the ledges" % corrections)
	_finish()

## Hop to full speed, then hold crouch with jump still held: the server allows the standing speed for a moment, the body sheds it in the air.
func _crouch(l: LocalController) -> void:
	_last_corr = l.corr_echo
	var yaw0 := l.yaw
	var t0 := Time.get_ticks_msec()
	var sp_crouch := 0.0
	var t_cr := 0.0
	while Time.get_ticks_msec() - t0 < 12000:
		await get_tree().physics_frame
		var t := (Time.get_ticks_msec() - t0) / 1000.0
		var cr := t > 6.0
		l.bot = {"move": Vector2(0, -1), "sprint": not cr, "jump": true, "crouch": cr, "yaw": yaw0 + 0.4 * minf(t, 6.0)}
		if l.corr_echo != _last_corr: corrections += 1; _last_corr = l.corr_echo; print("[np_hop]   corrected at t=%.2f speed %.1f" % [t, Vector2(l.velocity.x, l.velocity.z).length()])
		if t < 6.0: max_speed = maxf(max_speed, Vector2(l.velocity.x, l.velocity.z).length())
		if cr and t > 6.0 and t_cr == 0.0: t_cr = t; print("[np_hop]   crouch starts at speed %.1f hop %.1f" % [Vector2(l.velocity.x, l.velocity.z).length(), l.hop])
		if t > 10.0: sp_crouch = Vector2(l.velocity.x, l.velocity.z).length()
	l.bot = {"move": Vector2.ZERO}
	print("[np_hop] crouch: top speed before %.2f, crouched speed at the end %.2f, %d corrections" % [max_speed, sp_crouch, corrections])
	if expect_on: _ok(max_speed > 10.0, "hopped up to %.2f m/s before crouching" % max_speed)
	_ok(corrections == 0, "the server corrected the player %d times while crouch-hopping from speed" % corrections)
	_ok(sp_crouch < 3.2, "the crouched body is down to crouch speed (%.2f m/s)" % sp_crouch)
	_finish()

## One sprint jump with crouch pressed in the air keeps its speed until the landing, as it always did: only repeated crouch-hopping sheds speed.
func _crouch_jump(l: LocalController) -> void:
	# A fixed start and direction: from a random spawn (they face outward, four of them straight along an axis) the same distance can end at the wall of the map.
	# Along -X from x 120 the lane at z 64 is free of the ledges the setup builds (they stand in the lane of -Z).
	var yaw := PI / 2.0
	Net.to_server(SETUP, [Vector3(120.5, float(Game.world.voxels.height_at(120, 64)), 64.5), yaw])
	l.bot = {"move": Vector2.ZERO, "yaw": yaw}
	await get_tree().create_timer(2.0).timeout
	_last_corr = l.corr_echo
	var slowest := 99.0
	for n in 4:
		l.bot = {"move": Vector2(0, -1), "sprint": true, "yaw": yaw}
		for i in 90: await get_tree().physics_frame
		l.bot = {"move": Vector2(0, -1), "sprint": true, "jump": true, "yaw": yaw}
		for i in 4: await get_tree().physics_frame
		var frames := 0
		while not l.is_on_floor() and frames < 120:
			l.bot = {"move": Vector2(0, -1), "crouch": true, "yaw": yaw}
			await get_tree().physics_frame
			frames += 1
			if not l.is_on_floor(): slowest = minf(slowest, Vector2(l.velocity.x, l.velocity.z).length())
		print("[np_hop]   crouch jump %d: %d frames in the air, slowest so far %.2f, at x %.1f z %.1f" % [n, frames, slowest, l.global_position.x, l.global_position.z])
		_ok(frames > 15, "jump %d left the ground" % n)
		if l.corr_echo != _last_corr: corrections += 1; _last_corr = l.corr_echo
	l.bot = {"move": Vector2.ZERO}
	_ok(slowest > 7.0, "a crouch jump keeps its speed in the air (slowest %.2f m/s)" % slowest)
	_ok(corrections == 0, "the server corrected the player %d times in crouch jumps" % corrections)
	_finish()

## A turn of the view in the air: past about 57 degrees from the travel direction it ends the streak, at any moment of the jump; a small turn does not.
func _turns(l: LocalController) -> void:
	_last_corr = l.corr_echo
	var yaw := l.yaw
	var cases := [[deg_to_rad(30.0), 0.05, true], [deg_to_rad(90.0), 0.05, false], [deg_to_rad(90.0), 0.35, false], [deg_to_rad(120.0), 0.6, false], [deg_to_rad(180.0), 0.05, false], [deg_to_rad(180.0), 0.35, false], [deg_to_rad(75.0), 0.35, false]]
	for c: Array in cases:
		var ang: float = c[0]; var after: float = c[1]; var keep: bool = c[2]
		# hop straight on (slowly curving, to stay on the map) until the extra is at the cap
		var t0 := Time.get_ticks_msec()
		var took := false
		while true:
			await get_tree().physics_frame
			yaw += 0.003
			l.bot = {"move": Vector2(0, -1), "sprint": true, "jump": true, "yaw": yaw}
			if l.corr_echo != _last_corr: corrections += 1; _last_corr = l.corr_echo
			if Time.get_ticks_msec() - t0 > 2500 and l.hop > 2.9 and not l.is_on_floor() and l.velocity.y > 4.0: break
			if Time.get_ticks_msec() - t0 > 9000: break
		var hop0 := l.hop
		var sp0 := Vector2(l.velocity.x, l.velocity.z).length()
		var t1 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t1 < after * 1000.0:
			await get_tree().physics_frame
			l.bot = {"move": Vector2(0, -1), "sprint": true, "jump": true, "yaw": yaw}
		yaw += ang
		for i in 5:
			await get_tree().physics_frame
			l.bot = {"move": Vector2(0, -1), "sprint": true, "jump": true, "yaw": yaw}
		var hop1 := l.hop
		var sp1 := Vector2(l.velocity.x, l.velocity.z).length()
		print("[np_hop] turn %3.0f deg %.2f s after take-off: hop %.2f -> %.2f, speed %.1f -> %.1f" % [rad_to_deg(ang), after, hop0, hop1, sp0, sp1])
		_ok(hop0 > 2.9, "turn %.0f deg: the streak was at the cap before (%.2f)" % [rad_to_deg(ang), hop0])
		if keep: _ok(hop1 > 2.0, "turn %.0f deg %.2f s after take-off keeps the extra (%.2f)" % [rad_to_deg(ang), after, hop1])
		else: _ok(hop1 < 0.8 and sp1 < 9.5, "turn %.0f deg %.2f s after take-off ends the streak (hop %.2f, speed %.1f m/s)" % [rad_to_deg(ang), after, hop1, sp1])
	l.bot = {"move": Vector2.ZERO}
	_ok(corrections == 0, "the server corrected the player %d times during the turns" % corrections)
	_finish()

func _run(l: LocalController) -> void:
	_last_corr = l.corr_echo
	_ground_y = l.global_position.y
	var yaw0 := l.yaw
	var t0 := Time.get_ticks_msec()
	_running = true
	var jumps := 0; var was_air := false
	while Time.get_ticks_msec() - t0 < 20000:
		await get_tree().physics_frame
		var t := (Time.get_ticks_msec() - t0) / 1000.0
		l.bot = {"move": Vector2(0, -1), "sprint": true, "jump": true, "yaw": yaw0 + 0.5 * t}
		var sp := Vector2(l.velocity.x, l.velocity.z).length()
		if t > 1.0: max_speed = maxf(max_speed, sp)
		if t > 3.0: _speeds.append(sp)
		if l.corr_echo != _last_corr: corrections += 1; _last_corr = l.corr_echo
		if l.is_on_floor(): _ground_y = l.global_position.y
		max_rise = maxf(max_rise, l.global_position.y - _ground_y)
		if not l.is_on_floor() and not was_air: jumps += 1
		was_air = not l.is_on_floor()
		if int(t * 2.0) != int((t - 0.02) * 2.0) and int(t) % 4 == 0 and absf(t - roundf(t)) < 0.03: print("[np_hop]   t=%.0f s speed %.2f hop %.2f" % [t, sp, l.hop])
	var hop_end := l.hop
	# letting go of jump (still running): the extra is gone within a second
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 1200:
		await get_tree().physics_frame
		l.bot = {"move": Vector2(0, -1), "sprint": true, "jump": false, "yaw": l.yaw}
	var after_stop := Vector2(l.velocity.x, l.velocity.z).length()
	l.bot = {"move": Vector2.ZERO}
	var avg := 0.0
	for s: float in _speeds: avg += s
	avg /= maxf(1.0, _speeds.size())
	print("[np_hop] %d jumps, top speed %.2f m/s, average after 3 s %.2f m/s, highest rise %.2f m, %d corrections" % [jumps, max_speed, avg, max_rise, corrections])
	_ok(corrections == 0, "the server corrected the player %d times (150 ms late, 2 %% loss)" % corrections)
	_ok(max_rise > 1.0 and max_rise < 1.45, "the jump is as high as before (%.2f m, the normal jump is 1.3 m)" % max_rise)
	if expect_on:
		_ok(hop_end > 2.9, "hop on: still hopping at the end the extra speed is at the cap (%.2f)" % hop_end)
		_ok(l.hop == 0.0 and after_stop < 8.2, "hop on: 1.2 s after letting go of jump the extra is gone (hop %.2f, speed %.2f)" % [l.hop, after_stop])
		_ok(max_speed > 10.0, "hop on: the speed climbs beyond the sprint speed of 8 (top %.2f m/s)" % max_speed)
		_ok(max_speed < 11.6, "hop on: and stops at the cap (top %.2f m/s)" % max_speed)
	else:
		_ok(max_speed < 8.4, "hop off: the speed stays at the sprint speed (top %.2f m/s)" % max_speed)
	_finish()
