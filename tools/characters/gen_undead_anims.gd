extends Node
## Makes the clips of the five undead kinds from the retargeted human libraries (assets/humans/anims_<m|f>.res, made by gen_anims.gd):
##   res://assets/humans/undead_anims_m.res and undead_anims_f.res    clips named <kind>_<state>: idle walk run windup attack hit death rise (+ climb)
## Every clip is the pack's zombie, jog or death clip with the kind's posture and gait written into it (world-space bone rotations, longer or shorter
## strides by two-bone leg solving, time scaling so that the feet fit the kind's real speed); the crawler's are made entirely by solving
## the four limbs onto planted contact points. Each clip carries the meta "speed": how fast (m/s at model scale 1) its planted feet move backwards, so
## NpcView can set the playback speed from the real speed and the feet do not slide.
## Run from the worktree root:  ./gd run -- --no-ui --no-save --test=res://../tools/characters/gen_undead_anims.gd [--sex=m]
const OUT := "res://assets/humans/undead_anims_%s.res"
const SKEL := "Rig/Skeleton3D:"
const FPS := 30.0
const D2R := PI / 180.0
## Authoritative ground speed (m/s at model scale 1) of the pack's own clips, from the packs' root-motion files (tools/characters/undead_rm.gd).
const BASE_SPEED := {"Zombie_Walk_Fwd_Loop": 1.05, "Walk_Loop": 0.97, "Jog_Fwd_Loop": 5.36, "Sprint_Loop": 8.25}

var d: Dictionary
var lib: AnimationLibrary
var sex := "m"

# ------------------------------------------------------------------------------------------------ kinds
## scale: node scale of the character (HumanChar's own 0.989 included); speed / run: m/s of the server (npc_kinds.gd); k: stride length factor
## post: static posture {bone: Vector3(deg about world X = lean forward, Y = turn to the left, Z = roll to the right)}; the keys are applied parent first.
func kinds() -> Dictionary:
	return {
	"walker": {"scale": 1.0, "speed": 2.1, "run": 3.6,
		"idle": {"base": "Zombie_Idle_Loop"},
		"walk": {"base": "Zombie_Walk_Fwd_Loop", "k": 1.35},
		"runc": {"base": "Jog_Fwd_Loop", "k": 0.62},
		"post": {"spine_01": Vector3(2, 0, 0), "spine_03": Vector3(0, 0, 0), "neck_01": Vector3(-8, 0, 0), "Head": Vector3(-34, 0, 12),
			"upperarm_r": Vector3(0, 0, 8), "lowerarm_l": Vector3(14, 0, 0)},
		"sway": {"spine_02": [Vector3(0, 7, 4), 1.0, 0.0], "Head": [Vector3(0, 8, 5), 1.0, 0.25], "pelvis": [Vector3(0, 4, 3), 1.0, 0.0]}},
	"runner": {"scale": 1.07, "speed": 4.6, "run": 4.6,
		"idle": {"base": "Zombie_Idle_Loop"},
		"walk": {"base": "Jog_Fwd_Loop", "k": 1.0},
		"runc": {"base": "Jog_Fwd_Loop", "k": 1.0},
		"post": {"pelvis": Vector3(10, 0, 0), "spine_01": Vector3(10, 0, 0), "spine_03": Vector3(16, 0, 0), "neck_01": Vector3(-6, 0, 0), "Head": Vector3(-56, 0, 14),
			"upperarm_r": Vector3(-48, 0, 0), "lowerarm_r": Vector3(-50, 0, 0), "upperarm_l": Vector3(20, 0, 14), "lowerarm_l": Vector3(-50, 0, 0)},
		"sway": {"spine_02": [Vector3(0, 12, 7), 1.0, 0.0], "Head": [Vector3(0, 14, 10), 1.0, 0.3], "upperarm_l": [Vector3(30, 0, 22), 1.0, 0.5],
			"upperarm_r": [Vector3(-22, 0, 10), 1.0, 0.0], "pelvis": [Vector3(0, 6, 4), 1.0, 0.0]}},
	"brute": {"scale": 1.45, "speed": 1.5, "run": 3.0,
		"idle": {"base": "Zombie_Idle_Loop"},
		"walk": {"base": "Zombie_Walk_Fwd_Loop", "k": 1.25},
		"runc": {"base": "Jog_Fwd_Loop", "k": 0.5},
		"post": {"pelvis": Vector3(3, 0, 0), "spine_01": Vector3(2, 0, 0), "spine_02": Vector3(2, 0, 0), "spine_03": Vector3(0, 0, 0), "neck_01": Vector3(-8, 0, 0),
			"Head": Vector3(-36, 0, 0), "upperarm_l": Vector3(-25, 0, 12), "upperarm_r": Vector3(-25, 0, -12),
			"thigh_l": Vector3(0, 0, 2), "thigh_r": Vector3(0, 0, -2)},
		"sway": {"pelvis": [Vector3(0, 8, 7), 1.0, 0.0], "spine_02": [Vector3(0, -12, -9), 1.0, 0.0], "Head": [Vector3(0, 0, 6), 1.0, 0.2]}},
	"crawler": {"scale": 0.78, "speed": 2.7, "run": 3.6},
	"climber": {"scale": 0.97, "speed": 3.0, "run": 4.2,
		"idle": {"base": "Zombie_Idle_Loop"},
		"walk": {"base": "Jog_Fwd_Loop", "k": 0.82},
		"runc": {"base": "Jog_Fwd_Loop", "k": 0.9},
		"post": {"pelvis": Vector3(6, 0, 0), "spine_01": Vector3(8, 0, 0), "spine_03": Vector3(6, 0, 0), "neck_01": Vector3(-6, 0, 0), "Head": Vector3(-44, 0, 0),
			"upperarm_l": Vector3(-95, 0, 16), "upperarm_r": Vector3(-110, 0, -12), "lowerarm_l": Vector3(-40, 0, 0), "lowerarm_r": Vector3(-30, 0, 0)},
		"sway": {"spine_02": [Vector3(0, 9, 6), 1.0, 0.0], "Head": [Vector3(0, 10, 4), 1.0, 0.4]}},
	}

