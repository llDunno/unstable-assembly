extends SurfBase
class_name SurfClockwork
## Team V6 (Kinetic Courses). Clockwork: three stages of wide chutes whose bridges move. Every gap is closed by a piece of the chute that
## shuttles sideways or rises and sinks on a timer; the run clock starts when you leave the pad, so the rhythm is the same on every
## attempt and you learn it. Stage 1 has two shuttles, stage 2 one rising bridge, stage 3 all of them with different beats.
## `PH` is the phase of each moving piece in ticks, found with tests/v6_kin_tune.gd so that the reference bot crosses in the middle of
## the time a bridge is in place; a player can arrive a second early or late and still cross.
func title() -> String: return "Clockwork"
func description() -> String: return "Slipstream, intermediate. Bridges that slide and rise on a beat: learn the rhythm, hit each one as it swings in."
func level() -> String: return "intermediate"
func accent() -> Color: return Color(1.0, 0.72, 0.28)

const PH := [124, 98, 143, 46, 54, 61]

func make_course() -> SCourse:
	var c := SCourse.new(); c.name = "Clockwork"; c.vmax = 50.0
	c.stages.append(stage_from(Vector3(30, 56, 118), 0, func(b: SBuild) -> void:
		b.roll = 58.0; b.width = 8.0
		arc(b, 10, 0, 11)
		arc(b, 14, -24, 11)
		b.mark()
		_bridge(b, SMotion.SLIDE, 10.0, 6.0, 300, 80, PH[0])
		arc(b, 16, 0, 12)
		b.mark()
		_bridge(b, SMotion.SLIDE, -10.0, 6.0, 360, 70, PH[1])
		arc(b, 20, 0, 13)))
	c.stages.append(stage_from(Vector3(98, 56, 118), 0, func(b: SBuild) -> void:
		b.roll = 58.0; b.width = 8.0
		arc(b, 14, 0, 11)
		arc(b, 14, 0, 12)
		b.mark()
		_bridge(b, SMotion.LIFT, -4.0, 6.0, 330, 90, PH[2])
		arc(b, 14, 0, 12)
		arc(b, 18, 0, 13)))
	c.stages.append(stage_from(Vector3(64, 92, 118), 0, func(b: SBuild) -> void:
		b.roll = 58.0; b.width = 8.0
		arc(b, 12, 0, 12)
		arc(b, 15, 30, 12)
		b.mark()
		_bridge(b, SMotion.SLIDE, 10.0, 5.0, 240, 50, PH[3])
		arc(b, 10, 0, 12)
		_bridge(b, SMotion.LIFT, -4.0, 5.0, 300, 60, PH[4])
		arc(b, 12, 0, 13)
		b.mark()
		_bridge(b, SMotion.SLIDE, -10.0, 5.0, 360, 60, PH[5])
		arc(b, 20, 0, 13)))
	return c

## A piece of the chute `length` long that moves: `amp` metres (sideways for a slide, up for a lift; negative = right or down),
## one cycle in `per` ticks, resting `hold` ticks at each end, `ph` ticks into the cycle when the run starts.
static func _bridge(b: SBuild, kind: String, amp: float, length: float, per: int, hold: int, ph: int) -> void:
	b.moving({"k": kind, "amp": amp, "per": per, "hold": hold, "ph": ph})
	b.run(length)
	b.still()
