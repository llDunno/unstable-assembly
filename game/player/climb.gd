class_name Climb
extends RefCounted
## Getting up things (docs/DEPTH.md items 243 and 244). Owned by LocalController (`climb`), one per local player.
## **Ladders** (the ladder block): inside a ladder cell forward or jump climbs at 3 m/s, back or crouch goes down, nothing holds you
## still, strafing steps off; at the top forward pulls you onto the ledge. **Ropes**: E on a rope within reach hangs you on it; forward
## and jump climb toward the higher end, back and crouch toward the lower, E lets go; the rope's ends carry you (a cut rope drops you).
## **Mantle**: holding jump on the ground against a wall whose top is 1.05 to 2.2 m above your feet pulls you up onto it (a one-block step is just a
## jump). The server learns of all three from the `PMsg.F_CLIMB` flag and lets the rise through while a ladder, a rope or a wall is
## really there (`assist`).
const UP_SPEED := 3.0
const STRAFE := 1.6
const MANTLE_MIN := 1.05
const MANTLE_MAX := 2.2
const TOP_OUT_MIN := 0.2
const MANTLE_TIME := 0.5
const ROPE_SPEED := 2.4
const ROPE_REACH := 2.4      ## how far the nearest point of the rope may be from the eye
const ROPE_GRAB := 0.45
const ROPE_HANG := 1.25      ## the hands are this far above the feet
const NONE := 0
const LADDER := 1
const ROPE := 2
const MANTLE := 3

var c: LocalController
var mode := NONE
var vy := 0.0                ## climbing speed of the last step, for the animation
var _rope := 0
var _k := 0.0                ## position along the rope, 0 at its first end
var _m_t := 0.0
var _m_from := Vector3.ZERO
var _m_top := Vector3.ZERO
var _m_to := Vector3.ZERO
var _released := 0.0

func _init(lc: LocalController) -> void:
	c = lc

## True while the body is on a ladder, a rope or being pulled up (the `F_CLIMB` flag).
func active() -> bool: return mode != NONE

func cancel() -> void:
	mode = NONE; _rope = 0; vy = 0.0

# ===== blocks ===================================================================================

static func _ladder_id() -> int: return Registry.block_id("ladder")

## True when a ladder cell is at `p` (a world position).
static func ladder_at(world: World, p: Vector3) -> bool:
	return world.voxels.get_block(Vector3i(p.floor())) == _ladder_id()

## Ladder cell at the knees or the chest of a body standing at `feet`.
static func on_ladder(world: World, feet: Vector3) -> bool:
	return ladder_at(world, feet + Vector3.UP * 0.15) or ladder_at(world, feet + Vector3.UP * 0.9)

## The ledge a body at `feet` could pull itself onto when facing `dir`: {"to": the standing spot, "top": height of the ledge above the feet}
## or {} when there is none. A ledge is a solid block whose top is between `min_h` and MANTLE_MAX above the feet with two free cells above it,
## reached through a wall in front of the chest and a free column to climb along.
static func find_ledge(world: World, feet: Vector3, dir: Vector3, min_h: float) -> Dictionary:
	var f := Vector3(dir.x, 0.0, dir.z)
	if f.length_squared() < 0.0001: return {}
	f = f.normalized()
	var v := world.voxels
	var ahead := feet + f * (PMsg.RADIUS + 0.22)
	var cx := floori(ahead.x); var cz := floori(ahead.z)
	if not v.is_solid(Vector3i(cx, floori(feet.y + 0.3), cz)): return {}
	var first := ceili(feet.y + min_h - 1.0 - 0.001)
	for cy in range(first, floori(feet.y + MANTLE_MAX - 0.001)):
		if not v.is_solid(Vector3i(cx, cy, cz)): return {}
		if v.is_solid(Vector3i(cx, cy + 1, cz)): continue
		if v.is_solid(Vector3i(cx, cy + 2, cz)): return {}
		var top := float(cy + 1)
		for h in range(floori(feet.y + 1.8), floori(top + 1.8) + 1):   # the column we rise along must be free
			if v.is_solid(Vector3i(floori(feet.x), h, floori(feet.z))): return {}
		return {"to": Vector3(cx + 0.5, top + 0.02, cz + 0.5), "top": top - feet.y}
	return {}

