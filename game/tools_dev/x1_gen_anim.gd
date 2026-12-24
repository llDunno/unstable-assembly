extends Node
## Dev tool (x1): retargets the KayKit clips onto the adult skeleton and saves res://assets/characters2/anims.res.
## Run: ./gd run -- --no-ui --no-save --test=res://tools_dev/x1_gen_anim.gd
func _ready() -> void:
	var m: Node3D = (load("res://assets/characters/Knight.glb") as PackedScene).instantiate()
	add_child(m)
	var sk_o: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
	var ap: AnimationPlayer = m.find_children("*", "AnimationPlayer", true, false)[0]
	var sk_n := BodyRig.make_skeleton(BodyRig.BUILD_A)
	add_child(sk_n); BodyRig.rest_pose(sk_n)
	var k := sk_n.get_bone_global_rest(sk_n.find_bone("upperleg.l")).origin.y / sk_o.get_bone_global_rest(sk_o.find_bone("upperleg.l")).origin.y
	print("scale k ", k)
	var lib := AnimationLibrary.new()
	for c: String in AnimFit.CLIPS:
		var t0 := Time.get_ticks_msec()
		var a := AnimFit.retarget(ap.get_animation(c), sk_o, sk_n, k)
		lib.add_animation(c, a)
		print(c, " tracks ", a.get_track_count(), " ", Time.get_ticks_msec() - t0, " ms")
	var err := ResourceSaver.save(lib, "res://assets/characters2/anims.res")
	print("saved ", err)
	get_tree().quit(0 if err == OK else 1)
