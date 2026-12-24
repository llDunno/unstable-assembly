class_name HumanMotion
extends RefCounted
## Movement and pose of one human character as other players (and the own body in third person) see it. `Avatar` owns one of these
## for every human model and feeds it the replicated state: velocity, view yaw and pitch and the PMsg flags.
##
## What it does:
##  * Legs: a blend space over the signed ground speed (idle, walk, jog, sprint, and the walk and jog played backwards), so the planted
##    foot moves at the speed of the body. Strafing and walking backwards turn the HIPS to the direction of travel (the legs always walk
##    forward or backward along it) and twist the spine back so chest and head keep facing the view.
##  * Hips and view are separate: standing still the hips stay until the view is 50 degrees away, then turn on the spot.
##  * Pose modifier (`Pose`): spine twist, aim pitch, lean into turns, hit flinch, head look, left hand IK on the weapon, right arm
##    gestures (wave, point).
##  * Layers: aim or carry (upper body), shoot, reload, melee, throw, hit (upper body), landing, roll, knock-back and getting up (whole body).
##  * Full-body states: crouch, air, sit, drive, swim, fly, slide, surf, emote, dead.
## Source clip speeds come from tools/characters/measure_stride.gd (the planted foot of each clip).

const SPEEDS := {"m": [1.02, 6.19, 9.25, 0.75], "f": [0.99, 5.92, 8.95, 0.74]}   ## walk, jog, sprint, crouch walk (m/s)
const STATE_ORDER := ["gait", "crouch", "air", "sit", "drive", "dead", "swim", "fly", "slide", "surf", "emote", "lie", "climb", "mantle"]
const STATE_CLIP := {"air": "Jump_Loop", "sit": "Sitting_Idle_Loop", "drive": "Driving_Loop", "dead": "Death01", "fly": "Fly_Loop",
	"slide": "Slide_Loop", "surf": "Surf_Loop", "emote": "Idle_Loop", "lie": "LayToIdle", "climb": "Idle_Loop", "mantle": "ClimbUp_1m"}
const SKEL := "Rig/Skeleton3D:"
const TURN_LIMIT := 0.87          ## view this far from the hips (50 degrees): the hips turn on the spot
const TURN_STOP := 0.12
const MAX_TWIST := 1.75           ## hips never turn further from the view than this (100 degrees)
## Torso twist, spread over the spine, neck and head (sums to 1) and the weights of the aim pitch (sums to 1).
const TWIST_BONES := ["spine_01", "spine_02", "spine_03", "neck_01", "Head"]
const TWIST_W := [0.18, 0.22, 0.28, 0.12, 0.2]
const PITCH_W := [0.15, 0.25, 0.3, 0.1, 0.2]
const LEAN_W := [0.3, 0.35, 0.35, 0.0, 0.0]
const XFADE := {"air": 0.06, "crouch": 0.1, "dead": 0.05, "gait": 0.12, "climb": 0.1, "mantle": 0.05, "slide": 0.08}
## Where the playing of a one-shot starts (seconds into the clip): the wind-up is skipped, the blow or the throw begins at once.
const CLIP_START := {"OverhandThrow": 0.24, "Punch_Jab": 0.06, "Punch_Cross": 0.1, "Melee_Hook": 0.1, "Sword_Regular_A": 0.1, "Sword_Regular_B": 0.1}
const ACT_RELOAD := 1
const ACT_MELEE := 2
const ACT_THROW := 3
const ACT_HIT := 4
const ACT_HOP := 5
const ACT_INTERACT := 6
const ACT_MAX := 6
## How each thing is held (index = Avatar.HELD_KEYS): `reach` is how far the grip is from the shoulder along the aim, `side` toward the middle of the body (positive) and `drop`
## below the line of the aim, `two` whether the left hand supports it, `gt` where the left hand takes hold (fraction of the muzzle's distance from the grip) and `gz`
## how far under the barrel. A pistol is held at arm's length, a rifle or a launcher is brought in to the shoulder, the physgun is held in two hands out in front, the
## gravity gun is bigger and lower, the toolgun is a one-handed pointer.
const HOLDS := [
	{"reach": 0.50, "side": 0.0, "drop": 0.0, "two": false, "gt": 0.0, "gz": 0.0},          # 0 nothing (carry)
	{"reach": 0.52, "side": 0.04, "drop": -0.02, "two": true, "gt": 0.0, "gz": 0.045},        # 1 blaster: pistol grip, the left hand cups the right
	{"reach": 0.44, "side": 0.10, "drop": -0.03, "two": true, "gt": 0.45, "gz": 0.027},       # 2 repeater
	{"reach": 0.38, "side": 0.12, "drop": -0.04, "two": true, "gt": 0.30, "gz": 0.022},       # 3 shotgun: pump grip
	{"reach": 0.42, "side": 0.10, "drop": -0.03, "two": true, "gt": 0.40, "gz": 0.027},       # 4 smg
	{"reach": 0.34, "side": 0.13, "drop": -0.05, "two": true, "gt": 0.45, "gz": 0.022},       # 5 rifle: shouldered
	{"reach": 0.32, "side": 0.14, "drop": -0.05, "two": true, "gt": 0.42, "gz": 0.022},       # 6 marksman
	{"reach": 0.30, "side": 0.10, "drop": -0.10, "two": true, "gt": 0.40, "gz": 0.05},        # 7 launcher: on the shoulder
	{"reach": 0.40, "side": 0.0, "drop": 0.0, "two": false, "gt": 0.0, "gz": 0.0},           # 8 grenade (not aimed)
	{"reach": 0.40, "side": 0.0, "drop": 0.0, "two": false, "gt": 0.0, "gz": 0.0},           # 9 knife
	{"reach": 0.40, "side": 0.0, "drop": 0.0, "two": false, "gt": 0.0, "gz": 0.0},           # 10 bat
	{"reach": 0.40, "side": 0.0, "drop": 0.0, "two": false, "gt": 0.0, "gz": 0.0},           # 11 axe
	{"reach": 0.46, "side": 0.08, "drop": -0.03, "two": true, "gt": 0.25, "gz": 0.02},        # 12 physgun
	{"reach": 0.40, "side": 0.09, "drop": -0.07, "two": true, "gt": 0.30, "gz": 0.045},       # 13 gravity gun
	{"reach": 0.56, "side": 0.02, "drop": -0.01, "two": false, "gt": 0.0, "gz": 0.0},        # 14 toolgun
]
const MELEE_CLIPS := ["Punch_Jab", "Punch_Cross", "Melee_Hook"]
const SWORD_CLIPS := ["Sword_Regular_A", "Sword_Regular_B"]