## Server: may a body at `pos` rise more than a jump allows? True beside a ladder, near a rope, or against a wall it could be pulling itself up.
static func assist(world: World, pos: Vector3, height: float) -> bool:
	if on_ladder(world, pos) or ladder_at(world, pos + Vector3.UP * (height - 0.2)): return true
	if rope_near(world, pos + Vector3.UP * ROPE_HANG) >= 0: return true
	var v := world.voxels
	for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var q := pos + d * (PMsg.RADIUS + 0.35)
		for h: float in [-0.3, 0.3, 0.9]:   # the wall beside the climb, or the ledge's edge once the feet are over it
			if v.is_solid(Vector3i(floori(q.x), floori(pos.y + h), floori(q.z))): return true
	return false

# ===== ropes ====================================================================================

## Id of the rope whose line passes within ROPE_GRAB + 0.5 of `p`, or -1.
static func rope_near(world: World, p: Vector3) -> int:
	for cid: int in world.constraints.cons:
		var con: ConstraintManager.Con = world.constraints.cons[cid]
		if con.kind != "rope": continue
		var e := RopeCut.ends(world, con)
		if e.is_empty(): continue
		var q := Geometry3D.get_closest_point_to_segment(p, e[0], e[1])
		if q.distance_to(p) <= ROPE_GRAB + 0.55: return cid
	return -1

## E pressed: let go of the rope, or grab the one under the crosshair. True when the press was used.
func use_pressed() -> bool:
	if mode == ROPE: _let_go(); return true
	if mode != NONE or not c.alive or c.seat != null: return false
	var eye := c.eye_pos(); var dir := c.look_dir()
	var hit: Dictionary = c.aim().hit
	var limit := minf(ROPE_REACH, float(hit.get("dist", ROPE_REACH)))
	var best := -1; var best_d := ROPE_GRAB; var best_k := 0.0
	for cid: int in c.pm.world.constraints.cons:
		var con: ConstraintManager.Con = c.pm.world.constraints.cons[cid]
		if con.kind != "rope": continue
		var e := RopeCut.ends(c.pm.world, con)
		if e.is_empty(): continue
		var pts := Geometry3D.get_closest_points_between_segments(eye, eye + dir * limit, e[0], e[1])
		var d: float = pts[0].distance_to(pts[1])
		if d < best_d:
			best_d = d; best = cid
			var len: float = (e[1] as Vector3).distance_to(e[0])
			best_k = (pts[1] as Vector3).distance_to(e[0]) / maxf(len, 0.01)
	if best < 0: return false
	mode = ROPE; _rope = best; _k = clampf(best_k, 0.0, 1.0)
	c.velocity = Vector3.ZERO
	return true

func _let_go() -> void:
	mode = NONE; _rope = 0; vy = 0.0
	c.velocity = Vector3.ZERO
	_released = 0.3

func _rope_ends() -> Array:
	var con: ConstraintManager.Con = c.pm.world.constraints.cons.get(_rope)
	return [] if con == null else RopeCut.ends(c.pm.world, con)

# ===== movement =================================================================================

## One physics step. Returns true when the climb moved the body (the normal walking is skipped).
func step(inp: Dictionary, dt: float) -> bool:
	_released = maxf(_released - dt, 0.0)
	if mode == MANTLE: return _mantle(dt)
	if mode == ROPE: return _on_rope(inp, dt)
	var move: Vector2 = inp.get("move", Vector2.ZERO)
	if c.frozen: move = Vector2.ZERO
	var up: bool = (move.y < -0.1 or inp.get("jump", false)) and not c.frozen
	var down: bool = (move.y > 0.1 or inp.get("crouch", false)) and not c.frozen
	var world := c.pm.world
	var here := on_ladder(world, c.global_position)
	if mode == LADDER and not here:
		mode = NONE
	elif mode == NONE and here and (up or down) and _released <= 0.0:
		mode = LADDER
	if mode == LADDER:
		return _ladder(inp, move, up, down, dt)
	if inp.get("jump", false) and not c.frozen and _released <= 0.0 and c.is_on_floor():
		var ledge := find_ledge(world, c.global_position, c.look_dir(), MANTLE_MIN)
		if not ledge.is_empty():
			_start_mantle(ledge)
			return true
	return false