# ------------------------------------------------------------------------------------------------ run
func _ready() -> void:
	var sexes: Array = [str(Config.args["sex"])] if Config.args.has("sex") else ["m", "f"]
	for s: String in sexes:
		sex = s
		d = HumanChar._body(sex)
		lib = HumanChar.library(sex)
		var out := AnimationLibrary.new()
		var kd := kinds()
		for kind: String in kd:
			for nm: String in ["idle", "walk", "run", "windup", "attack", "hit", "death", "rise", "climb"]:
				if nm == "climb" and kind != "climber": continue
				var a: Animation = call("clip_" + nm, kind, kd[kind])
				if a == null: continue
				a.optimize(0.0015, 0.001, 3)
				out.add_animation("%s_%s" % [kind, nm], a)
		for n in out.get_animation_list(): out.get_animation(n).compress(8192, 120, 4.0)
		var err := ResourceSaver.save(out, OUT % sex, ResourceSaver.FLAG_COMPRESS)
		print("[undead] %s: %d clips saved, %d bytes, err %d" % [sex, out.get_animation_list().size(), FileAccess.get_file_as_bytes(OUT % sex).size(), err])
		for n in out.get_animation_list():
			var a := out.get_animation(n)
			print("  %-18s len %.2f speed %.2f" % [n, a.length, float(a.get_meta("speed", 0.0))])
	get_tree().quit(0)

# ------------------------------------------------------------------------------------------------ baking
var _bake_bones: Array = []

func _bones() -> Array:
	if _bake_bones.is_empty():
		for i in d.names.size():
			var n: String = d.names[i]
			if i == 0 or n.begins_with("handslot") or n.begins_with("wp_"): continue
			_bake_bones.append(i)
	return _bake_bones

