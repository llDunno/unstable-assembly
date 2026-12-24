extends Node
## Surf movement simulation tests (headless, no networking): ./gd run -- --no-ui --no-save --test=res://tests/s_sim.gd
## Steep ramp: strafing gains speed, wrong strafing loses it, no sticking at seams, identical results at 30/60/144 fps.
var fails := 0

func _ready() -> void:
	await get_tree().process_frame
	_energy()
	_strafe()
	_seams()
	_fps()
	print("[test] ", "PASS s_sim" if fails == 0 else "FAIL s_sim (%d)" % fails)
	get_tree().quit(1 if fails else 0)

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

## A wide slab tilted `roll` degrees across, descending `pitch` along the travel line (a single surf ramp).
static func slab_course(roll := 55.0, pitch := 12.0, length := 160.0, width := 120.0) -> SCourse:
	var c := SCourse.new(); c.vmax = 60.0
	var s := SCourse.new_stage(Vector3(0, 60, 0), 0.0, Vector3(0, -500, 0), Vector3(2, 2, 2), -400.0)
	s.pieces.append(SCourse.ramp(Vector3(0, 40, 0), 0.0, length, width, roll, pitch))
	c.stages.append(s)
	return c

## n chained chutes (V shaped, so the player cannot slide off), each `length` long, turning `joint_yaw` degrees at each joint.
static func chute_course(n: int, length: float, pitch: float, joint_yaw := 0.0) -> SCourse:
	var c := SCourse.new(); c.vmax = 60.0
	var s := SCourse.new_stage(Vector3(0, 60, 0), 0.0, Vector3(0, -500, 0), Vector3(2, 2, 2), -400.0)
	var b := SBuild.new().at(Vector3(0, 40, 0), 0.0, pitch)
	for i in n: b.chute(length, joint_yaw, 55.0, 8.0)
	s.pieces.append_array(b.done())
	c.stages.append(s)
	return c

static func fresh(c: SCourse, pos: Vector3, vel: Vector3) -> SSim:
	var sim := SSim.new(c)
	sim.st.pos = pos; sim.st.vel = vel
	return sim

func _energy() -> void:
	var sim := fresh(slab_course(), Vector3(-4, 40.0, -1), Vector3(0, 0, -12))
	var e0 := -1.0; var maxe := 0.0; var touched := 0
	for i in 300:
		sim.tick(0, 0)
		if not sim.st.touching: continue
		touched += 1
		var e := 0.5 * sim.st.vel.length_squared() + SurfMove.GRAVITY * sim.st.pos.y
		if e0 < 0.0: e0 = e
		maxe = maxf(maxe, e - e0)
	_check(touched > 100 and maxe < 0.05, "energy never rises on a straight ramp without input (%d ticks in contact, max rise %.4f J/kg)" % [touched, maxe])

## Rides the slab for `ticks`; yaw changes by `turn` radians per tick while `key` is held. Returns the final speed.
func _ride(turn: float, key: int, ticks := 150) -> float:
	var sim := fresh(slab_course(), Vector3(8, 41.0, -1), Vector3(0, 0, -20))
	var yaw := 0.0
	for i in ticks:
		sim.tick(key, SLog.quant_yaw(yaw))
		yaw += turn
	return sim.st.vel.length()

