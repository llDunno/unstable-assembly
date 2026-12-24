extends SurfBase
## OWNER S. Overpass: five long runs of narrow walls with gaps between them. Each wall tilts one way, so you press into it, look
## along it and let go in the air; the next wall is further down and to the other side.
func title() -> String: return "Overpass"
func description() -> String: return "Slipstream, expert. 3 m ramps, 6 to 10 m gaps, a drop-in start."
func level() -> String: return "expert"
func accent() -> Color: return Color(1.0, 0.62, 0.25)
func make_course() -> SCourse:
	var c := SCourse.new(); c.name = "Overpass"; c.vmax = 60.0
	# per stage: wall width, gap lengths, [wall length, turn degrees, side] for each wall
	var defs := [
		[3.4, 6.0, [[20, 0, "R"], [18, 8, "L"], [18, -8, "R"], [14, 0, "L"]]],
		[3.2, 7.0, [[20, 6, "L"], [16, -10, "R"], [16, 10, "L"], [14, -6, "R"]]],
		[3.0, 8.0, [[18, 0, "R"], [16, 0, "R"], [16, -12, "L"], [14, 12, "L"]]],
		[3.0, 9.0, [[16, 10, "L"], [16, -10, "R"], [14, 10, "L"], [14, -10, "R"]]],
		[2.9, 9.5, [[16, 0, "R"], [14, 0, "L"], [14, 0, "R"], [14, 0, "L"]]]]
	for i in defs.size():
		var d: Array = defs[i]
		var w: float = d[0]; var gap: float = d[1]; var walls: Array = d[2]
		var lane_x := 16.0 + i * 24.0
		var s := stage_from(Vector3(lane_x, 55, 120), 0, func(b: SBuild) -> void:
			b.roll = 58.0; b.width = 8.0
			arc(b, 9, 0, 14)
			b.width = w
			for k in walls.size():
				var wl: Array = walls[k]
				if k == 1 or k > 2:
					b.advance(gap)
					var a := w * cos(deg_to_rad(58.0)) * 0.5
					b.lower(0.3 * gap + 0.2)
					b.shift(a * ((1.0 if walls[k - 1][2] == "R" else -1.0) - (1.0 if wl[2] == "R" else -1.0)))
				SurfSpiral.wall_line(b, float(wl[0]), float(wl[1]), 17.0, wl[2])
				if k == 1:    # a short catching chute half way, with a checkpoint
					b.advance(gap * 0.7); b.lower(0.3 * gap * 0.7 + 1.6)
					b.kind = "V"; b.roll = 58.0; b.width = 8.0
					arc(b, 4, 0, 14); b.mark(); arc(b, 8, 0, 14)
					b.width = w
			b.advance(gap * 0.8); b.lower(3.2)
			b.kind = "V"; b.roll = 60.0; b.width = 9.0
			arc(b, 16, 0, 16), Vector2(10, 10), 9.0, 5.0, 14.0)
		s.bot_target = w * cos(deg_to_rad(58.0)) * 0.5
		c.stages.append(s)
	return c