## frames: Callable(t) -> Array of local transforms. Writes rotation tracks for every bone and the pelvis position.
func bake(length: float, frame_fn: Callable, loop: bool, speed := 0.0) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var tr := {}
	for i: int in _bones():
		var t := a.add_track(Animation.TYPE_ROTATION_3D)
		a.track_set_path(t, NodePath(SKEL + str(d.names[i])))
		tr[i] = t
	var tp := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(tp, NodePath(SKEL + "pelvis"))
	var pel: int = d.index["pelvis"]
	var n := int(ceil(length * FPS))
	for k in n + 1:
		var t := minf(k / FPS, length)
		var loc: Array = frame_fn.call(t)
		for i: int in _bones(): a.rotation_track_insert_key(tr[i], t, (loc[i] as Transform3D).basis.get_rotation_quaternion())
		a.position_track_insert_key(tp, t, (loc[pel] as Transform3D).origin)
	a.set_meta("speed", speed)
	return a

func _src(name: String) -> Animation: return lib.get_animation(name)

func _sample(name: String, t: float, loop: bool) -> Array:
	var a := _src(name)
	var tt := fposmod(t, a.length) if loop else clampf(t, 0.0, a.length)
	return UndeadRig.pose_from(d, a, tt)

## Post posture and sway on a pose: world rotations per bone, parents first.
func _posture(loc: Array, post: Dictionary, sway: Dictionary, phase: float, amount := 1.0) -> void:
	for i in d.names.size():
		var n: String = d.names[i]
		var v := Vector3.ZERO
		if post.has(n): v += (post[n] as Vector3) * amount
		if sway.has(n):
			var s: Array = sway[n]
			v += (s[0] as Vector3) * sin((phase * float(s[1]) + float(s[2])) * TAU) * amount
		if v != Vector3.ZERO: UndeadRig.rotate_world(d, loc, i, UndeadRig.euler_world(v))

## Longer or shorter strides: the ankles' forward distance from the pelvis is scaled by k, the legs are solved onto the new places and the
## pelvis sinks when a leg would be overstretched. Feet keep their world orientation and height.
func _stride(loc: Array, k: float) -> void:
	if absf(k - 1.0) < 0.01: return
	var g := UndeadRig.globals(d, loc)
	var pel: int = d.index["pelvis"]
	var po: Vector3 = (g[pel] as Transform3D).origin
	var targets := {}; var poles := {}
	for sd in ["l", "r"]:
		var lg := UndeadRig.leg(d, sd)
		var hip: Vector3 = (g[lg[0]] as Transform3D).origin
		var knee: Vector3 = (g[lg[1]] as Transform3D).origin
		var ank: Vector3 = (g[lg[2]] as Transform3D).origin
		var rel := ank - po
		rel.z *= k
		targets[sd] = po + rel
		var ax := (ank - hip).normalized()
		poles[sd] = (knee - hip) - ax * (knee - hip).dot(ax)
	# sink the pelvis until both legs can reach
	var sink := 0.0
	var l1: float = ((g[d.index["calf_l"]] as Transform3D).origin - (g[d.index["thigh_l"]] as Transform3D).origin).length()
	var l2: float = ((g[d.index["foot_l"]] as Transform3D).origin - (g[d.index["calf_l"]] as Transform3D).origin).length()
	for _it in 40:
		var worst := 0.0
		for sd in ["l", "r"]:
			var hip := (g[UndeadRig.leg(d, sd)[0]] as Transform3D).origin - Vector3(0, sink, 0)
			worst = maxf(worst, (targets[sd] - hip).length() - (l1 + l2) * 0.97)
		if worst <= 0.0: break
		sink += 0.006
	loc[pel] = Transform3D((loc[pel] as Transform3D).basis, (loc[pel] as Transform3D).origin + _up_local(-sink))
	for sd in ["l", "r"]:
		UndeadRig.solve_limb(d, loc, UndeadRig.leg(d, sd), targets[sd], poles[sd])

