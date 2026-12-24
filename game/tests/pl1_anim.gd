extends Node
## Wave 7 (animation, response first) measurements, no window and no network:
##   aim      the held tool or gun points along the view at every pitch and while strafing (degrees of error), both adult bodies and a classic one
##   muzzle   Avatar.muzzle_global() against the muzzle worked out from the skeleton (centimetres): standing, walking, crouching, turning, all detail levels
##   response frames from a change of input to the first visible change of the body (one frame = 1/60 s)
##   aimat    Avatar.aim_at(point): the barrel on a point instead of the view
##   perf     16 characters in view: cost per frame, and micro: one pose update; crowd: 16 bodies shooting and being hit, by detail level
## ./gd run -- --no-ui --no-save --test=res://tests/pl1_anim.gd [--part=aim,aimat,muzzle,response,perf,crowd,carry,micro]
const DT := 1.0 / 60.0
const F := PMsg.F_GROUND | PMsg.F_ALIVE
var root: Node3D
var fails := 0
var vals := {}            ## numbers for the polish gate (--out=<dir> writes <dir>/values.anim.json, read by tools/polish_gate_rules.json)

func check(name: String, ok: bool, detail := "") -> void:
	if ok: print("[pl1] ok   ", name, "  ", detail)
	else: fails += 1; print("[pl1] FAIL ", name, "  ", detail)

func _ready() -> void:
	root = Node3D.new(); add_child(root)
	var parts := str(Config.args.get("part", "aim,aimat,muzzle,response,perf,crowd,carry")).split(",")
	for p: String in parts:
		if has_method("_" + p): await call("_" + p)
	var out := str(Config.args.get("out", ""))
	if out != "":
		var f := FileAccess.open(out.path_join("values.anim.json"), FileAccess.WRITE)
		if f != null: f.store_string(JSON.stringify(vals, " ")); f.close()
	print("[test] ", "PASS" if fails == 0 else "FAIL %d" % fails)
	get_tree().quit(0 if fails == 0 else 1)

func _avatar(body := 7, lod := 0, manual := true) -> Avatar:
	var av := Avatar.new(); root.add_child(av); av.show_tag = false; av.manual_clock = manual
	av.set_view({"outfit": Outfit.default_for(body), "key": "t%d_%d" % [body, lod], "team_color": Color(0, 0, 0, 0)}, lod)
	return av

func _bone(av: Avatar, bone: String) -> Vector3:
	var sk: Skeleton3D = av._skel
	var i := sk.find_bone(bone)
	return sk.global_transform * sk.get_bone_global_pose(i).origin if i >= 0 else Vector3.ZERO

## Steps the avatar n frames, one real frame each (the bone attachments of the hand slot are updated at the end of a frame).
func _run(av: Avatar, n: int, vel: Vector3, yaw: float, pitch: float, flags: int) -> void:
	for f in n:
		av.position += vel * DT
		av.update_motion(DT, vel, yaw, pitch, flags)
		await get_tree().process_frame

## The barrel direction of the held model in the world (its -Z axis).
func _barrel(av: Avatar) -> Vector3:
	var m := av._weapon.get_child(0) as Node3D
	return (m.global_transform.basis * Vector3(0, 0, -1)).normalized()

static func view_dir(yaw: float, pitch: float) -> Vector3: return Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3.FORWARD

