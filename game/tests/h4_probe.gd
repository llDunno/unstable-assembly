extends Node
## Prints vertices of a garment glb near a point (development probe): --glb=shoe_work_m --near=0.053,0.274,-0.03 --r=0.015
func _ready() -> void:
	var scene := load("res://assets/humans/garments/%s.glb" % str(Config.args.get("glb", "shoe_work_m"))) as PackedScene
	var inst: Node = scene.instantiate()
	var sk: Skeleton3D = inst.find_children("*", "Skeleton3D", true, false)[0]
	var mi := sk.get_node("lod0") as MeshInstance3D
	var p := str(Config.args.get("near", "0,0,0")).split(",")
	var c := Vector3(float(p[0]), float(p[1]), float(p[2]))
	var r := float(Config.args.get("r", 0.02))
	var mesh := mi.mesh as ArrayMesh
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var per := b.size() / maxi(1, v.size())
		var bs: Array = mesh.surface_get_blend_shape_arrays(s)[0]
		for i in v.size():
			if v[i].distance_to(c) < r:
				var ws := []
				for k in per: ws.append("%d:%.2f" % [b[i * per + k], w[i * per + k]])
				print("[probe] s%d v%d " % [s, i], v[i], " plain ", (bs[Mesh.ARRAY_VERTEX] as PackedVector3Array)[i], " ", ws)
	print("[probe] per ", mesh.surface_get_arrays(0)[Mesh.ARRAY_BONES].size() / mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size())
	get_tree().quit()
