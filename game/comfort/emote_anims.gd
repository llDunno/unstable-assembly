class_name EmoteAnims
extends RefCounted
## The six emotes of the wheel (docs/DEPTH.md item 267): wave, point, cheer, sit, shrug, lie down. Wave, point, cheer and shrug are
## short arm animations built here from the rig's own idle pose (the rig has no clips for them); they play over whatever the
## legs do. Sit and lie are body poses of the Avatar (sitting on the ground like a rug, lying on the back). Sit and lie hold until
## the player moves; the rest end by themselves.
const LIST := [
	{"id": "wave", "name": "Wave", "len": 2.6}, {"id": "point", "name": "Point", "len": 2.2}, {"id": "cheer", "name": "Cheer", "len": 2.4},
	{"id": "sit", "name": "Sit", "hold": true}, {"id": "shrug", "name": "Shrug", "len": 2.0}, {"id": "lie", "name": "Lie down", "hold": true}]
const HZ := 24.0
const ROOT := "Rig/Skeleton3D:"
## The bones the layer owns (Avatar.UPPER), parents first: the order the deltas are applied in.
const TRACKED := ["spine", "chest", "head", "upperarm.r", "lowerarm.r", "wrist.r", "hand.r", "handslot.r", "upperarm.l", "lowerarm.l", "wrist.l", "hand.l", "handslot.l"]

static func count() -> int: return LIST.size()
static func is_hold(i: int) -> bool: return i >= 0 and i < LIST.size() and bool(LIST[i].get("hold", false))
static func anim_name(i: int) -> String: return "emote_" + str(LIST[i].id)
static func has_clip(i: int) -> bool: return i >= 0 and i < LIST.size() and not is_hold(i)
static func length_of(i: int) -> float: return float(LIST[i].get("len", 0.0))

## Adds the four arm clips to the animation library of `ap` (once per library). `skel` is the rig they are built for.
static func install(ap: AnimationPlayer, skel: Skeleton3D) -> void:
	var lib := ap.get_animation_library("")
	var idle := ap.get_animation("Idle") if ap.has_animation("Idle") else null
	if lib == null or idle == null or skel == null or lib.has_animation(anim_name(0)): return
	var base := _base_pose(skel, idle)
	for i in LIST.size():
		if has_clip(i): lib.add_animation(anim_name(i), _build(i, skel, base))

## Local rotation of every bone of the chain at the first frame of the idle clip (the rest pose where it has no track).
static func _base_pose(skel: Skeleton3D, idle: Animation) -> Dictionary:
	var out := {}
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i)
		var t := idle.find_track(NodePath(ROOT + n), Animation.TYPE_ROTATION_3D)
		out[n] = idle.rotation_track_interpolate(t, 0.0) if t >= 0 else skel.get_bone_rest(i).basis.get_rotation_quaternion()
	return out

static func _global(skel: Skeleton3D, bone: int, local: Dictionary) -> Quaternion:
	var q := Quaternion.IDENTITY
	var chain: Array[int] = []
	var b := bone
	while b >= 0: chain.push_front(b); b = skel.get_bone_parent(b)
	for c in chain: q = q * (local[skel.get_bone_name(c)] as Quaternion)
	return q

static func _build(i: int, skel: Skeleton3D, base: Dictionary) -> Animation:
	var a := Animation.new()
	var len := length_of(i)
	a.length = len; a.loop_mode = Animation.LOOP_NONE
	var tracks := {}
	var frames := int(len * HZ) + 1
	for f in frames:
		var t := minf(float(f) / HZ, len)
		var w := smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(len - 0.35, len, t))
		var d := deltas(str(LIST[i].id), t)
		var local := base.duplicate()
		for bn: String in TRACKED:   # every upper-body bone gets a key, or the layer would drop the ones it does not move to the rest pose
			var bi := skel.find_bone(bn)
			if bi < 0: continue
			if d.has(bn):
				var pg := _global(skel, skel.get_bone_parent(bi), local)
				var want: Variant = d[bn]
				var now_g := pg * (base[bn] as Quaternion)
				var full: Quaternion = (want as Quaternion) if want is Quaternion else Quaternion((now_g * Vector3.UP).normalized(), (want as Vector3).normalized())   # the bone runs along +Y
				var dq := Quaternion.IDENTITY.slerp(full, w)
				local[bn] = pg.inverse() * dq * pg * (base[bn] as Quaternion)
			if not tracks.has(bn):
				var tr := a.add_track(Animation.TYPE_ROTATION_3D)
				a.track_set_path(tr, NodePath(ROOT + bn))
				tracks[bn] = tr
			a.rotation_track_insert_key(tracks[bn], t, local[bn])
	return a

## What each bone does at time `t` (before the fade in and out). A Vector3 means "point the bone along this direction" (skeleton space:
## x is the character's left, y up, z forward; the right arm is at -x); a Quaternion is a rotation on top of the idle pose.
static func deltas(id: String, t: float) -> Dictionary:
	var d := {}
	match id:
		"wave":
			d["upperarm.r"] = Vector3(-0.85, 0.7, 0.1)
			d["lowerarm.r"] = Vector3(-0.15 + 0.55 * sin(TAU * 2.2 * t), 1.0, 0.15)
			d["head"] = Quaternion(Vector3.BACK, -0.12)
		"point":
			d["upperarm.r"] = Vector3(-0.3, 0.0, 0.95)
			d["lowerarm.r"] = Vector3(-0.28, 0.0, 0.96)
			d["head"] = Quaternion(Vector3.UP, 0.18)
			d["spine"] = Quaternion(Vector3.RIGHT, 0.06)
		"cheer":
			var s := sin(TAU * 3.0 * t)
			d["upperarm.r"] = Vector3(-0.45, 0.85 + 0.12 * s, 0.15)
			d["upperarm.l"] = Vector3(0.45, 0.85 - 0.12 * s, 0.15)
			d["lowerarm.r"] = Vector3(-0.3, 1.0, 0.1)
			d["lowerarm.l"] = Vector3(0.3, 1.0, 0.1)
			d["spine"] = Quaternion(Vector3.RIGHT, -0.12)
			d["head"] = Quaternion(Vector3.RIGHT, -0.2)
		"shrug":
			var lift := sin(PI * clampf(t / 2.0, 0.0, 1.0))
			d["upperarm.r"] = Vector3(-0.5, -0.8 + 0.25 * lift, 0.25)
			d["upperarm.l"] = Vector3(0.5, -0.8 + 0.25 * lift, 0.25)
			d["lowerarm.r"] = Vector3(-0.95, 0.3, 0.35)
			d["lowerarm.l"] = Vector3(0.95, 0.3, 0.35)
			d["head"] = Quaternion(Vector3.BACK, 0.22) * Quaternion(Vector3.RIGHT, 0.1)
			d["chest"] = Quaternion(Vector3.RIGHT, -0.05)
	return d