## The pelvis position lives in the (turned) root's space: a world displacement upwards of h, or the pelvis moved to world height h (keeping its other axes).
func _up_local(h: float, keep := Vector3.INF) -> Vector3:
	var rb: Basis = (d.grest[0] as Transform3D).basis
	var up := rb.inverse() * Vector3(0, h, 0)
	if keep == Vector3.INF: return up
	var w := rb * keep        # current world position of the pelvis (root at the origin)
	return rb.inverse() * Vector3(0, h, w.z * 0.0)

func _speed_of(base: String, k: float, ts: float) -> float:
	return float(BASE_SPEED.get(base, UndeadRig.contact(d, _src(base))[0])) * k * ts

## A cyclic clip of a kind: base clip (loop) + stride + posture + sway. `v` is the speed in m/s the clip is made for (the kind's server speed or run speed).
func _gait(kind: String, spec: Dictionary, v: float, key: String) -> Animation:
	var kd: Dictionary = kinds()[kind]
	var base: String = spec.base
	var k: float = spec.get("k", 1.0)
	var sc: float = kd.scale
	var ts := v / (float(BASE_SPEED.get(base, 1.0)) * k * sc)
	var length := _src(base).length / ts
	var post: Dictionary = kd.get("post", {}); var sway: Dictionary = kd.get("sway", {})
	var fn := func(t: float) -> Array:
		var loc := _sample(base, t * ts, true)
		_stride(loc, k)
		_posture(loc, post, sway, t / length)
		return loc
	var a := bake(length, fn, true, v / sc)
	a.set_meta("speed", v / sc)
	return a

# ------------------------------------------------------------------------------------------------ clips
func clip_idle(kind: String, kd: Dictionary) -> Animation:
	if kind == "crawler": return _crawl(kd, 0.0, "idle")
	var base: String = kd.idle.base
	var post: Dictionary = kd.get("post", {}); var sway: Dictionary = kd.get("sway", {})
	var length := _src(base).length
	var fn := func(t: float) -> Array:
		var loc := _sample(base, t, true)
		_posture(loc, post, {}, t / length, 0.8)
		return loc
	return bake(length, fn, true, 0.0)

func clip_walk(kind: String, kd: Dictionary) -> Animation:
	if kind == "crawler": return _crawl(kd, kd.speed, "move")
	return _gait(kind, kd.walk, kd.speed, "walk")

func clip_run(kind: String, kd: Dictionary) -> Animation:
	if kind == "crawler": return _crawl(kd, kd.run, "move")
	return _gait(kind, kd.runc, kd.run, "run")

## A pose blended from keys: [[time, {bone: Vector3 deg}], ...] (world rotations on top of a base pose, eased between the keys).
func _keyed(keys: Array, t: float) -> Dictionary:
	if t <= float(keys[0][0]): return keys[0][1]
	for i in range(1, keys.size()):
		var t1: float = keys[i][0]
		if t <= t1:
			var t0: float = keys[i - 1][0]
			var w := smoothstep(0.0, 1.0, (t - t0) / maxf(t1 - t0, 1e-4))
			var out := {}
			var a: Dictionary = keys[i - 1][1]; var b: Dictionary = keys[i][1]
			for n: String in a: out[n] = (a[n] as Vector3).lerp(b.get(n, Vector3.ZERO), w)
			for n: String in b: if not out.has(n): out[n] = Vector3.ZERO.lerp(b[n], w)
			return out
	return keys[keys.size() - 1][1]

func _apply_keyed(loc: Array, pose: Dictionary, amount := 1.0) -> void:
	for i in d.names.size():
		var n: String = d.names[i]
		if pose.has(n): UndeadRig.rotate_world(d, loc, i, UndeadRig.euler_world((pose[n] as Vector3) * amount))