func _aim() -> void:
	var worst := {}
	for body in [7, 8, 0]:
		var av := _avatar(body)
		await get_tree().process_frame
		for hs: String in str(Config.args.get("held", "1,4,5,7,12,13,14")).split(","):
			var held := int(hs)
			av.set_held(held)
			var per := []
			await _run(av, 40, Vector3.ZERO, 0.0, 0.0, F)
			for mode: Array in [["stand", Vector3.ZERO, 0.0, F], ["walk", Vector3(0, 0, -2.0), 0.0, F], ["strafe", Vector3(5, 0, 0), 0.0, F], ["crouch", Vector3.ZERO, 0.0, F | PMsg.F_CROUCH], ["turned", Vector3.ZERO, 1.2, F]]:
				var row := []
				await _run(av, 40, mode[1], mode[2], 0.0, mode[3])
				for pitch: float in [-1.4, -0.9, -0.4, 0.0, 0.4, 0.9, 1.4]:
					await _run(av, 6, mode[1], mode[2], pitch, mode[3])
					var e := rad_to_deg(_barrel(av).angle_to(view_dir(mode[2], pitch)))
					row.append(e)
				per.append([mode[0], row])
			var mx := 0.0
			var line := ""
			for r: Array in per:
				var m := 0.0
				for e: float in r[1]: m = maxf(m, e)
				mx = maxf(mx, m)
				line += " %s %.0f" % [r[0], m]
			if str(Config.args.get("rows", "")) == "1": for r: Array in per: print("[pl1]   ", r[0], " ", r[1].map(func(e): return snappedf(e, 0.1)))
			print("[pl1] aim body %d held %d: worst error in degrees over pitch -80..80:%s" % [body, held, line])
			worst["%d_%d" % [body, held]] = mx
		av.queue_free()
	var all := 0.0; var classic := 0.0
	for k: String in worst:
		if k.begins_with("0_"): classic = maxf(classic, worst[k])
		else: all = maxf(all, worst[k])
	vals["anim.aim_err_deg_humans"] = snappedf(all, 0.1); vals["anim.aim_err_deg_classic"] = snappedf(classic, 0.1)
	check("the held object points along the view within 2 degrees at every pitch, standing, walking, strafing, crouching, turned (humans, worst %.2f)" % all, all < 2.0)
	check("... and within 10 degrees on the classic bodies, whose squashed crouch bends the aim (worst %.1f)" % classic, classic < 10.0)
	await _holds()

## Muzzle exactness, two ways. (1) What the code reads right after update_motion in the same frame against what is drawn at the end of that frame (the marker in the
## hand slot, after the engine updated the bone attachments). (2) Avatars at detail 1 and 2, whose pose is refreshed at 15 and 8 Hz, against a reference that is
## refreshed every frame: the same inputs, the same place, so any difference is the pose that is stale (or the modifiers a far body skips).
func _muzzle() -> void:
	var modes := [["stand", Vector3.ZERO, F, 0.0, false], ["walk", Vector3(0, 0, -2.0), F, 0.0, false], ["run", Vector3(0, 0, -6.0), F, 0.0, false], ["crouch", Vector3.ZERO, F | PMsg.F_CROUCH, 0.0, false],
		["turning 2.5 rad/s", Vector3.ZERO, F, 2.5, false], ["aiming sweep", Vector3(0, 0, -2.0), F, 0.0, true], ["strafe+turn", Vector3(4, 0, 0), F, 1.5, true]]
	for body in [7, 8, 0]:
		var av := _avatar(body)
		await get_tree().process_frame
		av.set_held(12)
		var worst := 0.0
		for mode: Array in modes:
			var yaw := 0.0; var pitch := 0.0; var w := 0.0
			for f in 120:
				yaw += float(mode[3]) * DT
				if mode[4]: pitch = sin(f * 0.07) * 1.2
				var v := (mode[1] as Vector3).rotated(Vector3.UP, yaw)
				av.position += v * DT
				av.update_motion(DT, v, yaw, pitch, mode[2])
				var read := av.muzzle_global()
				await get_tree().process_frame
				if f > 30: w = maxf(w, read.distance_to(av._muzzle.global_position) * 100.0)
			worst = maxf(worst, w)
			print("[pl1] muzzle read in the frame vs drawn, body %d %s: worst %.2f cm" % [body, mode[0], w])
		if body == 0: vals["anim.muzzle_cm_classic"] = snappedf(worst, 0.01)
		else: vals["anim.muzzle_cm_near"] = maxf(float(vals.get("anim.muzzle_cm_near", 0.0)), snappedf(worst, 0.01))
		check("muzzle_global() is where the muzzle is drawn (body %d%s, worst %.2f cm)" % [body, " classic" if body == 0 else "", worst], worst < 1.0)
		av.queue_free()
	# At mid and far detail the body is refreshed at 15 and 8 Hz. While a beam is pointed (aim_at, called every frame by the beam) it is refreshed every frame, so the muzzle is exactly
	# where the every-frame body has it; without a beam only the regular rate, the early refresh of near and mid bodies and the changes of state refresh it.
	for body in [7, 8]:
		for lod in [1, 2]:
			for beam in [true, false]:
				var ref := _avatar(body, 0)
				var av := _avatar(body, lod, false)
				await get_tree().process_frame
				ref.set_held(12); av.set_held(12)
				var worst := 0.0
				for mode: Array in modes:
					var yaw := 0.0; var pitch := 0.0; var w := 0.0
					for f in 150:
						yaw += float(mode[3]) * DT
						if mode[4]: pitch = sin(f * 0.07) * 1.2
						var v := (mode[1] as Vector3).rotated(Vector3.UP, yaw)
						ref.position += v * DT; av.position += v * DT
						if beam:
							var off := Vector3(0, 1.5, 0) + Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3(0, 0, -8.0)   # the end of the beam: the prop held out in the view
							ref.aim_at(ref.position + off, 0.4); av.aim_at(av.position + off, 0.4)
						ref.update_motion(DT, v, yaw, pitch, mode[2]); av.update_motion(DT, v, yaw, pitch, mode[2])
						if f > 40:
							w = maxf(w, ref.muzzle_global().distance_to(av.muzzle_global()) * 100.0)
						await get_tree().process_frame
					worst = maxf(worst, w)
					print("[pl1] muzzle at detail %d (%s) against a body refreshed every frame, body %d %s: worst %.2f cm" % [lod, "beam" if beam else "no beam", body, mode[0], w])
				print("[pl1] muzzle body %d detail %d %s worst over all cases: %.1f cm" % [body, lod, "beam" if beam else "no beam", worst])
				var lim := 6.0 if beam else (30.0 if lod == 1 else 70.0)
				var key := "anim.muzzle_cm_detail%d%s" % [lod, "" if beam else "_nobeam"]
				vals[key] = maxf(float(vals.get(key, 0.0)), snappedf(worst, 0.1))
				check("muzzle at detail %d %s within %.0f cm of the every-frame muzzle, running and turning included (body %d, worst %.1f cm)" % [lod, "with a beam" if beam else "without a beam", lim, body, worst], worst < lim)
				ref.queue_free(); av.queue_free()

