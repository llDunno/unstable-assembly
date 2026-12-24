class_name SurfMove
extends RefCounted
## OWNER S. The surf movement model, used only while a mode (Slipstream, the Sandbox ramp lab) drives the local player
## through SurfDriver. One call to step() is one 60 Hz tick; it uses no frame time, no engine physics and no random
## numbers, so the same inputs give the same state on every machine and at any rendered frame rate.
## Ground: friction and acceleration. Air and steep ramps (contact normal y below GROUND_N): no friction, and air
## acceleration limited by AIR_CAP, so turning the view while holding a strafe key bends the velocity without losing it.
const DT := 1.0 / 60.0
const GRAVITY := 15.2
const AIR_ACCEL := 150.0
const AIR_CAP := 0.76
const WISH_SPEED := 6.5
const GROUND_N := 0.7
const GROUND_ACCEL := 10.0
const FRICTION := 5.2
const STOP_SPEED := 2.5
const JUMP_SPEED := 6.4
const QUANT := 1.0 / 1024.0
const MAX_BUMPS := 4
const RESET_DIST := 0.02
const OVERBOUNCE := 1.001          ## clipped velocity leaves the surface a hair, so the next trace does not re-hit it
const GROUND_PROBE := 0.06
const LEAVE_GROUND_VY := 2.5
const KEEP_MIN_SPEED := 10.0        ## shallow joints between ramps keep speed above this
const KEEP_MAX_ANGLE := 0.175       ## 10 degrees
const KEEP_MIN_ANGLE := 0.021       ## 1.2 degrees: smaller hits are gravity pressing into the surface

class State extends RefCounted:
	var pos := Vector3.ZERO          ## feet
	var vel := Vector3.ZERO
	var ground := false
	var normal := Vector3.UP         ## last contact normal
	var touching := false            ## in contact with something (ground or ramp) after the last move
	func copy() -> State:
		var s := State.new(); s.pos = pos; s.vel = vel; s.ground = ground; s.normal = normal; s.touching = touching; return s

## Wish direction from the strafe keys (forward -1..1 on y negative like Input.get_vector) and the yaw.
static func wish_dir(move_x: int, move_y: int, yaw: float) -> Vector3:
	if move_x == 0 and move_y == 0: return Vector3.ZERO
	var local := Vector3(move_x, 0.0, move_y).normalized()
	var s := sin(yaw); var c := cos(yaw)
	return Vector3(local.x * c + local.z * s, 0.0, -local.x * s + local.z * c)

## One tick. `traces` is any object with trace(from, to) -> [fraction, normal, allsolid].
static func step(st: State, move_x: int, move_y: int, yaw: float, jump: bool, course: Object, vmax: float) -> void:
	var wish := wish_dir(move_x, move_y, yaw)
	var wish_speed := WISH_SPEED if wish != Vector3.ZERO else 0.0
	_categorize(st, course)
	if st.ground and jump:
		st.vel.y = JUMP_SPEED; st.ground = false
	if st.ground:
		_friction(st)
		_accelerate(st, wish, wish_speed, GROUND_ACCEL, wish_speed)
	elif wish_speed > 0.0:
		_accelerate(st, wish, minf(wish_speed, AIR_CAP), AIR_ACCEL, wish_speed)
	st.vel.y -= GRAVITY * DT
	if st.touching:     # resting contact: press nothing into the surface under us
		var into := st.vel.dot(st.normal)
		if into < 0.0: st.vel -= st.normal * into * OVERBOUNCE
	_move(st, course)
	st.pos = course.settle(st.pos)
	var sp := st.vel.length()
	if sp > vmax: st.vel *= vmax / sp
	st.pos = st.pos.snapped(Vector3.ONE * QUANT)
	st.vel = st.vel.snapped(Vector3.ONE * QUANT)

static func _categorize(st: State, course: Object) -> void:
	st.ground = false; st.touching = false
	if st.vel.y > LEAVE_GROUND_VY: return
	var tr: Array = course.trace(st.pos, st.pos - Vector3(0.0, GROUND_PROBE, 0.0))
	if tr[0] < 1.0:
		st.touching = true; st.normal = tr[1]
		st.ground = (tr[1] as Vector3).y >= GROUND_N

