extends SurfBase
## OWNER S. First Light: four wide chutes, no gaps. Start on the pad, step off, and let the curve carry you.
func title() -> String: return "First Light"
func description() -> String: return "Slipstream, beginner. Four wide chutes with gentle curves. No gaps."
func level() -> String: return "beginner"
func accent() -> Color: return Color(0.30, 0.82, 1.0)

func make_course() -> SCourse:
	var c := SCourse.new(); c.name = "First Light"; c.vmax = 45.0
	var set := func(b: SBuild) -> void: b.roll = 60.0; b.width = 8.0
	c.stages.append(stage_from(circle_start(Vector3(34, 44, 43), 26, 0, 1), 0, func(b: SBuild) -> void:
		set.call(b); arc(b, 8, 0, 10); bend(b, 26, 240, 13); arc(b, 10, 0, 13)))
	c.stages.append(stage_from(circle_start(Vector3(94, 44, 43), 22, 0, -1), 0, func(b: SBuild) -> void:
		set.call(b); arc(b, 10, 0, 11); bend(b, 22, -270, 12); arc(b, 14, 0, 13)))
	c.stages.append(stage_from(circle_start(Vector3(34, 44, 96), 17, 0, 1), 0, func(b: SBuild) -> void:
		set.call(b); arc(b, 8, 0, 10); bend(b, 17, 270, 10); arc(b, 14, 0, 12)))
	c.stages.append(stage_from(Vector3(94, 44, 114), 0, func(b: SBuild) -> void:
		set.call(b); arc(b, 14, 0, 12); arc(b, 20, 25, 22); arc(b, 20, -25, 24)))
	return c