## Bends spine and head after the animations ran: torso twist, pitch, lean, flinch, hand IK.
class Pose extends RefCounted:
	var skel: Skeleton3D
	var active := true
	var lod := 0                    ## detail level of the body (Avatar): from 1 on the fingers of the left hand are not curled (a few pixels)
	var counter := 0.0              ## yaw the spine turns against the hips so that chest and head face the view
	var pitch := 0.0                ## aim pitch (positive looks up)
	var lean := 0.0                 ## roll of the spine in radians, positive leans to the character's left
	var flinch := Vector2.ZERO      ## (forward-bend, roll) of the chest from a hit
	var bend := 0.0                 ## forward bend of the whole spine (flying)
	var pitch_w := HumanMotion.PITCH_W
	var grip_w := 0.0               ## left hand IK weight on the weapon grip
	var grip_gap := 0.0             ## metres the left wrist is short of the place on the weapon it should be at (the arm does not reach)
	var grip := Vector3.ZERO        ## grip point in the frame of handslot_r
	var grip_hand := Basis.IDENTITY ## orientation of the left hand relative to handslot_r when gripping
	var floor_w := 0.0              ## legs stretched forward on the surface (beds, rugs, sitting on the ground); there is no clip for it
	var arm_w := 0.0                ## right arm gesture weight
	var arm_target := Vector3.ZERO  ## right hand target in skeleton space (hips frame, +Z forward)
	var arm_pole := Vector3(-0.5, -1.0, -0.2)   ## elbow direction of the right arm gesture
	var arm_wl := 0.0               ## left arm gesture weight (cheer)
	var arm_target_l := Vector3.ZERO
	var arm_pole_l := Vector3(0.5, -1.0, -0.2)
	var aim_w := 0.0                ## aimed hold: the right arm puts the barrel along `aim_pitch` / `aim_yaw` (see _aim), by IK from the shoulder
	var aim_pitch := 0.0            ## where the held thing points, relative to the body (view pitch unless Avatar aims at a point)
	var aim_yaw := 0.0              ## ... and how far it is turned from the view yaw (radians)
	var hold: Dictionary = HumanMotion.HOLDS[0]   ## the entry of HumanMotion.HOLDS for what is held
	var barrel := Vector3(0, 1, 0)  ## barrel direction in the frame of handslot_r
	var up_axis := Vector3(0, 0, -1)   ## the top of the held thing in the frame of handslot_r
	var carry := 0.0                ## 0..1: holds a prop with the physgun or gravity gun (the arms come in, the body leans back against the weight)
	var weight := 0.0               ## 0..1: how heavy the carried prop is (Avatar.carry_load)
	var drive_w := 0.0              ## in a driver's seat: the hands turn the wheel by `steer` (-1 left .. 1 right)
	var steer := 0.0
	var bars := false               ## the vehicle has handlebars (a motorcycle), not a wheel
	var fold := 0.0                 ## forward fold of the spine of a landing (radians, decays)
	var snap := 0.0                 ## the head snaps forward (positive) or back with a hit (radians, decays)
	var kick := 0.0                 ## recoil of the last shot, 1 to 0: the muzzle flips up and the gun comes back toward the shoulder
	var ledge_w := 0.0              ## pulling up onto a ledge: the hands hold the edge (world points `ledge_r`, `ledge_l`; Avatar finds the ledge in the voxels)
	var ledge_r := Vector3.ZERO
	var ledge_l := Vector3.ZERO
	var climb_w := 0.0              ## ladders and ropes: hands reach up alternately, the feet step (by IK; there is no clip for it)
	var climb_phase := 0.0          ## radians, advanced by the height climbed
	var _idx := {}
	var calls := 0
	const POLE_L := Vector3(0.5, -1.0, -0.2)
	const CURL_AXIS := Vector3(0, 0, -1)
	const CURL := [0.1, 0.3, 0.25]   ## curl of the left fingers round the weapon, per joint (radians)

	func _bone(n: String) -> int:
		if not _idx.has(n): _idx[n] = skel.find_bone(n)
		return _idx[n]

	func _turn(sk: Skeleton3D, bone: String, q: Basis) -> void:
		var i := _bone(bone)
		if i < 0: return
		var gp := sk.get_bone_global_pose(i)
		gp.basis = q * gp.basis
		sk.set_bone_global_pose(i, gp)

	## Runs after the animation tree has written the pose of this tick.
	func apply() -> void:
		var sk := skel
		if sk == null or not active: return
		calls += 1
		var yaw_q := Basis(Vector3.UP, counter)
		var view_right := yaw_q * Vector3.RIGHT
		for k in HumanMotion.TWIST_BONES.size():
			var b: String = HumanMotion.TWIST_BONES[k]
			var q := Basis(Vector3.UP, counter * HumanMotion.TWIST_W[k])
			if not is_zero_approx(pitch): q = Basis(view_right, -pitch * pitch_w[k]) * q
			if not is_zero_approx(lean) and HumanMotion.LEAN_W[k] > 0.0: q = Basis(Vector3(0, 0, 1), -lean * HumanMotion.LEAN_W[k]) * q
			if not is_zero_approx(bend) and HumanMotion.LEAN_W[k] > 0.0: q = Basis(view_right, bend * HumanMotion.LEAN_W[k]) * q
			if carry > 0.01 and k >= 3: q = Basis(view_right, carry * (0.05 + 0.3 * weight) * (0.5 if k == 3 else 0.8)) * q   # the head stays up: it looks at the load, not at the sky
			if fold != 0.0 and HumanMotion.LEAN_W[k] > 0.0: q = Basis(view_right, fold * HumanMotion.LEAN_W[k]) * q
			if snap != 0.0 and k >= 3: q = Basis(view_right, snap * (0.4 if k == 3 else 0.6)) * q
			if flinch != Vector2.ZERO and k >= 1 and k <= 2:
				q = Basis(view_right, flinch.x * 0.5) * Basis(Vector3(0, 0, 1), flinch.y * 0.5) * q
			_turn(sk, b, q)
		if drive_w > 0.01: _wheel(sk)
		if aim_w > 0.01: _aim(sk)
		if grip_w > 0.01: _left_hand(sk)
		if floor_w > 0.01: _legs_forward(sk)
		if arm_w > 0.01: _ik(sk, "upperarm_r", "lowerarm_r", "hand_r", arm_target, arm_pole, arm_w)
		if arm_wl > 0.01: _ik(sk, "upperarm_l", "lowerarm_l", "hand_l", arm_target_l, arm_pole_l, arm_wl)
		if climb_w > 0.01: _climb(sk)
		if ledge_w > 0.01: _ledge(sk)

	## Aimed hold of a gun or tool: the barrel points along the aim direction at any pitch and whatever the legs and hips do, whatever the clip's arm did.
	## The hand is put at `reach` metres from the shoulder along the aim (a pistol at arm's length, a rifle at the shoulder), the elbow bends down and out, and the
	## held thing is turned about the hand so that its barrel is on the aim and its top up (the roll of the clip is not kept). Targets are in skeleton space.
	func _aim(sk: Skeleton3D) -> void:
		var ih := _bone("hand_r"); var isl := _bone("handslot_r"); var iu := _bone("upperarm_r")
		if ih < 0 or isl < 0 or iu < 0: return
		var yaw_q := Basis(Vector3.UP, counter + aim_yaw)
		var ap := aim_pitch + kick * 0.14
		var sp := sin(ap); var cp := cos(ap)
		var d := yaw_q * Vector3(0, sp, cp)
		var up := yaw_q * Vector3(0, cp, -sp)
		var side := up.cross(d)    # +X of the skeleton is the character's left
		var gh := sk.get_bone_global_pose(ih)
		var rel := gh.affine_inverse() * sk.get_bone_global_pose(isl)   # the slot in the frame of the hand
		var frame_slot := Basis(barrel, up_axis, barrel.cross(up_axis))
		var frame_want := Basis(d, up, d.cross(up))
		var bs := frame_want * frame_slot.inverse()
		var hand_basis := bs * rel.basis.inverse()
		var q := gh.basis.orthonormalized().get_rotation_quaternion().slerp(hand_basis.get_rotation_quaternion(), aim_w)
		var shoulder := sk.get_bone_global_pose(iu).origin
		var p: Vector3 = (float(hold.reach) - kick * 0.06 - carry * (0.05 + 0.16 * weight)) * d + float(hold.side) * side + (float(hold.drop) - carry * (0.02 + 0.09 * weight)) * up
		if carry > 0.01 and weight > 0.1:   # a heavy load makes the arms tremble
			var t := Time.get_ticks_msec() * 0.001
			p += (side * sin(t * 83.0) + up * sin(t * 61.0 + 1.0)) * (0.006 * (weight - 0.1) * carry)
		var slot_at := shoulder + p
		var wrist := slot_at - Basis(q) * rel.origin
		_ik(sk, "upperarm_r", "lowerarm_r", "hand_r", wrist, yaw_q * Vector3(-0.45, -1.0, -0.25), aim_w)
		gh = sk.get_bone_global_pose(ih)
		gh.basis = Basis(q)   # the weapon last: the IK carried the hand along, this puts its barrel exactly on the aim
		sk.set_bone_global_pose(ih, gh)

	## At the wheel: the clip holds both hands at the rim; the rim is taken to be the circle round the middle of the two hands and the wheel turns about its axis (tilted up and
	## back toward the driver) by the steering: the hands go with it. No clip is needed and the vehicle's own model has no wheel to follow, so this is the driver's view of it.
	func _wheel(sk: Skeleton3D) -> void:
		var ir := _bone("hand_r"); var il := _bone("hand_l")
		if ir < 0 or il < 0: return
		var gr := sk.get_bone_global_pose(ir); var gl := sk.get_bone_global_pose(il)
		var c := (gr.origin + gl.origin) * 0.5
		var axis := Vector3.UP if bars else Vector3(0.0, 0.42, -0.9).normalized()   # handlebars turn about the steering column, a wheel about its axis
		var rot := Basis(axis, -steer * 1.5 * drive_w)   # steering right turns the wheel clockwise seen from the driver
		_ik(sk, "upperarm_r", "lowerarm_r", "hand_r", c + rot * (gr.origin - c), Vector3(-0.5, -1.0, -0.2), drive_w)
		_ik(sk, "upperarm_l", "lowerarm_l", "hand_l", c + rot * (gl.origin - c), Vector3(0.5, -1.0, -0.2), drive_w)
		for p: Array in [[ir, gr], [il, gl]]:
			var g := sk.get_bone_global_pose(p[0])
			g.basis = rot * (p[1] as Transform3D).basis
			sk.set_bone_global_pose(p[0], g)

	## Pulling up onto a ledge: the clip is for a one metre ledge and the game's go up to 2.2 m, so the hands are put on the edge itself (the body rises past them).
	func _ledge(sk: Skeleton3D) -> void:
		var inv := sk.global_transform.affine_inverse()
		var yaw_q := Basis(Vector3.UP, counter)
		_ik(sk, "upperarm_r", "lowerarm_r", "hand_r", inv * ledge_r, yaw_q * Vector3(-0.7, -0.8, -0.4), ledge_w)
		_ik(sk, "upperarm_l", "lowerarm_l", "hand_l", inv * ledge_l, yaw_q * Vector3(0.7, -0.8, -0.4), ledge_w)

	## On a ladder or a rope: the hands take hold alternately above the head and pull down to the chest, the knees come up alternately.
	## Targets are in skeleton space (feet at the origin, +Z forward, +X the character's left); `climb_phase` is half a turn per rung.
	func _climb(sk: Skeleton3D) -> void:
		var s := sin(climb_phase)
		var yaw_q := Basis(Vector3.UP, counter)
		for k: Array in [["r", -1.0, s], ["l", 1.0, -s]]:
			var side: float = k[1]; var ph: float = k[2]
			var hand := Vector3(0.2 * side, 1.5 + 0.34 * ph, 0.35)
			_ik(sk, "upperarm_" + k[0], "lowerarm_" + k[0], "hand_" + k[0], yaw_q * hand, Vector3(0.9 * side, -0.5, -0.6), climb_w)
			var knee := maxf(-ph, 0.0)   # the foot of the hand that is down comes up
			var foot := Vector3(0.12 * side, 0.12 + 0.42 * knee, 0.30 + 0.08 * knee)
			_ik(sk, "thigh_" + k[0], "calf_" + k[0], "foot_" + k[0], yaw_q * foot, Vector3(0.3 * side, 0.2, 1.0), climb_w)

	## The feet go in front of the hips, a little above the surface, with the knees slightly up.
	func _legs_forward(sk: Skeleton3D) -> void:
		var hip := sk.get_bone_global_pose(_bone("pelvis")).origin
		for s: Array in [["l", 1.0], ["r", -1.0]]:
			_ik(sk, "thigh_" + s[0], "calf_" + s[0], "foot_" + s[0], hip + Vector3(0.13 * s[1], -0.03, 0.76), Vector3(0.12 * s[1], 1.0, 0.0), floor_w)

	## The left hand's own axes (finger direction, the thumb side, and the palm's normal), taken once from the bones: hand to middle finger, pinky to index finger.
	var _hf := Vector3.ZERO
	var _hl := Vector3.ZERO
	var _hn := Vector3.ZERO
	var _fing := []
	func _hand_axes(sk: Skeleton3D) -> bool:
		if _hf != Vector3.ZERO: return true
		var ih := _bone("hand_l"); var im := _bone("middle_01_l"); var i2 := _bone("middle_02_l"); var i4 := _bone("middle_04_leaf_l")
		if ih < 0 or im < 0 or i2 < 0 or i4 < 0: return false
		var gh := sk.get_bone_global_pose(ih)
		var inv := gh.basis.orthonormalized().inverse()
		_hf = (inv * (sk.get_bone_global_pose(im).origin - gh.origin)).normalized()
		# the palm faces the way the finger tips go when the fingers close (the clip that is playing holds the left hand round a grip, so the fingers are bent)
		var tip := inv * (sk.get_bone_global_pose(i4).origin - sk.get_bone_global_pose(i2).origin)
		_hn = (tip - _hf * _hf.dot(tip)).normalized()
		_hl = _hf.cross(_hn)    # closing the fingers turns them about this axis (lateral x fingers = palm normal)
		return true

	## The left hand under the weapon, palm up and fingers forward along the barrel (guns), at `grip` in the frame of the slot.
	func _left_hand(sk: Skeleton3D) -> void:
		var hs := _bone("handslot_r")
		if hs < 0 or not _hand_axes(sk): return
		var gs := sk.get_bone_global_pose(hs)
		var rb := barrel.cross(up_axis)
		var want := gs.basis * (Basis(barrel, rb, up_axis) * Basis(_hf, _hl, _hn).inverse())
		var target := gs.origin + gs.basis * grip - want * (_hf * 0.08)   # the palm's middle, not the wrist, goes under the weapon
		_ik(sk, "upperarm_l", "lowerarm_l", "hand_l", target, POLE_L, grip_w)
		var hi := _bone("hand_l")
		if hi < 0: return
		var gh := sk.get_bone_global_pose(hi)
		grip_gap = gh.origin.distance_to(target)
		gh.basis = gh.basis.orthonormalized().slerp(want, grip_w)
		sk.set_bone_global_pose(hi, gh)
		if lod >= 1: return
		if _fing.is_empty():   # the joints of the four fingers and their parents, found once
			for f: String in ["index", "middle", "ring", "pinky"]:
				for k in 3:
					var fi := _bone("%s_%02d_l" % [f, k + 1])
					if fi >= 0: _fing.append([fi, sk.get_bone_parent(fi), k])
		# the fingers close toward the palm (the normal is lateral x fingers), each joint on top of the one before: the same axis for all of them, so it is turned into the frame of
		# each joint's parent as it was before any curl and the joints are turned by their local poses (reading the global pose after every joint was dear)
		var axis := (gh.basis * _hl).normalized()
		var locals := []
		for j: Array in _fing: locals.append(sk.get_bone_global_pose(j[1]).basis.orthonormalized().inverse() * axis)
		for n in _fing.size():
			var j: Array = _fing[n]
			sk.set_bone_pose_rotation(j[0], Quaternion(locals[n], CURL[j[2]] * grip_w) * sk.get_bone_pose_rotation(j[0]))

	## Analytic two-bone IK: the hand goes to `target` (skeleton space); the elbow bends towards `pole`. `w` blends from the animated pose.
	func _ik(sk: Skeleton3D, a: String, b: String, c: String, target: Vector3, pole: Vector3, w: float) -> void:
		var ia := _bone(a); var ib := _bone(b); var ic := _bone(c)
		if ia < 0 or ib < 0 or ic < 0: return
		var ga := sk.get_bone_global_pose(ia)
		var gb := sk.get_bone_global_pose(ib)
		var gc := sk.get_bone_global_pose(ic)
		var pa := ga.origin; var pb := gb.origin; var pc := gc.origin
		var l1 := pa.distance_to(pb); var l2 := pb.distance_to(pc)
		var to_t := target - pa
		var d := clampf(to_t.length(), 0.06, (l1 + l2) * 0.998)
		var u := to_t.normalized()
		var x := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
		var h := sqrt(maxf(l1 * l1 - x * x, 0.0))
		var pv := pole - u * pole.dot(u)
		if pv.length() < 1e-4: pv = u.cross(Vector3.RIGHT)
		pv = pv.normalized()
		var pb2 := pa + u * x + pv * h
		var qa := Quaternion((pb - pa).normalized(), (pb2 - pa).normalized())
		qa = Quaternion.IDENTITY.slerp(qa, w)
		ga.basis = Basis(qa) * ga.basis
		sk.set_bone_global_pose(ia, ga)
		gb = sk.get_bone_global_pose(ib)
		gc = sk.get_bone_global_pose(ic)
		var qb := Quaternion((gc.origin - gb.origin).normalized(), (pa + u * d - gb.origin).normalized())
		qb = Quaternion.IDENTITY.slerp(qb, w)
		gb.basis = Basis(qb) * gb.basis
		sk.set_bone_global_pose(ib, gb)