static func _friction(st: State) -> void:
	var h := Vector3(st.vel.x, 0.0, st.vel.z)
	var sp := h.length()
	if sp < 0.01: st.vel.x = 0.0; st.vel.z = 0.0; return
	var drop := maxf(sp, STOP_SPEED) * FRICTION * DT
	var k := maxf(sp - drop, 0.0) / sp
	st.vel.x *= k; st.vel.z *= k

## Source style acceleration: add speed along `wish` until the velocity's component reaches `cap`.
static func _accelerate(st: State, wish: Vector3, cap: float, accel: float, wish_speed: float) -> void:
	if wish == Vector3.ZERO: return
	var add := cap - st.vel.dot(wish)
	if add <= 0.0: return
	st.vel += wish * minf(accel * wish_speed * DT, add)

static func _move(st: State, course: Object) -> void:
	var left := DT
	var original := st.vel
	var primal := st.vel
	var planes: Array[Vector3] = []
	for bump in MAX_BUMPS:
		if st.vel.length_squared() < 1e-10: break
		var end := st.pos + st.vel * left
		var tr: Array = course.trace(st.pos, end)
		if tr[2]: st.vel = Vector3.ZERO; break
		var frac: float = tr[0]
		if frac > 0.0:
			var step := st.vel * left * frac
			st.pos += step
			if step.length_squared() > RESET_DIST * RESET_DIST:    # real progress: earlier contacts no longer constrain
				original = st.vel
				planes.clear()
		if frac >= 1.0: break
		var n: Vector3 = tr[1]
		st.touching = true; st.normal = n
		left -= left * frac
		if planes.has(n): st.vel = original - n * minf(original.dot(n) * OVERBOUNCE, 0.0); continue
		planes.append(n)
		var nv: Variant = _clip_all(original, planes)
		if nv == null:
			if planes.size() != 2: st.vel = Vector3.ZERO; break
			var dir := planes[0].cross(planes[1]).normalized()
			st.vel = _keep_crease(original, dir, planes)
		else:
			st.vel = _keep_speed(original, nv as Vector3, planes)
		if st.vel.dot(primal) <= 0.0: st.vel = Vector3.ZERO; break

## A velocity parallel to every plane in `planes`, or null when none exists (a crease or a corner).
static func _clip_all(v: Vector3, planes: Array[Vector3]) -> Variant:
	for i in planes.size():
		var c := v - planes[i] * minf(v.dot(planes[i]) * OVERBOUNCE, 0.0)
		var ok := true
		for j in planes.size():
			if j != i and c.dot(planes[j]) < -1e-9: ok = false; break
		if ok: return c
	return null

## A shallow hit on a steep surface turns the velocity instead of cutting it, as a smooth curve would.
static func _keep_speed(before: Vector3, clipped: Vector3, planes: Array[Vector3]) -> Vector3:
	if planes.size() != 1 or planes[0].y >= GROUND_N: return clipped
	var sp := before.length()
	if sp < KEEP_MIN_SPEED or clipped.length_squared() < 1e-9: return clipped
	var ang := asin(clampf(-before.dot(planes[0]) / sp, 0.0, 1.0))
	if ang < KEEP_MIN_ANGLE or ang > KEEP_MAX_ANGLE: return clipped
	return clipped.normalized() * sp

## Sliding into a crease between two steep surfaces: a shallow turn of the crease direction keeps the speed.
static func _keep_crease(before: Vector3, dir: Vector3, planes: Array[Vector3]) -> Vector3:
	var along := before.dot(dir)
	var out := dir * along
	var sp := before.length()
	if sp < KEEP_MIN_SPEED or planes[0].y >= GROUND_N or planes[1].y >= GROUND_N or absf(along) < 1e-6: return out
	var ang := acos(clampf(absf(along) / sp, 0.0, 1.0))
	if ang < KEEP_MIN_ANGLE or ang > KEEP_MAX_ANGLE: return out
	return dir * signf(along) * sp