# ------------------------------------------------------------------------------------------------ response
const SIG := ["hand_l", "hand_r", "foot_l", "foot_r", "pelvis", "Head", "spine_03", "calf_l", "calf_r"]

func _sig(av: Avatar) -> Array:
	var out := []
	for b: String in SIG: out.append(av.to_local(_bone(av, b)))
	return out

func _sig_diff(a: Array, b: Array) -> float:
	var d := 0.0
	for i in a.size(): d = maxf(d, (a[i] as Vector3).distance_to(b[i]))
	return d

## Two identical bodies run side by side; at frame 0 one of them gets `change`. The first frame in which any tracked bone is 5 mm away from the other's is the first visible
## change; `peak80` is the frame where the difference first reaches 80 % of its largest value in the next 40 frames (how long the body takes to get there).
func _case(name: String, body: int, held: int, before: Array, change: Callable, after: Array, detail := 0) -> Array:
	var a := _avatar(body, detail, detail == 0); var b := _avatar(body, detail, detail == 0)
	await get_tree().process_frame
	if held > 0: a.set_held(held); b.set_held(held)
	var yaw := 0.0
	for f in 120:
		for av: Avatar in [a, b]:
			av.position += (before[0] as Vector3) * DT
			av.update_motion(DT, before[0], yaw, before[1], before[2])
		await get_tree().process_frame
	var first := -1; var peak := 0.0; var diffs := []
	for f in 40:
		a.position += (before[0] as Vector3) * DT; b.position += (after[0] as Vector3) * DT
		if f == 0: change.call(b)
		a.update_motion(DT, before[0], yaw, before[1], before[2])
		b.update_motion(DT, after[0], after[3], after[1], after[2])
		# the body that changes keeps the root of the other one so that only the pose is compared
		var d := _sig_diff(_sig(a), _sig(b))
		diffs.append(d); peak = maxf(peak, d)
		if first < 0 and d > 0.005: first = f + 1
		await get_tree().process_frame
	if str(Config.args.get("dump", "")) != "": print("[pl1]   diffs in cm: ", diffs.slice(0, 16).map(func(x): return snappedf(x * 100.0, 0.1)))
	var p80 := -1
	for f in diffs.size():
		if diffs[f] >= 0.8 * peak: p80 = f + 1; break
	print("[pl1] response %-34s body %d: first visible change after %s frames (%s ms), 80%% of the change after %d frames (peak %.0f cm)" % [name, body, str(first) if first > 0 else ">40", str(snappedf(first * 16.7, 1.0)) if first > 0 else "-", p80, peak * 100.0])
	a.queue_free(); b.queue_free()
	return [first, p80, peak]

