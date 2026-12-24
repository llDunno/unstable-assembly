class_name MachineParts
extends RefCounted
## Team V1. What the machine parts do on the server: wheels that work on any prop (drive, steer, brake), the lever, and the
## automatic hinge when a wheel or lever is welded to something. The LogicManager calls these from its physics and sensor steps.
## A wheel's axle is the `mount` of its def (default: its own X, through its centre); a modelled part gets its mount from the face
## the maker tagged (docs/DESIGN.md "Machine parts"). Forward is `up x axle` (-Z for the stock wheel).
const SPEED := 20.0            ## rad/s at Drive = 1
const TORQUE := 100.0          ## N m a wheel pushes with
const BRAKE_TORQUE := 160.0    ## N m at Brake = 1
const GAIN := 20.0             ## N m per rad/s of speed error
const STEER_MIX := 0.7         ## how much of the drive the two sides trade at full Steer
const STEER_FADE := 3.0        ## m/s: at this speed the steering has half its effect
const SIDE_DEAD := 0.12        ## m from the machine's middle line inside which a wheel counts as central
const COM_REFRESH := 0.5       ## seconds a wheel keeps the centre of its machine
const LEVER_TORQUE := 60.0     ## N m while E throws a lever
const LEVER_THROW := 0.45      ## seconds of that torque
const LEVER_DAMP := 5.0

## The mount of a def in its own space: {pos: Vector3, dir: Vector3}. {} when the kind does not mount.
static func mount_of(def: Dictionary) -> Dictionary:
	var kind := str(def.get("gadget", ""))
	var base: Dictionary = PartKinds.MOUNTS.get(kind, {})
	if base.is_empty(): return {}
	var m: Variant = def.get("mount")
	var pos: Array = base.pos
	var dir: Array = base.dir
	if m is Dictionary and (m as Dictionary).get("pos") is Array and (m as Dictionary).get("dir") is Array:
		pos = m.pos; dir = m.dir
	var d := Vector3(float(dir[0]), float(dir[1]), float(dir[2]))
	if d.length() < 0.001: d = Vector3.RIGHT
	return {"pos": Vector3(float(pos[0]), float(pos[1]), float(pos[2])), "dir": d.normalized()}

static func is_mounting(p: Prop) -> bool:
	return p != null and not mount_of(p.def).is_empty()

static func axle_world(pr: Prop) -> Vector3:
	return (pr.global_basis * mount_of(pr.def).get("dir", Vector3.RIGHT)).normalized()

## Rolling direction of a wheel: `up x axle` with up the world's (the wheel itself spins, so its own axes say nothing). Reverse flips it.
static func forward_world(pr: Prop, reverse := false) -> Vector3:
	var ax := axle_world(pr)
	var f := Vector3.UP.cross(ax)
	f = f.normalized() if f.length() > 0.2 else Vector3.FORWARD   # an axle that stands upright has no rolling direction: use -Z
	return -f if reverse else f

## The axle of the wheel gadget `g` on `pr`; the mount of its def is read once and kept in the gadget (it is asked twenty times a second per wheel).
static func axle_of(g: Gadget, pr: Prop) -> Vector3:
	var d: Variant = g.scratch.get("mount_dir")
	if d == null:
		d = mount_of(pr.def).get("dir", Vector3.RIGHT); g.scratch["mount_dir"] = d
	return (pr.global_basis * (d as Vector3)).normalized()

static func _forward_from(ax: Vector3, reverse: bool) -> Vector3:
	var f := Vector3.UP.cross(ax)
	f = f.normalized() if f.length() > 0.2 else Vector3.FORWARD
	return -f if reverse else f

static func prepare(g: Gadget, pr: Prop) -> void:
	if g.kind == PartKinds.LEVER:
		g.scratch["free_phys"] = [pr.gravity_scale, pr.angular_damp, pr.linear_damp]   # what a lever is while nothing holds it: an ordinary prop
		set_lever_mode(g, pr, false)

