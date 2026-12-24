class_name SMotion
extends RefCounted
## Team V6 (Kinetic Courses). How a piece of a Slipstream course moves. A piece may carry "mv": {k, amp, per, hold, ph, ax, piv}.
## The motion is a pure function of an integer clock (ticks of the 60 Hz run simulation, see SSim.kinetic_clock): it uses no frame
## time, no random numbers and only the four basic operations (rotations are taken from a table of at most STEPS poses whose
## corners are snapped to 1/4096 m), so the client's live run, a ghost and the server's re-simulation of a record see the same
## course at the same tick.
##   slide  the piece moves `amp` metres along `ax` and back (a shuttle)
##   lift   the same, always straight up (a rising bridge)
##   swing  the piece turns `amp` degrees about the line through `piv` along `ax` and back (a trapdoor or drawbridge)
## One cycle is `per` ticks (even): out, back, with `hold` ticks of rest at each end; `ph` shifts it in time. Position 0 is the piece as
## it is stored, so the course looks as it was drawn whenever the clock stands at 0 (on the start pad).
const SLIDE := "slide"
const LIFT := "lift"
const SWING := "swing"
const KINDS := [SLIDE, LIFT, SWING]
const PER := Vector2i(60, 1200)
const AMP_MOVE := Vector2(0.5, 16.0)
const AMP_SWING := Vector2(5.0, 85.0)
const STEPS := 120            ## poses of a swing in one cycle
const MAX_MOVERS := 16        ## moving pieces in one stage
const MAX_SWING_SECTIONS := 3 ## a swinging strip has at most this many cross sections
const SNAP := 1.0 / 4096.0

## Safe description of the motion of a piece, or {} when it is none. Untrusted data allowed. A swing needs a pivot and an axis; a
## strip may only swing when it is short (a table of poses is built for it).
static func clean(v: Variant, piece_type := "r", sections := 2) -> Dictionary:
	if not v is Dictionary: return {}
	var k := str(v.get("k", ""))
	if k not in KINDS or (k == SWING and piece_type == "s" and sections > MAX_SWING_SECTIONS): return {}
	var per := clampi(int(_num(v.get("per"), 240.0)), PER.x, PER.y) & ~1
	var out := {"k": k, "per": per, "hold": clampi(int(_num(v.get("hold"), 0.0)), 0, per / 4), "ph": posmod(int(_num(v.get("ph"), 0.0)), per)}
	var ax: Variant = _vec(v.get("ax"))
	if k == SWING:
		var piv: Variant = _vec(v.get("piv"))
		if ax == null or piv == null or (ax as Vector3).length() < 0.5: return {}
		out["amp"] = clampf(_num(v.get("amp"), 40.0), AMP_SWING.x, AMP_SWING.y)
		out["ax"] = (ax as Vector3).normalized(); out["piv"] = piv
		return out
	var amp := _num(v.get("amp"), 4.0)
	out["amp"] = clampf(absf(amp), AMP_MOVE.x, AMP_MOVE.y) * (-1.0 if amp < 0.0 else 1.0)
	if k == LIFT: out["ax"] = Vector3.UP
	else:
		if ax == null or (ax as Vector3).length() < 0.5: return {}
		out["ax"] = (ax as Vector3).normalized()
	return out

static func _num(v: Variant, def: float) -> float:
	return float(v) if (v is float or v is int) and is_finite(float(v)) else def

static func _vec(v: Variant) -> Variant:
	return (v as Vector3).clamp(Vector3.ONE * -400.0, Vector3.ONE * 400.0) if v is Vector3 and (v as Vector3).is_finite() else null

## 0 at one end of the motion, 1 at the other, for the tick `t` (already within 0..per-1).
static func progress_at(mv: Dictionary, t: int) -> float:
	var per: int = mv.per
	var half := per / 2
	var hold: int = mv.hold
	var move := half - hold
	var second := t >= half
	if second: t -= half
	var u := 0.0
	if t < hold: u = 0.0
	elif t < hold + move: u = float(t - hold) / float(move)
	else: u = 1.0
	if second: u = 1.0 - u
	return u * u * (3.0 - 2.0 * u)

static func progress(mv: Dictionary, clock: int) -> float:
	return progress_at(mv, (maxi(clock, 0) + int(mv.ph)) % int(mv.per))

## Translation of a slide or lift at `clock`.
static func offset(mv: Dictionary, clock: int) -> Vector3:
	return (mv.ax as Vector3) * (float(mv.amp) * progress(mv, clock))

## Index of the pose of a swing at `clock` (0 .. STEPS-1), and the angle (degrees) that pose stands for.
static func pose_index(mv: Dictionary, clock: int) -> int:
	return ((maxi(clock, 0) + int(mv.ph)) % int(mv.per)) * STEPS / int(mv.per)

static func pose_angle(mv: Dictionary, idx: int) -> float:
	return float(mv.amp) * progress_at(mv, idx * int(mv.per) / STEPS)

## The transform that takes the piece as stored to its place at `clock`.
static func transform_at(mv: Dictionary, clock: int) -> Transform3D:
	if mv.k == SWING: return swing_transform(mv, pose_index(mv, clock))
	return Transform3D(Basis(), offset(mv, clock))

static func swing_transform(mv: Dictionary, idx: int) -> Transform3D:
	var r := Basis(mv.ax, deg_to_rad(pose_angle(mv, idx)))
	var piv: Vector3 = mv.piv
	return Transform3D(r, piv - r * piv)

## Peak speed in m/s of the fastest point of a piece that sits `radius` metres from the pivot (the slope of the ease is at most 1.5).
static func peak_speed(mv: Dictionary, radius := 8.0) -> float:
	var move := float(int(mv.per) / 2 - int(mv.hold)) / 60.0
	var reach: float = absf(float(mv.amp)) if mv.k != SWING else deg_to_rad(float(mv.amp)) * radius
	return reach * 1.5 / maxf(move, 0.0166)

## How far the motion carries the piece (metres): for the bounds of a stage.
static func reach(mv: Dictionary, radius := 12.0) -> float:
	return absf(float(mv.amp)) if mv.k != SWING else deg_to_rad(float(mv.amp)) * radius * 1.2
