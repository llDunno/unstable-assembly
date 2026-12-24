class_name MxProps
extends RefCounted
## Scales one prop (Giant props mutator). Collision shapes and the visual are scaled around the body origin; on the server
## the mass follows the volume and a prop that rests on the floor is lifted so that it does not start inside it.
static func scale_prop(pr: Prop, k: float, server: bool) -> void:
	if pr.has_meta("mx_scale"): return
	pr.set_meta("mx_scale", k)
	for c in pr.get_children():
		if c is CollisionShape3D or (c is Node3D and c.get_script() == null):
			(c as Node3D).scale *= k; (c as Node3D).position *= k
	if not server: return
	pr.mass *= k * k * k
	if not pr.freeze: pr.global_position.y += pr.size.y * (k - 1.0) * 0.5
	pr.sleeping = false

static func is_scaled(pr: Prop) -> bool: return pr.has_meta("mx_scale")