## A lever on a hinge hangs weightless and damped (it holds where it is thrown); a loose one falls like any prop.
static func set_lever_mode(g: Gadget, pr: Prop, hinged: bool) -> void:
	if bool(g.scratch.get("hinged_mode", false)) == hinged and g.scratch.has("hinged_mode"): return
	g.scratch["hinged_mode"] = hinged
	if hinged: pr.gravity_scale = 0.0; pr.angular_damp = LEVER_DAMP; pr.linear_damp = 1.0
	else:
		var f: Array = g.scratch.get("free_phys", [1.0, 0.0, 0.0])
		pr.gravity_scale = f[0]; pr.angular_damp = f[1]; pr.linear_damp = f[2]

## Where the middle of the machine is, for telling a wheel's side: the mass centre of everything welded, hinged or roped to it.
static func _centre(lm: LogicManager, g: Gadget) -> Vector3:
	var c: Dictionary = g.scratch.get("mcom", {})
	if not c.is_empty() and lm.clock - float(c.t) < COM_REFRESH: return c.pos
	var sum := Vector3.ZERO
	var mass := 0.0
	for pid: int in lm.world.constraints.connected_props(g.pid):
		var o := lm.world.props.get_prop(pid)
		if o == null or o.freeze: continue
		sum += o.global_position * o.mass; mass += o.mass
	var pos := sum / mass if mass > 0.0 else lm._prop(g.pid).global_position
	g.scratch["mcom"] = {"t": lm.clock, "pos": pos}
	return pos

## -1, 0 or 1: which side of the machine's middle line the wheel sits on (1 = right when facing forward).
static func side_of(lm: LogicManager, g: Gadget, pr: Prop) -> float:
	var rev := float(g.cfg.get("reverse", 0.0)) != 0.0
	var fwd := _forward_from(axle_of(g, pr), rev)
	var right := fwd.cross(Vector3.UP)
	var d := (pr.global_position - _centre(lm, g)).dot(right)
	return 0.0 if absf(d) < SIDE_DEAD else signf(d)

## Server, every physics frame: the wheel turns towards the speed Drive (plus the steering difference) asks for.
static func drive_wheel(lm: LogicManager, g: Gadget, pr: Prop) -> void:
	var axis := axle_of(g, pr)
	var rev := float(g.cfg.get("reverse", 0.0)) != 0.0
	var drive := clampf(float(g.ins.get("Drive", 0.0)), -1.0, 1.0)
	var steer := clampf(float(g.ins.get("Steer", 0.0)), -1.0, 1.0)
	var brake := clampf(float(g.ins.get("Brake", 0.0)), 0.0, 1.0)
	var cmd := drive
	if steer != 0.0:
		var speed := pr.linear_velocity.length()
		steer /= 1.0 + speed / STEER_FADE   # like a real vehicle the steering gets gentler with speed: full lock at 6 m/s would throw the machine over
		cmd = clampf(drive - steer * side_of(lm, g, pr) * (STEER_MIX + (1.0 - STEER_MIX) * (1.0 - absf(drive))), -1.0, 1.0)
	# rolling along `up x axle` needs a negative spin about the axle (Drive 1 of the stock wheel goes towards -Z); Reverse turns it round
	var target := -cmd * SPEED * (-1.0 if rev else 1.0)
	var cur := pr.angular_velocity.dot(axis)
	var limit := TORQUE
	if brake > 0.0:
		target = 0.0; limit = BRAKE_TORQUE * brake + TORQUE * (1.0 - brake)
	if absf(target - cur) < 0.02 and absf(target) < 0.02: return
	pr.sleeping = false
	pr.apply_torque(axis * clampf(GAIN * (target - cur), -limit, limit))

static func sense_wheel(lm: LogicManager, g: Gadget, pr: Prop) -> void:
	var axis := axle_of(g, pr)
	var rev := float(g.cfg.get("reverse", 0.0)) != 0.0
	var fwd := _forward_from(axis, rev)
	lm.set_out(g, "Spin", snappedf(-pr.angular_velocity.dot(axis), 0.1))
	lm.set_out(g, "Speed", snappedf(pr.linear_velocity.dot(fwd), 0.05))

