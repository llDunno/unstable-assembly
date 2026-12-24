extends Node
## Every bed: the height people lie at (data/use.json "top") is the height of the mattress in the model, so nobody floats over it.
## ./gd run -- --host --map=void --no-ui --no-save --port=33525 --test=res://tests/gaps_beds.gd
var bad := 0
func _ready() -> void:
	await get_tree().process_frame
	Seats.install()
	var rows: Dictionary = UseData.data().seats
	for id: String in rows:
		if rows[id].get("pose","") != "lie" or not Registry.has_prop(id): continue
		var p := Game.world.props.spawn(id, Transform3D(Basis(), Vector3(60, 10, 60)), 1, true)
		await get_tree().create_timer(0.4).timeout
		var node: Node3D = p
		var size := Registry.prop_size(id)
		var tris: Array[PackedVector3Array] = []
		for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			var xf := node.global_transform.affine_inverse() * m.global_transform
			var f := m.mesh.get_faces()
			for i in f.size(): f[i] = xf * f[i]
			tris.append(f)
		var seat: Array = Registry.props[id].seats[0]
		var s := "%s size %s top=%.2f seat %s | mesh height above bottom, from feet to head:" % [id, size, rows[id].top, seat]
		var hs: Array[float] = []
		var yaw: float = deg_to_rad(float(seat[3]))
		for k in range(-2, 18, 2):
			var off := Vector2(sin(yaw), cos(yaw)) * (k * -0.1)
			for sg: float in [1.0]:
				var x: float = seat[0] + off.x * sg; var z: float = seat[2] + off.y * sg
				var best := -9.0
				for f in tris:
					for i in range(0, f.size(), 3):
						var h: Variant = Geometry3D.ray_intersects_triangle(Vector3(x, 5, z), Vector3.DOWN, f[i], f[i+1], f[i+2])
						if h != null: best = maxf(best, h.y)
				if best > -8 and k >= 0 and k <= 10: hs.append(best + size.y * 0.5)
				s += " %.1f:%.2f" % [k * 0.1, best + size.y * 0.5 if best > -8 else -1.0]
		hs.sort()
		var mid: float = hs[hs.size() / 2] if not hs.is_empty() else -1.0
		var ok := absf(mid - float(rows[id].top)) < 0.12
		if not ok: bad += 1
		print("[bed] ", "ok   " if ok else "FAIL ", s)
	print("[bed] ", "PASS" if bad == 0 else "FAIL %d" % bad)
	get_tree().quit(bad)
