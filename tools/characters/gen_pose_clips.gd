extends "res://../tools/characters/gen_undead_anims.gd"
## The two movement poses the packs lack, made from the pack's Idle_Loop with the pose maths of the undead generator (world rotations, two-bone legs):
##   Surf_Loop  standing on a board: knees bent with the feet where they were, chest leaning in, both arms out to the sides for balance, a slow sway
##   Fly_Loop   a glide: the whole body pitched forward, legs trailing, arms swept back, head up
## Written to res://assets/humans/pose_anims_<m|f>.res, which HumanChar.library adds to the body's library.
## Run: ./gd run -- --no-ui --no-save --test=res://../tools/characters/gen_pose_clips.gd
const POSE_OUT := "res://assets/humans/pose_anims_%s.res"

func _ready() -> void:
	for s: String in ["m", "f"]:
		sex = s
		d = HumanChar._body(sex)
		lib = HumanChar.library(sex)
		var out := AnimationLibrary.new()
		out.add_animation("Surf_Loop", _surf())
		out.add_animation("Fly_Loop", _fly())
		for n in out.get_animation_list(): out.get_animation(n).compress(8192, 120, 4.0)
		var err := ResourceSaver.save(out, POSE_OUT % sex, ResourceSaver.FLAG_COMPRESS)
		print("[poses] %s saved, err %d, %d bytes" % [sex, err, FileAccess.get_file_as_bytes(POSE_OUT % sex).size()])
	get_tree().quit(0)

## Knees bent with the ankles kept where the clip had them: the pelvis sinks by `sink` and both legs are solved onto the old ankle places, knees forward.
func _squat(loc: Array, sink: float) -> void:
	var g := UndeadRig.globals(d, loc)
	var pel: int = d.index["pelvis"]
	var targets := {}
	for sd in ["l", "r"]: targets[sd] = (g[UndeadRig.leg(d, sd)[2]] as Transform3D).origin
	loc[pel] = Transform3D((loc[pel] as Transform3D).basis, (loc[pel] as Transform3D).origin + _up_local(-sink))
	for sd in ["l", "r"]: UndeadRig.solve_limb(d, loc, UndeadRig.leg(d, sd), targets[sd], Vector3(0, 0, 1))

func _surf() -> Animation:
	var base := "Idle_Loop"
	var length := _src(base).length
	var post := {"pelvis": Vector3(4, 8, 0), "spine_01": Vector3(6, 0, 0), "spine_03": Vector3(6, -8, 0), "neck_01": Vector3(-4, 0, 0), "Head": Vector3(-10, -8, 0),
		"upperarm_l": Vector3(-12, 0, 62), "upperarm_r": Vector3(-12, 0, -62), "lowerarm_l": Vector3(-10, 0, 0), "lowerarm_r": Vector3(-10, 0, 0)}
	var sway := {"spine_02": [Vector3(0, 0, 5), 1.0, 0.0], "upperarm_l": [Vector3(0, 0, 6), 1.0, 0.25], "upperarm_r": [Vector3(0, 0, -6), 1.0, 0.25]}
	var fn := func(t: float) -> Array:
		var loc := _sample(base, t, true)
		_squat(loc, 0.17)
		_posture(loc, post, sway, t / length)
		return loc
	return bake(length, fn, true, 0.0)

func _fly() -> Animation:
	var base := "Idle_Loop"
	var length := _src(base).length
	var post := {"pelvis": Vector3(54, 0, 0), "spine_01": Vector3(-6, 0, 0), "spine_03": Vector3(-8, 0, 0), "neck_01": Vector3(-14, 0, 0), "Head": Vector3(-30, 0, 0),
		"upperarm_l": Vector3(50, 0, 18), "upperarm_r": Vector3(50, 0, -18), "lowerarm_l": Vector3(-8, 0, 0), "lowerarm_r": Vector3(-8, 0, 0),
		"thigh_l": Vector3(-10, 0, 4), "thigh_r": Vector3(-10, 0, -4), "calf_l": Vector3(14, 0, 0), "calf_r": Vector3(14, 0, 0)}
	var sway := {"spine_02": [Vector3(0, 0, 3), 1.0, 0.0], "calf_l": [Vector3(6, 0, 0), 1.0, 0.0], "calf_r": [Vector3(6, 0, 0), 1.0, 0.5]}
	var fn := func(t: float) -> Array:
		var loc := _sample(base, t, true)
		_posture(loc, post, sway, t / length)
		return loc
	return bake(length, fn, true, 0.0)
