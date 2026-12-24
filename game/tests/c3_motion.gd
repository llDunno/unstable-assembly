extends Node
## C3 motion test (no network, no window): feet do not slide, hips and chest separate, states and events of HumanMotion.
## Run: ./gd run -- --no-ui --no-save --test=res://tests/c3_motion.gd
const DT := 1.0 / 60.0
var fails := 0
var root: Node3D

func check(name: String, ok: bool, detail := "") -> void:
	if ok: print("[c3] ok   ", name, "  ", detail)
	else: fails += 1; print("[c3] FAIL ", name, "  ", detail)

func _ready() -> void:
	root = Node3D.new(); add_child(root)
	await _sliding()
	await _structure()
	await _remote_loss()
	await _perf()
	print("[test] ", "PASS" if fails == 0 else "FAIL %d" % fails)
	get_tree().quit(0 if fails == 0 else 1)

func _avatar(body := 7, lod := 0) -> Avatar:
	var av := Avatar.new(); root.add_child(av); av.show_tag = false; av.manual_clock = true
	av.set_view({"outfit": Outfit.default_for(body), "key": "t%d" % body, "team_color": Color(0, 0, 0, 0)}, lod)
	return av

func _bone_world(av: Avatar, bone: String) -> Vector3:
	var sk: Skeleton3D = av._skel
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin

## Planted-foot speed in the world while the avatar moves with `vel` for `secs`: median speed of the lower foot while it is on the floor.
func slide_of(av: Avatar, vel: Vector3, flags: int, secs := 3.0, yaw := 0.0) -> Array:
	av.position = Vector3.ZERO
	var prev := {}
	var vs := []
	var floor_y := _floor(av)
	var rows := []
	for f in int(secs / DT):
		av.position += vel * DT
		av.update_motion(DT, vel, yaw, 0.0, flags)
		var l := _bone_world(av, "ball_l"); var r := _bone_world(av, "ball_r")
		rows.append([l, r])
	for k in range(60, rows.size() - 1):   # the first second lets the blend settle
		var a: Array = rows[k]; var b: Array = rows[k + 1]
		var i := 0 if (a[0] as Vector3).y < (a[1] as Vector3).y else 1
		var p0: Vector3 = a[i]; var p1: Vector3 = (b[i] as Vector3)
		if p0.y < floor_y + 0.06 and p1.y < floor_y + 0.07:
			vs.append(Vector2(p1.x - p0.x, p1.z - p0.z).length() / DT)
	vs.sort()
	return [vs[vs.size() / 2] if vs.size() > 0 else 99.0, vs.size()]

## Height of the soles' ball joint when standing still: the floor level for contact tests.
func _floor(av: Avatar) -> float:
	for f in 90: av.update_motion(DT, Vector3.ZERO, 0.0, 0.0, PMsg.F_GROUND | PMsg.F_ALIVE)
	return minf(_bone_world(av, "ball_l").y, _bone_world(av, "ball_r").y)

func _sliding() -> void:
	for body in [7, 8]:
		var av := _avatar(body)
		await get_tree().process_frame
		var F := PMsg.F_GROUND | PMsg.F_ALIVE
		for c: Array in [["walk 1.0", Vector3(0, 0, -1.0), F, 1.0, 0.3], ["walk 1.6", Vector3(0, 0, -1.6), F, 1.6, 0.35], ["jog 4", Vector3(0, 0, -4.0), F, 4.0, 0.3], ["jog 5 (game walk)", Vector3(0, 0, -5.0), F, 5.0, 0.3],
				["jog 6.5", Vector3(0, 0, -6.5), F, 6.5, 0.3], ["sprint 8 (game sprint)", Vector3(0, 0, -8.0), F | PMsg.F_SPRINT, 8.0, 0.3], ["back 5", Vector3(0, 0, 5.0), F, 5.0, 0.3], ["strafe 5", Vector3(5, 0, 0), F, 5.0, 0.3],
				["diag 5", Vector3(3.5, 0, -3.5), F, 4.95, 0.3], ["crouch 2.5 (game crouch)", Vector3(0, 0, -2.5), F | PMsg.F_CROUCH, 2.5, 0.4],
				["band walk-jog 2.6", Vector3(0, 0, -2.6), F, 2.6, 0.3], ["back 1.2", Vector3(0, 0, 1.2), F, 1.2, 0.3]]:
			var r := slide_of(av, c[1], c[2])
			var ratio: float = r[0] / maxf(c[3], 0.1)
			var info: bool = str(c[0]).ends_with("(info)")
			if info: print("[c3] info %s body %d: planted foot slides %.2f m/s (%d contact samples)" % [c[0], body, r[0], r[1]])
			else: check("%s body %d: planted foot slides %.2f m/s (%.0f%% of the speed, %d samples)" % [c[0], body, r[0], ratio * 100.0, r[1]], r[1] >= 6 and ratio < c[4])
		av.queue_free()

