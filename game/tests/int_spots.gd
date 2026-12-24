extends Node
## Spawn points and mode spots must not be inside decor. ./gd run -- --server --map=town --mode=traitor --port=P --no-save --test=res://tests/int_spots.gd
func _ready() -> void:
	await get_tree().create_timer(1.0).timeout
	for i in 5: await get_tree().physics_frame
	var w := Game.world; var bad := 0; var n := 0
	var pts: Array = PUtil.flat_spots(w, 12, 2.0, 6.0) + PUtil.flat_spots(w, 8, 6.0, 20.0)
	for t in 3: for i in 60: pts.append(w.mode.free_spawn(w.map.spawns(t)).origin)
	var q := PhysicsShapeQueryParameters3D.new(); var c := CapsuleShape3D.new(); c.radius = 0.3; c.height = 1.5; q.shape = c; q.collision_mask = Layers.WORLD
	for p: Vector3 in pts:
		n += 1; q.transform = Transform3D(Basis(), p + Vector3.UP * 1.0)
		var hits := w.get_world_3d().direct_space_state.intersect_shape(q, 4)
		if not hits.is_empty(): bad += 1; print("[int] blocked: ", p, " by ", hits[0].collider.get_path())
	print("[int] %s %d spots on %s, %d blocked" % ["PASS" if bad == 0 else "FAIL", n, Game.map_id, bad]); get_tree().quit(0 if bad == 0 else 1)
