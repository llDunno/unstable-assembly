class_name HoldCtrl
extends RefCounted
## OWNER B. The physgun / gravity gun spring, shared by the server (which drives the real bodies) and the holder's
## client (which predicts the held prop without the network delay). A critically damped spring on the grab point,
## written as a cascade so it brakes in time: a speed that closes the error, limited by the braking curve of the
## acceleration limit, then an acceleration towards that speed. Heavier props (or welded groups) get a lower
## stiffness, a lower acceleration limit and a lower top speed, so they feel weighty and cannot tear a joint.
const F_MAX := 25000.0     ## N the gun can apply; acceleration limit = F_MAX / mass
const A_CAP := 90.0        ## m/s2, light props
const A_MIN := 6.0         ## m/s2, very heavy groups
const V_CAP := 26.0        ## m/s, light props
const THROW_CAP := 22.0    ## m/s kept when the prop is let go
const TARGET_OMEGA := 50.0 ## rad/s, smoothing of the aim target (removes the 30 Hz staircase)
const DIST_OMEGA := 14.0   ## rad/s, wheel distance
const PULL_OMEGA := 6.0    ## rad/s, gravity gun pull-in
const MAX_STEP := 1.0 / 90.0

var mass := 10.0          ## effective mass: the whole welded group
var soft := false         ## gravity gun: slower distance changes
var tp := Vector3.ZERO    ## smoothed target
var tv := Vector3.ZERO    ## its velocity
var dist := 5.0           ## smoothed distance
var dist_v := 0.0
var _inited := false

static func omega(m: float) -> float: return clampf(26.0 / pow(1.0 + m / 40.0, 0.25), 8.0, 26.0)
static func accel_limit(m: float) -> float: return clampf(F_MAX / maxf(m, 0.1), A_MIN, A_CAP)
static func speed_limit(m: float) -> float: return V_CAP / sqrt(1.0 + m / 600.0)

## Unconditionally stable critically damped smoothing. Returns [new value, new velocity].
static func damp(cur: Vector3, vel: Vector3, goal: Vector3, wn: float, dt: float) -> Array:
	var x := wn * dt
	var ex := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change := cur - goal
	var temp := (vel + change * wn) * dt
	return [goal + (change + temp) * ex, (vel - temp * wn) * ex]

static func damp_f(cur: float, vel: float, goal: float, wn: float, dt: float) -> Array:
	var r := damp(Vector3(cur, 0, 0), Vector3(vel, 0, 0), Vector3(goal, 0, 0), wn, dt)
	return [r[0].x, r[1].x]

## Acceleration of the grab point x (velocity v) towards the target (position t, velocity tv_) over a step dt.
## The velocity relaxes exponentially towards the wanted one, so the step is stable at any dt.
static func accel(x: Vector3, v: Vector3, t: Vector3, tv_: Vector3, m: float, dt: float) -> Vector3:
	var w := omega(m); var a_lim := accel_limit(m); var v_lim := speed_limit(m)
	var e := t - x
	var d := e.length()
	var vd := e * (w * 0.5)
	var cap := minf(v_lim, sqrt(2.0 * a_lim * 0.7 * d))
	if vd.length() > cap: vd = vd.normalized() * cap
	var want := tv_.limit_length(v_lim * 1.5) + vd
	var dv := (want - v) * (1.0 - exp(-2.0 * w * dt))
	return dv.limit_length(a_lim * dt) / maxf(dt, 0.0001)

## Starts holding: the target begins at the grab point, so nothing pops.
func begin(grab_pos: Vector3, dist0: float) -> void:
	_inited = true; tp = grab_pos; tv = Vector3.ZERO; dist = dist0; dist_v = 0.0

## Feeds the aim (eye, extrapolated view direction, wanted distance); keeps dist, tp and tv smooth.
## offset: extra world offset of the target (gravity gun bob).
func feed(eye: Vector3, dir: Vector3, dist_goal: float, dt: float, offset := Vector3.ZERO) -> void:
	if not _inited:
		_inited = true; dist = dist_goal; dist_v = 0.0; tp = eye + dir * dist + offset; tv = Vector3.ZERO; return
	var d := damp_f(dist, dist_v, dist_goal, PULL_OMEGA if soft else DIST_OMEGA, dt)
	dist = d[0]; dist_v = d[1]
	var r := damp(tp, tv, eye + dir * dist + offset, TARGET_OMEGA, dt)
	tp = r[0]; tv = r[1]

## The aim ray is blocked by blocks and decor; stop the target in front of them so the prop is not pushed into walls.
static func clip(world: World, eye: Vector3, target: Vector3, radius: float) -> Vector3:
	var d := target - eye
	var len := d.length()
	if len < 0.01: return target
	var off := minf(radius, 1.2) * 0.9 + 0.05
	var h := world.aim(eye, d / len, len + off, Layers.WORLD)
	if h.is_empty(): return target
	return (h.pos as Vector3) + (h.normal as Vector3) * off

## Total mass of the welded group that moves with the prop, capped so one hold stays cheap. members: Array of Prop.
static func group_mass(members: Array) -> float:
	var m := 0.0
	for p: Prop in members: m += p.mass
	return m
