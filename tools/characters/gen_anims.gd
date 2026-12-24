extends Node
## Builds the one shared animation library of the humans from the two Quaternius libraries (CC0):
##   res://assets/humans/anims_m.res and anims_f.res   (all clips of UAL1 and UAL2, bone tracks renamed to Rig/Skeleton3D:<bone>, loops fixed,
##                                    keys thinned and compressed)
## The clips are RETARGETED to each body's skeleton (assets/humans/body_<m|f>.glb, built by build_humans.py first): the world rotation each
## bone has in a clip relative to the pack's own rest pose is applied on top of the body's rest pose, and the pelvis height is scaled to its legs.
## One script, one clip list, one file per body (the rests differ by up to 8 degrees at neck and head).
## Run from the worktree root:  ./gd run -- --no-ui --no-save --test=res://../tools/characters/gen_anims.gd
## (the raw packs are found by walking up from the project to .tools/dl/quaternius, or --quat=<dir>)
const OUT := "res://assets/humans/anims_%s.res"
const SKEL := "Rig/Skeleton3D:"
## Clips that must loop although the pack flags them as one-shot, and one-shots the pack flags as loops.
const FORCE_LOOP := ["Sword_Idle", "Idle_Rail_Call_X"]
const FORCE_ONCE := []

func _quat_dir() -> String:
	if Config.args.has("quat"): return str(Config.args["quat"])
	var p := ProjectSettings.globalize_path("res://").trim_suffix("/")
	for _i in 8:
		var c := p + "/.tools/dl/quaternius"
		if DirAccess.dir_exists_absolute(c): return c
		c = p + "/dl/quaternius"
		if DirAccess.dir_exists_absolute(c): return c
		p = p.get_base_dir()
	return ""

func _load(path: String) -> Node:
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	if doc.append_from_file(path, st) != OK: return null
	return doc.generate_scene(st)

func _ready() -> void:
	var q := _quat_dir()
	if q == "": push_error("raw packs not found"); get_tree().quit(1); return
	var srcs := [q + "/x_universal-animation-library/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard.glb",
		q + "/x_universal-animation-library-2/Universal Animation Library 2[Standard]/Unreal-Godot/UAL2_Standard.glb"]
	var err: Error = OK
	for sex in ["m", "f"]:
		var lib := AnimationLibrary.new()
		var raw := 0
		var body: Skeleton3D = ((load("res://assets/humans/body_%s.glb" % sex) as PackedScene).instantiate() as Node).find_children("*", "Skeleton3D", true, false)[0]
		for s: String in srcs:
			var sc := _load(s)
			if sc == null: push_error("cannot load " + s); get_tree().quit(1); return
			var ap: AnimationPlayer = sc.find_children("*", "AnimationPlayer", true, false)[0]
			var sk_src: Skeleton3D = sc.find_children("*", "Skeleton3D", true, false)[0]
			for n in ap.get_animation_list():
				if n == "A_TPose" and lib.has_animation(n): continue
				var a := _retarget(ap.get_animation(n), sk_src, body)
				for t in a.get_track_count():
					a.track_set_path(t, NodePath(SKEL + String(a.track_get_path(t))))
				if n.ends_with("_Loop") or n in FORCE_LOOP: a.loop_mode = Animation.LOOP_LINEAR
				elif n in FORCE_ONCE: a.loop_mode = Animation.LOOP_NONE
				raw += _bytes(a)
				a.optimize(0.002, 0.0012, 3)
				lib.add_animation(n, a)
			sc.free()
		_gait_family(lib, sex)
		if not Config.args.has("nocompress"):
			for n in lib.get_animation_list(): lib.get_animation(n).compress(8192, 120, 4.0)
		err = ResourceSaver.save(lib, OUT % sex, ResourceSaver.FLAG_COMPRESS)
		var disk := FileAccess.get_file_as_bytes(OUT % sex).size()
		print("[anims] %d clips, keys %d bytes raw estimate, saved %s (%d bytes on disk) err %d" % [lib.get_animation_list().size(), raw, OUT % sex, disk, err])

	get_tree().quit(0 if err == OK else 1)

func _bytes(a: Animation) -> int:
	var b := 0
	for t in a.get_track_count(): b += a.track_get_key_count(t) * (16 if a.track_get_type(t) == Animation.TYPE_ROTATION_3D else 12)
	return b

const FPS := 30.0

static func _bone(path: NodePath) -> String:
	return String(path).get_slice(":", 1)

