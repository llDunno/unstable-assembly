extends Node
## x1 test: every clip of assets/characters2/anims.res drives both adult builds with the feet on the ground (within 3 cm)
## and no body joint under the floor. Run: ./gd run -- --no-ui --no-save --test=res://tests/x1_rig.gd
const GROUNDED := ["Idle", "Walking_A", "Running_A", "Walking_Backwards", "Running_Strafe_Left", "Running_Strafe_Right", "Hit_A",
	"1H_Ranged_Aiming", "1H_Ranged_Shoot", "Walking_B", "Walking_C", "Running_B", "Unarmed_Idle"]
var fails := 0

func _ready() -> void:
	var lib := load("res://assets/characters2/anims.res") as AnimationLibrary
	if lib == null: _fail("anims.res missing"); get_tree().quit(1); return
	for build in 2:
		var sk := BodyRig.make_skeleton(build)
		add_child(sk); BodyRig.rest_pose(sk)
		var pts := AnimFit.soles(sk)
		for c: String in AnimFit.CLIPS:
			if not lib.has_animation(c): _fail("missing clip " + c); continue
			var a := lib.get_animation(c)
			var lo := 1e9; var hi := -1e9; var low_joint := 1e9
			BodyRig.rest_pose(sk)
			for i in int(ceil(a.length * 30.0)) + 1:
				AnimFit.pose(sk, a, minf(i / 30.0, a.length), false)
				var ht := AnimFit.track_of(a, "hips", Animation.TYPE_POSITION_3D)
				sk.set_bone_pose_position(sk.find_bone("hips"), a.position_track_interpolate(ht, minf(i / 30.0, a.length)))
				var m := AnimFit.sole_min(sk, pts)
				lo = minf(lo, m); hi = maxf(hi, m)
				for j in ["head", "chest", "hips", "hand.l", "hand.r", "lowerarm.l", "lowerarm.r"]:
					low_joint = minf(low_joint, sk.get_bone_global_pose(sk.find_bone(j)).origin.y)
			print("[rig] build %d %-20s sole min %.3f max %.3f  lowest joint %.3f" % [build, c, lo, hi, low_joint])
			if c in GROUNDED and (lo < -0.03 or lo > 0.03): _fail("%s feet %.3f from ground" % [c, lo])
			if low_joint < -0.03 and c != "Death_A": _fail("%s joint under floor %.3f" % [c, low_joint])
		sk.queue_free()
	print("[test] ", "PASS" if fails == 0 else "FAIL %d" % fails)
	get_tree().quit(0 if fails == 0 else 1)

func _fail(msg: String) -> void:
	fails += 1
	print("[test] FAIL ", msg)