## The arms come up (windup) and slam or sweep forward (attack): per kind, on the idle base and the kind's posture.
func _arms_up(kind: String) -> Dictionary:
	match kind:
		"runner": return {"upperarm_r": Vector3(-150, 0, -14), "lowerarm_r": Vector3(-20, 0, 0), "upperarm_l": Vector3(-30, 0, 20), "spine_03": Vector3(-14, -18, 0), "Head": Vector3(-14, 0, 0)}
		"brute": return {"upperarm_l": Vector3(-170, 0, 12), "upperarm_r": Vector3(-170, 0, -12), "lowerarm_l": Vector3(-30, 0, 0), "lowerarm_r": Vector3(-30, 0, 0),
			"spine_02": Vector3(-26, 0, 0), "spine_03": Vector3(-14, 0, 0), "neck_01": Vector3(-14, 0, 0), "pelvis": Vector3(-6, 0, 0)}
		"climber": return {"upperarm_l": Vector3(-130, 0, 34), "upperarm_r": Vector3(-140, 0, -20), "lowerarm_l": Vector3(-40, 0, 0), "lowerarm_r": Vector3(-30, 0, 0), "spine_03": Vector3(-16, 0, 0), "Head": Vector3(-16, 0, 0)}
	return {"upperarm_l": Vector3(-125, 0, 14), "upperarm_r": Vector3(-135, 0, -14), "lowerarm_l": Vector3(-20, 0, 0), "lowerarm_r": Vector3(-20, 0, 0),
		"spine_03": Vector3(-16, 0, 0), "neck_01": Vector3(-8, 0, 0), "Head": Vector3(-8, 0, 0)}

func _arms_down(kind: String) -> Dictionary:
	match kind:
		"runner": return {"upperarm_r": Vector3(-60, 0, -10), "lowerarm_r": Vector3(-10, 0, 0), "upperarm_l": Vector3(-30, 0, 20), "spine_03": Vector3(30, 40, 0), "spine_01": Vector3(10, 0, 0), "Head": Vector3(10, 0, 0), "pelvis": Vector3(6, 20, 0)}
		"brute": return {"upperarm_l": Vector3(-60, 0, 6), "upperarm_r": Vector3(-60, 0, -6), "lowerarm_l": Vector3(-6, 0, 0), "lowerarm_r": Vector3(-6, 0, 0),
			"spine_01": Vector3(14, 0, 0), "spine_02": Vector3(30, 0, 0), "spine_03": Vector3(26, 0, 0), "neck_01": Vector3(16, 0, 0), "pelvis": Vector3(14, 0, 0)}
		"climber": return {"upperarm_l": Vector3(-70, 0, 12), "upperarm_r": Vector3(-95, 0, -26), "lowerarm_l": Vector3(-14, 0, 0), "lowerarm_r": Vector3(-14, 0, 0), "spine_03": Vector3(26, 0, 0), "spine_01": Vector3(10, 0, 0), "Head": Vector3(10, 0, 0), "pelvis": Vector3(10, 0, 0)}
	return {"upperarm_l": Vector3(-60, 0, 8), "upperarm_r": Vector3(-72, 0, -8), "lowerarm_l": Vector3(-8, 0, 0), "lowerarm_r": Vector3(-8, 0, 0),
		"spine_01": Vector3(10, 0, 0), "spine_03": Vector3(24, 0, 0), "neck_01": Vector3(8, 0, 0), "pelvis": Vector3(6, 0, 0)}

func _action(kind: String, kd: Dictionary, keys: Array, length: float, loop: bool) -> Animation:
	if kind == "crawler": return _crawl_action(kd, keys, length)
	var post: Dictionary = kd.get("post", {})
	var fn := func(t: float) -> Array:
		var loc := _sample("Zombie_Idle_Loop", t, true)
		_posture(loc, post, {}, 0.0, 0.8)
		_apply_keyed(loc, _keyed(keys, t))
		return loc
	return bake(length, fn, loop, 0.0)

