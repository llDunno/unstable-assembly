extends Node
## Ramp editor data tests: ./gd run -- --no-ui --no-save --test=res://tests/s_lab.gd
## A program builds a course, a share code round-trips, hostile input is clamped, the autopilot finishes the demo course.
var fails := 0

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

func _ready() -> void:
	await get_tree().process_frame
	var prog := SLab.demo()
	var c := SLab.build(prog)
	_check(c != null and c.stage_count() == 1, "the demo program builds one stage")
	var code := SLab.share_code(prog)
	var back := SLab.from_share_code(code)
	_check(not back.is_empty() and back.items.size() == prog.items.size() and SLab.build(back).stages[0].pieces.size() == c.stages[0].pieces.size(), "share code round-trips (%d characters)" % code.length())
	_check(SLab.from_share_code("SURF1:AAAA").is_empty() and SLab.from_share_code("nonsense").is_empty(), "garbage is refused")
	var evil := {"name": "x".repeat(500), "vmax": NAN, "items": [{"t": "start", "p": Vector3(1e9, -1e9, NAN)}, {"t": "run", "k": "Z"}, {"t": "run", "k": "V", "len": 1e12, "turn": -1e9, "descent": 1e9, "roll": 0, "width": -5},
		{"t": "gap", "len": INF}, {"t": "shift", "v": "no"}, 5, {"t": "start", "p": Vector3(64, 40, 64), "yaw": 1e30}]}
	for i in 400: (evil.items as Array).append({"t": "gate"})
	var clean := SLab.sanitize(evil)
	_check(clean.name.length() <= 24 and clean.items.size() <= SLab.MAX_ITEMS, "hostile program is clamped (%d items kept)" % clean.items.size())
	var ok := true
	for it: Dictionary in clean.items:
		if it.t == "run": ok = ok and it.len <= 16.0 and it.len >= 2.0 and absf(it.turn) <= 30.0 and it.width >= 3.0 and it.roll >= 46.0
		if it.t == "start": ok = ok and is_finite(it.yaw) and (it.p as Vector3).is_finite()
	_check(ok, "every number of the clamped program is in range")
	_check(SLab.build(clean) == null or SLab.build(clean).stage_count() <= 1, "a clamped program still builds or is refused cleanly")
	# the strip/course data survives encode and the size limits
	var enc := c.encode()
	var dec := SCourse.decode(enc)
	_check(dec != null and dec.stage_count() == 1 and dec.stages[0].pieces.size() == c.stages[0].pieces.size(), "course encode/decode (%d bytes)" % enc.size())
	_check(SCourse.decode(PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8, 9])) == null, "a broken course message is refused")
	# play it
	var sim := SSim.new(c); var auto := SAuto.new(c); var done := false
	for t in 60 * 40:
		var inp := auto.inputs(sim)
		for e in sim.tick(SLog.keys_from(inp.move, false, false, false), SLog.quant_yaw(inp.yaw)): if e.k == SSim.FINISH: done = true
		if done: break
	_check(done, "the autopilot finishes the demo course in %.1f s" % (sim.map_ticks / 60.0))
	# an editor session: start, three pieces, checkpoint, gate
	var p2 := SLab.new_program("t")
	p2.items.append({"t": "start", "p": Vector3(30, 40, 30), "yaw": 90.0})
	for i in 3: p2.items.append(SLab.run_item("V", 8.0, 0.0, 14.0, 55.0, 8.0))
	p2.items.append({"t": "cp"}); p2.items.append({"t": "gate"})
	var c2 := SLab.build(p2)
	_check(c2 != null and c2.stages[0].cps.size() == 1 and c2.stages[0].kill < 40.0, "start, pieces, checkpoint and gate build a stage with a kill floor below it")
	# checkpoints: after touching one, a fall puts you back there and the stage clock keeps running
	var sim2 := SSim.new(c2)
	for i in 80: sim2.tick(SLog.FWD, 0)     # leave the pad
	var clock := sim2.stage_ticks
	sim2.st.pos = c2.stages[0].cps[0].p; sim2.st.vel = Vector3.ZERO
	var ev := sim2.tick(0, 0)
	var got_cp := ev.any(func(e): return e.k == SSim.CP)
	sim2.st.pos = Vector3(c2.stages[0].cps[0].p.x, c2.kill_y(0) - 1.0, c2.stages[0].cps[0].p.z)
	ev = sim2.tick(0, 0)
	var fell: Dictionary = ev.filter(func(e): return e.k == SSim.FALL)[0] if ev.any(func(e): return e.k == SSim.FALL) else {}
	_check(got_cp and not fell.is_empty() and fell.cp == 0 and not fell.reset and sim2.stage_ticks > clock and sim2.st.pos.distance_to(c2.stages[0].cps[0].p) < 0.01, "a checkpoint is reached, a fall returns there and the stage clock keeps going")
	print("[test] ", "PASS s_lab" if fails == 0 else "FAIL s_lab (%d)" % fails)
	get_tree().quit(1 if fails else 0)