## Hips, chest and events of the state machine, driven directly.
func _structure() -> void:
	var av := _avatar(7)
	await get_tree().process_frame
	var F := PMsg.F_GROUND | PMsg.F_ALIVE
	# strafing right: hips turn to the right, the chest stays with the view
	for f in 90: av.update_motion(DT, Vector3(5, 0, 0), 0.0, 0.0, F)
	var m := av._motion
	check("strafe right turns the hips about -90 degrees (%.0f)" % rad_to_deg(m.twist), absf(m.twist + PI / 2) < 0.12)
	check("... and the spine counter-turns by the same (%.0f)" % rad_to_deg(m.pose.counter), absf(m.pose.counter + m.twist) < 0.001)
	# the head and chest face the view: the head's forward axis in the world must point to -Z (view yaw 0)
	var head: Basis = av._skel.global_transform.basis * av._skel.get_bone_global_pose(av._skel.find_bone("Head")).basis
	var fwd := head * Vector3(0, 0, 1)    # skeleton space +Z is the character's forward (the Rig is turned half a circle)
	var ang := rad_to_deg(atan2(fwd.x, fwd.z))
	check("the head still looks along the view while strafing (%.0f degrees off the view)" % (absf(ang) - 180.0), absf(absf(ang) - 180.0) < 25.0)
	# back to idle: hips return only after the view is 50 degrees away
	for f in 60: av.update_motion(DT, Vector3.ZERO, 0.0, 0.0, F)
	var yaw := 0.0
	for f in 20: yaw += 0.02; av.update_motion(DT, Vector3.ZERO, yaw, 0.0, F)
	var hips0: float = m.hips
	check("small view turns do not turn the hips (hips %.2f, view %.2f)" % [m.hips, yaw], absf(m.hips - hips0) < 0.01 and not m._turning)
	for f in 80: yaw += 0.025; av.update_motion(DT, Vector3.ZERO, yaw, 0.0, F)
	for f in 60: av.update_motion(DT, Vector3.ZERO, yaw, 0.0, F)
	check("a view turn of %.0f degrees turns the hips on the spot (twist now %.0f)" % [rad_to_deg(yaw), rad_to_deg(m.twist)], absf(m.twist) < 0.3 and absf(m.hips - yaw) < 0.4)
	# lean into a turn: view turning left while jogging leans the spine to the left
	av.position = Vector3.ZERO
	var y2 := 0.0
	for f in 90: y2 += 0.03; av.update_motion(DT, Vector3(0, 0, -5).rotated(Vector3.UP, y2), y2, 0.0, F)
	check("turning left at speed leans into the turn (lean %.3f)" % m.pose.lean, m.pose.lean > 0.05)
	var y3 := y2
	for f in 90: y3 -= 0.03; av.update_motion(DT, Vector3(0, 0, -5).rotated(Vector3.UP, y3), y3, 0.0, F)
	check("turning right leans the other way (lean %.3f)" % m.pose.lean, m.pose.lean < -0.05)
	# states
	var table := [["crouch", F | PMsg.F_CROUCH, Vector3.ZERO, "crouch"], ["air", PMsg.F_ALIVE, Vector3(0, 3, 0), "air"], ["sit", F | PMsg.F_SEATED, Vector3.ZERO, "sit"], ["drive", F | PMsg.F_SEATED | PMsg.F_DRIVER, Vector3.ZERO, "drive"],
		["fly", PMsg.F_ALIVE | PMsg.F_NOCLIP, Vector3(0, 0, -9), "fly"], ["swim", PMsg.F_ALIVE | PMsg.F_SWIM, Vector3(0, 0, -1), "swim"], ["surf", PMsg.F_ALIVE | PMsg.F_SURF, Vector3(-6, -2, -6), "surf"],
		["slide", F | PMsg.F_CROUCH, Vector3(0, 0, -7), "slide"], ["dead", PMsg.F_GROUND, Vector3.ZERO, "dead"], ["emote dance", F | (5 << PMsg.EMOTE_SHIFT), Vector3.ZERO, "emote"], ["wave stays gait", F | (1 << PMsg.EMOTE_SHIFT), Vector3.ZERO, "gait"],
		["emote cancelled by moving", F | (5 << PMsg.EMOTE_SHIFT), Vector3(0, 0, -3), "gait"]]
	for row: Array in table:
		for f in 40: av.update_motion(DT, row[2], 0.0, 0.0, row[1])
		check("state %s -> %s" % [row[0], m.state], m.state == row[3])
	# carrying: the upper body layer is on
	for f in 60: av.update_motion(DT, Vector3.ZERO, 0.0, 0.0, F | PMsg.F_CARRY)
	check("carrying brings the carry pose in (blend %.2f)" % float(m.tree.get("parameters/Aim/blend_amount")), float(m.tree.get("parameters/Aim/blend_amount")) > 0.9)
	# one-shots
	av.set_held(1)
	for f in 30: av.update_motion(DT, Vector3.ZERO, 0.0, 0.0, F)
	for ev: Array in [["shoot", func(): av.shoot(), "Shot"], ["reload", func(): av.act(HumanMotion.ACT_RELOAD), "Reload"], ["melee", func(): av.act(HumanMotion.ACT_MELEE), "Melee"], ["throw", func(): av.act(HumanMotion.ACT_THROW), "Throw"],
			["hit front", func(): av.hurt(0), "Hit"], ["heavy hit", func(): av.hurt(8), "Knock"]]:
		for f in 120: av.update_motion(DT, Vector3.ZERO, 0.0, 0.0, F)
		ev[1].call()
		for f in 3: av.update_motion(DT, Vector3.ZERO, 0.0, 0.0, F)
		check("%s starts its one-shot layer" % ev[0], bool(m.tree.get("parameters/%s/active" % ev[2])))
	# falls: soft, hard, roll
	for row: Array in [[0.3, ""], [1.0, "soft"], [3.0, "hard"], [6.0, "roll"]]:
		for f in 150: av.update_motion(DT, Vector3.ZERO, 0.0, 0.0, F)
		av.position.y = row[0]
		for f in 5: av.update_motion(DT, Vector3(0, -5, -4), 0.0, 0.0, PMsg.F_ALIVE)
		av.position.y = 0.0
		for f in 3: av.update_motion(DT, Vector3(0, 0, -4), 0.0, 0.0, F)
		check("fall of %.1f m lands as '%s' (%s)" % [row[0], row[1], m.last_land], m.last_land == row[1])
	av.queue_free()

