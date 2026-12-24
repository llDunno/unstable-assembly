class_name RobotParts
extends RefCounted
## OWNER P3. What the robot gadgets do on the server (docs/VISION.md moonshot 7): the drive wheel pushes with a limited torque,
## the gyro and the radar read the world. The LogicManager calls these from its physics step (wheel) and its sensor step (all).
const WHEEL_SPEED := 20.0       ## rad/s at Drive = 1 (a 0.3 m wheel then rolls at 6 m/s)
const WHEEL_TORQUE := 100.0     ## N m a wheel can push with: more than the grip of a light robot, so weight decides a shoving match
const WHEEL_GAIN := 20.0        ## N m per rad/s of speed difference
const WHEEL_FRICTION := 1.2
const RADAR_RANGE := 30.0
const RADAR_HALF := 60.0        ## degrees to each side
const OWN_REFRESH := 1.0        ## seconds a gadget keeps its list of parts of its own machine

static var _wheel_mat: PhysicsMaterial

## A wheel grips better than the metal gadget default; the server calls this when the prop appears.
static func prepare(g: Gadget, pr: Prop) -> void:
	if g.kind != "wheel": return
	if _wheel_mat == null:
		_wheel_mat = PhysicsMaterial.new(); _wheel_mat.friction = WHEEL_FRICTION; _wheel_mat.bounce = 0.0
	pr.physics_material_override = _wheel_mat

## Server, every physics frame: the wheel turns towards the speed `Drive` asks for with at most WHEEL_TORQUE.
static func drive_wheel(g: Gadget, pr: Prop) -> void:
	var axis := pr.global_basis.x.normalized()
	var cur := pr.angular_velocity.dot(axis)
	var target := -clampf(float(g.ins.get("Drive", 0.0)), -1.0, 1.0) * WHEEL_SPEED
	if absf(target - cur) < 0.02 and absf(target) < 0.02: return
	var torque := clampf(WHEEL_GAIN * (target - cur), -WHEEL_TORQUE, WHEEL_TORQUE)
	pr.sleeping = false
	pr.apply_torque(axis * torque)

## The bodies of the machine this gadget belongs to (welded, roped and hinged together), as physics ids, kept for a second.
static func own_rids(lm: LogicManager, g: Gadget, pr: Prop) -> Array[RID]:
	var c: Dictionary = g.scratch.get("own", {})
	if c.is_empty() or lm.clock - float(c.t) > OWN_REFRESH:
		var pids: Array = lm.world.constraints.connected_props(g.pid)
		var rids: Array[RID] = [pr.get_rid()]
		for pid: int in pids:
			var o := lm.world.props.get_prop(pid)
			if o != null and o != pr: rids.append(o.get_rid())
		c = {"t": lm.clock, "pids": pids, "rids": rids}
		g.scratch["own"] = c
	return c.rids

## Server, every logic step: gyro, radar and wheel readings.
static func sense(lm: LogicManager, g: Gadget) -> void:
	var pr := lm._prop(g.pid)
	if pr == null: return
	match g.kind:
		"wheel":
			lm.set_out(g, "Spin", snappedf(-pr.angular_velocity.dot(pr.global_basis.x.normalized()), 0.1))
		"gyro":
			var fwd := -pr.global_basis.z
			var flat := Vector3(fwd.x, 0.0, fwd.z)
			var heading := rad_to_deg(atan2(fwd.x, -fwd.z))
			lm.set_out(g, "Heading", snappedf(heading, 0.5))
			lm.set_out(g, "Tilt", snappedf(rad_to_deg(acos(clampf(pr.global_basis.y.dot(Vector3.UP), -1.0, 1.0))), 0.5))
			lm.set_out(g, "Speed", snappedf(pr.linear_velocity.dot(flat.normalized()) if flat.length() > 0.01 else 0.0, 0.05))
			lm.set_out(g, "Turn", snappedf(-rad_to_deg(pr.angular_velocity.y), 0.5))
			var p := pr.global_position
			lm.set_out(g, "X", snappedf(p.x, 0.05)); lm.set_out(g, "Y", snappedf(p.y, 0.05)); lm.set_out(g, "Z", snappedf(p.z, 0.05))
			lm.set_out(g, "Arena", snappedf(float(lm.world.get_meta("robot_radius", RobotArena.R)), 0.1))
		"radar": _radar(lm, g, pr)

static func _radar(lm: LogicManager, g: Gadget, pr: Prop) -> void:
	if lm.clock < float(g.scratch.get("radar_at", 0.0)): return
	g.scratch["radar_at"] = lm.clock + 0.1
	own_rids(lm, g, pr)
	var own: Array = g.scratch.own.pids
	var inv := pr.global_transform.affine_inverse()
	var best: Prop = null
	var best_d := RADAR_RANGE
	var best_b := 0.0
	for o: Prop in lm.world.props.props.values():
		if o == pr or not is_instance_valid(o) or o.freeze or o.mass < 2.0 or o.pid in own: continue
		var local := inv * o.global_position
		var d := local.length()
		if d >= best_d or local.z >= 0.0: continue
		var b := rad_to_deg(atan2(local.x, -local.z))
		if absf(b) > RADAR_HALF: continue
		best = o; best_d = d; best_b = b
	var closing := 0.0
	if best != null:
		if int(g.scratch.get("radar_pid", 0)) == best.pid: closing = (float(g.scratch.get("radar_d", best_d)) - best_d) / 0.1
		g.scratch["radar_pid"] = best.pid; g.scratch["radar_d"] = best_d
	else:
		g.scratch["radar_pid"] = 0
	lm.set_out(g, "Seen", 0.0 if best == null else 1.0)
	lm.set_out(g, "Distance", snappedf(best_d if best != null else RADAR_RANGE, 0.05))
	lm.set_out(g, "Bearing", snappedf(best_b, 0.5))
	lm.set_out(g, "Closing", snappedf(closing, 0.1))