## Rotation tracks resampled at 30 fps in the target's rest pose; the pelvis position scaled to the target's height.
func _retarget(src: Animation, sa: Skeleton3D, sb: Skeleton3D) -> Animation:
	var out := Animation.new()
	out.length = src.length
	out.loop_mode = src.loop_mode
	var rot := {}; var pos := -1
	for t in src.get_track_count():
		var bn := _bone(src.track_get_path(t))
		if src.track_get_type(t) == Animation.TYPE_ROTATION_3D: rot[bn] = t
		elif src.track_get_type(t) == Animation.TYPE_POSITION_3D and bn == "pelvis": pos = t
	var order: Array[String] = []
	for i in sb.get_bone_count():
		var n := sb.get_bone_name(i)
		if sa.find_bone(n) >= 0: order.append(n)
	var out_rot := {}
	for bn: String in rot:
		var ti := out.add_track(Animation.TYPE_ROTATION_3D); out.track_set_path(ti, NodePath(bn)); out_rot[bn] = ti
	var ti_pos := -1
	if pos >= 0:
		ti_pos = out.add_track(Animation.TYPE_POSITION_3D); out.track_set_path(ti_pos, NodePath("pelvis"))
	var hk: float = sb.get_bone_rest(sb.find_bone("pelvis")).origin.z / sa.get_bone_rest(sa.find_bone("pelvis")).origin.z
	var steps := int(ceil(src.length * FPS))
	var rest_a := {}; var rest_b := {}
	for n in order:
		rest_a[n] = _grest(sa, sa.find_bone(n))
		rest_b[n] = _grest(sb, sb.find_bone(n))
	for k in steps + 1:
		var tm := minf(k / FPS, src.length)
		var pa := Vector3.ZERO
		if pos >= 0: pa = src.position_track_interpolate(pos, tm)
		var ga := {}    # world basis of every source bone in this frame (computed by hand: no tree needed)
		for i in sa.get_bone_count():
			var bn := sa.get_bone_name(i)
			var loc: Basis = Basis(src.rotation_track_interpolate(rot[bn], tm)) if rot.has(bn) else sa.get_bone_rest(i).basis
			var par := sa.get_bone_parent(i)
			ga[bn] = (ga[sa.get_bone_name(par)] as Basis) * loc if par >= 0 else loc
		var want := {}   # world basis wanted for each target bone
		for n in order:
			want[n] = (rest_b[n] as Basis) * (rest_a[n] as Basis).inverse() * (ga[n] as Basis)
		for n in order:
			if not rot.has(n): continue
			var par := sb.get_bone_parent(sb.find_bone(n))
			var pw := Basis.IDENTITY
			if par >= 0:
				var pn := sb.get_bone_name(par)
				pw = want[pn] if want.has(pn) else _grest(sb, par)
			var q := (pw.inverse() * (want[n] as Basis)).get_rotation_quaternion()
			out.rotation_track_insert_key(out_rot[n], tm, q)
		if ti_pos >= 0: out.position_track_insert_key(ti_pos, tm, pa * hk)
	return out

## World rest basis of a bone, composed by hand (a skeleton outside the tree keeps stale caches).
static func _grest(sk: Skeleton3D, i: int) -> Basis:
	var b := Basis.IDENTITY
	while i >= 0:
		b = sk.get_bone_rest(i).basis * b
		i = sk.get_bone_parent(i)
	return b


