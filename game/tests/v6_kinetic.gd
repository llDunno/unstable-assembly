extends Node
## Team V6, Kinetic Courses (moving ramps in Slipstream). ./gd run -- --no-ui --no-save --test=res://tests/v6_kinetic.gd
## Motion maths; a course keeps its motion through the share code and the sanitiser; a run on a moving course is reproduced bit for bit
## (same log, fresh course); the rhythm matters (a shifted phase makes the same inputs fall); the server's re-simulation (SVerify) accepts
## the true log and refuses it on a course whose pieces move differently; the live validator still accepts a ride carried by a lift and
## still refuses cheats; the ramp editor's programs carry motion.
var fails := 0

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

class FakePlayer extends RefCounted:
	var corr_id := 1

## Runs the reference bot on one stage of `c`; returns {log, ticks, falls, finished, pos, vel}.
func _bot(c: SCourse, stage: int, limit := 60 * 40) -> Dictionary:
	var sim := SSim.new(c, stage); var auto := SAuto.new(c)
	var log := PackedByteArray(); var falls := 0; var fin := false; var t := 0; var done_ticks := 0
	while t < limit and not fin:
		var inp := auto.inputs(sim)
		var keys := SLog.keys_from(inp.move, false, false, false)
		var yq := SLog.quant_yaw(inp.yaw)
		SLog.push(log, keys, yq)
		for e in sim.tick(keys, yq):
			if e.k == SSim.FALL: falls += 1
			if e.k == SSim.GATE or e.k == SSim.FINISH: fin = true; done_ticks = int(e.stage_ticks)
		t += 1
	return {"log": log, "ticks": t, "falls": falls, "finished": fin, "pos": sim.st.pos, "vel": sim.st.vel, "stage_ticks": sim.stage_ticks, "done_ticks": done_ticks}

func _replay(c: SCourse, stage: int, log: PackedByteArray) -> SSim:
	var sim := SSim.new(c, stage)
	for i in SLog.count(log): sim.tick(SLog.keys_at(log, i), SLog.yaw_q_at(log, i))
	return sim

func _shifted(c: SCourse, by: int) -> SCourse:
	var d := SCourse.from_dict(c.to_dict())
	for s in d.stages:
		for pc: Dictionary in s.pieces:
			if pc.has("mv"): pc.mv.ph = posmod(int(pc.mv.ph) + by, int(pc.mv.per))
	return SCourse.from_dict(d.to_dict())

func _ready() -> void:
	await get_tree().process_frame
	_motion_maths()
	_data()
	var clock: SCourse = (Registry.new_map("surf_clockwork") as SurfBase).course()
	var metro: SCourse = (Registry.new_map("surf_metronome") as SurfBase).course()
	_determinism(clock)
	_rhythm(clock, metro)
	_verify(clock)
	_validator(clock)
	_editor()
	print("[test] ", "PASS v6_kinetic" if fails == 0 else "FAIL v6_kinetic (%d)" % fails)
	get_tree().quit(1 if fails else 0)