func _response() -> void:
	var G := F
	var fwd := Vector3(0, 0, -5.0)
	var cases := [
		["start jogging from standing", 0, [Vector3.ZERO, 0.0, G], func(av): pass, [fwd, 0.0, G, 0.0]],
		["stop from jogging", 0, [fwd, 0.0, G], func(av): pass, [Vector3.ZERO, 0.0, G, 0.0]],
		["jog -> strafe right", 0, [fwd, 0.0, G], func(av): pass, [Vector3(5, 0, 0), 0.0, G, 0.0]],
		["jog -> walk backwards", 0, [fwd, 0.0, G], func(av): pass, [Vector3(0, 0, 3.0), 0.0, G, 0.0]],
		["jump (leaves the ground)", 0, [Vector3.ZERO, 0.0, G], func(av): pass, [Vector3(0, 7.2, 0), 0.0, PMsg.F_ALIVE, 0.0]],
		["jump while jogging", 0, [fwd, 0.0, G], func(av): pass, [Vector3(0, 7.2, -5.0), 0.0, PMsg.F_ALIVE, 0.0]],
		["crouch", 0, [Vector3.ZERO, 0.0, G], func(av): pass, [Vector3.ZERO, 0.0, G | PMsg.F_CROUCH, 0.0]],
		["draw a rifle (held changes)", 0, [Vector3.ZERO, 0.0, G], func(av): av.set_held(5), [Vector3.ZERO, 0.0, G, 0.0]],
		["fire (armed)", 5, [Vector3.ZERO, 0.0, G], func(av): av.shoot(), [Vector3.ZERO, 0.0, G, 0.0]],
		["throw", 0, [Vector3.ZERO, 0.0, G], func(av): av.act(HumanMotion.ACT_THROW), [Vector3.ZERO, 0.0, G, 0.0]],
		["hit from the front", 0, [Vector3.ZERO, 0.0, G], func(av): av.hurt(0), [Vector3.ZERO, 0.0, G, 0.0]],
		["start carrying (physgun)", 12, [Vector3.ZERO, 0.0, G], func(av): av.carry_load = 0.6, [Vector3.ZERO, 0.0, G | PMsg.F_CARRY, 0.0]],
		["view turns 60 degrees (standing)", 0, [Vector3.ZERO, 0.0, G], func(av): pass, [Vector3.ZERO, 0.0, G, 1.05]],
		["view turns 60 degrees (jogging)", 0, [fwd, 0.0, G], func(av): pass, [fwd, 0.0, G, 1.05]],
		["aim pitch 0 -> 60 degrees up (armed)", 5, [Vector3.ZERO, 0.0, G], func(av): pass, [Vector3.ZERO, 1.05, G, 0.0]],
	]
	for body in [7, 8]:
		for c: Array in cases:
			var r: Array = await _case(c[0], body, c[1], c[2], c[3], c[4])
			vals["anim.response_frames_max"] = maxi(int(vals.get("anim.response_frames_max", 0)), int(r[0]) if r[0] > 0 else 99)
			if body == 7:
				var ok: bool = r[0] > 0 and r[0] <= 3
				check("%s: visible within 3 frames (%d)" % [c[0], r[0]], ok)
	# mid and far bodies are refreshed at 15 and 8 Hz: a change must still show within the same time
	for detail in [1, 2]:
		for c: Array in [cases[4]]:
			var r: Array = await _case(c[0] + " (detail %d)" % detail, 7, c[1], c[2], c[3], c[4], detail)