# ------------------------------------------------------------------------------------------------ state
var sex := "m"
var model: Node3D
var skel: Skeleton3D
var tree: AnimationTree
var ap: AnimationPlayer
var pose: Pose
var state := ""
var spd := 0.0                  ## smoothed ground speed (m/s)
var hips := 0.0                 ## world yaw of the hips
var twist := 0.0                ## hips minus view yaw
var reverse := false            ## walking backwards: the legs play the walk backwards
var theta_move := 0.0           ## wanted hips yaw relative to the view while moving
var airborne := false
var peak_y := 0.0
var fall_h := 0.0               ## height of the last fall (m)
var last_land := ""
var armed := false
var carrying := false
var emote := 0
var emote_t := 0.0
var alive_prev := true
var _first := true
var _yaw_prev := 0.0
var _yaw_rate := 0.0
var _turning := false
var _lean := 0.0
var _flinch := Vector2.ZERO
var _flinch_v := Vector2.ZERO
var _death_off := 0.0
var _hit_ms := 0
var _grip_target := 0.0
var _arm_target_w := 0.0
var _gest := ""
var _drop := 0.0
var _ahead := 0.0                ## how far the body moves forward (floor seats)
var seat_drop := 0.22
## The seat lists are made for the hips of the classic characters (tests/h1_merge.gd measures both): 0.35 m above the feet on a chair, on the surface and 9 cm
## ahead of the feet on a floor seat. The sitting clip has the hips at 0.56 m.
const CHAIR_DROP := 0.2
const FLOOR_DROP := 0.44
const FLOOR_AHEAD := 0.4
## Lying (beds, the Lie down emote): the first frame of LayToIdle. The seat origin is the mattress surface with the feet on it (Seats), the body lies
## on its back with the head behind (+Z of the avatar); tests/gaps_human.gd measures that the back touches the surface and the head is on the pillow.
const LIE_DROP := 0.0
const LIE_AHEAD := -0.62       ## in a bed the feet are at the seat origin and the head toward the pillow
const LIE_PILLOW := -0.45      ## in a bed the chest and head bend up onto the pillow, which is 17 cm higher than the mattress
const LIE_AHEAD_FREE := 0.2    ## the Lie down emote: the body is centred on the spot where the player stands
const CLIMB_AHEAD := 0.1       ## on a ladder or a rope the body is this far in front of its capsule: the rungs are on the face of the cell, half a metre ahead, and the hands and feet reach them
const MANTLE_CLIP_LEN := 0.6667   ## length of the clip ClimbUp_1m
var _melee_i := 0
var _clip_emote := ""
var _fly_pitch := 0.0
var _aim_clip := ""
var _two_hands := true
var bars := false
var steer := 0.0                 ## -1..1 steering of the vehicle this body drives (set by Avatar from steer_input)
var _stag := Vector2.ZERO           ## how far a hit has pushed the body (x right, y back, metres) and how fast it is going back
var _stag_v := Vector2.ZERO
var _fold := 0.0
var _snap := 0.0
var _snap_v := 0.0
var weight := 0.0               ## 0..1, how heavy the carried prop is (set by Avatar from carry_load)
var _kick := 0.0
var base_node: AnimationNodeTransition   ## the whole-body state transition (its cross-fade time is set per state, see XFADE)

