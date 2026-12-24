class_name Platform
extends RefCounted
## Standing on moving things (docs/DEPTH.md item 218). Mirrors of props on a client are teleported kinematic bodies, so the physics
## engine hands a character no platform velocity: this does it by hand. The body that last held the feet up (a Prop under a
## floor-like contact) is remembered with the feet position in its own space; every physics step the feet are put back at the same
## spot of the prop, so truck beds, lifts, rafts and carried planks take you along, and a turntable turns your view with it. The ground's
## velocity is added when you leave it, by jumping or by walking off, so a jump from a moving truck keeps its speed. The server's
## movement check reads the same velocity from the prop under the player (`ServerPlayer.ride_vel`).
## LocalController runs after the props (process_physics_priority) so it sees this step's pose of the thing it stands on.
const MAX_SHIFT := 4.0      ## a larger jump of the ground is a teleport, not a ride
const MAX_TURN := 0.5       ## radians per step
const SMOOTH := 0.5
const GRACE := 0.12         ## seconds in the air before the ground is let go

var c: LocalController
var prop: Prop
var vel := Vector3.ZERO     ## velocity of the ground under the feet
var _local := Vector3.ZERO
var _prev_local := Vector3.ZERO   ## the same one step earlier: the body is drawn between the two, on the ground as it is drawn now (item 83)
var _yaw := 0.0
var _lost := 0.0

func _init(lc: LocalController) -> void:
	c = lc

static func _yaw_of(p: Prop) -> float:
	var f := p.global_basis * Vector3.FORWARD
	return atan2(-f.x, -f.z)

func forget() -> void:
	prop = null; vel = Vector3.ZERO; _lost = 0.0

## Before the body moves: follow the ground of the last step.
func carry(dt: float) -> void:
	if prop == null: return
	if not is_instance_valid(prop) or not prop.is_inside_tree() or prop.held_by == Net.my_id(): forget(); return
	var want := prop.to_global(_local)
	var shift := want - c.global_position
	if shift.length() > MAX_SHIFT: forget(); return
	c.global_position = want
	vel = vel.lerp(shift / maxf(dt, 0.001), SMOOTH)
	var now := _yaw_of(prop)
	var turn := wrapf(now - _yaw, -PI, PI)
	if absf(turn) < MAX_TURN: c.yaw = wrapf(c.yaw + turn, -PI, PI)
	_yaw = now

## Where the feet are drawn: between the last two steps in the space of the ground, put on the ground's pose of this frame. The ground is a mirror
## posed every drawn frame (PropManager), so a rider drawn between physics poses would trail it by up to a step (0.3 m on a truck at 20 m/s).
## null when not riding. `f` is the physics interpolation fraction.
func draw_pos(f: float) -> Variant:
	if prop == null or not is_instance_valid(prop) or not prop.is_inside_tree(): return null
	return prop.shown_xf() * _prev_local.lerp(_local, f)

## After the body moved: find what it stands on. A body that jumps or has been in the air for GRACE seconds leaves the ground and takes
## its velocity along; a moving mirror may lose the contact for a frame, which does not count.
func update(dt: float) -> void:
	var found: Prop = null
	var prev_found := prop
	if c.is_on_floor():
		for i in c.get_slide_collision_count():
			var col := c.get_slide_collision(i)
			if col.get_normal().y > 0.6 and col.get_collider() is Prop:
				found = col.get_collider() as Prop
				break
	if found == null and c.is_on_floor():   # held by the floor snap there is no slide collision (a lift that moves down, a body standing still): look under the feet
		var q := PhysicsRayQueryParameters3D.create(c.global_position + Vector3.UP * 0.2, c.global_position + Vector3.DOWN * 0.3, Layers.PROPS, [c.get_rid()])
		var h := c.get_world_3d().direct_space_state.intersect_ray(q)
		if not h.is_empty() and h.collider is Prop and h.normal.y > 0.6: found = h.collider as Prop
	if found != null:
		_lost = 0.0
		if found != prop:
			prop = found; vel = Vector3.ZERO; _yaw = _yaw_of(prop)
		_prev_local = _local if found == prev_found else prop.to_local(c.global_position)
		_local = prop.to_local(c.global_position)
		return
	if prop == null: return
	_lost += dt
	if c.velocity.y > 1.0 or _lost > GRACE:
		if vel.length() > 0.3 and vel.length() < 40.0: c.velocity += vel
		forget()