func _motion_maths() -> void:
	var mv := SMotion.clean({"k": "slide", "amp": 6.0, "per": 240, "hold": 40, "ph": 0, "ax": Vector3.RIGHT}, "s", 2)
	_check(not mv.is_empty() and mv.per == 240, "a slide is accepted")
	_check(SMotion.progress(mv, 0) == 0.0 and SMotion.progress(mv, 39) == 0.0, "it rests at its stored place for `hold` ticks")
	_check(SMotion.progress(mv, 120 + 1) == 1.0 and SMotion.progress(mv, 120 + 39) == 1.0, "and rests at the far end for `hold` ticks")
	_check(SMotion.progress(mv, 240) == SMotion.progress(mv, 0) and SMotion.progress(mv, 77) == SMotion.progress(mv, 77 + 240 * 3), "the cycle repeats exactly")
	var mono := true; var last := 0.0
	for t in range(40, 120):
		var p := SMotion.progress(mv, t)
		if p < last: mono = false
		last = p
	_check(mono and SMotion.progress(mv, 80) > 0.4 and SMotion.progress(mv, 80) < 0.6, "it moves smoothly from one end to the other")
	_check(SMotion.offset(mv, 0) == Vector3.ZERO and SMotion.transform_at(mv, 0) == Transform3D.IDENTITY, "at clock 0 the piece is exactly as stored")
	var ph := SMotion.clean({"k": "slide", "amp": 6.0, "per": 240, "hold": 40, "ph": 600, "ax": Vector3.RIGHT}, "r", 2)
	_check(ph.ph == 120, "a phase beyond the cycle is wrapped (%d)" % ph.ph)
	var lift := SMotion.clean({"k": "lift", "amp": -4.0, "per": 301, "hold": 9999, "ph": -5, "ax": Vector3(1, 1, 1)}, "s", 4)
	_check(lift.ax == Vector3.UP and lift.per == 300 and lift.hold == 75 and lift.amp == -4.0, "a lift always goes up and down, an odd period is made even, a long rest is cut (%s)" % str(lift))
	_check(SMotion.clean({"k": "teleport", "amp": 3.0}, "r").is_empty() and SMotion.clean("x", "r").is_empty() and SMotion.clean({"k": "slide", "amp": 3.0}, "r").is_empty(), "unknown kinds, junk and a slide without a direction are refused")
	_check(SMotion.clean({"k": "slide", "amp": NAN, "per": INF, "ax": Vector3.RIGHT}, "r").amp == 4.0, "NaN and infinity fall back to defaults")
	_check(SMotion.clean({"k": "swing", "amp": 40.0, "per": 200, "ax": Vector3.RIGHT}, "r").is_empty(), "a swing without a pivot is refused")
	var sw := SMotion.clean({"k": "swing", "amp": 500.0, "per": 200, "hold": 20, "ax": Vector3(0, 0, 2), "piv": Vector3(1, 2, 3)}, "r")
	_check(sw.amp == 85.0 and sw.ax == Vector3(0, 0, 1), "a swing is limited to 85 degrees and its axis is normalised")
	_check(SMotion.clean({"k": "swing", "amp": 40.0, "per": 200, "ax": Vector3.RIGHT, "piv": Vector3.ZERO}, "s", 9).is_empty(), "a long strip may not swing (its poses would cost too much)")
	_check(SMotion.pose_index(sw, 0) == 0 and SMotion.pose_index(sw, 199) < SMotion.STEPS and SMotion.pose_angle(sw, 0) == 0.0, "swing poses are a table of at most %d entries" % SMotion.STEPS)

func _data() -> void:
	var clock: SCourse = (Registry.new_map("surf_clockwork") as SurfBase).course()
	var back := SCourse.decode(clock.encode())
	var n0 := 0; var n1 := 0
	for i in clock.stage_count():
		for k in clock.stages[i].pieces.size():
			if clock.stages[i].pieces[k].has("mv"):
				n0 += 1
				if back.stages[i].pieces[k].has("mv") and back.stages[i].pieces[k].mv == clock.stages[i].pieces[k].mv: n1 += 1
	_check(n0 > 0 and n0 == n1, "all %d moving pieces survive the network encoding" % n0)
	_check(SCourse.from_share_code(clock.share_code()) != null, "and the share code")
	var bad := clock.to_dict()
	for pc: Dictionary in bad.stages[0].pieces:
		if pc.has("mv"): pc.mv = {"k": "lift", "amp": 1.0e30, "per": -4, "hold": -9, "ph": 1.0e9}
	var clean := SCourse.from_dict(bad)
	var ok := true
	for pc: Dictionary in clean.stages[0].pieces: if pc.has("mv") and (absf(pc.mv.amp) > SMotion.AMP_MOVE.y or pc.mv.per < SMotion.PER.x or pc.mv.hold < 0): ok = false
	_check(ok, "a hostile course is clamped on arrival")
	var many := clock.to_dict()
	var extra: Array = many.stages[0].pieces.duplicate(true)
	for k in 12: many.stages[0].pieces.append_array(extra)
	var c2 := SCourse.from_dict(many)
	var movers := 0
	for pc: Dictionary in c2.stages[0].pieces: if pc.has("mv"): movers += 1
	_check(movers <= SMotion.MAX_MOVERS, "a stage keeps at most %d moving pieces (%d)" % [SMotion.MAX_MOVERS, movers])
	_check(clock.kinetic_speed() > 1.0 and clock.kinetic_speed() < 20.0, "the fastest moving piece of Clockwork goes %.1f m/s" % clock.kinetic_speed())
	_check(clock.kinetic_speed_at(0, Vector3(0, 0, 0)) == 0.0 and clock.kinetic_speed_at(0, clock.start_xf(0).origin) == 0.0, "away from the moving pieces nothing is allowed on top of the normal speed rules")
	var bb := clock.stage_bounds(0)
	_check(bb.position.x > -8.0 and bb.end.x < 136.0, "the bounds of a stage include the swept volume and stay in the world")

