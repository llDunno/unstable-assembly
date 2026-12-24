extends SurfBase
class_name SurfSpiral
## OWNER S. Twin Spiral: six stages of banked spirals. A single wall holds you only while you press into it; every stage
## swaps between a left and a right spiral across a gap.
func title() -> String: return "Twin Spiral"
func description() -> String: return "Slipstream, intermediate. Banked spirals, 3 to 6 m gaps, a transfer between spirals."
func level() -> String: return "intermediate"
func accent() -> Color: return Color(0.95, 0.45, 0.85)
func make_course() -> SCourse:
	var c := SCourse.new(); c.name = "Twin Spiral"; c.vmax = 52.0
	# [centre x, centre z, first turn (+1 left), radius, gap, width]
	var defs := [[19, 36, 1, 11.5, 3.0, 7.0], [109, 36, -1, 11.5, 4.0, 7.0], [19, 76, 1, 11.5, 4.0, 6.5],
		[109, 76, -1, 11.5, 5.0, 6.5], [19, 116, 1, 11.5, 5.0, 6.0], [109, 116, -1, 11.5, 6.0, 6.0]]
	for d in defs:
		var dir: int = d[2]; var r: float = d[3]; var gap: float = d[4]; var w: float = d[5]
		var start := circle_start(Vector3(d[0], 44, d[1]), r, 0, dir)
		c.stages.append(stage_from(start, 0, func(b: SBuild) -> void:
			var first := "R" if dir > 0 else "L"
			var second := "L" if dir > 0 else "R"
			b.roll = 62.0; b.width = w
			arc(b, 8, 0, 9)
			b.kind = first; wall(b, r, 360.0 * dir, 9.0, first)
			b.advance(gap); b.shift(w * 0.12 * dir)
			wall(b, r, -360.0 * dir, 9.0, second)
			b.advance(gap); b.shift(w * 0.12 * dir); b.lower(3.6)
			b.kind = "V"; b.roll = 60.0; b.width = 9.0
			arc(b, 18, 0, 10)))
	return c

## A one sided wall: `kind` R = high edge on the right of the path.
static func wall(b: SBuild, r: float, deg: float, descent: float, kind: String) -> void:
	var n := maxi(1, roundi(r * deg_to_rad(absf(deg)) / 3.0))
	for i in n: b.run(r * deg_to_rad(absf(deg)) / n, deg / n, kind, NAN, NAN, descent if i == 0 else NAN)

## A straight one sided wall of `length`, bending `turn` degrees over it.
static func wall_line(b: SBuild, length: float, turn: float, descent: float, kind: String) -> void:
	var n := maxi(1, roundi(length / 3.0))
	for i in n: b.run(length / n, turn / n, kind, NAN, NAN, descent if i == 0 else NAN)
