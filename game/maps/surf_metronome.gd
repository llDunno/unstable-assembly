extends SurfBase
class_name SurfMetronome
## Team V6 (Kinetic Courses). Metronome: two stages of single walls with trapdoors. A section of the wall hangs on a hinge along its low
## edge and swings open and shut on a beat; run along the wall, keep your line and be over the door while it is shut. Each stage has
## a different tempo, and the second runs a shuttle across the last wall for the finish. `PH` as in Clockwork.
func title() -> String: return "Metronome"
func description() -> String: return "Slipstream, expert. Trapdoors in the walls swing open on a beat. Cross each one while it is shut."
func level() -> String: return "expert"
func accent() -> Color: return Color(0.95, 0.5, 0.35)

const PH := [51, 51, 12, 13, 29]

func make_course() -> SCourse:
	var c := SCourse.new(); c.name = "Metronome"; c.vmax = 56.0
	c.stages.append(stage_from(Vector3(30, 70, 118), 0, func(b: SBuild) -> void:
		b.roll = 58.0; b.width = 8.0
		arc(b, 14, 0, 14)
		b.roll = 58.0; b.width = 7.0
		SurfSpiral.wall_line(b, 15, 0, 14, "R")
		b.mark()
		_door(b, 6.0, "R", 70.0, 240, 70, PH[0])
		SurfSpiral.wall_line(b, 14, 0, 14, "R")
		_door(b, 6.0, "R", 70.0, 300, 80, PH[1])
		SurfSpiral.wall_line(b, 12, 0, 14, "R")
		b.roll = 60.0; b.width = 9.0
		arc(b, 16, 0, 14)))
	c.stages.append(stage_from(Vector3(98, 70, 118), 0, func(b: SBuild) -> void:
		b.roll = 58.0; b.width = 8.0
		arc(b, 14, 0, 14)
		b.roll = 58.0; b.width = 7.0
		SurfSpiral.wall_line(b, 14, 0, 14, "L")
		b.mark()
		_door(b, 5.0, "L", 70.0, 200, 50, PH[2])
		SurfSpiral.wall_line(b, 12, 0, 14, "L")
		_door(b, 5.0, "L", 70.0, 260, 50, PH[3])
		SurfSpiral.wall_line(b, 12, 0, 14, "L")
		b.mark()
		_door(b, 5.0, "L", 70.0, 320, 60, PH[4])
		SurfSpiral.wall_line(b, 10, 0, 14, "L")
		b.roll = 60.0; b.width = 9.0
		arc(b, 16, 0, 14)))
	return c

## A trapdoor in a wall: `length` metres that swing `deg` degrees about their low edge, one cycle in `per` ticks.
static func _door(b: SBuild, length: float, kind: String, deg: float, per: int, hold: int, ph: int) -> void:
	b.moving({"k": SMotion.SWING, "amp": deg, "per": per, "hold": hold, "ph": ph})
	b.run(length, 0.0, kind)
	b.still()