func spd_of(i: int) -> float: return (SPEEDS[sex] as Array)[i]

## Planted-foot speeds (m/s at time scale 1) of the gait family Gait_0 .. Gait_6 of a body: walk, four blends of walk and jog, jog, sprint. The clips are one second
## long and in phase (tools/characters/gen_anims.gd), so any blend of neighbours keeps the feet on the ground.
const GAIT_N := 12
static var _gait_speeds := {}
static func gait_speeds(sex_: String) -> Array:
	if _gait_speeds.has(sex_): return _gait_speeds[sex_]
	var out := []
	var lib := HumanChar.library(sex_)
	for k in GAIT_N:
		var a := lib.get_animation("Gait_%d" % k)
		out.append(float(a.get_meta("speed", 1.0 + k)))
	_gait_speeds[sex_] = out
	return out

## Gait for ground speed `v`: x = position in the gait blend space (a planted-foot speed), y = time scale. The step cadence rises with the speed (time scale 0.74 at a
## crawl, 1.0 near 4.5 m/s, 1.3 at the game's sprint of 8 m/s); the position follows from v / scale, so the planted foot always moves at the body's speed.
static func gait_params(v: float, gs: Array) -> Vector2:
	var lo := 0.74
	if v <= float(gs[0]) * lo: return Vector2(v / lo, lo * _slow_fix(v))
	var ts := lerpf(lo, 1.3, smoothstep(1.0, 8.0, v))
	var p := v / ts
	var top := float(gs[GAIT_N - 1])
	if p > top: p = top; ts = v / p
	return Vector2(p, ts * _slow_fix(v))