func _strafe() -> void:
	var none := _ride(0.0, 0)
	var fwd := _ride(0.0, SLog.FWD)
	var best := 0.0; var worst := 1e9; var best_cfg := ""; var worst_cfg := ""
	for key in [SLog.LEFT, SLog.RIGHT]:
		for turn in [-0.016, -0.008, 0.008, 0.016]:
			var v := _ride(turn, key)
			if v > best: best = v; best_cfg = "key %d turn %.3f" % [key, turn]
			if v < worst: worst = v; worst_cfg = "key %d turn %.3f" % [key, turn]
	var back := _ride(0.0, SLog.BACK)
	print("[test] ramp speeds after 2.5 s: none %.2f, forward %.2f, best strafe %.2f (%s), worst strafe %.2f (%s), back %.2f" % [none, fwd, best, best_cfg, worst, worst_cfg, back])
	_check(best > none + 0.4, "correct air-strafing on the ramp gains speed")
	_check(back < none - 1.0 and worst <= none + 0.01, "holding back loses speed, wrong-way strafing never gains")
	_check(absf(fwd - none) < 0.5, "holding only forward does not gain speed")
	# free air: pure strafe test
	var a := _air(0.0, SLog.FWD); var g := _air(0.013, SLog.LEFT); var w := _air(0.0, SLog.BACK)
	print("[test] air speeds after 1 s at 20 m/s: forward %.2f, turn+strafe %.2f, back %.2f" % [a, g, w])
	_check(g > a + 0.2 and w < a - 5.0, "in the air: strafe with the turn gains, holding back brakes")

func _air(turn: float, key: int) -> float:
	var sim := fresh(slab_course(), Vector3(0, 300, 0), Vector3(0, 0, -20))
	sim.course.stages[0].kill = -1000.0
	var yaw := 0.0
	for i in 60:
		sim.tick(key, SLog.quant_yaw(yaw)); yaw += turn
	return Vector2(sim.st.vel.x, sim.st.vel.z).length()

func _seams() -> void:
	var c := chute_course(50, 16.0, 0.0)   # level crease: speed only changes at the joints
	var sim := fresh(c, Vector3(0, 41.0, -0.5), Vector3(0, -1, -30))
	var lowest := 99.0; var sp0 := -1.0
	for i in 1500:
		sim.tick(0, 0)
		if sim.st.touching and sp0 < 0.0: sp0 = sim.st.vel.length()
		elif sp0 > 0.0: lowest = minf(lowest, sim.st.vel.length())
	var loss := (sp0 - lowest) / sp0
	_check(sim.st.pos.z < -700.0 and sim.st.touching, "slid across 50 coplanar joints (z %.1f)" % sim.st.pos.z)
	_check(loss < 0.001, "speed lost across 50 joints %.3f%% (limit 0.1%%)" % (loss * 100.0))
	# a curve built from 5 degree joints
	var cc := chute_course(40, 3.0, 0.0, 2.0)   # level 80 degree arc of 2 degree joints, radius 86 m
	var sim2 := fresh(cc, Vector3(0, 41.0, -0.5), Vector3(0, -1, -22))
	var touch := 0; var slowest := 99.0; var sp_start := -1.0
	for i in 330:
		sim2.tick(0, 0)
		if sim2.st.touching:
			touch += 1
			if sp_start < 0.0: sp_start = sim2.st.vel.length()
			slowest = minf(slowest, sim2.st.vel.length())
	_check(touch > 300 and slowest > sp_start * 0.97, "an arc of 2 degree joints keeps the player on the surface and 97%% of the speed (%d ticks in contact, %.1f of %.1f m/s)" % [touch, slowest, sp_start])

## Same scripted inputs per tick, driven by render frames of different lengths: identical end state.
func _fps() -> void:
	var results := []
	for fps in [30, 60, 144]:
		var sim := fresh(slab_course(), Vector3(8, 41.0, -1), Vector3(0, 0, -20))
		var acc := 0.0; var tick_i := 0; var yaw := 0.0
		var frames := int(ceil(4.0 * fps))
		for f in frames:
			acc += 1.0 / fps
			while acc >= SurfMove.DT - 1e-9 and tick_i < 240:
				acc -= SurfMove.DT
				sim.tick(SLog.LEFT, SLog.quant_yaw(yaw)); yaw += 0.012; tick_i += 1
		results.append([sim.st.pos, sim.st.vel, tick_i])
	print("[test] fps results: ", results)
	_check(results[0] == results[1] and results[1] == results[2] and results[0][2] == 240, "30, 60 and 144 fps give identical state after 240 ticks")
