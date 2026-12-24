extends Node
## The live movement validator (Slipstream.validate_move): legitimate surf at up to the course limit is accepted at a jittery 30 Hz
## sample rate; teleports, speed hacks, impossible speeds and free energy are refused.
## ./gd run -- --no-ui --no-save --test=res://tests/s_valid.gd
var fails := 0

class FakePlayer extends RefCounted:
	var corr_id := 1

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

## A very long steep V chute from y 112 down to y 24: the fastest legitimate thing in the game.
func _course() -> SCourse:
	var c := SCourse.new(); c.name = "valid"; c.vmax = 60.0
	var s := SCourse.new_stage(Vector3(60, 114, 120), 0.0, Vector3(60, 20, -40), Vector3(10, 11, 3), -10.0)
	var b := SBuild.new().at(Vector3(60, 110, 118), 0.0, 40.0)
	b.roll = 58.0; b.width = 9.0
	for i in 14: b.chute(8.0)
	s.pieces = b.done()
	c.stages.append(s)
	return c

func _ready() -> void:
	await get_tree().process_frame
	var c := _course()
	var mode = Registry.new_mode("slipstream")
	mode.course = c
	var fp := FakePlayer.new()
	var p := PlayerInfo.new()
	# record a legit run, sampled every second tick
	var sim := SSim.new(c)
	sim.st.pos = Vector3(60, 111, 114)
	var samples := []
	var peak := 0.0
	for t in 300:
		sim.tick(0, 0)
		peak = maxf(peak, sim.st.vel.length())
		if t % 2 == 0: samples.append([sim.st.pos, sim.st.vel])
	_check(peak > 42.0, "the test chute reaches %.1f m/s (course limit %.0f)" % [peak, c.vmax])
	var bad := 0
	var jitter := [0.020, 0.047, 0.033, 0.012, 0.050]
	for i in samples.size():
		var why: String = mode.validate_move(fp, p, samples[i][0], samples[i][1], jitter[i % jitter.size()])
		if why != "": bad += 1; print("   refused sample ", i, ": ", why)
	_check(bad == 0, "a legitimate %.0f s surf run at up to %.1f m/s is accepted (%d samples, jittery timing)" % [samples.size() / 30.0, peak, samples.size()])
	# the cheats, each sustained over 20 samples from the middle of the run (a hacker does not do it once)
	var k := 60
	var names := ["teleport 30 m", "2.5 times the distance travelled", "claimed speed over the limit", "free height: 1 m up per sample", "speed boost in place (1.5 times the speed)"]
	for ci in names.size():
		var fp2 := FakePlayer.new(); var p2 := PlayerInfo.new()
		for i in range(k - 8, k): mode.validate_move(fp2, p2, samples[i][0], samples[i][1], 0.033)
		var why := ""
		var extra := Vector3.ZERO
		for j in 20:
			var i := k + j
			var pos: Vector3 = samples[i][0]; var vel: Vector3 = samples[i][1]
			match ci:
				0: if j == 0: extra = Vector3(30, 0, 0)
				1: extra += (samples[i][0] - samples[i - 1][0]) * 1.5
				2: vel = vel.normalized() * 75.0
				3: extra += Vector3(0, 1.0, 0)
				4: vel = vel * 1.5
			why = mode.validate_move(fp2, p2, pos + extra, vel, 0.033)
			if why != "": break
		_check(why != "", "cheat refused: %s (%s)" % [names[ci], why])
	# a server move (teleport after a gate) resets the baseline
	var fp3 := FakePlayer.new(); var p3 := PlayerInfo.new()
	mode.validate_move(fp3, p3, samples[10][0], samples[10][1], 0.033)
	fp3.corr_id = 2
	_check(mode.validate_move(fp3, p3, samples[100][0], Vector3.ZERO, 0.033) == "", "after a server teleport the player may be anywhere")
	print("[test] ", "PASS s_valid" if fails == 0 else "FAIL s_valid (%d)" % fails)
	get_tree().quit(1 if fails else 0)