# ------------------------------------------------------------------------------------------------ cost
## 16 characters in view (6 near, 6 mid, 4 far, a third of them armed, all running and turning), update_motion for all of them each frame: milliseconds per frame, the
## best of three runs (the PC is shared, so the mean of one run is noise) and the number of full pose updates per second per body of each detail level.
func _perf() -> void:
	var cam := Camera3D.new(); root.add_child(cam); cam.position = Vector3(2.5, 1.7, 14.0); cam.current = true
	var avs: Array[Avatar] = []
	var lods := []
	for k in 3: for _i in [6, 6, 4][k]: lods.append(k)
	for i in 16:
		var av := Avatar.new(); root.add_child(av); av.show_tag = false
		av.set_view({"outfit": Outfit.default_for(7 + (i % 2)), "key": "q%d" % i, "team_color": Color(0, 0, 0, 0)}, lods[i])
		av.position = Vector3(i % 6, 0, i / 6)
		av.set_held([1, 0, 12][i % 3])
		avs.append(av)
	await get_tree().process_frame
	var best := 1.0e9
	var calls := [0, 0, 0]
	for rep in 3:
		var usec := 0; var n := 0
		var c0 := []
		for av in avs: c0.append(av._motion.pose.calls)
		for f in 300:
			var t0 := Time.get_ticks_usec()
			for i in avs.size():
				var yaw := 0.4 * sin(f * 0.02 + i)
				avs[i].update_motion(DT, Vector3(0, 0, -5.0).rotated(Vector3.UP, yaw), yaw, 0.2 * sin(f * 0.05), F)
			if f >= 30: usec += Time.get_ticks_usec() - t0; n += 1
			await get_tree().process_frame
		best = minf(best, usec / 1000.0 / n)
		if rep == 2:
			for i in avs.size(): calls[lods[i]] += avs[i]._motion.pose.calls - c0[i]
	print("[pl1] cost: 16 characters (6 near, 6 mid, 4 far) %.2f ms per frame (best of 3 runs); full pose updates per second per body: near %.0f, mid %.0f, far %.0f" % [best, calls[0] / 6.0 / 5.0, calls[1] / 6.0 / 5.0, calls[2] / 4.0 / 5.0])
	vals["anim.cost_ms_16"] = snappedf(best, 0.01)
	check("16 characters cost under 2 ms per frame (%.2f)" % best, best < 2.0)
	for av in avs: av.queue_free()
	cam.queue_free()