func clip_windup(kind: String, kd: Dictionary) -> Animation:
	var up := _arms_up(kind)
	return _action(kind, kd, [[0.0, {}], [0.45, up]], 0.5, false)

func clip_attack(kind: String, kd: Dictionary) -> Animation:
	var up := _arms_up(kind); var dn := _arms_down(kind)
	return _action(kind, kd, [[0.0, up], [0.18, dn], [0.30, dn], [0.55, {}]], 0.6, false)

func clip_hit(kind: String, kd: Dictionary) -> Animation:
	var back := {"spine_01": Vector3(-6, 0, 0), "spine_03": Vector3(-14, 0, 0), "neck_01": Vector3(-8, 0, 0), "Head": Vector3(-12, 0, 8),
		"upperarm_l": Vector3(-20, 0, 10), "upperarm_r": Vector3(-20, 0, -10), "pelvis": Vector3(-5, 0, 0)}
	if kind == "crawler": back = {"spine_03": Vector3(-12, 0, 0), "Head": Vector3(-20, 0, 10), "pelvis": Vector3(-6, 0, 0)}
	return _action(kind, kd, [[0.0, {}], [0.08, back], [0.34, {}]], 0.36, false)

func clip_death(kind: String, kd: Dictionary) -> Animation:
	if kind == "crawler": return _crawl_death(kd, false)
	var post: Dictionary = kd.get("post", {})
	var ts := 1.0 if kind != "brute" else 0.8
	var length := _src("Death01").length / ts
	var fn := func(t: float) -> Array:
		var loc := _sample("Death01", t * ts, false)
		_posture(loc, post, {}, 0.0, clampf(1.0 - t / (length * 0.3), 0.0, 1.0) * 0.8)
		return loc
	return bake(length, fn, false, 0.0)

func clip_rise(kind: String, kd: Dictionary) -> Animation:
	if kind == "crawler": return _crawl_death(kd, true)
	var post: Dictionary = kd.get("post", {})
	var length := _src("LayToIdle").length * 1.15
	var fn := func(t: float) -> Array:
		var loc := _sample("LayToIdle", t / 1.15, false)
		_posture(loc, post, {}, 0.0, smoothstep(0.55, 1.0, t / length) * 0.8)
		return loc
	return bake(length, fn, false, 0.0)

func clip_climb(kind: String, kd: Dictionary) -> Animation:
	var post: Dictionary = kd.get("post", {})
	var fn := func(t: float) -> Array:
		var loc := _sample("ClimbUp_1m", t, true)
		_posture(loc, {"Head": Vector3(-10, 0, 8)}, {}, 0.0)
		return loc
	var a := bake(_src("ClimbUp_1m").length, fn, true, 0.0)
	a.set_meta("rise", 1.0)      # metres of height the clip climbs in one cycle (the pack's mantle clip is 1 m)
	return a

# ------------------------------------------------------------------------------------------------ the crawler
## Bone positions are in skeleton space (+Z forward). The body is carried on hands and knees: the torso nearly horizontal, the head lifted.
const CR := {"hip": 0.50, "pitch": 80.0, "spine": [-5.0, -6.0, -7.0], "neck": -22.0, "head": -26.0}

func _crawl_base(hip_h: float) -> Array:
	var loc: Array = d.rest.duplicate()
	var pel: int = d.index["pelvis"]
	UndeadRig.rotate_world(d, loc, pel, UndeadRig.euler_world(Vector3(CR.pitch, 0, 0)))
	var sp: Array = CR.spine
	for i in 3: UndeadRig.rotate_world(d, loc, d.index["spine_0%d" % (i + 1)], UndeadRig.euler_world(Vector3(sp[i], 0, 0)))
	UndeadRig.rotate_world(d, loc, d.index["neck_01"], UndeadRig.euler_world(Vector3(CR.neck, 0, 0)))
	UndeadRig.rotate_world(d, loc, d.index["Head"], UndeadRig.euler_world(Vector3(CR.head, 0, 0)))
	var o := (loc[pel] as Transform3D)
	loc[pel] = Transform3D(o.basis, _up_local(hip_h, (o.origin)))
	return loc