func _ladder(inp: Dictionary, move: Vector2, up: bool, down: bool, dt: float) -> bool:
	var world := c.pm.world
	if up and not down and not ladder_at(world, c.global_position + Vector3.UP * 0.9):
		var ledge := find_ledge(world, c.global_position, c.look_dir(), TOP_OUT_MIN)
		if ledge.is_empty():
			# also from the middle of the ladder cell: entered from the side, the body hangs at the cell edge and the search ahead stays inside the cell
			var mid := Vector3(floorf(c.global_position.x) + 0.5, c.global_position.y, floorf(c.global_position.z) + 0.5)
			for from: Vector3 in [c.global_position, mid]:
				for d: Vector3 in [c.look_dir(), Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
					ledge = find_ledge(world, from, d, TOP_OUT_MIN)
					if not ledge.is_empty(): break
				if not ledge.is_empty(): break
		if not ledge.is_empty():
			_start_mantle(ledge)
			return true
	var target := UP_SPEED if (up and not down) else (-UP_SPEED if down and not up else 0.0)
	vy = move_toward(vy, target, 30.0 * dt)
	var side := Basis(Vector3.UP, c.yaw) * Vector3(move.x, 0.0, 0.0) * STRAFE
	c.velocity = Vector3(side.x, vy, side.z)
	c.sprinting = false
	c.floor_snap_length = 0.0
	c.move_and_slide()
	if c.is_on_floor() and vy < 0.0: mode = NONE   # climbed down to the ground
	return true

func _on_rope(inp: Dictionary, dt: float) -> bool:
	var e := _rope_ends()
	if e.is_empty():
		_let_go()
		return false
	var a: Vector3 = e[0]; var b: Vector3 = e[1]
	var move: Vector2 = inp.get("move", Vector2.ZERO)
	var up: bool = (move.y < -0.1 or inp.get("jump", false)) and not c.frozen
	var down: bool = (move.y > 0.1 or inp.get("crouch", false)) and not c.frozen
	var len := maxf(a.distance_to(b), 0.05)
	var toward_b := 1.0 if b.y >= a.y else -1.0   # +1: moving up the rope increases k
	var dir := (1.0 if up and not down else (-1.0 if down and not up else 0.0)) * toward_b
	vy = ROPE_SPEED * (1.0 if dir * toward_b > 0.0 else (-1.0 if dir != 0.0 else 0.0))
	_k = clampf(_k + dir * ROPE_SPEED * dt / len, 0.0, 1.0)
	var hands := a.lerp(b, _k)
	c.velocity = Vector3(0.0, vy, 0.0)   # only for the state stream and the animation
	c.global_position = hands - Vector3.UP * ROPE_HANG
	c.sprinting = false
	return true

func _start_mantle(ledge: Dictionary) -> void:
	mode = MANTLE; _m_t = 0.0
	_m_from = c.global_position
	_m_to = ledge.to
	_m_top = Vector3(_m_from.x, _m_to.y, _m_from.z)
	c.velocity = Vector3.ZERO
	vy = UP_SPEED
	Sfx.play("jump", null, -6.0)

func _mantle(dt: float) -> bool:
	_m_t += dt / MANTLE_TIME
	var k := clampf(_m_t, 0.0, 1.0)
	if k < 0.6:
		var s := smoothstep(0.0, 1.0, k / 0.6)
		c.global_position = _m_from.lerp(_m_top, s)
	else:
		c.global_position = _m_top.lerp(_m_to, smoothstep(0.0, 1.0, (k - 0.6) / 0.4))
	c.velocity = Vector3(0.0, UP_SPEED, 0.0)
	if _m_t >= 1.0:
		mode = NONE; vy = 0.0; _released = 0.15
		c.velocity = Vector3.ZERO
	return true