# ------------------------------------------------------------------------------------------------ gait family
## The gait clips of the game's speeds, all ONE SECOND long and in phase: Gait_0 is the walk, Gait_5 the jog (walk and jog poses blended at the same phase of
## the step, weight k/5), Gait_6 the sprint. A blend space of clips with different lengths drifts out of phase (the feet then slide 60 to 90 cm per step in the
## walk-to-jog band); clips of one length and one phase blend into a believable stride. Each carries the meta `speed`: the planted foot's ground speed at time scale 1.
const GAIT_L := 1.0
const GAIT_N := 11
func _gait_family(lib: AnimationLibrary, sex: String) -> void:
	var d := HumanChar._body(sex)
	var walk := lib.get_animation("Walk_Loop"); var jog := lib.get_animation("Jog_Fwd_Loop"); var spr := lib.get_animation("Sprint_Loop")
	var off_j := _phase_offset(d, walk, jog)
	var off_s := _phase_offset(d, jog, spr)
	print("[anims] %s gait phase offsets: jog %.2f of its cycle, sprint %.2f" % [sex, off_j, off_s])
	var names := []
	for k in GAIT_N + 1:
		var a := Animation.new(); a.length = GAIT_L; a.loop_mode = Animation.LOOP_LINEAR
		var w := k / float(GAIT_N - 1)
		var tracks := {}
		for t in walk.get_track_count():
			var ty := walk.track_get_type(t)
			var ti := a.add_track(ty); a.track_set_path(ti, walk.track_get_path(t)); tracks[t] = ti
		var n := int(GAIT_L * FPS)
		for f in n + 1:
			var ph := fmod(f / float(n), 1.0)
			for t in walk.get_track_count():
				var path := walk.track_get_path(t)
				var ty := walk.track_get_type(t)
				if k < GAIT_N:
					var qa: Variant = _sample(walk, t, ph, ty); var qb: Variant = _sample(jog, _track(jog, path, ty), fmod(ph + off_j, 1.0), ty)
					a.track_insert_key(tracks[t], f / FPS, _mix(qa, qb, w, ty))
				else:
					a.track_insert_key(tracks[t], f / FPS, _sample(spr, _track(spr, path, ty), fmod(ph + off_s + off_j, 1.0), ty))
		var nm := "Gait_%d" % k
		lib.add_animation(nm, a)
		names.append(nm)
	for nm: String in names:
		var a := lib.get_animation(nm)
		a.set_meta("speed", _planted(d, a))
		print("[anims] %s %s planted-foot speed %.2f m/s" % [sex, nm, a.get_meta("speed")])

func _track(a: Animation, path: NodePath, ty: int) -> int:
	return a.find_track(path, ty)

func _sample(a: Animation, t: int, ph: float, ty: int) -> Variant:
	if t < 0: return Quaternion.IDENTITY if ty == Animation.TYPE_ROTATION_3D else Vector3.ZERO
	var tm := ph * a.length
	return a.rotation_track_interpolate(t, tm) if ty == Animation.TYPE_ROTATION_3D else a.position_track_interpolate(t, tm)

func _mix(x: Variant, y: Variant, w: float, ty: int) -> Variant:
	if ty == Animation.TYPE_ROTATION_3D: return (x as Quaternion).slerp(y as Quaternion, w)
	return (x as Vector3).lerp(y as Vector3, w)

## Forward position of the left ball relative to the pelvis over one cycle, 48 samples.
func _foot_curve(d: Dictionary, a: Animation) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var bl: int = d.index["ball_l"]; var pv: int = d.index["pelvis"]
	for k in 48:
		var g := UndeadRig.globals(d, UndeadRig.pose_from(d, a, a.length * k / 48.0))
		out.append((g[bl] as Transform3D).origin.z - (g[pv] as Transform3D).origin.z)
	return out

## The fraction of clip `b`'s cycle that has to be played to be in the same step phase as clip `a` at its start (best correlation of the left foot's swing).
func _phase_offset(d: Dictionary, a: Animation, b: Animation) -> float:
	var ca := _foot_curve(d, a); var cb := _foot_curve(d, b)
	var ma := 0.0; var mb := 0.0
	for v in ca: ma += v / 48.0
	for v in cb: mb += v / 48.0
	var best := -1e9; var bi := 0
	for sh in 48:
		var sc := 0.0
		for i in 48: sc += (ca[i] - ma) * (cb[(i + sh) % 48] - mb)
		if sc > best: best = sc; bi = sh
	return bi / 48.0

## Median speed at which the planted foot moves backward against the body (what a character moving at this ground speed needs not to slide).
func _planted(d: Dictionary, a: Animation) -> float:
	var n := 60
	var bl: int = d.index["ball_l"]; var br: int = d.index["ball_r"]
	var pl := []; var pr := []
	for k in n + 1:
		var g := UndeadRig.globals(d, UndeadRig.pose_from(d, a, minf(a.length * k / n, a.length)))
		pl.append((g[bl] as Transform3D).origin); pr.append((g[br] as Transform3D).origin)
	var floor_y := 1e9
	for p: Vector3 in pl + pr: floor_y = minf(floor_y, p.y)
	var vs := []
	for k in n:
		var f2: Array = pl if (pl[k] as Vector3).y < (pr[k] as Vector3).y else pr
		if (f2[k] as Vector3).y < floor_y + 0.04 and (f2[k + 1] as Vector3).y < floor_y + 0.06:
			vs.append(-((f2[k + 1] as Vector3).z - (f2[k] as Vector3).z) * n / a.length)
	vs.sort()
	return vs[vs.size() / 2] if vs.size() > 0 else 0.0
