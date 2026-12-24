extends Node
## Measures the ground speed each locomotion clip was made for (the speed of the planted foot, so a character moving at that speed does not slide).
## Prints a table; the values are copied into HumanMotion.CLIP_SPEED. Run: ./gd run -- --no-ui --no-save --test=res://../tools/characters/measure_stride.gd
const CLIPS := ["Walk_Loop", "Jog_Fwd_Loop", "Sprint_Loop", "Crouch_Fwd_Loop", "Walk_Formal_Loop", "Swim_Fwd_Loop", "Zombie_Walk_Fwd_Loop", "Walk_Carry_Loop", "Slide_Loop"]

func _ready() -> void:
	for sex in ["m", "f"]:
		var d := HumanChar._body(sex)
		for clip: String in CLIPS:
			if not HumanChar.library(sex).has_animation(clip): continue
			var a := HumanChar.library(sex).get_animation(clip)
			var n := int(round(a.length * 60.0))
			var xs := {"ball_l": [], "ball_r": []}
			for k in n + 1:
				var t := minf(k / 60.0, a.length)
				var pose: Array = d.rest.duplicate()
				for tr in a.get_track_count():
					var bi := int(d.index.get(String(a.track_get_path(tr)).get_slice(":", 1), -1))
					if bi < 0: continue
					var cur := pose[bi] as Transform3D
					if a.track_get_type(tr) == Animation.TYPE_ROTATION_3D: pose[bi] = Transform3D(Basis(a.rotation_track_interpolate(tr, t)), cur.origin)
					elif a.track_get_type(tr) == Animation.TYPE_POSITION_3D: pose[bi] = Transform3D(cur.basis, a.position_track_interpolate(tr, t))
				var g := HumanChar._globals(d, pose)
				for f: String in xs: xs[f].append((g[d.index[f]] as Transform3D).origin)
			# per frame the lower of the two balls is the planted one; its backward speed in the body frame is the ground speed the clip was made for
			var floor_y := 1e9
			for f: String in xs: for p: Vector3 in xs[f]: floor_y = minf(floor_y, p.y)
			var vs := []
			for k in n:
				var pl: Array = xs["ball_l"]; var pr: Array = xs["ball_r"]
				var f2: Array = pl if (pl[k] as Vector3).y < (pr[k] as Vector3).y else pr
				if (f2[k] as Vector3).y < floor_y + 0.04 and (f2[k + 1] as Vector3).y < floor_y + 0.06:
					vs.append(-((f2[k + 1] as Vector3).z - (f2[k] as Vector3).z) * 60.0)
			vs.sort()
			var q := func(r: float) -> float: return vs[clampi(int(vs.size() * r), 0, vs.size() - 1)] if vs.size() > 0 else 0.0
			print("[stride] %s %-22s length %.3f s  planted-foot speed median %.2f (quartiles %.2f %.2f, %d samples)" % [sex, clip, a.length, q.call(0.5), q.call(0.25), q.call(0.75), vs.size()])
		print("[stride] (sign: foot moves backwards relative to the body when walking forward, +z is the body's forward)")
	get_tree().quit()
