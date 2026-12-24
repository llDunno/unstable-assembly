class_name AnimFit
extends RefCounted
## Retargets the KayKit clips onto the adult skeleton: rotation tracks are kept, position tracks of every bone but the
## root and hips are dropped, and the hips track is rebuilt from the original horizontal motion (scaled) with the height
## solved per frame so the feet touch the ground exactly where the original feet did.

const CLIPS := ["Idle", "Walking_A", "Running_A", "Walking_Backwards", "Running_Strafe_Left", "Running_Strafe_Right",
	"Jump_Idle", "Sit_Chair_Idle", "Death_A", "Hit_A", "1H_Ranged_Aiming", "1H_Ranged_Shoot",
	"Walking_B", "Walking_C", "Running_B", "Unarmed_Idle"]
const FPS := 30.0
const ARM_IN := 0.21   ## radians of shoulder adduction added to every clip
const SKEL_PATH := "Rig/Skeleton3D"
const FEET := ["foot.l", "toes.l", "foot.r", "toes.r"]

## Sole points: heel on the foot bone and toe tip on the toes bone of each side, as [bone name, local point].
static func soles(sk: Skeleton3D) -> Array:
	var out: Array = []
	for sfx in [".l", ".r"]:
		var foot := sk.find_bone("foot" + sfx); var toes := sk.find_bone("toes" + sfx)
		var fr := sk.get_bone_global_rest(foot); var tr := sk.get_bone_global_rest(toes)
		var heel := Vector3(fr.origin.x, 0.0, fr.origin.z - 0.05)
		var tip := Vector3(tr.origin.x, 0.0, tr.origin.z + 0.10)
		out.append([foot, fr.affine_inverse() * heel])
		out.append([toes, tr.affine_inverse() * tip])
	return out

## Lowest sole point height of the current pose.
static func sole_min(sk: Skeleton3D, pts: Array) -> float:
	var m := 1e9
	for p: Array in pts:
		m = minf(m, (sk.get_bone_global_pose(p[0]) * (p[1] as Vector3)).y)
	return m

static func bone_of(path: NodePath) -> String:
	var s := String(path)
	return s.substr(s.find(":") + 1)

## Poses `sk` from `anim` at time `t`. `with_pos` also applies position tracks (the original skeleton).
static func pose(sk: Skeleton3D, anim: Animation, t: float, with_pos: bool) -> void:
	for tr in anim.get_track_count():
		var b := sk.find_bone(bone_of(anim.track_get_path(tr)))
		if b < 0: continue
		match anim.track_get_type(tr):
			Animation.TYPE_ROTATION_3D: sk.set_bone_pose_rotation(b, anim.rotation_track_interpolate(tr, t))
			Animation.TYPE_POSITION_3D:
				if with_pos: sk.set_bone_pose_position(b, anim.position_track_interpolate(tr, t))

static func track_of(anim: Animation, bone: String, type: int) -> int:
	for tr in anim.get_track_count():
		if anim.track_get_type(tr) == type and bone_of(anim.track_get_path(tr)) == bone: return tr
	return -1

## Builds the retargeted clip. `orig` is posed on `sk_o`, the result is evaluated on `sk_n` (both in the tree).
static func retarget(orig: Animation, sk_o: Skeleton3D, sk_n: Skeleton3D, k: float) -> Animation:
	var a := orig.duplicate() as Animation
	var hips_new := sk_n.get_bone_rest(sk_n.find_bone("hips")).origin
	for tr in range(a.get_track_count() - 1, -1, -1):
		var b := bone_of(a.track_get_path(tr))
		var type := a.track_get_type(tr)
		if sk_n.find_bone(b) < 0 or (type == Animation.TYPE_POSITION_3D and b != "root" and b != "hips"):
			a.remove_track(tr)
		elif type == Animation.TYPE_ROTATION_3D and b.begins_with("upperarm"):
			var side := 1.0 if b.ends_with(".l") else -1.0   # the adult torso is narrower than the chibi one: bring the arms in
			var adduct := Quaternion(Vector3(0, 0, 1), -ARM_IN * side)
			for i in a.track_get_key_count(tr): a.track_set_key_value(tr, i, adduct * (a.track_get_key_value(tr, i) as Quaternion))
		elif type == Animation.TYPE_POSITION_3D and b == "root":
			for i in a.track_get_key_count(tr): a.track_set_key_value(tr, i, (a.track_get_key_value(tr, i) as Vector3) * k)
	var hips_tr := track_of(orig, "hips", Animation.TYPE_POSITION_3D)
	var old_hips := track_of(a, "hips", Animation.TYPE_POSITION_3D)
	if old_hips >= 0: a.remove_track(old_hips)
	var ht := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(ht, NodePath(SKEL_PATH + ":hips"))
	var so := soles(sk_o); var sn := soles(sk_n)
	BodyRig.rest_pose(sk_o); BodyRig.rest_pose(sk_n)
	var n := int(ceil(orig.length * FPS))
	for i in n + 1:
		var t := minf(i / FPS, orig.length)
		pose(sk_o, orig, t, true)
		var h_orig := sole_min(sk_o, so)
		pose(sk_n, a, t, false)
		var hp := Vector3(0, hips_new.y, 0)
		if hips_tr >= 0:
			var ov := orig.position_track_interpolate(hips_tr, t)
			hp.x = ov.x * k; hp.z = ov.z * k
		sk_n.set_bone_pose_position(sk_n.find_bone("hips"), hp)
		var m_new := sole_min(sk_n, sn)
		hp.y += maxf(h_orig, 0.0) * k - m_new
		a.position_track_insert_key(ht, t, hp)
	return a
