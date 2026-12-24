class_name CamPath
extends RefCounted
## Film rig: a camera move as a function of shot time. Build one with the fluent calls below, ask it for the pose with eval(t).
## Position, look-at target, lens and roll are separate tracks, so "dolly right while looking at the car" is two short calls.
##   var p := rig.path()                                  # spans the whole shot including the 0.5 s handles
##   p.spline([a, b, c, d]).look_at(Callable(self, "car_pos")).lens(55, 62).easing(CamPath.SMOOTH)
## Shot time t = 0 is the first frame of the cut, t = seconds the last; the handles are t < 0 and t > seconds. A move is
## stretched over [t0, t1] (the whole shot including handles unless told otherwise) and goes on in a straight line past its ends,
## so a cut that is slid on the beat still has motion in it.
enum { LINEAR, IN, OUT, SMOOTH, SMOOTHER }

var t0 := 0.0
var t1 := 1.0
var ease_kind := LINEAR
var _pos: Callable = func(_u: float, _t: float) -> Vector3: return Vector3.ZERO
var _look: Callable = func(_u: float, _t: float) -> Vector3: return Vector3.FORWARD
var _fov: Callable = func(_u: float, _t: float) -> float: return 60.0
var _roll: Callable = func(_u: float, _t: float) -> float: return 0.0
var _yaw_extra: Callable = func(_t: float) -> float: return 0.0     ## degrees added after the look-at (whip pans)
var _pitch_extra: Callable = func(_t: float) -> float: return 0.0
var _lag := 0.0
var _last := {}

static func make(from_t: float, to_t: float) -> CamPath:
	var p := CamPath.new(); p.t0 = from_t; p.t1 = to_t; return p

# --- easing ------------------------------------------------------------------------------------
static func shape(u: float, kind: int) -> float:
	var x := clampf(u, 0.0, 1.0)
	match kind:
		IN: return x * x
		OUT: return 1.0 - (1.0 - x) * (1.0 - x)
		SMOOTH: return x * x * (3.0 - 2.0 * x)
		SMOOTHER: return x * x * x * (x * (x * 6.0 - 15.0) + 10.0)
	return x

## u (0..1 inside the move, linear outside) after easing. Outside the move the slope at the end is kept so motion carries on.
func _u(t: float) -> float:
	var raw := (t - t0) / maxf(t1 - t0, 0.0001)
	if raw >= 0.0 and raw <= 1.0: return shape(raw, ease_kind)
	var edge := 0.0 if raw < 0.0 else 1.0
	var h := 0.001
	var slope := (shape(edge + (h if edge == 0.0 else -h), ease_kind) - shape(edge, ease_kind)) / h * (1.0 if edge == 0.0 else -1.0)
	slope = maxf(slope, 0.0)
	return edge + (raw - edge) * slope

func easing(kind: int) -> CamPath: ease_kind = kind; return self
func span(from_t: float, to_t: float) -> CamPath: t0 = from_t; t1 = to_t; return self

# --- where the camera is ---------------------------------------------------------------------------
func at(p: Vector3) -> CamPath:
	_pos = func(_u: float, _t: float) -> Vector3: return p
	return self

func dolly(a: Vector3, b: Vector3) -> CamPath:
	_pos = func(u: float, _t: float) -> Vector3: return a.lerp(b, u)
	return self

## Catmull-Rom through the points, evenly spread in time.
func spline(pts: Array) -> CamPath:
	_pos = func(u: float, _t: float) -> Vector3: return CamPath.catmull(pts, u)
	return self

## Round `centre` at `radius`, from compass angle a to b (degrees, 0 = looking from +z towards -z, 90 = from +x), height h above the centre.
func orbit(centre: Vector3, radius: float, h: float, deg_a: float, deg_b: float, radius_b := -1.0, h_b := NAN) -> CamPath:
	_pos = func(u: float, _t: float) -> Vector3:
		var a := deg_to_rad(lerpf(deg_a, deg_b, u))
		var r := lerpf(radius, radius if radius_b < 0.0 else radius_b, u)
		var hh := lerpf(h, h if is_nan(h_b) else h_b, u)
		return centre + Vector3(sin(a) * r, hh, cos(a) * r)
	return self

## Rides along with something that moves: `target` is a Callable returning its world position, `offset` stays fixed in the world.
## `lag` (seconds) lets the camera trail behind the target.
func follow(target: Callable, offset: Vector3, lag := 0.0) -> CamPath:
	_lag = lag
	_pos = func(_u: float, t: float) -> Vector3: return (target.call() as Vector3) + offset
	return self

