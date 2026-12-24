class_name SurfBase
extends MapDef
## OWNER S. Base of the Slipstream maps: a course of floating stages. There are no blocks; the ramps, pads and gates are
## built by SCourseView from course(). Subclasses fill in make_course().
static var _cache := {}

func title() -> String: return "Surf"
func modes() -> Array: return ["slipstream"]
func level() -> String: return "beginner"
func accent() -> Color: return Color(0.3, 0.8, 1.0)
func make_course() -> SCourse: return null

func course() -> SCourse:
	var key: String = get_script().resource_path
	if not _cache.has(key):
		var c := make_course()
		c.accent = accent()
		_cache[key] = c
	return _cache[key]

func build_decor(parent: Node3D) -> void:
	SCourseView.build(parent, course())
	MapDress.place(parent, background(), 400.0)

## Far rock islands round the course (maps/map_dress.gd): the course floats in clouds with nothing to measure the height against. A ring well outside
## the stages (0..128), at different depths, in the grey-blue of the haze; visual only, far from every chute and from the kill floor.
func background() -> Array:
	var out := []
	var rng := MapUtil.rng(5150 + get_script().resource_path.hash() % 1000)
	for k in 16:
		var a := TAU * float(k) / 16.0 + rng.randf() * 0.3
		var r := rng.randf_range(112.0, 180.0)
		var yy := rng.randf_range(-34.0, 8.0)
		var sc := rng.randf_range(14.0, 30.0)
		var tint := Color(rng.randf_range(0.62, 0.78), rng.randf_range(0.7, 0.84), rng.randf_range(0.82, 0.95))
		out.append(["rock_" + "abc"[k % 3], Vector3(64.0 + cos(a) * r, yy, 64.0 + sin(a) * r), rng.randf() * TAU, Vector3(sc, sc * rng.randf_range(0.8, 1.6), sc), {"tint": tint}])
		if k % 3 == 0: out.append(["shrub_a", Vector3(64.0 + cos(a) * r, yy + 2.2 * sc * 0.9, 64.0 + sin(a) * r), 0.0, sc * 0.6, {"tint": Color(0.7, 0.85, 0.7)}])
	return out
func spawns(_team: int) -> Array: return [course().start_xf(0)]
func surface_y(_x: float, _z: float) -> float: return -30.0

func sky() -> Dictionary:
	return LightLook.of("clear_day", {"sun_deg": Vector3(-52, 40, 0), "cloud": 0.35, "fog_begin": 80.0, "fog_end": 900.0, "style": "clouds", "cloud_y": -2.0})

# --- helpers for map authors ----------------------------------------------------------------------
## One stage. `origin` is the middle of the start pad's top; `heading` degrees (0 = -z, positive turns left). `legs` builds the
## chute with the turtle; the gate sits in its last metres. The kill floor lies below the finish.
static func stage(origin: Vector3, heading: float, legs: Callable, pad := Vector2(10, 10), lead := 7.0, drop := 2.0, first_descent := 8.0) -> Dictionary:
	var b := SBuild.new()
	var hb := Basis(Vector3.UP, deg_to_rad(heading))
	var fwd := hb * Vector3(0, 0, -1)
	b.slab(origin, pad.x, pad.y, 1.5, deg_to_rad(heading))
	b.at(origin + fwd * lead - Vector3(0, drop, 0), heading, first_descent)
	legs.call(b)
	var pieces := b.done()
	var end := b.p
	var gate_fwd := b.heading_vec()
	var gate_pos := end - gate_fwd * 2.2 + Vector3(0, 3.6, 0)
	var s := SCourse.new_stage(origin, deg_to_rad(heading), gate_pos, Vector3(10, 11, 3.0), maxf(end.y - 16.0, -17.0), b.yaw)
	s.start.sz = pad
	s.pieces = pieces
	s.path = b.trail
	s.pside = b.sides
	for m in b.marks: s.cps.append(m)
	return s

## `length` metres of chute, turning `turn` degrees in total, in pieces of about 3 m.
static func arc(b: SBuild, length: float, turn: float, descent := NAN, roll := NAN, width := NAN) -> void:
	var n := maxi(1, roundi(length / 3.0))
	for i in n: b.chute(length / n, turn / n, roll, width, descent if i == 0 else NAN)

## The same, but placed by where the chute starts (the pad is put behind it).
static func stage_from(p0: Vector3, heading: float, legs: Callable, pad := Vector2(10, 10), lead := 7.0, drop := 2.0, first_descent := 8.0) -> Dictionary:
	var fwd := Basis(Vector3.UP, deg_to_rad(heading)) * Vector3(0, 0, -1)
	return stage(p0 - fwd * lead + Vector3(0, drop, 0), heading, legs, pad, lead, drop, first_descent)

## Chute start so that a turn of `dir` (+1 left, -1 right) of radius `r` circles `centre`.
static func circle_start(centre: Vector3, r: float, heading: float, dir: int) -> Vector3:
	var left := Basis(Vector3.UP, deg_to_rad(heading)) * Vector3(-1, 0, 0)
	return centre - left * float(dir) * r

## An arc of radius `r`, `deg` degrees (positive turns left).
static func bend(b: SBuild, r: float, deg: float, descent := NAN, roll := NAN, width := NAN) -> void:
	arc(b, r * deg_to_rad(absf(deg)), deg, descent, roll, width)
