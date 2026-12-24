class_name UseDoors
extends RefCounted
## Doors that swing about their hinge edge (docs/DEPTH.md items 237 and 279). The server moves a door prop along its arc,
## stops it for any body in the way and resumes when the way is clear, so a door never crushes anyone. Clients receive the
## angle and place the mirror. The first E on a standing door fixes it in place like the freeze tool does.
const SEND_EVERY := 0.05
const BLOCK_GIVE_UP := 6.0     ## seconds a door waits for something in its way before it stays where it is
const SKIN := 0.06           ## how much thinner the door is for the test against blocks

class Door extends RefCounted:
	var pid := 0
	var closed := Transform3D.IDENTITY   ## the pose at angle 0
	var hinge := Vector3.ZERO            ## prop space
	var angle := 0.0                     ## degrees, signed
	var target := 0.0
	var max_angle := 90.0
	var speed := 150.0
	var blocked := 0.0
	var moving := false
	var send_t := 0.0
	var started := false                 ## client: a swing sound was played for the current move

var doors := {}   ## pid -> Door (server, and clients once a door moved)
var _thin_cache := {}   ## shape instance id -> the thinner copy used against blocks
var verbs: UseVerbs
var world: World

func _init(v: UseVerbs) -> void:
	verbs = v; world = v.world

## The pose of a door closed at `closed` and swung `angle` degrees about `hinge` (prop space).
static func pose(closed: Transform3D, hinge: Vector3, angle: float) -> Transform3D:
	var b := Basis(Vector3.UP, deg_to_rad(angle))
	return closed * Transform3D(b, hinge - b * hinge)

func is_open(pid: int) -> bool:
	var d: Door = doors.get(pid)
	return d != null and absf(d.target) > 1.0

## Server: E on a door. Returns "" when it started to move, else the reason it did not.
func toggle(p: PlayerInfo, prop: Prop) -> String:
	var d: Door = doors.get(prop.pid)
	if d == null:
		if prop.held_by != 0: return "Someone is holding it"
		if absf(prop.global_transform.basis.y.y) < 0.92: return "Stand the door upright first"
		if not prop.user_frozen:
			if not world.props.may_modify(p, prop): return "Not yours"
			world.props.set_user_frozen(prop, true)
		d = _make(prop)
	if absf(d.target) > 1.0:
		d.target = 0.0
	else:
		var side := d.closed.basis.z.dot(p.position - d.closed.origin)
		d.target = d.max_angle if side > 0.0 else -d.max_angle
	d.blocked = 0.0
	_begin(prop, d)
	return ""

func _make(prop: Prop) -> Door:
	var d := Door.new()
	var row := UseData.door(prop.def_id)
	d.pid = prop.pid; d.closed = prop.global_transform; d.hinge = row.hinge; d.max_angle = row.max; d.speed = row.speed
	doors[prop.pid] = d
	return d

func _begin(prop: Prop, d: Door) -> void:
	d.moving = true; d.send_t = 0.0
	prop.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	prop.sleeping = false
	_send(d, true, true)
	verbs.set_bit(prop.pid, UseVerbs.OPEN, absf(d.target) > 1.0)

func step(dt: float) -> void:
	for d: Door in doors.values():
		if not d.moving:
			var rest := world.props.get_prop(d.pid)
			if rest == null or not rest.user_frozen or rest.held_by != 0:   # unfrozen and moved: it is a loose prop, not this door any more
				doors.erase(d.pid); verbs.set_bit(d.pid, UseVerbs.OPEN, false)
			continue
		var prop := world.props.get_prop(d.pid)
		if prop == null or not is_instance_valid(prop): d.moving = false; continue
		if prop.held_by != 0 or not prop.user_frozen:   # grabbed by a tool meanwhile: it is a loose prop again
			doors.erase(d.pid); verbs.set_bit(d.pid, UseVerbs.OPEN, false); continue
		var next := move_toward(d.angle, d.target, d.speed * dt)
		var xf := pose(d.closed, d.hinge, next)
		if _hits(prop, xf, Layers.PLAYERS) or _hits(prop, xf, Layers.WORLD, SKIN):
			d.blocked += dt
			if d.blocked > BLOCK_GIVE_UP:
				d.target = d.angle; d.moving = false
				verbs.set_bit(d.pid, UseVerbs.OPEN, absf(d.angle) > 1.0)
				_finish(prop, d)
			continue
		d.blocked = 0.0
		d.angle = next
		prop.global_transform = xf
		d.send_t -= dt
		if d.send_t <= 0.0: d.send_t = SEND_EVERY; _send(d, false, false)
		if is_equal_approx(d.angle, d.target):
			d.moving = false
			_finish(prop, d)