## Crowds in a fight: 16 bodies, armed, shooting and being hit, by detail level. Milliseconds per frame (best of 3 runs of 300 frames). `shots` is frames between shots of a body (0: none),
## `hits` frames between hits (0: none). Run the same on unchanged code and compare: the PC is shared.
func _crowd() -> void:
	var cam := Camera3D.new(); root.add_child(cam); cam.position = Vector3(2.5, 1.7, 14.0); cam.current = true
	var scenarios := [
		["mixed 6/6/4, 12 shots/s, hit every 40 frames", [6, 6, 4], 5, 40],
		["16 far, 12 shots/s, hit every 40 frames", [0, 0, 16], 5, 40],
		["16 far, 3 shots/s, no hits", [0, 0, 16], 20, 0],
		["16 far, 12 shots/s, no hits", [0, 0, 16], 5, 0],
		["16 far, no shots, hit every 40 frames", [0, 0, 16], 0, 40],
		["16 far, idle running", [0, 0, 16], 0, 0],
		["mixed 6/6/4, idle running", [6, 6, 4], 0, 0],
	]
	var only := str(Config.args.get("scenario", ""))
	var rates := {}; var costs := {}
	for sc: Array in scenarios:
		if only != "" and not str(sc[0]).begins_with(only): continue
		var lods := []
		for k in 3: for _i in int((sc[1] as Array)[k]): lods.append(k)
		var avs: Array[Avatar] = []
		for i in 16:
			var av := Avatar.new(); root.add_child(av); av.show_tag = false
			av.set_view({"outfit": Outfit.default_for(7 + (i % 2)), "key": "w%d" % i, "team_color": Color(0, 0, 0, 0)}, lods[i])
			av.position = Vector3(i % 6, 0, i / 6)
			av.set_held([5, 1, 12][i % 3])
			avs.append(av)
		await get_tree().process_frame
		var best := 1.0e9
		var calls := 0
		var reps := int(Config.args.get("reps", 3))
		for rep in reps:
			var usec := 0; var n := 0
			var c0 := 0
			for av in avs: c0 += av._motion.pose.calls
			for f in 300:
				var t0 := Time.get_ticks_usec()
				for i in avs.size():
					var yaw := 0.4 * sin(f * 0.02 + i)
					if int(sc[2]) > 0 and (f + i * 3) % int(sc[2]) == 0: avs[i].shoot()
					if int(sc[3]) > 0 and (f + i * 7) % int(sc[3]) == 0: avs[i].hurt(0)
					avs[i].update_motion(DT, Vector3(0, 0, -5.0).rotated(Vector3.UP, yaw), yaw, 0.2 * sin(f * 0.05), F)
				if f >= 30: usec += Time.get_ticks_usec() - t0; n += 1
				await get_tree().process_frame
			best = minf(best, usec / 1000.0 / n)
			if rep == reps - 1:
				for av in avs: calls += av._motion.pose.calls
				calls -= c0
		print("[pl1] crowd %s: %.2f ms per frame (best of %d), %.1f full pose updates per second per body" % [sc[0], best, reps, calls / 16.0 / 5.0])
		rates[sc[0]] = calls / 16.0 / 5.0; costs[sc[0]] = best
		for av in avs: av.queue_free()
		await get_tree().process_frame
	cam.queue_free()
	if only != "": return
	# events do not make a body dearer: shooting and being hit leave the number of pose updates where the level of detail puts it (a far body 8 per second, whatever it does)
	var far_idle: float = rates["16 far, idle running"]; var mixed_idle: float = rates["mixed 6/6/4, idle running"]
	vals["anim.crowd_far_hz"] = snappedf(maxf(rates["16 far, 12 shots/s, hit every 40 frames"], rates["16 far, 12 shots/s, no hits"]), 0.1)
	vals["anim.crowd_mixed_fight_ratio"] = snappedf(rates["mixed 6/6/4, 12 shots/s, hit every 40 frames"] / mixed_idle, 0.01)
	vals["anim.crowd_fight_ms"] = snappedf(costs["mixed 6/6/4, 12 shots/s, hit every 40 frames"], 0.01)
	check("16 far bodies firing 12 shots/s and being hit are updated at most 8.5 times a second (%.1f), as when idle (%.1f)" % [vals["anim.crowd_far_hz"], far_idle], vals["anim.crowd_far_hz"] <= 8.5)
	check("a fight does not raise the pose updates of 16 mixed bodies by more than 10 %% (x%.2f)" % vals["anim.crowd_mixed_fight_ratio"], vals["anim.crowd_mixed_fight_ratio"] <= 1.1)
	check("16 mixed bodies shooting and being hit cost under 2.5 ms per frame (%.2f; unchanged code 0.9 to 1.3 on the same PC)" % vals["anim.crowd_fight_ms"], vals["anim.crowd_fight_ms"] < 2.5)

## Carrying: the lean of the trunk (pelvis to neck, degrees back from the vertical in the body's own plane), with no load and with the heaviest, physgun in
## both hands, walking at 2 m/s. A heavy load must show from far away: the trunk leans back (the head is judged by the pictures: its bone does not say where it looks).
func _carry() -> void:
	var res := {}
	for body in [7, 8]:
		for load_f in [0.0, 0.5, 1.0]:
			var av := _avatar(body); await get_tree().process_frame
			av.set_held(12); av.carry_load = load_f
			var back := 0.0; var head := 0.0; var n := 0
			var feet := []
			var yaw := 0.0
			for f in 150:
				av.position += Vector3(0, 0, -2.0) * DT
				av.update_motion(DT, Vector3(0, 0, -2.0), yaw, 0.0, F | PMsg.F_CARRY)
				await get_tree().process_frame
				if f >= 60:
					var pel := av.to_local(_bone(av, "pelvis")); var neck := av.to_local(_bone(av, "neck_01")); var hd := av.to_local(_bone(av, "Head"))
					var tr := neck - pel
					back += rad_to_deg(atan2(tr.z, tr.y)); n += 1   # the avatar faces -Z: the neck behind (positive z) is a lean back
					head += rad_to_deg(atan2((hd - neck).z, (hd - neck).y))
					feet.append(absf(av.to_local(_bone(av, "foot_l")).z - av.to_local(_bone(av, "foot_r")).z))
			feet.sort()
			res["%d_%.1f" % [body, load_f]] = [back / n, head / n, feet[-1]]
			print("[pl1] carry body %d load %.1f: trunk leans %.1f degrees back, head %.1f degrees back of the trunk, widest stride %.0f cm" % [body, load_f, back / n, head / n, feet[-1] * 100.0])
			av.queue_free()
	var lean: float = res["7_1.0"][0] - res["7_0.0"][0]
	vals["anim.carry_lean_extra_deg"] = snappedf(lean, 0.1)
	check("carrying the heaviest load leans the trunk at least 15 degrees further back than carrying nothing (%.1f)" % lean, lean >= 15.0)

