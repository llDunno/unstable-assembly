class_name PropFx
## OWNER B. Cosmetic effects for props (clients and listen host only).

## Burst of small debris cubes at pos; parent should be inside the 3D world.
static func burst(parent: Node3D, pos: Vector3, color: Color, count := 16, speed := 4.0) -> void:
	if Net.is_dedicated() or not is_instance_valid(parent): return
	var p := FxPool.take("pfx", count, 0.9, pos)
	if p != null:   # a full budget drops only the cubes: the dust below stays
		var m := BoxMesh.new(); m.size = Vector3.ONE * 0.12
		var mat := StandardMaterial3D.new(); mat.albedo_color = color; mat.roughness = 0.8
		m.material = mat
		p.mesh = m
		p.explosiveness = 1.0
		p.direction = Vector3.UP; p.spread = 80.0
		p.initial_velocity_min = speed * 0.5; p.initial_velocity_max = speed
		p.gravity = Vector3(0, -12, 0)
		p.angle_min = 0.0; p.angle_max = 360.0
		p.scale_amount_min = 0.5; p.scale_amount_max = 1.4
		FxPool.start(p, parent, pos)
	Fx.dust(parent, pos, color, 4, 0.6, 1.8, 0.5)
