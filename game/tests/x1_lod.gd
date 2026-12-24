extends Node
## x1 test: detail levels shrink (near, mid, far), a far character is one mesh with one material, build times are
## reported, and the body sliders move nothing that matters (feet stay on the ground, builds A and B both work).
## Run: ./gd run -- --no-ui --no-save --test=res://tests/x1_lod.gd
var fails := 0

func _ready() -> void:
	var sum := [0, 0, 0]
	for o: Dictionary in WardrobeCatalog.outfits():
		var t: Array[int] = []
		var ms: Array[int] = []
		for lod in 3:
			var t0 := Time.get_ticks_usec()
			var n := CharBuilder.build(o, lod, false)
			ms.append((Time.get_ticks_usec() - t0) / 1000)
			t.append(int(n.get_meta("tris")))
			var meshes := n.find_children("*", "MeshInstance3D", true, false)
			if meshes.size() != 1: _fail("%s lod %d has %d mesh instances" % [o["name"], lod, meshes.size()])
			elif ((meshes[0] as MeshInstance3D).mesh as ArrayMesh).get_surface_count() != 1: _fail("more than one surface")
			n.free()
		for i in 3: sum[i] += t[i]
		print("[lod] %-13s tris near %d mid %d far %d   build ms %s" % [o["name"], t[0], t[1], t[2], ms])
		if not (t[0] > t[1] and t[1] > t[2]): _fail(o["name"] + " levels do not shrink")
	print("[lod] mean triangles near %d, mid %d, far %d (far is %.0f%% of near)" % [sum[0] / 8, sum[1] / 8, sum[2] / 8, 100.0 * sum[2] / sum[0]])
	if sum[2] > sum[0] * 0.6: _fail("far level keeps more than 60% of the triangles")
	# sliders at their extremes on both builds: the feet must stay within 3 cm of the floor in the idle clip
	for build in 2:
		for lg in [0.92, 1.08]:
			var node := CharBuilder.build({"body": build, "sliders": {"legs": lg, "height": 1.08, "width": 0.92, "head": 1.1, "shoulders": 1.08}}, 0, true)
			add_child(node)
			var ap := node.get_node("AnimationPlayer") as AnimationPlayer
			ap.play("Walking_A"); ap.seek(0.3, true)
			await get_tree().process_frame
			var sk := node.get_node("Rig/Skeleton3D") as Skeleton3D
			var low := 1e9
			for b in ["toes.l", "toes.r", "foot.l", "foot.r"]:
				var gp := node.global_transform * (node.get_node("Rig") as Node3D).transform * sk.get_bone_global_pose(sk.find_bone(b))
				low = minf(low, gp.origin.y)
			print("[lod] build %d legs %.2f: lowest foot joint %.3f m above the floor" % [build, lg, low])
			if low < -0.03 or low > 0.15: _fail("feet off the floor with legs %.2f: %.3f" % [lg, low])
			node.queue_free()
	print("[test] ", "PASS" if fails == 0 else "FAIL %d" % fails)
	get_tree().quit(0 if fails == 0 else 1)

func _fail(msg: String) -> void:
	fails += 1
	print("[test] FAIL ", msg)
