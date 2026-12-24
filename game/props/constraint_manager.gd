class_name ConstraintManager
extends Node3D
## OWNER B. Welds (locked 6DOF joints), axes (hinge joints), ropes (spring-damper forces) and thrusters.
## The server owns the physics; clients keep the same table for visuals and connected_props().
const KINDS := ["weld", "rope", "axis", "thruster"]
const ROPE_K := 60.0       ## stiffness per kg (1/s^2)
const ROPE_C := 10.0       ## damping per kg (1/s)
const ROPE_MAX_ACC := 500.0
const THRUST_ACC := 22.0   ## m/s^2 per unit of power, applied to the whole connected group's mass
const MAX_THRUSTERS := 8

class Con extends RefCounted:
	var id := 0
	var kind := ""
	var a := 0
	var b := 0
	var owner := 0
	var params := {}
	var joint: Joint3D
	var vis: Node3D
	var flame: Node3D
	var local_xf := Transform3D.IDENTITY   ## thruster and axis pieces: where they sit on prop a, kept to put them on the drawn pose
	var shifted := false
	var rest := 0.0

signal added(owner: int)   ## server: a constraint was made (owner 0 = the map or the server itself)
signal removed             ## server: a constraint was taken away (a tool, a break, a block that held it)
var cons := {}      ## cid -> Con
var world: World
var limit := 40
var _adj := {}      ## pid -> Array[cid] for two-body constraints
var _next := 1
var _server := false

func setup(w: World) -> void:
	world = w
	_server = Net.is_server()
	limit = int(Config.sv("max_constraints_per_player", 40))
	Net.on_client(PropNet.CON_ADD, _cl_add)
	Net.on_client(PropNet.CON_DEL, _cl_del)
	if _server: w.voxels.block_changed.connect(_block_changed)

func has(cid: int) -> bool: return cons.has(cid)
func count_owned(peer: int) -> int:
	var n := 0
	for c: Con in cons.values(): if c.owner == peer: n += 1
	return n

func count_kind(peer: int, kind: String) -> int:
	var n := 0
	for c: Con in cons.values(): if c.owner == peer and c.kind == kind: n += 1
	return n

## server. b = 0 means the world. Returns 0 if refused.
func add(kind: String, a: int, b: int, params: Dictionary, owner := 0) -> int:
	if not _server or kind not in KINDS: return 0
	var pa: Prop = world.props.get_prop(a)
	var pb: Prop = world.props.get_prop(b) if b != 0 else null
	if pa == null or (b != 0 and pb == null) or a == b: return 0
	if owner > 0 and count_owned(owner) >= limit: return 0
	if kind == "weld" and pa.freeze and (pb == null or pb.freeze): return 0
	var c := Con.new()
	c.id = _next; _next += 1
	c.kind = kind; c.a = a; c.b = b; c.owner = owner; c.params = _normalise(kind, params, pa, pb)
	if kind == "weld" or kind == "axis": _make_joint(c, pa, pb)
	cons[c.id] = c
	if kind != "thruster":
		_link(a, c.id)
		if b != 0: _link(b, c.id)
	Net.broadcast(PropNet.CON_ADD, [[_entry(c)]])
	added.emit(owner)
	_make_visual(c)
	for p in [pa, pb]:
		if p != null and not p.freeze: p.sleeping = false
	return c.id

func _entry(c: Con) -> Array: return [c.id, c.kind, c.a, c.b, c.owner, c.params]

func _normalise(kind: String, prm: Dictionary, pa: Prop, pb: Prop) -> Dictionary:
	var out := {}
	match kind:
		"weld": out.pos = prm.get("pos", pa.global_position)
		"axis":
			out.pos = prm.get("pos", pa.global_position)
			var n: Vector3 = prm.get("axis", Vector3.UP)
			out.axis = n.normalized() if n.length() > 0.001 else Vector3.UP
			if prm.has("limit"): out.limit = clampf(float(prm.limit), 5.0, 170.0)   # degrees to each side of where the hinge was made (levers)
		"rope":
			out.la = prm.get("la", Vector3.ZERO)
			out.lb = prm.get("lb", pb.to_local(pa.global_position) if pb else pa.global_position)
			var wa := pa.to_global(out.la)
			var wb := pb.to_global(out.lb) if pb else (out.lb as Vector3)
			out.len = maxf(float(prm.get("len", wa.distance_to(wb))), 0.3)
		"thruster":
			out.pos = prm.get("pos", Vector3.ZERO)
			var dir: Vector3 = prm.get("dir", Vector3.UP)
			out.dir = dir.normalized() if dir.length() > 0.001 else Vector3.UP
			out.power = clampf(float(prm.get("power", 1.0)), 0.25, 3.0)
	if prm.has("cell"): out.cell = prm.cell
	return out