# --- the lever -----------------------------------------------------------------------------------------------
static func _hinge_of(lm: LogicManager, pid: int) -> ConstraintManager.Con:
	var cid: int = int(lm.gadgets[pid].scratch.get("hinge", 0)) if lm.gadgets.has(pid) else 0
	var c: ConstraintManager.Con = lm.world.constraints.cons.get(cid)
	if c != null and c.kind == "axis" and (c.a == pid or c.b == pid): return c
	for id: int in lm.world.constraints.constraints_of(pid):
		var k: ConstraintManager.Con = lm.world.constraints.cons[id]
		if k.kind == "axis": lm.gadgets[pid].scratch["hinge"] = id; return k
	lm.gadgets[pid].scratch.erase("hinge")
	return null

## Angle of the lever from where it hung when its hinge was made, in degrees, about its mount axis. NAN while it has no hinge.
static func lever_angle(lm: LogicManager, g: Gadget, pr: Prop) -> float:
	var c := _hinge_of(lm, g.pid)
	if c == null:
		g.scratch.erase("rest")
		return NAN
	var other := lm.world.props.get_prop(c.b if c.a == g.pid else c.a) if (c.b if c.a == g.pid else c.a) != 0 else null
	var ob := other.global_basis.orthonormalized() if other != null else Basis()
	var rel := ob.inverse() * pr.global_basis.orthonormalized()
	if not g.scratch.has("rest") or int(g.scratch.get("rest_cid", 0)) != c.id:
		g.scratch["rest"] = rel; g.scratch["rest_cid"] = c.id
		g.scratch["axis_local"] = (pr.global_basis.orthonormalized().inverse() * (c.params.axis as Vector3)).normalized()   # the hinge, whichever way it was made
	var dq: Quaternion = ((g.scratch.rest as Basis).inverse() * rel).get_rotation_quaternion()
	var dir: Vector3 = g.scratch.get("axis_local", mount_of(pr.def).dir)
	var ang := rad_to_deg(dq.get_angle())
	if ang > 180.0: ang -= 360.0
	var ax := dq.get_axis()
	return ang * signf(ax.dot(dir)) if ang != 0.0 else 0.0

static func sense_lever(lm: LogicManager, g: Gadget, pr: Prop) -> void:
	var a := lever_angle(lm, g, pr)
	set_lever_mode(g, pr, not is_nan(a))
	if is_nan(a): a = 0.0
	var lim := float(pr.def.get("limit", PartKinds.LEVER_LIMIT))
	var pos := clampf(a / lim, -1.0, 1.0)
	lm.set_out(g, "Angle", snappedf(a, 0.5))
	lm.set_out(g, "Pos", snappedf(pos, 0.02))
	lm.set_out(g, "Pulled", 1.0 if pos > 0.5 else 0.0)

## E on a lever: throw it to the other end.
static func throw_lever(lm: LogicManager, g: Gadget) -> void:
	var a := float(g.outs.get("Pos", 0.0))
	g.scratch["throw"] = {"dir": -1.0 if a > 0.3 else 1.0, "until": lm.clock + LEVER_THROW}

static func drive_lever(lm: LogicManager, g: Gadget, pr: Prop) -> void:
	var t: Variant = g.scratch.get("throw")
	if not (t is Dictionary): return
	if lm.clock > float(t.until): g.scratch.erase("throw"); return
	pr.sleeping = false
	var local: Vector3 = g.scratch.get("axis_local", mount_of(pr.def).dir)
	pr.apply_torque((pr.global_basis * local).normalized() * float(t.dir) * LEVER_TORQUE)

# --- welding a wheel or a lever --------------------------------------------------------------------------------
## The Weld tool joined `a` and `b` (b may be null: a block, with `params.cell`). When exactly one of them is a wheel or a lever the joint is a hinge
## through its mount instead of a rigid weld. Returns the constraint id (0 = refused), or -1 when this is an ordinary weld.
static func mount(world: World, peer: int, a: Prop, b: Prop, params: Dictionary) -> int:
	var am := is_mounting(a)
	var bm := b != null and is_mounting(b)
	if am == bm: return -1
	var part: Prop = a if am else b
	var other: Prop = b if am else a
	var m := mount_of(part.def)
	var prm := {"pos": part.to_global(m.pos), "axis": axle_world(part)}
	if str(part.def.get("gadget", "")) == PartKinds.LEVER: prm["limit"] = float(part.def.get("limit", PartKinds.LEVER_LIMIT))
	if params.has("cell"): prm["cell"] = params.cell
	return world.constraints.add("axis", part.pid, other.pid if other != null else 0, prm, peer)
