class_name Hop
extends RefCounted
## Hop speed (host rule `bhop`): keep jumping while you run and each take-off adds a little speed, up to a cap. The extra is lost soon after
## you stop hopping, when you turn hard (at take-off or in the air; the speed that was the extra goes with it) or when you hit a wall. Walking, sprinting and the jump itself stay as they are. The numbers live here
## for the local controller (which moves) and the server's movement check (which allows MAX more metres a second while the rule is on).
const GAIN := 0.75         ## m/s added by each take-off made while holding jump and running ahead
const MAX := 3.0           ## m/s: the most that can be added (walk 5 -> 8, sprint 8 -> 11)
const GRACE := 0.14        ## s on the ground without jumping before the extra starts to drain (a landing and the next take-off are one frame apart)
const DRAIN := 12.0        ## m/s lost per second after the grace
const AIR_GRACE := 0.5     ## s: the server allows the extra speed this long after a state that says the body was in the air (a landing and the next jump are one frame apart)
const MIN_SPEED := 3.5     ## m/s: slower than this a jump starts no hop streak (standing jumps and shuffling)
const TURN_DOT := 0.55     ## the wish must point within about 57 degrees of the travel direction, else the streak ends
const CROUCH_BLEED := 14.0 ## m/s lost per second by a crouching body in the air that is faster than the crouch speed (the server allows the standing speed only for CROUCH_GRACE after a standing state)
const CROUCH_GRACE := 0.5 ## s: the server keeps the standing allowance this long after the last state that was not crouched
const WALL_KEEP := 0.6     ## a step that keeps less than this part of the horizontal speed was a wall: the streak ends

## The extra speed after a take-off. `hv` the horizontal velocity, `wish` the horizontal direction wanted (any length), `held` jump is still down.
static func take_off(hop: float, hv: Vector3, wish: Vector3, held: bool, crouching: bool) -> float:
	if not held or crouching or wish.length_squared() < 0.0001: return 0.0
	var v := Vector3(hv.x, 0.0, hv.z)
	if v.length() < MIN_SPEED: return 0.0
	if v.normalized().dot(Vector3(wish.x, 0.0, wish.z).normalized()) < TURN_DOT: return 0.0
	return minf(hop + GAIN, MAX)

## True when the wish points too far from the way the body travels (more than about 57 degrees): the streak ends, in the air as well as at take-off.
static func turned(hv: Vector3, wish: Vector3) -> bool:
	var v := Vector3(hv.x, 0.0, hv.z)
	var w := Vector3(wish.x, 0.0, wish.z)
	if v.length() < MIN_SPEED or w.length_squared() < 0.0001: return false
	return v.normalized().dot(w.normalized()) < TURN_DOT

## Drains the extra while on the ground and not jumping; returns the new [hop, idle seconds].
static func on_ground(hop: float, idle: float, jumping: bool, dt: float) -> Array:
	if jumping: return [hop, 0.0]
	idle += dt
	if idle > GRACE: hop = maxf(hop - DRAIN * dt, 0.0)
	return [hop, idle]

## Did the last step run into something? `before` and `after` are the horizontal speeds around move_and_slide.
static func hit_wall(before: float, after: float) -> bool:
	return before > 2.0 and after < before * WALL_KEEP