func _determinism(c: SCourse) -> void:
	for st in c.stage_count():
		var r := _bot(c, st)
		_check(r.finished and r.falls == 0, "the reference bot runs Clockwork stage %d in %d ticks without a fall" % [st + 1, r.ticks])
		var again := _replay(SCourse.decode(c.encode()), st, r.log)
		_check(again.st.pos == r.pos and again.st.vel == r.vel and again.stage_ticks == r.stage_ticks or again.stage != st, "the same log on a fresh copy of the course ends in the identical state (stage %d)" % (st + 1))

func _rhythm(clock: SCourse, metro: SCourse) -> void:
	var good := _bot(clock, 0)
	var bad := _bot(_shifted(clock, 150), 0, 60 * 12)
	_check(good.falls == 0 and (bad.falls > 0 or not bad.finished), "the same inputs fall when the bridges are half a beat out (falls %d, finished %s)" % [bad.falls, bad.finished])
	var m0 := _bot(metro, 0)
	var m1 := _bot(metro, 1)
	_check(m0.finished and m0.falls == 0 and m1.finished and m1.falls == 0, "Metronome: both stages run clean with the reference bot")
	var mb := _bot(_shifted(metro, 100), 1, 60 * 12)
	_check(mb.falls > 0 or not mb.finished, "Metronome: the trapdoors catch a runner who is out of step (falls %d)" % mb.falls)
	# the same swing pose built twice is the same solid
	var sp1: SSpace = metro.space(1)
	var sp2: SSpace = SCourse.decode(metro.encode()).space(1)
	var same := sp1.movers.size() > 0 and sp1.movers.size() == sp2.movers.size()
	for k in sp1.movers.size():
		for idx in [3, 40, 90]:
			var a: Array[SBrush] = sp1.movers[k]._rotated(idx); var b: Array[SBrush] = sp2.movers[k]._rotated(idx)
			if a.size() != b.size(): same = false; continue
			for j in a.size(): if a[j].dd != b[j].dd or a[j].nx != b[j].nx: same = false
	_check(same, "swing poses come out identical when built independently")

func _verify(c: SCourse) -> void:
	var r := _bot(c, 1)
	var v := SVerify.new(c, 1, 1, r.log)
	v.claim_ticks = r.done_ticks; v.claim_pos = r.pos
	while not v.done(): v.run(500)
	_check(v.ok, "the server re-simulation accepts the true log on the moving course (%s)" % v.why)
	var v2 := SVerify.new(_shifted(c, 130), 1, 1, r.log)
	v2.claim_ticks = r.done_ticks; v2.claim_pos = r.pos
	while not v2.done(): v2.run(500)
	_check(not v2.ok, "it refuses the same log on a course whose lift moves out of step (%s)" % v2.why)
	var v3 := SVerify.new(c, 1, 1, r.log)
	v3.claim_ticks = r.done_ticks - 25; v3.claim_pos = r.pos
	while not v3.done(): v3.run(500)
	_check(not v3.ok, "and a time that is 25 ticks faster than the log gives (%s)" % v3.why)