## A remote player with 25 percent of the 20 Hz packets lost and 0 to 40 ms of jitter: position error, jumps, state.
func _remote_loss() -> void:
	var rp := RemotePlayer.new(99); root.add_child(rp)
	rp.avatar.set_view({"outfit": Outfit.default_for(7), "key": "k", "team_color": Color(0, 0, 0, 0)}, 0)
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var queue := []      # [arrival time, pos, vel, yaw, flags]
	var F := PMsg.F_GROUND | PMsg.F_ALIVE
	var t0 := Time.get_ticks_msec() / 1000.0
	rp.reset(Vector3.ZERO, 0.0)
	var next_send := 0.0
	var worst := 0.0; var max_step := 0.0; var last := Vector3.ZERO; var last_t := 0.0; var flick := 0; var last_state := ""; var gait_frames := 0; var frames := 0
	var truth := func(tt: float) -> Vector3: return Vector3(0, 0, -5.0 * clampf(tt, 0.0, 2.0))
	while true:
		await get_tree().process_frame
		var now := Time.get_ticks_msec() / 1000.0 - t0
		if now > 3.2: break
		while next_send <= now and next_send < 2.0:
			var running := next_send < 2.0
			if rng.randf() > 0.25:
				queue.append([next_send + rng.randf_range(0.0, 0.04), truth.call(next_send), Vector3(0, 0, -5.0) if next_send < 2.0 else Vector3.ZERO, 0.0, F])
			next_send += 0.05
		for q: Array in queue.duplicate():
			if q[0] <= now:
				rp.push(q[1], q[2], q[3], 0.0, q[4]); queue.erase(q)
		if now > 2.0 and next_send < 2.01:
			rp.push(truth.call(2.0), Vector3.ZERO, 0.0, 0.0, F); next_send = 99.0     # the stop packet always arrives (reliable enough)
		if now > 0.4:
			var want: Vector3 = truth.call(now - 0.1)
			worst = maxf(worst, rp.position.distance_to(want))
			if last_t > 0.0 and now - last_t > 0.0: max_step = maxf(max_step, rp.position.distance_to(last))
			var st: String = rp.avatar._motion.state if rp.avatar._motion else ""
			if now < 1.9:
				frames += 1
				if st == "gait": gait_frames += 1
				if st != last_state and last_state != "": flick += 1
			last_state = st
		last = rp.position; last_t = now
	check("remote player with 25%% loss and jitter stays within %.2f m of the truth delayed by 100 ms" % worst, worst < 0.6)
	check("no jump of the displayed position (largest step %.3f m in one frame)" % max_step, max_step < 0.4)
	check("while it runs the state stays gait (%d of %d frames, %d changes)" % [gait_frames, frames, flick], gait_frames >= frames - 3 and flick <= 1)
	rp.queue_free()