## Limb target of a phase u in 0..1: stance (moves back at the ground speed) then swing (forward, lifted).
func _limb_z(u: float, amp: float, duty: float) -> Vector2:
	if u < duty:
		var s := u / duty
		return Vector2(amp - 2.0 * amp * s, 0.0)
	var w := (u - duty) / (1.0 - duty)
	return Vector2(-amp + 2.0 * amp * smoothstep(0.0, 1.0, w), sin(PI * w))

func _crawl(kd: Dictionary, v: float, mode: String) -> Animation:
	var amp_a := 0.27; var amp_l := 0.22; var duty := 0.56
	var length := 2.0 * amp_a / (duty * maxf(v, 0.1)) if mode == "move" else 2.4
	var fn := func(t: float) -> Array:
		var loc := _crawl_base(CR.hip)
		var ph := t / length if mode == "move" else 0.0
		_crawl_limbs(loc, ph, amp_a, amp_l, duty, mode == "move")
		if mode == "idle":
			var br := sin(t / length * TAU)
			UndeadRig.rotate_world(d, loc, d.index["spine_03"], UndeadRig.euler_world(Vector3(1.5 * br, 3.0 * sin(t / length * TAU * 2.0), 0)))
			UndeadRig.rotate_world(d, loc, d.index["Head"], UndeadRig.euler_world(Vector3(0, 10.0 * sin(t / length * TAU), 8.0)))
		elif mode == "move":
			var s := sin(ph * TAU)
			UndeadRig.rotate_world(d, loc, d.index["spine_02"], UndeadRig.euler_world(Vector3(0, 7.0 * s, 4.0 * s)))
			UndeadRig.rotate_world(d, loc, d.index["Head"], UndeadRig.euler_world(Vector3(0, -9.0 * s, 10.0)))
		return loc
	var a := bake(length, fn, true, v / float(kd.scale))
	return a

func _crawl_limbs(loc: Array, ph: float, amp_a: float, amp_l: float, duty: float, moving: bool) -> void:
	var g := UndeadRig.globals(d, loc)
	var pel_o: Vector3 = (g[d.index["pelvis"]] as Transform3D).origin
	# diagonal pairs: left arm with right leg, right arm with left leg
	var phases := {"al": 0.0, "ar": 0.5, "ll": 0.0, "lr": 0.5}
	var lift_a := 0.10; var lift_l := 0.12
	for sd in ["l", "r"]:
		var ab := UndeadRig.arm(d, sd)
		var sh: Vector3 = (g[ab[0]] as Transform3D).origin
		var za := Vector2(0.0, 0.0)
		if moving: za = _limb_z(fposmod(ph + float(phases["a" + sd]), 1.0), amp_a, duty)
		var reach := 0.10 if moving else 0.04
		var tgt := Vector3(sh.x * 1.12, 0.045 + za.y * lift_a, sh.z + reach + za.x)
		# wrist above the floor, the palm turned to the floor: the hand's world basis faces down
		UndeadRig.solve_limb(d, loc, ab, tgt, Vector3(sd == "l" and 1.0 or -1.0, 0.2, -0.6), false)
		UndeadRig.set_global_basis(d, loc, ab[2], _hand_basis(sd))
		var lb := UndeadRig.leg(d, sd)
		var hip: Vector3 = (g[lb[0]] as Transform3D).origin
		var zl := Vector2(0.0, 0.0)
		if moving: zl = _limb_z(fposmod(ph + float(phases["l" + sd]), 1.0), amp_l, duty)
		var ankle := Vector3(hip.x * 1.1, 0.075 + zl.y * lift_l, hip.z - 0.43 + zl.x)
		UndeadRig.solve_limb(d, loc, lb, ankle, Vector3(0, -1, 0.25), false)
		UndeadRig.set_global_basis(d, loc, lb[2], _foot_basis(sd))