## Between 0.7 and 2.5 m/s a blend of the walk's and the jog's poses plants its foot 5 to 25 percent slower than the clips' own speeds predict (the stance of a blended pose is
## longer than either's); the playback is made faster by that much. Measured with tests/h0_slide.gd (the "time scale factor to fix" column), both bodies averaged.
const SLOW_FIX := [[0.7, 1.10], [0.8, 1.12], [1.0, 1.08], [1.2, 1.15], [1.4, 1.22], [1.6, 1.23], [1.8, 1.17], [2.0, 1.11], [2.3, 1.05], [2.6, 1.0]]
static func _slow_fix(v: float) -> float:
	if v >= 2.6: return 1.0
	if v <= 0.7: return 1.10
	for i in range(1, SLOW_FIX.size()):
		if v <= float(SLOW_FIX[i][0]):
			var a: Array = SLOW_FIX[i - 1]; var b: Array = SLOW_FIX[i]
			return lerpf(float(a[1]), float(b[1]), (v - float(a[0])) / (float(b[0]) - float(a[0])))
	return 1.0

func setup(m: Node3D, sk: Skeleton3D, player: AnimationPlayer, sex_: String) -> void:
	model = m; skel = sk; ap = player; sex = sex_
	_loop_clips()
	pose = Pose.new(); pose.skel = sk
	pose.pitch_w = PITCH_W
	_build_tree()

func _loop_clips() -> void:
	var lib := HumanChar.library(sex)
	for c: String in ["Yes", "Idle_No_Loop", "Dance_Loop", "Idle_FoldArms_Loop", "Idle_Talking_Loop", "Idle_TalkingPhone_Loop", "Idle_Rail_Loop", "TreeChopping_Loop", "Spell_Simple_Idle_Loop", "Sitting_Talking_Loop", "Sitting_Idle_Loop", "Driving_Loop", "Slide_Loop", "Surf_Loop", "Fly_Loop", "NinjaJump_Idle_Loop", "Jump_Loop", "Pistol_Aim_Neutral"]:
		if lib.has_animation(c): lib.get_animation(c).loop_mode = Animation.LOOP_LINEAR
	for c: String in ["Pistol_Aim_Neutral"]:
		if lib.has_animation(c): lib.get_animation(c).loop_mode = Animation.LOOP_LINEAR

func _anim(clip: String, backward := false) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new(); a.animation = clip
	if backward: a.play_mode = AnimationNodeAnimation.PLAY_MODE_BACKWARD
	return a

func _space(points: Array, lo: float, hi: float) -> AnimationNodeBlendSpace1D:
	var bs := AnimationNodeBlendSpace1D.new()
	bs.min_space = lo; bs.max_space = hi; bs.snap = 0.01
	bs.sync = true
	var k := 0
	for p: Array in points:
		bs.add_blend_point(_anim(p[1], p[2]), p[0], -1, "p%d" % k); k += 1
	return bs

func _upper_filter(n: AnimationNode) -> void:
	n.filter_enabled = true
	for b: String in HumanChar.upper_bones(): n.set_filter_path(NodePath(SKEL + b), true)

func _build_tree() -> void:
	var c := spd_of(3)
	var bt := AnimationNodeBlendTree.new()
	var gs := gait_speeds(sex)
	var pts := [[0.0, "Idle_Loop", false]]
	for k in GAIT_N:
		pts.append([gs[k], "Gait_%d" % k, false])
		pts.append([-gs[k], "Gait_%d" % k, true])
	bt.add_node("gait", _space(pts, -float(gs[GAIT_N - 1]) - 0.01, float(gs[GAIT_N - 1]) + 0.01))
	bt.add_node("gait_ts", AnimationNodeTimeScale.new()); bt.connect_node("gait_ts", 0, "gait")
	bt.add_node("crouch", _space([[-c, "Crouch_Fwd_Loop", true], [0.0, "Crouch_Idle_Loop", false], [c, "Crouch_Fwd_Loop", false]], -c - 0.01, c + 0.01))
	bt.add_node("crouch_ts", AnimationNodeTimeScale.new()); bt.connect_node("crouch_ts", 0, "crouch")
	bt.add_node("a_air", _anim("Jump_Loop"))
	bt.add_node("a_hop", _anim("Jump_Start"))
	bt.add_node("hop_ts", AnimationNodeTimeScale.new()); bt.connect_node("hop_ts", 0, "a_hop")
	var hop := AnimationNodeOneShot.new(); hop.fadein_time = 0.04; hop.fadeout_time = 0.2
	bt.add_node("Hop", hop); bt.connect_node("Hop", 0, "a_air"); bt.connect_node("Hop", 1, "hop_ts")
	bt.add_node("a_sit", _anim("Sitting_Idle_Loop"))
	bt.add_node("a_drive", _anim("Driving_Loop"))
	bt.add_node("a_dead", _anim("Death01"))
	bt.add_node("dead_ts", AnimationNodeTimeScale.new()); bt.connect_node("dead_ts", 0, "a_dead")
	bt.add_node("swim", _space([[0.0, "Swim_Idle_Loop", false], [1.0, "Swim_Fwd_Loop", false]], 0.0, 1.0))
	bt.add_node("a_fly", _anim("Fly_Loop"))
	bt.add_node("a_slide", _anim("Slide_Loop"))
	bt.add_node("a_surf", _anim("Surf_Loop"))
	bt.add_node("a_emote", _anim("Idle_Loop"))
	bt.add_node("a_lie", _anim("LayToIdle"))   # the first frame of the get-up clip: a body on its back (beds, the Lie down emote); the time scale holds it there
	bt.add_node("lie_ts", AnimationNodeTimeScale.new()); bt.connect_node("lie_ts", 0, "a_lie")
	bt.add_node("a_climb", _anim("Idle_Loop"))
	bt.add_node("a_mantle", _anim("ClimbUp_1m"))   # pulling up onto a ledge, in place (the capsule does the rising)
	bt.add_node("mantle_ts", AnimationNodeTimeScale.new()); bt.connect_node("mantle_ts", 0, "a_mantle")
	var base := AnimationNodeTransition.new()
	base.xfade_time = 0.15
	base_node = base
	base.input_count = STATE_ORDER.size()
	var src := {"gait": "gait_ts", "crouch": "crouch_ts", "air": "Hop", "sit": "a_sit", "drive": "a_drive", "dead": "dead_ts", "swim": "swim", "fly": "a_fly",
		"slide": "a_slide", "surf": "a_surf", "emote": "a_emote", "lie": "lie_ts", "climb": "a_climb", "mantle": "mantle_ts"}
	bt.add_node("Base", base)
	for i in STATE_ORDER.size():
		base.set_input_name(i, STATE_ORDER[i])
		base.set_input_reset(i, STATE_ORDER[i] in ["dead", "emote", "slide", "sit", "drive", "lie", "mantle"])
		bt.connect_node("Base", i, src[STATE_ORDER[i]])
	# whole-body one-shots: landing (scaled by the fall), roll, getting up
	var last := "Base"
	for spec: Array in [["Land", "Jump_Land", 0.05, 0.25], ["Roll", "Roll", 0.06, 0.2], ["Knock", "Hit_Knockback", 0.05, 0.2], ["Spawn", "LayToIdle", 0.0, 0.15]]:
		bt.add_node("a_" + spec[0], _anim(spec[1]))
		bt.add_node("ts_" + spec[0], AnimationNodeTimeScale.new()); bt.connect_node("ts_" + spec[0], 0, "a_" + spec[0])
		var os := AnimationNodeOneShot.new(); os.fadein_time = spec[2]; os.fadeout_time = spec[3]
		bt.add_node(spec[0], os)
		bt.connect_node(spec[0], 0, last); bt.connect_node(spec[0], 1, "ts_" + spec[0])
		last = spec[0]
	# upper body layers
	bt.add_node("a_aim", _anim("Pistol_Aim_Neutral"))
	var aim := AnimationNodeBlend2.new(); _upper_filter(aim)
	bt.add_node("Aim", aim); bt.connect_node("Aim", 0, last); bt.connect_node("Aim", 1, "a_aim")
	last = "Aim"
	for spec: Array in [["Shot", "Pistol_Shoot", 0.01, 0.12], ["Reload", "Pistol_Reload", 0.1, 0.15], ["Melee", "Punch_Jab", 0.02, 0.2], ["Throw", "OverhandThrow", 0.02, 0.2], ["Hit", "Hit_Chest", 0.02, 0.2], ["Act", "Interact", 0.1, 0.2]]:
		var an := _anim(spec[1]); _trim(an, spec[1])
		bt.add_node("a_" + spec[0], an)
		var os := AnimationNodeOneShot.new(); os.fadein_time = spec[2]; os.fadeout_time = spec[3]; _upper_filter(os)
		bt.add_node(spec[0], os)
		bt.connect_node(spec[0], 0, last); bt.connect_node(spec[0], 1, "a_" + spec[0])
		last = spec[0]
	bt.connect_node("output", 0, last)
	tree = AnimationTree.new()
	tree.name = "HumanTree"
	tree.tree_root = bt
	model.add_child(tree)
	tree.anim_player = tree.get_path_to(ap)
	tree.active = true
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL   # Avatar advances it, then applies the pose modifiers by hand
	_p("lie_ts/scale", 0.0)                                        # held on its first frame
	_p("mantle_ts/scale", MANTLE_CLIP_LEN / Climb.MANTLE_TIME)         # the clip fits the half second the capsule takes