func _make_joint(c: Con, pa: Prop, pb: Prop) -> void:
	var j: Joint3D
	var at: Vector3 = c.params.pos
	var basis := Basis()
	if c.kind == "weld":
		var g := Generic6DOFJoint3D.new()
		for ax in ["x", "y", "z"]:
			g.call("set_flag_" + ax, Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
			g.call("set_flag_" + ax, Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
			g.call("set_param_" + ax, Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
			g.call("set_param_" + ax, Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.0)
			g.call("set_param_" + ax, Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, 0.0)
			g.call("set_param_" + ax, Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, 0.0)
		j = g
	else:
		j = HingeJoint3D.new()
		var n: Vector3 = c.params.axis
		var up := Vector3.RIGHT if absf(n.y) > 0.99 else Vector3.UP
		basis = Basis.looking_at(-n, up)   # joint local +Z = axis
	j.exclude_nodes_from_collision = true
	if c.kind == "axis" and float(c.params.get("limit", 0.0)) > 0.0:
		var hj := j as HingeJoint3D
		hj.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
		hj.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, deg_to_rad(float(c.params.limit)))
		hj.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, -deg_to_rad(float(c.params.limit)))
	add_child(j)
	j.global_transform = Transform3D(basis, at)
	j.node_a = j.get_path_to(pa)
	if pb != null: j.node_b = j.get_path_to(pb)
	c.joint = j

func _link(pid: int, cid: int) -> void:
	var l: Array = _adj.get_or_add(pid, [])
	l.append(cid)

func _unlink(pid: int, cid: int) -> void:
	var l: Array = _adj.get(pid, [])
	l.erase(cid)
	if l.is_empty(): _adj.erase(pid)

## server and client: drop one constraint. Joints leave the tree before anything else is freed.
func _drop(cid: int) -> void:
	var c: Con = cons.get(cid)
	if c == null: return
	cons.erase(cid)
	if c.joint != null and is_instance_valid(c.joint):
		remove_child(c.joint); c.joint.queue_free()
	if c.vis != null and is_instance_valid(c.vis):
		if c.vis.get_parent(): c.vis.get_parent().remove_child(c.vis)
		c.vis.queue_free()
	if c.kind != "thruster":
		_unlink(c.a, cid)
		if c.b != 0: _unlink(c.b, cid)

func remove(cid: int) -> void:
	if not cons.has(cid): return
	_drop(cid)
	Net.broadcast(PropNet.CON_DEL, [cid])
	removed.emit()

## server: joints and ropes go first, then the caller frees the body
func remove_for_prop(pid: int) -> void:
	for cid: int in cons.keys():
		var c: Con = cons.get(cid)
		if c != null and (c.a == pid or c.b == pid): remove(cid)

## server
func remove_owned_by(peer: int) -> void:
	for cid: int in cons.keys():
		var c: Con = cons.get(cid)
		if c != null and c.owner == peer: remove(cid)

func _block_changed(cell: Vector3i, _old: int, new: int, _by: int) -> void:
	if new != 0: return
	for cid: int in cons.keys():
		var c: Con = cons.get(cid)
		if c != null and c.b == 0 and c.params.get("cell", Vector3i(-999999, 0, 0)) == cell: remove(cid)

## server
func sync_to(peer: int) -> void:
	var list: Array = cons.values()
	for i in range(0, list.size(), 40):
		var entries := []
		for c: Con in list.slice(i, i + 40): entries.append(_entry(c))
		Net.send(peer, PropNet.CON_ADD, [entries])

## pids welded/roped/hinged together with this one, including itself
func connected_props(pid: int) -> Array:
	var seen := {pid: true}
	var queue := [pid]
	while not queue.is_empty():
		var cur: int = queue.pop_back()
		for cid: int in _adj.get(cur, []):
			var c: Con = cons.get(cid)
			if c == null: continue
			for o in [c.a, c.b]:
				if o != 0 and not seen.has(o): seen[o] = true; queue.append(o)
	return seen.keys()

func constraints_of(pid: int) -> Array:
	var out := []
	for c: Con in cons.values(): if c.a == pid or c.b == pid: out.append(c.id)
	return out

# --- physics ------------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	if not _server: return
	RopeCut.burn(self, dt)
	for c: Con in cons.values():
		if c.kind == "rope": _rope(c, dt)
		elif c.kind == "thruster": _thruster(c)

## Spring-damper that only pulls. Bodies at rest on a taut rope are put to sleep so a hanging contraption costs no bandwidth.
func _rope(c: Con, dt: float) -> void:
	var pa: Prop = world.props.get_prop(c.a)
	var pb: Prop = world.props.get_prop(c.b) if c.b != 0 else null
	if pa == null: return
	var da := pa.freeze
	var db := pb == null or pb.freeze
	if da and db: return
	var sa := da or pa.sleeping
	var sb := db or pb.sleeping
	if sa and sb: return
	var wa: Vector3 = pa.to_global(c.params.la)
	var wb: Vector3 = pb.to_global(c.params.lb) if pb else c.params.lb
	var d := wb - wa
	var dist := d.length()
	var stretch := dist - float(c.params.len)
	if stretch <= 0.0 or dist < 0.001:
		c.rest = 0.0; return
	if (sa or sb) and stretch < 0.35: return   # the sleeping end only wakes when pulled hard
	var n := d / dist
	var va := pa.linear_velocity + pa.angular_velocity.cross(wa - pa.global_position)
	var vb := Vector3.ZERO
	if pb: vb = pb.linear_velocity + pb.angular_velocity.cross(wb - pb.global_position)
	var sep := (vb - va).dot(n)
	var meff := pa.mass
	if da: meff = pb.mass
	elif not db: meff = pa.mass * pb.mass / (pa.mass + pb.mass)
	var f := minf(meff * (ROPE_K * stretch + ROPE_C * maxf(sep, 0.0)), meff * ROPE_MAX_ACC)
	var still := (da or pa.linear_velocity.length_squared() < 0.0025) and (db or pb.linear_velocity.length_squared() < 0.0025)
	c.rest = c.rest + dt if still else 0.0
	if c.rest > 1.5:
		c.rest = 0.0
		if not da: pa.sleeping = true
		if not db: pb.sleeping = true
		return
	if not da:
		pa.sleeping = false
		pa.apply_force(n * f, wa - pa.global_position)
	if not db:
		pb.sleeping = false
		pb.apply_force(-n * f, wb - pb.global_position)

func _thruster(c: Con) -> void:
	if not world.tools.is_thrusting(c.owner): return
	var p: Prop = world.props.get_prop(c.a)
	if p == null or p.freeze or not world.factory.runs_at(p.global_position): return
	var m := 0.0
	for pid: int in connected_props(c.a):
		var o: Prop = world.props.get_prop(pid)
		if o: m += o.mass
	var f := minf(m * THRUST_ACC * float(c.params.power), m * 60.0)
	p.sleeping = false
	p.apply_force(p.global_transform.basis * (c.params.dir as Vector3) * f, p.global_transform.basis * (c.params.pos as Vector3))

## client: show or hide the flames of a player's thrusters
func set_thrusting(peer: int, on: bool) -> void:
	for c: Con in cons.values():
		if c.kind == "thruster" and c.owner == peer and c.flame != null: c.flame.visible = on

# --- persistence ---------------------------------------------------------------------
func save_data() -> Array:
	var out := []
	for c: Con in cons.values():
		out.append({"t": "con", "k": c.kind, "a": c.a, "b": c.b, "p": c.params.duplicate()})
	return out

func load_data(d: Array, map: Dictionary) -> void:
	for e: Variant in d:
		if not (e is Dictionary) or e.get("t", "") != "con" or not (e.has("a") and e.has("b") and e.has("k") and e.get("p") is Dictionary): continue
		var a: int = map.get(int(e.a), 0)
		var b: int = map.get(int(e.b), 0) if int(e.b) != 0 else 0
		if a == 0 or (int(e.b) != 0 and b == 0): continue
		add(e.k, a, b, e.p, 0)

# --- client ---------------------------------------------------------------------------
func _cl_add(d: Array) -> void:
	if _server: return
	for e: Array in d[0]:
		if cons.has(e[0]): continue
		var c := Con.new()
		c.id = e[0]; c.kind = e[1]; c.a = e[2]; c.b = e[3]; c.owner = e[4]; c.params = e[5]
		cons[c.id] = c
		if c.kind != "thruster":
			_link(c.a, c.id)
			if c.b != 0: _link(c.b, c.id)
		_make_visual(c)

func _cl_del(d: Array) -> void:
	if _server: return
	_drop(d[0])

func _mat(color: Color, emissive := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = color; m.roughness = 0.6
	if emissive:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

func _make_visual(c: Con) -> void:
	if Net.is_dedicated(): return
	var pa: Prop = world.props.get_prop(c.a)
	if pa == null: return
	match c.kind:
		"rope":
			var mi := MeshInstance3D.new()
			var cy := CylinderMesh.new(); cy.top_radius = 0.025; cy.bottom_radius = 0.025; cy.height = 1.0; cy.radial_segments = 6; cy.rings = 1
			cy.material = _mat(Color(0.55, 0.38, 0.2))
			mi.mesh = cy
			add_child(mi)
			c.vis = mi
		"thruster":
			var root := Node3D.new()
			var dir: Vector3 = c.params.dir
			var up := Vector3.RIGHT if absf(dir.y) > 0.99 else Vector3.UP
			var out_dir := -dir    # nozzle faces away from the push
			var basis := Basis.looking_at(out_dir, up)
			root.transform = Transform3D(basis, c.params.pos)
			var noz := MeshInstance3D.new()
			var cm := CylinderMesh.new(); cm.top_radius = 0.1; cm.bottom_radius = 0.14; cm.height = 0.22; cm.material = _mat(Color(0.25, 0.27, 0.3))
			noz.mesh = cm
			noz.transform = Transform3D(Basis.from_euler(Vector3(-PI / 2, 0, 0)), Vector3(0, 0, -0.11))
			root.add_child(noz)
			var fl := MeshInstance3D.new()
			var fm := CylinderMesh.new(); fm.top_radius = 0.0; fm.bottom_radius = 0.1; fm.height = 0.75; fm.material = _mat(Color(1.0, 0.55, 0.12), true)
			fl.mesh = fm
			fl.transform = Transform3D(Basis.from_euler(Vector3(-PI / 2, 0, 0)), Vector3(0, 0, -0.22 - 0.375))
			fl.visible = false
			root.add_child(fl)
			pa.add_child(root)
			c.vis = root; c.flame = fl; c.local_xf = root.transform
		"axis":
			var root := Node3D.new()
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new(); cm.top_radius = 0.07; cm.bottom_radius = 0.07; cm.height = 0.3; cm.material = _mat(Color(0.9, 0.75, 0.2))
			mi.mesh = cm
			var n: Vector3 = c.params.axis
			var up := Vector3.RIGHT if absf(n.y) > 0.99 else Vector3.UP
			var wb := Basis.looking_at(n, up)   # -Z along axis; cylinder Y must match the axis
			root.add_child(mi)
			pa.add_child(root)
			root.global_transform = Transform3D(wb * Basis.from_euler(Vector3(PI / 2, 0, 0)), c.params.pos)
			c.vis = root; c.local_xf = root.transform

## Pieces are drawn on the pose that is shown (Prop.shown_xf), not on the physics tick: the host draws a moving body interpolated, and a rope end or a
## flame that followed the tick sat up to 14 cm off the box at 15 m/s.
func _process(_dt: float) -> void:
	if Net.is_dedicated(): return
	for c: Con in cons.values():
		if c.vis == null or not is_instance_valid(c.vis): continue
		var pa: Prop = world.props.get_prop(c.a)
		if c.kind != "rope":
			if pa == null or c.kind == "weld": continue
			if pa.is_smoothed(): c.vis.global_transform = pa.shown_xf() * c.local_xf; c.shifted = true
			elif c.shifted: c.vis.transform = c.local_xf; c.shifted = false   # at rest: the child of the body again
			continue
		var pb: Prop = world.props.get_prop(c.b) if c.b != 0 else null
		if pa == null or (c.b != 0 and pb == null): c.vis.visible = false; continue
		var wa: Vector3 = pa.shown_xf() * (c.params.la as Vector3)
		var wb: Vector3 = pb.shown_xf() * (c.params.lb as Vector3) if pb else c.params.lb
		var d := wb - wa
		var len := d.length()
		c.vis.visible = len > 0.01
		if len < 0.01: continue
		var y := d / len
		var x := y.cross(Vector3.UP if absf(y.y) < 0.99 else Vector3.RIGHT).normalized()
		var z := x.cross(y)
		c.vis.global_transform = Transform3D(Basis(x, y * len, z), (wa + wb) * 0.5)
