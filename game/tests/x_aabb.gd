extends Node
## Prints the extent of each first-person gun model in its own space (metres, barrel along -Z, origin at the grip).
func _ready() -> void:
	for k in GunView.KINDS:
		var path := "res://assets/weapons/view/%s.glb" % k
		if not ResourceLoader.exists(path): continue
		var m := (load(path) as PackedScene).instantiate() as Node3D
		add_child(m)
		var lo := Vector3(1e9, 1e9, 1e9); var hi := -lo
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			var n := mi as MeshInstance3D
			var bb := n.mesh.get_aabb()
			var xf := Transform3D.IDENTITY
			var q: Node3D = n
			while q != null: xf = q.transform * xf; q = q.get_parent() as Node3D   # stops at this Node (not a Node3D)
			for i in 8:
				var p := xf * bb.get_endpoint(i)
				lo = lo.min(p); hi = hi.max(p)
		var mz := m.find_child("Muzzle", true, false) as Node3D
		print("[aabb] %-9s x %.2f..%.2f  y %.2f..%.2f  z %.2f..%.2f  muzzle=%s" % [k, lo.x, hi.x, lo.y, hi.y, lo.z, hi.z, str(mz.position) if mz else "-"])
	get_tree().quit(0)