## Microsecond cost of one full pose update of one body, best of 8 batches of 250 (the shared PC makes means useless): unarmed, with a rifle, with the physgun.
func _micro() -> void:
	var av := _avatar(7)
	await get_tree().process_frame
	var out := []
	for held in [0, 5, 12]:
		av.set_held(held)
		for f in 60: av.update_motion(DT, Vector3(0, 0, -5), 0.0, 0.0, F)
		var best := 1.0e9
		for b in 8:
			var t0 := Time.get_ticks_usec()
			for f in 250: av.update_motion(DT, Vector3(0, 0, -5), 0.3 * sin(f * 0.1), 0.4 * sin(f * 0.07), F)
			best = minf(best, (Time.get_ticks_usec() - t0) / 250.0)
			await get_tree().process_frame
		out.append("held %d: %.0f us" % [held, best])
	print("[pl1] micro cost of one pose update: ", ", ".join(out))
	av.queue_free()

## Every tool and gun has its own hold: the distance of the grip from the shoulder and whether the left hand supports it, counted over the ten aimed things.
func _holds() -> void:
	var av := _avatar(7)
	await get_tree().process_frame
	var seen := {}
	var worst_gap := 0.0
	for held in [1, 2, 3, 4, 5, 6, 7, 12, 13, 14]:
		av.set_held(held)
		await _run(av, 30, Vector3.ZERO, 0.0, 0.0, F)
		var sh := _bone(av, "upperarm_r"); var grip: Vector3 = (av._skel.get_node("handslot_r") as Node3D).global_position
		var reach := sh.distance_to(grip)
		seen["%d_%d" % [roundi(reach / 0.03), 1 if av._motion._two_hands else 0]] = true
		var gap: float = av._motion.pose.grip_gap * av._skel.global_transform.basis.get_scale().x if av._motion._two_hands else 0.0
		worst_gap = maxf(worst_gap, gap)
		print("[pl1] hold of %s: grip %.2f m from the shoulder, left hand %s%s" % [Avatar.HELD_KEYS[held], reach, "on it" if av._motion._two_hands else "free", (", %.1f cm short of the forestock" % (gap * 100.0)) if gap > 0.0 else ""])
	vals["anim.holds_distinct"] = seen.size()
	check("the ten guns and tools have at least six different holds (%d)" % seen.size(), seen.size() >= 6)
	av.queue_free()

## Avatar.aim_at(point): the barrel points at the place (a beam's end, the prop in the beam) from where the muzzle is, standing and strafing, any side and height.
func _aimat() -> void:
	var worst := 0.0
	for body in [7, 8]:
		var av := _avatar(body)
		await get_tree().process_frame
		av.set_held(12)
		for mode: Array in [["stand", Vector3.ZERO], ["strafe", Vector3(5, 0, 0)]]:
			for target: Vector3 in [Vector3(3, 2.5, -4), Vector3(-4, 0.2, -2), Vector3(0.5, 1.0, -2.5), Vector3(5, 6, 2), Vector3(-1, -1.0, -5)]:
				av.position = Vector3.ZERO
				for f in 40:
					av.aim_at(target, 0.5)
					av.update_motion(DT, mode[1], 0.0, 0.0, F)
					await get_tree().process_frame
				var e := rad_to_deg(_barrel(av).angle_to((target - av.muzzle_global()).normalized()))
				worst = maxf(worst, e)
		av.queue_free()
	vals["anim.aim_at_err_deg"] = snappedf(worst, 0.1)
	check("aim_at(point): the barrel is on the point within 3 degrees from the muzzle (worst %.1f)" % worst, worst < 3.0)
