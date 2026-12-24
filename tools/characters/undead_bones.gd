extends Node
func _ready() -> void:
	var d := HumanChar._body("m")
	var g := HumanChar._globals(d, d.rest)
	for i in d.names.size():
		var o: Vector3 = (g[i] as Transform3D).origin
		var par := int(d.parent[i])
		print("%2d %-18s par %2d  at (%6.3f %6.3f %6.3f)  y-axis (%5.2f %5.2f %5.2f)" % [i, d.names[i], par, o.x, o.y, o.z, (g[i] as Transform3D).basis.y.x, (g[i] as Transform3D).basis.y.y, (g[i] as Transform3D).basis.y.z])
	var lib := HumanChar.library("m")
	var a := lib.get_animation("Zombie_Walk_Fwd_Loop")
	var names := []
	for t in a.get_track_count(): names.append("%s:%d" % [String(a.track_get_path(t)).get_slice(":", 1), a.track_get_type(t)])
	print("tracks ", a.get_track_count(), " ", names.slice(0, 8), " keys ", a.track_get_key_count(0))
	get_tree().quit()