func _node(n: String) -> AnimationNodeAnimation:
	return (tree.tree_root as AnimationNodeBlendTree).get_node(n) as AnimationNodeAnimation

func _set_clip(node: String, clip: String) -> void:
	var a := _node(node)
	if a.animation != clip: a.animation = clip; _trim(a, clip)

## Starts the clip `off` seconds in (CLIP_START) so the action does not wait for its wind-up.
func _trim(a: AnimationNodeAnimation, clip: String) -> void:
	var off: float = CLIP_START.get(clip, 0.0)
	var lib := HumanChar.library(sex)
	a.use_custom_timeline = off > 0.0 and lib.has_animation(clip)
	if a.use_custom_timeline: a.start_offset = off; a.timeline_length = lib.get_animation(clip).length - off

func _p(path: String, v: Variant) -> void: tree.set("parameters/" + path, v)
func _fire(path: String) -> void: tree.set("parameters/" + path + "/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
func _fade_out(path: String) -> void: tree.set("parameters/" + path + "/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)

# ------------------------------------------------------------------------------------------------ events
func shoot() -> void:
	if not armed: return
	_kick = 1.0   # the recoil shows on the next tick whatever the clip does in its first frames
	_fire("Shot")

func reload() -> void:
	if armed: _fire("Reload")

func stop_reload() -> void: _fade_out("Reload")

func melee(sword := false) -> void:
	var clips := SWORD_CLIPS if sword else MELEE_CLIPS
	_melee_i = (_melee_i + 1) % clips.size()
	_set_clip("a_Melee", clips[_melee_i])
	_fire("Melee")

func throw_item() -> void:
	_set_clip("a_Throw", "OverhandThrow"); _fire("Throw")
func interact() -> void: _fire("Act")

## `code` is -1 for a hit from nowhere, else bits 0-2 the octant the hit comes from (0 = front, counted anticlockwise seen from
## above), bit 3 a heavy hit (knock-back), bit 4 a hit to the head.
func hurt(code := -1) -> void:
	if state == "dead": return
	_hit_ms = Time.get_ticks_msec()
	var oct := 0 if code < 0 else code & 7
	var a := oct * (TAU / 8.0)
	var from := Vector2(-sin(a), -cos(a))      # direction the blow comes from, in the body frame (x right, y forward... y = -z)
	var heavy := code >= 0 and code & 8 != 0
	var head := code >= 0 and code & 16 != 0
	if heavy and state in ["gait", "crouch", "emote"]:
		_set_clip("a_Knock", "Hit_Knockback"); _fire("Knock")
	else:
		_set_clip("a_Hit", "Hit_Head" if head else "Hit_Chest"); _fire("Hit")
	# the chest folds away from the blow: bend forward when hit from behind, back when hit from the front, roll to the side
	# `from.y` is the blow's side along the body (negative: from the front): the chest rocks back from a blow in front and folds forward from one behind
	_flinch_v = Vector2(from.y * 11.0 * (1.0 if code >= 0 else 0.0), from.x * 9.0) * (1.6 if heavy else 1.0)
	if code >= 0:   # the body is pushed away from the blow and the head snaps: readable from far away
		_stag_v = Vector2(-from.x, -from.y) * (1.8 if heavy else 1.0)
		_snap_v = from.y * (11.0 if head else 7.0) * (1.4 if heavy else 1.0)
	else: _snap_v = 6.0

func hit_recent() -> bool: return Time.get_ticks_msec() - _hit_ms < 400

func set_emote(id: int) -> void:
	if id == emote: return
	emote = id
	emote_t = 0.0

func set_armed(on: bool, grip: Vector3) -> void:
	armed = on
	pose.grip = grip
	_grip_target = 1.0 if on else 0.0

## What is in the hand: `kind` is the held id (Avatar.HELD_KEYS), `barrel` and `up` the model's axes in the frame of the hand slot, `len` the distance of the muzzle from the grip.
## The left hand takes hold where HOLDS says; one-handed things leave it to the clip.
func set_hold(kind: int, barrel: Vector3, up: Vector3, len: float) -> void:
	var h: Dictionary = HOLDS[clampi(kind, 0, HOLDS.size() - 1)]
	pose.hold = h; pose.barrel = barrel; pose.up_axis = up
	pose.grip = barrel * (float(h.gt) * len) - up * float(h.gz)
	_two_hands = bool(h.two)

func set_carry(on: bool) -> void: carrying = on

# ------------------------------------------------------------------------------------------------ the tick
## One tick. `yaw` is the view yaw, `pitch` the view pitch. `ypos` is the height of the feet (for falls). Returns the hips yaw (the
## model is turned to it by the caller through `model.rotation.y = twist`).
func update(dt: float, vel: Vector3, yaw: float, pitch: float, flags: int, ypos: float) -> void:
	var alive := flags & PMsg.F_ALIVE != 0
	var seated := flags & PMsg.F_SEATED != 0
	var driver := flags & PMsg.F_DRIVER != 0
	var on_floor := seated and flags & PMsg.F_SIT_FLOOR != 0
	var crouch := flags & PMsg.F_CROUCH != 0
	var ground := flags & PMsg.F_GROUND != 0
	var noclip := flags & PMsg.F_NOCLIP != 0
	var swim := flags & PMsg.F_SWIM != 0
	var surf := flags & PMsg.F_SURF != 0
	var carry := flags & PMsg.F_CARRY != 0
	var lie_f := flags & PMsg.F_LIE != 0
	var climb_f := flags & PMsg.F_CLIMB != 0
	var mantle_f := flags & PMsg.F_MANTLE != 0
	var em := Emotes.of_flags(flags)
	set_carry(carry)
	if _first:
		_first = false; hips = yaw; _yaw_prev = yaw; alive_prev = alive; peak_y = ypos; airborne = not ground
		state = "x"
	var hv := Vector3(vel.x, 0.0, vel.z)
	spd = lerpf(spd, hv.length(), minf(1.0, dt * 14.0))
	if hv.length() < 0.05 and spd < 0.08: spd = 0.0
	_yaw_rate = lerpf(_yaw_rate, wrapf(yaw - _yaw_prev, -PI, PI) / maxf(dt, 0.001), minf(1.0, dt * 8.0))
	_yaw_prev = yaw
	var moving := spd > 0.2
	# ---- which state
	var st := "gait"
	if not alive: st = "dead"
	elif seated: st = "lie" if lie_f else ("drive" if driver else "sit")
	elif noclip: st = "fly"
	elif climb_f: st = "mantle" if mantle_f else "climb"
	elif swim: st = "swim"
	elif surf: st = "surf"
	elif not ground: st = "air"
	elif crouch and spd > 5.0: st = "slide"
	elif crouch: st = "crouch"
	elif em != 0 and Emotes.is_lie(em) and spd < 0.35: st = "lie"
	elif em != 0 and Emotes.LIST.has(em) and spd < 0.35 and (Emotes.LIST[em].has("clip") or not armed):
		st = "emote" if Emotes.LIST[em].has("clip") else "gait"
	var gesture := ""
	if em != 0 and st == "gait" and spd < 0.35 and not armed and Emotes.LIST.has(em): gesture = str(Emotes.LIST[em].get("gesture", ""))
	# ---- events from changes
	if alive and not alive_prev and not _first: _fire("Spawn")
	if not alive and alive_prev: _death_off = [0.0, 1.57, -1.57, 3.14][randi() % 4]; _p("dead_ts/scale", randf_range(0.9, 1.25)); _clear_layers()
	alive_prev = alive
	if st == "air" and not airborne:
		airborne = true; peak_y = ypos
		if vel.y > 1.5 and state in ["gait", "crouch"]:
			_p("hop_ts/scale", 2.2); _fire("Hop")
	elif st == "air" or st == "fly" or st == "surf":
		peak_y = maxf(peak_y, ypos)
	if airborne and (ground or st in ["sit", "drive", "swim", "fly", "dead"]):
		airborne = false
		if ground and st != "dead": _land(peak_y - ypos, spd, st)
	if not airborne: peak_y = ypos
	if emote != em: set_emote(em)
	if st == "emote":
		var cl: String = Emotes.LIST[em].clip
		if cl != _clip_emote: _clip_emote = cl; _set_clip("a_emote", cl)
	if st != state:
		state = st
		if st == "emote": _drop = float(Emotes.LIST[em].get("drop", 0.0))
		elif st == "lie": _drop = LIE_DROP
		elif st == "swim": _drop = -0.6        # the body floats at the middle of the capsule, not on the floor
		elif st == "drive" or st == "sit": pass   # a real-sized driver would stand out of the cabin of the game's cars (per vehicle: VehicleManager.seat_drop_for)
		else: _drop = 0.0
		_ahead = 0.0
		base_node.xfade_time = XFADE.get(st, 0.15)   # leaving the ground, crouching and dying show at once; settling into a pose may take longer
		tree.set("parameters/Base/transition_request", st)
	if st == "climb": _ahead = CLIMB_AHEAD
	if st == "lie": _drop = LIE_DROP; _ahead = LIE_AHEAD if seated else LIE_AHEAD_FREE
	elif st == "drive": _drop = seat_drop
	elif st == "sit": _drop = FLOOR_DROP if on_floor else seat_drop; _ahead = FLOOR_AHEAD if on_floor else 0.0
	var legs := 1.0 if (st == "sit" and on_floor) or (st == "emote" and float(Emotes.LIST[em].get("drop", 0.0)) > 0.0) else 0.0
	pose.floor_w = move_toward(pose.floor_w, legs, dt * 5.0)
	# ---- hips and view
	var h_target := yaw
	var follow := 10.0
	if st == "gait" or st == "crouch" or st == "slide":
		if moving:
			var local := hv.rotated(Vector3.UP, -yaw)
			var a := atan2(-local.x, -local.z)
			var fa := absf(a)
			if reverse and fa < 1.31: reverse = false
			elif not reverse and fa > 1.83: reverse = true
			theta_move = a if not reverse else wrapf(a + PI, -PI, PI)
			h_target = yaw + theta_move
			_turning = false
		else:
			var d := wrapf(yaw - hips, -PI, PI)
			if absf(d) > TURN_LIMIT: _turning = true
			if _turning:
				h_target = yaw - signf(d) * 0.1
				follow = 6.0
				if absf(wrapf(yaw - hips, -PI, PI)) < TURN_STOP: _turning = false
			else: h_target = hips; follow = 0.0
		if not moving: reverse = false
	elif st == "dead":
		h_target = hips; follow = 0.0
		if state == "dead" and _death_off != 0.0: h_target = hips + _death_off; follow = 40.0; _death_off = 0.0
	elif st == "slide" or st == "surf" or st == "fly":
		if spd > 0.5:
			var local2 := hv.rotated(Vector3.UP, -yaw)
			h_target = yaw + clampf(atan2(-local2.x, -local2.z), -1.2, 1.2) if st != "fly" else yaw
	if follow > 0.0: hips = lerp_angle(hips, h_target, 1.0 - exp(-follow * dt))
	elif st == "dead": pass
	if st in ["sit", "drive", "emote", "swim", "lie", "climb", "mantle"]: hips = lerp_angle(hips, yaw, 1.0 - exp(-8.0 * dt))
	if st == "air": hips = lerp_angle(hips, yaw, 1.0 - exp(-6.0 * dt))
	twist = wrapf(hips - yaw, -PI, PI)
	if st == "dead": twist = wrapf(hips - yaw, -PI, PI)
	elif absf(twist) > MAX_TWIST:
		twist = signf(twist) * MAX_TWIST; hips = yaw + twist
	model.rotation.y = twist
	pose.counter = 0.0 if st == "dead" else -twist
	# ---- gait parameters
	var ref_dir := -1.0 if reverse else 1.0
	if st == "gait":
		var gp := gait_params(spd, gait_speeds(sex))
		_p("gait/blend_position", gp.x * ref_dir)
		_p("gait_ts/scale", clampf(gp.y, 0.5, 2.0))
	elif st == "crouch":
		var c := spd_of(3)
		_p("crouch/blend_position", minf(spd, c) * ref_dir)
		_p("crouch_ts/scale", clampf(spd / c * 1.15, 1.0, 4.0) if spd > c else 1.0)
	elif st == "swim":
		_p("swim/blend_position", clampf(spd / 2.0, 0.0, 1.0))
	# ---- layers
	var want_up := 1.0 if (armed or carrying) and st in ["gait", "crouch", "air", "slide", "surf", "swim", "fly"] else 0.0
	var aim_clip := "Pistol_Aim_Neutral" if armed else "Walk_Carry_Loop"
	if aim_clip != _aim_clip: _aim_clip = aim_clip; _set_clip("a_aim", aim_clip)
	var cur_aim: float = tree.get("parameters/Aim/blend_amount")
	_p("Aim/blend_amount", move_toward(cur_aim, want_up, dt * 14.0))   # a drawn weapon is up within about 70 ms
	# ---- procedural parts
	var lim := 1.0 if st != "dead" and st != "sit" and st != "drive" and st != "lie" and st != "mantle" else 0.0
	pose.pitch = pitch * lim
	if st == "drive" or st == "sit" or st == "lie": pose.pitch = LIE_PILLOW if st == "lie" and seated else 0.0
	# ladders and ropes: the hands and feet follow the height climbed
	pose.climb_w = move_toward(pose.climb_w, 1.0 if st == "climb" else 0.0, dt * 8.0)
	if st == "climb": pose.climb_phase = fposmod(pose.climb_phase + vel.y * dt * PI / 0.6, TAU)
	var lean_t := 0.0
	if st in ["gait", "slide", "surf"] and spd > 1.0 and alive:
		lean_t = clampf(_yaw_rate * minf(spd, 9.0) * 0.012, -0.22, 0.22)
		if st == "surf" or st == "slide": lean_t *= 1.4
	if st == "fly": lean_t = 0.0
	_lean = lerpf(_lean, lean_t, minf(1.0, dt * 6.0))
	pose.lean = _lean
	# hit flinch: a damped spring driven by the impulse
	_flinch_v *= exp(-3.5 * dt)    # a hit shows for about a quarter of a second, long enough to be seen from far away
	_flinch = _flinch.lerp(_flinch_v * 0.075, minf(1.0, dt * 12.0))
	_flinch_v = _flinch_v.move_toward(Vector2.ZERO, dt * 3.0)
	pose.flinch = _flinch
	if _stag != Vector2.ZERO or _stag_v != Vector2.ZERO or _snap != 0.0 or _snap_v != 0.0:   # at rest the springs cost nothing
		var sdt := minf(dt, 0.02)   # stepped in small steps (a far body is updated every 125 ms)
		for _s in ceili(dt / sdt):
			_stag_v += (-_stag * 180.0 - _stag_v * 22.0) * sdt; _stag += _stag_v * sdt
			_snap_v += (-_snap * 220.0 - _snap_v * 20.0) * sdt; _snap += _snap_v * sdt
		if _stag.length_squared() < 1.0e-8 and _stag_v.length_squared() < 1.0e-6: _stag = Vector2.ZERO; _stag_v = Vector2.ZERO
		if absf(_snap) < 1.0e-4 and absf(_snap_v) < 1.0e-3: _snap = 0.0; _snap_v = 0.0
	_fold = _fold * exp(-7.0 * dt) if _fold > 0.005 else 0.0
	pose.snap = _snap; pose.fold = _fold
	pose.drive_w = move_toward(pose.drive_w, 1.0 if st == "drive" else 0.0, dt * 6.0)
	pose.steer = lerpf(pose.steer, steer, minf(1.0, dt * 14.0)); pose.bars = bars
	_grip_target = 1.0 if armed and _two_hands and st in ["gait", "crouch", "air", "slide", "surf"] else 0.0
	pose.grip_w = move_toward(pose.grip_w, _grip_target * clampf(cur_aim * 1.2, 0.0, 1.0), dt * 14.0)
	pose.aim_w = clampf(cur_aim, 0.0, 1.0) if armed and st in ["gait", "crouch", "air", "slide", "surf"] else move_toward(pose.aim_w, 0.0, dt * 14.0)
	pose.aim_pitch = pose.pitch
	pose.carry = move_toward(pose.carry, 1.0 if carry and armed and st in ["gait", "crouch", "air"] else 0.0, dt * 10.0)
	pose.weight = weight
	_kick = _kick * exp(-16.0 * dt) if _kick > 0.01 else 0.0
	pose.kick = _kick
	_gesture(dt, gesture, pitch)
	if st == "fly":
		_fly_pitch = lerpf(_fly_pitch, clampf(spd / 14.0, 0.0, 1.0) * 0.35, minf(1.0, dt * 4.0))
	else: _fly_pitch = lerpf(_fly_pitch, 0.0, minf(1.0, dt * 6.0))
	pose.bend = _fly_pitch - pose.carry * (0.10 + 0.55 * weight)   # leans back against what it holds: the heavier, the further (about 20 degrees more for the heaviest)
	if _drop != 0.0 or model.position.y != 0.0:
		model.position.y = lerpf(model.position.y, -_drop, minf(1.0, dt * 8.0))
	var mx := _stag.x if st in ["gait", "crouch"] else 0.0
	if model.position.x != mx: model.position.x = mx
	if _ahead != 0.0 or model.position.z != 0.0 or _stag.y != 0.0:
		model.position.z = lerpf(model.position.z, -_ahead + (_stag.y if st in ["gait", "crouch"] else 0.0), minf(1.0, dt * 8.0))
	if gesture != "" or st == "emote": emote_t += dt


func _clear_layers() -> void:
	for l: String in ["Shot", "Reload", "Melee", "Throw", "Hit", "Act", "Land", "Roll", "Knock", "Hop"]: _fade_out(l)

func _land(h: float, speed: float, st: String) -> void:
	fall_h = h
	last_land = ""
	if h >= 0.25: _fold = clampf(h * 0.22, 0.1, 0.55)   # every landing folds the body forward a little, more for a longer fall (the clip alone only starts at 0.55 m)
	if h < 0.55: return
	if h > 3.6 and speed > 3.0 and not reverse:
		last_land = "roll"; _p("ts_Roll/scale", 1.15); _fire("Roll")
	elif h > 1.8:
		last_land = "hard"; _p("ts_Land/scale", 1.0); _fire("Land")
	else:
		last_land = "soft"; _p("ts_Land/scale", 2.4); _fire("Land")

func _gesture(dt: float, gest: String, pitch: float) -> void:
	var want := 0.0
	if gest == "wave" or gest == "point" or gest == "cheer": want = 1.0
	_arm_target_w = move_toward(_arm_target_w, want, dt * 5.0)
	pose.arm_w = _arm_target_w
	pose.arm_wl = _arm_target_w if gest == "cheer" or (_arm_target_w > 0.0 and _gest == "cheer") else 0.0
	if gest != "": _gest = gest
	if _arm_target_w <= 0.01: _gest = ""; return
	# the target is in skeleton space (+Z forward, +X the character's left, y up) relative to the right shoulder, turned back by the torso
	var sh := Vector3(-0.2, 1.4, 0.0)
	var t := emote_t
	var tgt := Vector3.ZERO
	if _gest == "wave":
		tgt = Vector3(-0.4 + sin(t * 9.0) * 0.1, 1.62 + cos(t * 9.0) * 0.02, 0.12)
		pose.arm_pole = Vector3(-0.8, -0.4, -0.6)
	elif _gest == "point":
		var dir := Vector3(0.0, sin(pitch), cos(pitch)).normalized()
		tgt = sh + Vector3(0.0, 0.0, 0.0) + dir * 0.62 + Vector3(0.0, 0.0, 0.0)
		pose.arm_pole = Vector3(-0.2, -1.0, -0.3)
	elif _gest == "cheer":   # both fists up, pumping in turn
		var pump := sin(t * 10.0) * 0.07
		tgt = Vector3(-0.3, 2.02 + pump, 0.1)
		pose.arm_pole = Vector3(-1.0, -0.1, -0.3)
		pose.arm_target_l = Basis(Vector3.UP, pose.counter) * Vector3(0.3, 2.02 - pump, 0.1)
		pose.arm_pole_l = Vector3(1.0, -0.1, -0.3)
	pose.arm_target = Basis(Vector3.UP, pose.counter) * tgt