func _hand_basis(sd: String) -> Basis:
	# the rest hand (T pose, palm down) has its fingers along +X (left) or -X (right): turn them to point forward (+Z), the palm stays down
	var rest: Basis = (d.grest[d.index["hand_" + sd]] as Transform3D).basis
	return Basis(Vector3.UP, deg_to_rad(-90.0 if sd == "l" else 90.0)) * rest

func _foot_basis(sd: String) -> Basis:
	# the foot turned over (toes back, instep on the floor): half a turn about X from the rest foot
	return Basis(Vector3.RIGHT, PI) * (d.grest[d.index["foot_" + sd]] as Transform3D).basis

func _crawl_action(kd: Dictionary, keys: Array, length: float) -> Animation:
	var fn := func(t: float) -> Array:
		var loc := _crawl_base(CR.hip)
		_crawl_limbs(loc, 0.0, 0.0, 0.0, 0.5, false)
		var pose := _keyed(keys, t)
		# the crawler's arm moves are made on top of the crawl pose: raise a forearm, lunge the torso
		var p2 := {}
		for n: String in pose:
			p2[n] = pose[n]
		_apply_keyed(loc, p2, 0.6)
		return loc
	return bake(length, fn, false, 0.0)

func _blend(a: Array, b: Array, w: float) -> Array:
	var out := []
	for i in a.size():
		var ta := a[i] as Transform3D; var tb := b[i] as Transform3D
		out.append(Transform3D(Basis(ta.basis.get_rotation_quaternion().slerp(tb.basis.get_rotation_quaternion(), w)), ta.origin.lerp(tb.origin, w)))
	return out

func _prone() -> Array:
	var loc: Array = d.rest.duplicate()
	var pel: int = d.index["pelvis"]
	UndeadRig.rotate_world(d, loc, pel, UndeadRig.euler_world(Vector3(92, 0, 0)))
	UndeadRig.rotate_world(d, loc, d.index["neck_01"], UndeadRig.euler_world(Vector3(-8, 0, 0)))
	UndeadRig.rotate_world(d, loc, d.index["Head"], UndeadRig.euler_world(Vector3(0, 55, 0)))
	var o := (loc[pel] as Transform3D)
	loc[pel] = Transform3D(o.basis, _up_local(0.14, o.origin))
	# arms to the sides and a little forward, legs straight back
	for sd in ["l", "r"]:
		var sgn := 1.0 if sd == "l" else -1.0
		var g := UndeadRig.globals(d, loc)
		var ab := UndeadRig.arm(d, sd)
		var sh: Vector3 = (g[ab[0]] as Transform3D).origin
		UndeadRig.solve_limb(d, loc, ab, Vector3(sh.x + 0.28 * sgn, 0.07, sh.z + 0.42), Vector3(sgn, 0.3, -0.3), false)
		var lb := UndeadRig.leg(d, sd)
		var hip: Vector3 = (g[lb[0]] as Transform3D).origin
		UndeadRig.solve_limb(d, loc, lb, Vector3(hip.x + 0.06 * sgn, 0.07, hip.z - 0.83), Vector3(0, 1, 0), false)
	return loc

func _crawl_death(kd: Dictionary, reverse: bool) -> Animation:
	var length := 1.1
	var pr := _prone()
	var fn := func(t: float) -> Array:
		var u := t / length
		if reverse: u = 1.0 - u
		var base := _crawl_base(CR.hip)
		_crawl_limbs(base, 0.0, 0.0, 0.0, 0.5, false)
		var w := smoothstep(0.0, 0.8, u)
		return _blend(base, pr, w)
	return bake(length, fn, false, 0.0)