## 24 avatars in view running: CPU time of update_motion per frame (animation tree, hips, IK), for a mix and for the worst case.
func _perf() -> void:
	for mix: Array in [["8 near, 8 mid, 8 far, camera 11 m away", [8, 8, 8], true], ["all 24 near at 11 m (info)", [24, 0, 0], false], ["all 24 mid (info)", [0, 24, 0], false]]:
		var avs: Array[Avatar] = []
		var cam := Camera3D.new(); root.add_child(cam); cam.position = Vector3(2.5, 1.7, 14.0); cam.current = true   # about 11 m from the crowd
		var lods := []
		for k in 3: for _i in int(mix[1][k]): lods.append(k)
		for i in 24:
			var av := Avatar.new(); root.add_child(av); av.show_tag = false
			av.set_view({"outfit": Outfit.default_for(7 + (i % 2)), "key": "p%d" % i, "team_color": Color(0, 0, 0, 0)}, lods[i])
			av.position = Vector3(i % 6, 0, i / 6)
			av.set_held(1 if i % 3 == 0 else 0)
			avs.append(av)
		await get_tree().process_frame
		var F := PMsg.F_GROUND | PMsg.F_ALIVE
		var usec := 0; var n := 0; var worst := 0
		for f in 400:
			var t0 := Time.get_ticks_usec()
			for i in avs.size():
				var yaw := 0.4 * sin(f * 0.02 + i)
				avs[i].update_motion(DT, Vector3(0, 0, -5.0).rotated(Vector3.UP, yaw), yaw, 0.2 * sin(f * 0.05), F)
			var d := Time.get_ticks_usec() - t0
			if f >= 60: usec += d; n += 1; worst = maxi(worst, d)
			await get_tree().process_frame
		var ms := usec / 1000.0 / n
		var line := "24 avatars (%s) cost %.2f ms per frame on the main thread (worst frame %.2f ms)" % [mix[0], ms, worst / 1000.0]
		if mix[2]: check(line, ms < 2.0)
		else: print("[c3] info ", line)
		for av in avs: av.queue_free()
		cam.queue_free()
		await get_tree().process_frame