func _finish(prop: Prop, d: Door) -> void:
	prop.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	_send(d, false, true)

## True when any collision shape of `prop`, moved to `xf`, overlaps something on `mask`. With a `skin` the shapes are that much
## thinner in every direction, so resting on the floor or standing in a frame is no collision but a block in the arc is.
func _hits(prop: Prop, xf: Transform3D, mask: int, skin := 0.0) -> bool:
	var space := world.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	q.collision_mask = mask; q.exclude = [prop.get_rid()]; q.margin = 0.01 if skin <= 0.0 else 0.0
	for c in prop.get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape != null:
			q.shape = _thin((c as CollisionShape3D).shape, skin) if skin > 0.0 else (c as CollisionShape3D).shape
			q.transform = xf * (c as CollisionShape3D).transform
			if not space.intersect_shape(q, 1).is_empty(): return true
	return false

## `shape` made `skin` thinner along each axis (boxes and convex hulls; anything else as it is).
func _thin(shape: Shape3D, skin: float) -> Shape3D:
	var key := shape.get_instance_id()
	if _thin_cache.has(key): return _thin_cache[key]
	var out := shape
	if shape is BoxShape3D:
		var box := BoxShape3D.new()
		box.size = ((shape as BoxShape3D).size - Vector3.ONE * skin).max(Vector3.ONE * 0.02)
		out = box
	elif shape is ConvexPolygonShape3D:
		var pts := (shape as ConvexPolygonShape3D).points
		if not pts.is_empty():
			var lo := pts[0]; var hi := pts[0]
			for p in pts: lo = lo.min(p); hi = hi.max(p)
			var mid := (lo + hi) * 0.5
			var span := hi - lo
			var k := Vector3(maxf(1.0 - skin / maxf(span.x, 0.05), 0.1), maxf(1.0 - skin / maxf(span.y, 0.05), 0.1), maxf(1.0 - skin / maxf(span.z, 0.05), 0.1))
			var thin := PackedVector3Array()
			for p in pts: thin.append(mid + (p - mid) * k)
			var hull := ConvexPolygonShape3D.new()
			hull.points = thin
			out = hull
	_thin_cache[key] = out
	return out

func _send(d: Door, start: bool, reliable: bool) -> void:
	Net.broadcast(UseVerbs.DOOR, [d.pid, d.angle, d.closed, d.moving, start], Proto.CH_CTRL if reliable else Proto.CH_SNAP)

func erase(pid: int) -> void: doors.erase(pid)

## Server: the door states a late joiner needs.
func sync_to(peer: int) -> void:
	for d: Door in doors.values():
		Net.send(peer, UseVerbs.DOOR, [d.pid, d.angle, d.closed, false, false])

# --- save and load ----------------------------------------------------------------------------------

func save(pid: int) -> Dictionary:
	var d: Door = doors.get(pid)
	if d == null: return {}
	var o := d.closed.origin; var q := d.closed.basis.get_rotation_quaternion()
	return {"closed": [o.x, o.y, o.z, q.x, q.y, q.z, q.w], "angle": d.angle if not d.moving else d.target}

## Server: after the prop was spawned at its saved pose (open or closed).
func load_state(pid: int, s: Dictionary) -> void:
	var prop := world.props.get_prop(pid)
	if prop == null or not s.has("closed") or not UseData.is_door(prop.def_id): return
	var c: Array = s.closed
	var d := _make(prop)
	d.closed = Transform3D(Basis(Quaternion(c[3], c[4], c[5], c[6]).normalized()), Vector3(c[0], c[1], c[2]))
	d.angle = float(s.get("angle", 0.0)); d.target = d.angle
	prop.global_transform = pose(d.closed, d.hinge, d.angle)
	verbs.set_bit(pid, UseVerbs.OPEN, absf(d.angle) > 1.0)

# --- client -----------------------------------------------------------------------------------------

## Client: DOOR [pid, angle, closed transform, moving, start].
func client_apply(m: Array) -> void:
	var prop := world.props.get_prop(int(m[0]))
	if prop == null: return
	var angle := float(m[1])
	if not Net.is_server():   # the host moved the real body already
		var d: Door = doors.get(prop.pid)
		if d == null:
			d = Door.new(); d.pid = prop.pid
			d.hinge = UseData.door(prop.def_id).get("hinge", Vector3.ZERO)
			doors[prop.pid] = d
		d.closed = m[2]; d.angle = angle; d.moving = bool(m[3])
		prop.teleport_to(pose(d.closed, d.hinge, d.angle))
	if bool(m[4]) and not Net.is_dedicated():
		if bool(m[3]): Sfx.play("toggle", prop.global_position, -4.0)
		else: Sfx.play("impact" if absf(angle) < 1.0 else "click", prop.global_position, -6.0)