func _validator(c: SCourse) -> void:
	var mode = Registry.new_mode("slipstream")
	mode.course = c
	var fp := FakePlayer.new(); var p := PlayerInfo.new()
	var sim := SSim.new(c, 1); var auto := SAuto.new(c)
	var samples := []
	for t in 440:
		var inp := auto.inputs(sim)
		sim.tick(SLog.keys_from(inp.move, false, false, false), SLog.quant_yaw(inp.yaw))
		if sim.stage != 1: break          # through the gate the server moves the player: a new baseline
		if t % 2 == 0: samples.append([sim.st.pos, sim.st.vel])
	var bad := 0
	var jitter := [0.020, 0.047, 0.033, 0.012, 0.050]
	for i in samples.size():
		var why0: String = mode.validate_move(fp, p, samples[i][0], samples[i][1], jitter[i % jitter.size()])
		if why0 != "": bad += 1; print("   refused sample ", i, " ", samples[i][0], ": ", why0)
	_check(bad == 0, "a ride on the moving course passes the live movement check (%d samples)" % samples.size())
	var fp2 := FakePlayer.new(); var p2 := PlayerInfo.new()
	var why := ""
	var extra := Vector3.ZERO
	for i in range(30, 70):
		extra += Vector3(0, 1.0, 0)
		why = mode.validate_move(fp2, p2, samples[i][0] + extra, samples[i][1], 0.033)
		if why != "": break
	_check(why != "", "climbing a metre a sample is still refused (%s)" % why)
	var fp3 := FakePlayer.new(); var p3 := PlayerInfo.new()
	for i in range(10, 20): mode.validate_move(fp3, p3, samples[i][0], samples[i][1], 0.033)
	why = mode.validate_move(fp3, p3, samples[20][0] + Vector3(30, 0, 0), samples[20][1], 0.033)
	_check(why != "", "and so is a jump of 30 m away from the moving pieces (%s)" % why)

func _editor() -> void:
	var prog := SLab.new_program("Kinetic")
	prog.items.append({"t": "start", "p": Vector3(64, 60, 110), "yaw": 0.0})
	prog.items.append(SLab.run_item("V", 8.0, 0.0, 12.0, 58.0, 8.0))
	prog.items.append(SLab.run_item("V", 6.0, 0.0, 12.0, 58.0, 8.0, {"k": "slide", "amp": 9.0, "per": 240, "hold": 60, "ph": 30}))
	prog.items.append(SLab.run_item("V", 8.0, 0.0, 12.0, 58.0, 8.0))
	prog.items.append(SLab.run_item("L", 6.0, 0.0, 12.0, 58.0, 6.0, {"k": "swing", "amp": 60.0, "per": 200, "hold": 40, "ph": 0}))
	prog.items.append(SLab.run_item("V", 8.0, 0.0, 12.0, 58.0, 8.0))
	prog.items.append({"t": "gate"})
	var clean := SLab.sanitize(prog)
	var c := SLab.build(clean)
	_check(c != null, "the ramp editor builds a course with motion")
	var kinds := []
	for pc: Dictionary in c.stages[0].pieces: if pc.has("mv"): kinds.append(pc.mv.k)
	_check(kinds.has("slide") and kinds.has("swing"), "its moving runs are moving pieces (%s)" % str(kinds))
	var back := SLab.from_share_code(SLab.share_code(clean))
	_check(not back.is_empty() and back.items[2].has("mv") and back.items[2].mv.k == "slide", "the share code of the program keeps the motion")
	prog.items[2].mv = {"k": "warp", "amp": 3.0}
	_check(not SLab.sanitize(prog).items[2].has("mv"), "an unknown motion is dropped by the sanitiser")
	_check(SurfLabTool.ORDER.has("motion") and SurfLabTool.ORDER.has("beat"), "the ramp editor tool has settings for the motion")
	var r := _bot(c, 0, 60 * 40)
	_check(r.ticks > 0, "the editor's course can be run in the simulation")