## Fully free: f(u, t) -> Vector3.
func pos_fn(f: Callable) -> CamPath: _pos = f; return self

# --- where it looks ----------------------------------------------------------------------------
func look_at(target) -> CamPath:
	if target is Vector3:
		var v: Vector3 = target
		_look = func(_u: float, _t: float) -> Vector3: return v
	else:
		var c: Callable = target
		_look = func(_u: float, _t: float) -> Vector3: return c.call()
	return self

func look_path(a: Vector3, b: Vector3) -> CamPath:
	_look = func(u: float, _t: float) -> Vector3: return a.lerp(b, u)
	return self

func look_spline(pts: Array) -> CamPath:
	_look = func(u: float, _t: float) -> Vector3: return CamPath.catmull(pts, u)
	return self

## Looks in a fixed direction that is carried by the move (pos + dir).
func look_dir(dir: Vector3) -> CamPath:
	_look = func(u: float, t: float) -> Vector3: return (_pos.call(u, t) as Vector3) + dir
	return self

# --- lens, roll, whip -----------------------------------------------------------------------------
func lens(a: float, b := NAN) -> CamPath:
	var bb := a if is_nan(b) else b
	_fov = func(u: float, _t: float) -> float: return lerpf(a, bb, u)
	return self

func roll(deg_a: float, deg_b: float) -> CamPath:
	_roll = func(u: float, _t: float) -> float: return lerpf(deg_a, deg_b, u)
	return self

## A whip pan: from shot time ta to tb the view turns by `deg` more (positive turns left, negative right), fast at the end.
func whip(ta: float, tb: float, deg: float) -> CamPath:
	_yaw_extra = func(t: float) -> float: return deg * CamPath.shape((t - ta) / maxf(tb - ta, 0.0001), IN) if t < tb else deg
	return self

func tilt_extra(f: Callable) -> CamPath: _pitch_extra = f; return self

# --- evaluation --------------------------------------------------------------------------------------
## The pose at shot time t: {pos, look, fov, roll, xf}. The transform looks from pos at look with roll applied.
func eval(t: float) -> Dictionary:
	var u := _u(t)
	var pos: Vector3 = _pos.call(u, t)
	var look: Vector3 = _look.call(u, t)
	if look.distance_to(pos) < 0.01: look = pos + Vector3.FORWARD
	var xf := Transform3D(Basis.looking_at(look - pos, Vector3.UP), pos)
	var e := Vector3(deg_to_rad(_pitch_extra.call(t)), deg_to_rad(_yaw_extra.call(t)), deg_to_rad(float(_roll.call(u, t))))
	xf.basis = Basis(Vector3.UP, e.y) * xf.basis * Basis(Vector3.RIGHT, e.x)      # a whip turns about the world's up axis, so the horizon stays level
	xf.basis = xf.basis * Basis(Vector3(0, 0, 1), e.z)
	var out := {"pos": pos, "look": look, "fov": float(_fov.call(u, t)), "roll": e.z, "xf": xf}
	if _lag > 0.0 and not _last.is_empty():
		var dt: float = clampf(t - float(_last.t), 0.0, 0.2)
		var k := 1.0 - exp(-dt / _lag)
		out.pos = (_last.pos as Vector3).lerp(pos, k)
		out.xf = Transform3D(Basis.looking_at(look - out.pos, Vector3.UP), out.pos)
	_last = {"t": t, "pos": out.pos}
	return out

static func catmull(pts: Array, u: float) -> Vector3:
	var n := pts.size()
	if n == 1: return pts[0]
	var f := u * float(n - 1)
	var i := clampi(floori(f), 0, n - 2)
	var k := f - float(i)
	var p0: Vector3 = pts[maxi(i - 1, 0)]; var p1: Vector3 = pts[i]; var p2: Vector3 = pts[i + 1]; var p3: Vector3 = pts[mini(i + 2, n - 1)]
	var k2 := k * k; var k3 := k2 * k
	var out := 0.5 * ((2.0 * p1) + (-p0 + p2) * k + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * k2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * k3)
	if u < 0.0: out = pts[0] + (pts[1] - pts[0]) * (u * float(n - 1))     # straight on past the ends
	elif u > 1.0: out = pts[n - 1] + (pts[n - 1] - pts[n - 2]) * ((u - 1.0) * float(n - 1))
	return out
