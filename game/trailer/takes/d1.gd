extends TrailerShot
## D1 (2.5 s): Overpass (Slipstream, expert). A runner surfs the last ramps of the fifth run, leaves the lip, flies the gap at about 30 m/s and lands on the next ramp.
## The run is the game's own surf simulation (SSim) driven by its own autopilot (SAuto, the one the tests use): the whole run is simulated in setup, the
## stretch with the two longest flights is played back with a runner (the game's human character in its surf pose) at the simulated position every frame.
## Camera: a chase camera 3 to 4 m behind and a little to the west, wide lens that widens with speed, which lags in the gaps so that the runner outpaces it.
const FIRST_TICK := 2692          ## tick of the run at shot time -0.5 (stage 4: flights at 2714-2745 and 2767-2800)
var P := PackedVector3Array()
var V := PackedVector3Array()
var runner: TrailerPuppet
var _yaw := 0.0
var _fov_now := 85.0

func setup() -> void:
	rig.park_local(Vector3(64, 70, 64))
	rig.sun(58.0, 130.0)
	var m: SurfBase = Registry.new_map("surf_over")
	var c := m.course()
	var sim := SSim.new(c)
	var auto := SAuto.new(c)
	var done := false
	var t := 0
	while t < 60 * 60 and not done:
		var inp := auto.inputs(sim)
		var ev := sim.tick(SLog.keys_from(inp.move, false, false, false), SLog.quant_yaw(inp.yaw))
		P.append(sim.st.pos); V.append(sim.st.vel)
		t += 1
		for e in ev: if e.k == SSim.FINISH: done = true
	print("[d1] simulated ", P.size(), " ticks; at the first tick ", P[FIRST_TICK], " vel ", V[FIRST_TICK], " speed ", V[FIRST_TICK].length())
	var i0 := FIRST_TICK
	runner = rig.puppet(1, P[i0], 0.0, 3)
	runner.flags_now |= PMsg.F_SURF
	_yaw = atan2(-V[i0].x, -V[i0].z)
	await rig.wait(1.0)

func _idx(t: float) -> float: return float(FIRST_TICK) + (t + 0.5) * 60.0

func _p(i: float) -> Vector3:
	var k := clampf(i, 0.0, float(P.size() - 2))
	return P[int(k)].lerp(P[int(k) + 1], k - floorf(k))

func _v(i: float) -> Vector3:
	var k := clampf(i, 0.0, float(V.size() - 2))
	return V[int(k)].lerp(V[int(k) + 1], k - floorf(k))

func camera() -> void:
	cam = rig.path().pos_fn(func(_u: float, t: float) -> Vector3:
		var i := _idx(t)
		var lag := lerpf(2.0, 16.0, CamPath.shape((t - 0.3) / 0.8, CamPath.SMOOTH)) - 12.0 * CamPath.shape((t - 1.7) / 0.8, CamPath.SMOOTH)
		var tgt := _p(i - lag)
		var vel := _v(i - lag)
		var dir := Vector3(vel.x, 0.0, vel.z)
		dir = dir.normalized() if dir.length() > 0.5 else Vector3(0, 0, -1)
		var right := dir.cross(Vector3.UP)
		return tgt - dir * 3.0 - right * 0.2 + Vector3(0.0, 3.0, 0.0)
	).look_at(func() -> Vector3:
		var vv := _v(_idx(rig.t)); vv.y = 0.0
		return _p(_idx(rig.t)) + Vector3(0.0, 0.9, 0.0) + (vv.normalized() * 3.0 if vv.length() > 0.5 else Vector3.ZERO)
	).lens(85.0)
	cam._fov = func(_u: float, _t: float) -> float: return _fov_now

func frame(t: float, _dt: float) -> void:
	if runner == null: return
	var i := _idx(t)
	var p := _p(i)
	var v := _v(i)
	var sp := Vector2(v.x, v.z).length()
	if sp > 1.0: _yaw = lerp_angle(_yaw, atan2(-v.x, -v.z), 0.35)
	runner.position = p; runner.pos = p; runner.yaw = _yaw
	runner.flags_now |= PMsg.F_SURF
	_fov_now = 80.0 + clampf((v.length() - 18.0) * 0.6, 0.0, 12.0)
