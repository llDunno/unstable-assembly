extends Node
## Prints the skin-texture coordinates of the eye sockets (for undead_textures.py): ./gd run -- --no-ui --no-save --test=res://../tools/characters/undead_uv.gd
func _ready() -> void:
	for sex in ["m", "f"]:
		var d := HumanChar._body(sex)
		var eg: Dictionary = d.eyes[0]
		var ev: PackedVector3Array = eg.v
		var cl := Vector3.ZERO; var cr := Vector3.ZERO; var nl := 0; var nr := 0
		for p in ev:
			if p.x > 0: cl += p; nl += 1
			else: cr += p; nr += 1
		cl /= nl; cr /= nr
		var head: Dictionary = (d.lods[0] as Dictionary)["reg_head"]
		var hv: PackedVector3Array = head.v; var huv: PackedVector2Array = head.uv; var hn: PackedVector3Array = head.n
		print(sex, " eyes at ", cl, cr)
		for pair in [["eye_l", cl], ["eye_r", cr], ["mouth", (cl + cr) * 0.5 + Vector3(0, -0.075, 0.03)], ["nose", (cl + cr) * 0.5 + Vector3(0, -0.035, 0.05)]]:
			var c: Vector3 = pair[1]
			var acc := Vector2.ZERO; var wsum := 0.0; var mn := Vector2(9, 9); var mx := Vector2(-9, -9)
			for i in hv.size():
				var dd := Vector3(hv[i].x - c.x, hv[i].y - c.y, 0).length()
				if dd < 0.02 and hv[i].z > c.z - 0.02:
					acc += huv[i]; wsum += 1.0; mn = mn.min(huv[i]); mx = mx.max(huv[i])
			print("  ", pair[0], " uv ", acc / maxf(wsum, 1.0), " n ", wsum, " extent ", mx - mn)
		# up-axis of the face in uv: sample a vertex 2 cm lower
		var ce := cl
		var up := Vector2.ZERO; var dn := Vector2.ZERO; var nu := 0; var nd := 0
		for i in hv.size():
			var dx := absf(hv[i].x - ce.x)
			if dx < 0.012 and hv[i].z > ce.z - 0.02:
				if hv[i].y > ce.y + 0.015 and hv[i].y < ce.y + 0.03: up += huv[i]; nu += 1
				if hv[i].y < ce.y - 0.015 and hv[i].y > ce.y - 0.03: dn += huv[i]; nd += 1
		print("  above-eye uv ", up / maxf(nu, 1), " below-eye uv ", dn / maxf(nd, 1))
	get_tree().quit()
