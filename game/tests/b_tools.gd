extends Node
## Single-process listen-server test of every tool's server path, limits, undo, breaking, save/load.
## ./gd run -- --host --port=25201 --no-ui --no-save --test=res://tests/b_tools.gd
const T := preload("res://tests/b_util.gd")
var w: World
var me: PlayerInfo

class FakeCombat extends Combat:
	var booms := 0
	func explode(_pos: Vector3, _radius: float, _dmg: float, _by := 0) -> void: booms += 1

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "b_tools"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	# The test floor is at y = 0 under the map: stop the real player from moving our made-up one back to its spawn.
	w.players.process_mode = Node.PROCESS_MODE_DISABLED
	if w.players.get("local") is Node: w.players.local.process_mode = Node.PROCESS_MODE_DISABLED
	me = T.player(1, Vector3.ZERO)
	_no_terrain()
	me.yaw = 0.0; me.pitch = 0.0   # held props follow the view when no aim message came for a while
	me.admin = true
	await _run()
	T.finish(get_tree(), "b_tools")

## The test area lies inside the ground of today's maps: block colliders would stop the aim rays.
func _no_terrain() -> void:
	for b: StaticBody3D in w.find_children("*", "StaticBody3D", true, false):
		if b.get_meta("kind", "") == "block": b.collision_layer = 0

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func spawn(id: String, pos: Vector3, owner := 1, frozen := false) -> Prop:
	return w.props.spawn(id, Transform3D(Basis(), pos), owner, frozen)

func req(tool: String, action: String, prop: Prop = null, pos := Vector3.ZERO, normal := Vector3.UP, f := 1.0) -> void:
	Net.to_server(PropNet.TOOL_REQ, [tool, action, prop.pid if prop else 0, pos if pos != Vector3.ZERO or prop == null else prop.global_position, normal, f])

func aim(dir: Vector3, dist: float) -> void:
	Net.to_server(PropNet.TOOL_AIM, [dir, dist], Proto.CH_INPUT)

func clear_all() -> void:
	w.props.clear_owned_by(1)
	for p: Prop in w.props.props.values(): w.props.remove(p.pid)
	w.props._buckets.clear()

func _run() -> void:
	# --- spawn request path, rate limit, overlap, reach ---
	w.props.request_spawn("proto_box_a", Vector3(0, 0.3, -3), 0.0)
	T.ok(w.props.count_for(1) == 1, "request_spawn spawns one prop")
	for i in 12: w.props.request_spawn("proto_box_a", Vector3(1 + i * 0.5, 0.3, -3), 0.0)
	T.ok(w.props.count_for(1) <= 4, "spawn rate limit: burst of 13 requests gave %d props" % w.props.count_for(1))
	w.props.request_spawn("proto_box_a", Vector3(0, 0.3, -30), 0.0)
	T.ok(w.props.count_for(1) <= 4, "spawn beyond reach refused")
	await wait(1.1)
	var n := w.props.count_for(1)
	w.props.request_spawn("not_a_prop", Vector3(0, 0.3, -3), 0.0)
	T.ok(w.props.count_for(1) == n, "unknown prop id refused")
	w.props.request_undo()
	T.ok(w.props.count_for(1) == n - 1, "undo removes the last spawn")
	clear_all()
	# per-player and global limits
	Config.args["max_props_per_player"] = "5"
	for i in 9:
		w.props._buckets.clear()
		w.props.request_spawn("proto_can_a", Vector3(-4 + i * 0.6, 0.3, -4), 0.0)
	T.ok(w.props.count_for(1) == 5, "per-player limit 5 enforced (%d)" % w.props.count_for(1))
	Config.args.erase("max_props_per_player")
	clear_all()
	Config.args["max_props_total"] = "6"
	for i in 9: spawn("proto_can_a", Vector3(-4 + i * 0.6, 0.3, -4), 0)
	T.ok(w.props.props.size() == 6, "global limit 6 enforced (%d)" % w.props.props.size())
	Config.args.erase("max_props_total")
	clear_all()
	# --- physgun ---
	var a := spawn("proto_box_c", Vector3(0, 0.2, -4))
	await wait(0.6)
	req("physgun", "primary", a, a.global_position)
	T.ok(a.held_by == 1 and w.tools.holding(1) == a.pid, "physgun grabs a prop")
	aim(Vector3(0, 0, -1), 6.0)
	await wait(1.2)
	T.ok(a.global_position.distance_to(Vector3(0, 1.62, -6)) < 0.4, "physgun holds the prop at the aim target: %s" % a.global_position)
	for i in 12:
		aim(Vector3(1, 0, -1).normalized(), 9.0)
		await wait(0.1)
	T.ok(a.global_position.distance_to(Vector3(0, 1.62, 0) + Vector3(1, 0, -1).normalized() * 9.0) < 0.5, "wheel distance and direction followed %s" % a.global_position)
	req("physgun", "secondary")
	T.ok(a.held_by == 0 and not a.user_frozen, "RMB releases at once and eases the prop to a stop first")
	await wait(0.5)
	T.ok(a.user_frozen and a.gravity_scale == 1.0, "...then freezes it")
	var p1 := a.global_position
	await wait(0.5)
	T.ok(a.global_position.distance_to(p1) < 0.01, "frozen prop stays put")
	req("physgun", "reload", a)
	T.ok(not a.user_frozen, "R unfreezes")
	await wait(1.5)
	T.ok(a.global_position.y < 1.0, "unfrozen prop falls back to the floor")
	# physgun on frozen prop unfreezes it for the move
	w.props.set_user_frozen(a, true)
	req("physgun", "primary", a)
	T.ok(not a.user_frozen and a.held_by == 1, "grabbing a frozen prop unfreezes it")
	Net.to_server(PropNet.TOOL_REQ, ["physgun", "release", 0, Vector3.ZERO, Vector3.UP, 1.0])
	T.ok(a.held_by == 0, "release request drops the prop")
	# release on death
	req("physgun", "primary", a)
	me.alive = false
	await wait(0.2)
	T.ok(a.held_by == 0 and w.tools.holding(1) == 0, "death releases the held prop")
	me.alive = true
	# ownership
	var other := spawn("proto_box_a", Vector3(2, 0.3, -3), 77)
	me.admin = false
	req("physgun", "primary", other)
	T.ok(other.held_by == 0, "non-owner cannot grab someone else's prop")
	req("remover", "primary", other)
	T.ok(w.props.get_prop(other.pid) != null, "non-owner cannot remove someone else's prop")
	me.admin = true
	req("remover", "primary", other)
	T.ok(w.props.get_prop(other.pid) == null, "admin may remove it (remover primary)")
	# out of range
	var far := spawn("proto_box_a", Vector3(0, 0.3, -90))
	req("physgun", "primary", far)
	T.ok(far.held_by == 0, "physgun range limit 60 m")
	w.props.remove(far.pid)
	# --- gravgun ---
	var g := spawn("proto_barrel_a", Vector3(0, 0.4, -4))
	await wait(0.6)
	req("gravgun", "secondary", g, g.global_position)
	T.ok(g.held_by == 1 and g.held_kind == "gravgun", "gravgun picks a barrel (31 kg)")
	aim(Vector3(0, 0, -1), 2.6)
	await wait(1.0)
	T.ok(g.global_position.distance_to(Vector3(0, 1.62, -2.6)) < 0.5, "gravgun holds 2.6 m ahead: %s" % g.global_position)
	aim(Vector3(0, 0, -1), 2.6)
	req("gravgun", "primary")
	await wait(0.15)
	T.ok(g.held_by == 0 and g.linear_velocity.z < -5.0, "gravgun LMB punts (v=%s)" % g.linear_velocity)
	T.ok(g.last_toucher == 1, "punted prop credits the thrower")
	var heavy := spawn("proto_primitive_cube_small", Vector3(3, 0.8, -4))
	req("gravgun", "secondary", heavy, heavy.global_position)
	T.ok(heavy.held_by == 0, "gravgun refuses a 270 kg prop")
	await wait(2.0)
	# --- weld / rope / axis ---
	clear_all()
	var b1 := spawn("proto_box_c", Vector3(0, 0.2, -4))
	var b2 := spawn("proto_box_c", Vector3(0.8, 0.2, -4))
	var b3 := spawn("proto_box_c", Vector3(1.6, 0.2, -4))
	await wait(0.6)
	req("weld", "primary", b1, b1.global_position)
	req("weld", "primary", b2, b2.global_position)
	T.ok(w.constraints.cons.size() == 1, "weld: two clicks create one constraint")
	T.ok(w.constraints.connected_props(b1.pid).has(b2.pid), "connected_props lists the welded prop")
	req("weld", "primary", b2, b2.global_position)
	req("weld", "primary", b2, b2.global_position)
	T.ok(w.constraints.cons.size() == 1, "weld to the same prop refused")
	req("weld", "reload")
	req("rope", "primary", b2, b2.global_position)
	req("rope", "primary", b3, b3.global_position)
	T.ok(w.constraints.cons.size() == 2, "rope created")
	req("axis", "primary", b3, b3.global_position, Vector3.UP)
	req("axis", "primary", null, Vector3(1.6, 0.0, -4.3))
	T.ok(w.constraints.cons.size() == 3, "axis to the world created")
	T.ok(w.constraints.get_children().filter(func(n): return n is Joint3D).size() == 2, "weld and axis create exactly two joints")
	# weld holds: drag b1 with the physgun, b2 follows
	req("physgun", "primary", b1, b1.global_position)
	aim(Vector3(0, 0.3, -1).normalized(), 5.0)
	await wait(1.5)
	T.ok(b2.global_position.distance_to(b1.global_position) < 0.95, "welded prop follows (gap %.2f)" % b2.global_position.distance_to(b1.global_position))
	Net.to_server(PropNet.TOOL_REQ, ["physgun", "release", 0, Vector3.ZERO, Vector3.UP, 1.0])
	await wait(0.5)
	# remover secondary strips constraints
	req("remover", "secondary", b2, b2.global_position)
	T.ok(w.constraints.connected_props(b2.pid).size() == 1, "remover RMB removes constraints")
	T.ok(w.props.get_prop(b2.pid) != null, "remover RMB keeps the prop")
	# undo of constraints
	req("weld", "primary", b1, b1.global_position)
	req("weld", "primary", b2, b2.global_position)
	var c0 := w.constraints.cons.size()
	w.props.request_undo()
	T.ok(w.constraints.cons.size() == c0 - 1, "undo removes the last weld")
	# frozen both -> weld refused
	w.props.set_user_frozen(b1, true); w.props.set_user_frozen(b2, true)
	var c1 := w.constraints.cons.size()
	req("weld", "primary", b1, b1.global_position)
	req("weld", "primary", b2, b2.global_position)
	T.ok(w.constraints.cons.size() == c1, "welding two frozen props is refused")
	w.props.set_user_frozen(b1, false); w.props.set_user_frozen(b2, false)
	# --- thruster ---
	clear_all()
	var t := spawn("proto_box_c", Vector3(0, 0.2, -4))
	await wait(0.6)
	req("thruster", "primary", t, t.global_position + Vector3(0, -0.15, 0), Vector3.DOWN, 1.5)
	T.ok(w.constraints.count_kind(1, "thruster") == 1, "thruster placed")
	Net.to_server(PropNet.THRUST, [true])
	await wait(0.6)
	T.ok(t.global_position.y > 2.0, "thruster lifts the prop (y=%.2f)" % t.global_position.y)
	Net.to_server(PropNet.THRUST, [false])
	await wait(4.0)
	T.ok(t.global_position.y < 1.0, "thruster off: prop falls back")
	for i in 10:
		w.props._buckets.clear(); w.tools._bucket.clear()
		req("thruster", "primary", t, t.global_position, Vector3.UP)
	T.ok(w.constraints.count_kind(1, "thruster") == 8, "max 8 thrusters per player (%d)" % w.constraints.count_kind(1, "thruster"))
	# --- paint + undo ---
	w.tools._bucket.clear()
	req("paint", "primary", t, t.global_position, Vector3.UP, 5.0)
	T.ok(t.tint == 5, "paint sets the tint")
	req("paint", "secondary", t)
	T.ok(t.tint == 0, "paint RMB clears the tint")
	w.props.request_undo()
	T.ok(t.tint == 5, "undo restores the previous tint")
	# --- remover primary frees joints first ---
	req("remover", "primary", t)
	T.ok(w.props.get_prop(t.pid) == null and w.constraints.cons.is_empty() and w.constraints.get_child_count() == 0, "removing a prop removes its thrusters")
	# --- weld stiffness: a 5-box cantilever welded to the world ---
	clear_all()
	var chain: Array[Prop] = []
	for i in 5: chain.append(spawn("proto_box_c", Vector3(i * 0.62, 2.0, -4)))
	w.constraints.add("weld", chain[0].pid, 0, {"pos": chain[0].global_position}, 1)
	for i in 4: w.constraints.add("weld", chain[i].pid, chain[i + 1].pid, {"pos": (chain[i].global_position + chain[i + 1].global_position) * 0.5}, 1)
	await wait(3.0)
	var sag := 0.0
	for i in 5: sag = maxf(sag, chain[i].global_position.distance_to(Vector3(i * 0.62, 2.0, -4)))
	T.ok(sag < 0.25, "welded cantilever of 5 boxes sags %.3f m" % sag)
	# --- random removal order, zero orphans ---
	clear_all()
	var ps: Array[Prop] = []
	for i in 14: ps.append(spawn("proto_box_c", Vector3((i % 5) * 0.7 - 1.5, 0.2 + (i / 5) * 0.35, -4)))
	for i in 13:
		w.constraints.add(["weld", "rope", "axis"][i % 3], ps[i].pid, ps[i + 1].pid, {"pos": ps[i].global_position, "axis": Vector3.UP}, 1)
	w.constraints.add("rope", ps[0].pid, 0, {}, 1); w.constraints.add("thruster", ps[3].pid, 0, {}, 1)
	await wait(0.5)
	var order := range(14); order.shuffle()
	for i in order: w.props.remove(ps[i].pid)
	T.ok(w.constraints.cons.is_empty() and w.constraints.get_child_count() == 0 and w.constraints._adj.is_empty(), "random-order removal leaves no constraints or joints")
	# --- breaking and explosives ---
	clear_all()
	var fake := FakeCombat.new()
	w.combat = fake
	var barrel := spawn("proto_barrel_c", Vector3(0, 0.4, -4))
	var crate := spawn("proto_box_a", Vector3(2, 0.2, -4))
	await wait(0.5)
	w.props.damage(crate, 1000.0, 1)
	T.ok(w.props.get_prop(crate.pid) == null and fake.booms == 0, "a crate breaks without exploding")
	w.props.damage(barrel, 1000.0, 1)
	T.ok(w.props.get_prop(barrel.pid) == null and fake.booms == 1, "an explosive barrel calls combat.explode")
	var hit := spawn("proto_box_a", Vector3(-2, 14.0, -4))
	var hit_pid := hit.pid
	hit.linear_velocity = Vector3(0, -40, 0)
	await wait(1.0)
	T.ok(w.props.get_prop(hit_pid) == null, "a hard impact breaks a light prop")
	var tough := spawn("proto_pallet_large", Vector3(-6, 14.0, -4))
	tough.linear_velocity = Vector3(0, -40, 0)
	await wait(1.5)
	T.ok(w.props.get_prop(tough.pid) != null, "a heavy prop survives the same impact")
	# fall-out
	var lost := spawn("proto_can_a", Vector3(8, 0.3, -4))
	var lost_pid := lost.pid
	lost.global_position = Vector3(8, -30, -4)
	await wait(0.4)
	T.ok(w.props.get_prop(lost_pid) == null, "props below y=-20 are removed")
	# --- per-player constraint limit ---
	clear_all()
	var lim := spawn("proto_box_c", Vector3(0, 0.2, -4))
	for i in 45: w.constraints.add("rope", lim.pid, 0, {"lb": Vector3(0, 5, -4)}, 1)
	T.ok(w.constraints.count_owned(1) == 40, "per-player constraint limit 40 (%d)" % w.constraints.count_owned(1))
	# --- client handlers ---
	clear_all()
	var ph := w.handler_for("prop:proto_box_c") as PropHandler
	var th := w.handler_for("tool:physgun") as ToolHandler
	ph.select("prop:proto_box_c")
	ph.aim_override = {"from": Vector3(0, 1.62, 0), "dir": Vector3(0, -0.3, -1)}
	ph.tick(0.016, {})
	T.ok(ph.ghost != null and ph.ghost.visible, "prop ghost follows the aim point")
	ph.primary(true)
	T.ok(w.props.count_for(1) == 1, "PropHandler LMB spawns the prop")
	var hp: Prop = w.props.props.values()[0]
	T.ok(absf(hp.global_position.y - 0.17) < 0.05, "ghost position rests the prop on the floor (y=%.2f)" % hp.global_position.y)
	ph.reload(true)
	T.ok(absf(ph.yaw - PI / 4.0) < 0.001, "R rotates the ghost 45 degrees")
	await wait(0.6)
	ph.secondary(true)
	T.ok(w.props.count_for(1) == 2 and w.props.props.values().any(func(p: Prop) -> bool: return p.user_frozen), "RMB spawns a frozen prop")
	ph.deselect()
	await wait(1.0)
	_no_terrain()
	th.select("tool:physgun")
	th.aim_override = {"from": Vector3(0, 1.62, 0), "dir": (hp.global_position - Vector3(0, 1.62, 0)).normalized()}
	th.primary(true)
	T.ok(w.tools.holding(1) != 0 and th.holding, "ToolHandler physgun LMB grabs through the aim ray")
	var d0 := th.dist
	T.ok(th.wheel(1) and th.dist > d0, "wheel changes the hold distance")
	th.tick(0.05, {})
	th.primary(false)
	await wait(0.1)
	T.ok(w.tools.holding(1) == 0, "ToolHandler physgun release")
	th.select("tool:paint")
	th.reload(true)
	T.ok(th.paint_index == 2, "paint R cycles the colour")
	th.deselect()
	# --- save / load ---
	clear_all()
	var s1 := spawn("proto_box_c", Vector3(0, 0.2, -4))
	var s2 := spawn("proto_box_c", Vector3(0.8, 0.2, -4), 1, true)
	w.props.set_tint(s1, 3)
	w.constraints.add("rope", s1.pid, s2.pid, {}, 1)
	w.constraints.add("thruster", s1.pid, 0, {"dir": Vector3.UP}, 1)
	var data := w.props.save_data()
	T.ok(data.size() == 4, "save_data has 2 props and 2 constraints")
	clear_all()
	w.props.load_data(data)
	T.ok(w.props.props.size() == 2 and w.constraints.cons.size() == 2, "load_data restores props and constraints")
	var tints := w.props.props.values().map(func(p: Prop) -> int: return p.tint)
	T.ok(3 in tints, "tint survives a save")
	# --- cleanup request & player_left ---
	Config.args["disconnect_cleanup"] = "1.5"
	var o2 := spawn("proto_can_a", Vector3(3, 0.3, -3), 55).pid
	w.props.player_left(55)
	await wait(2.8)
	T.ok(w.props.get_prop(o2) == null, "a departed player's props are removed after the timeout")
	w.props.request_cleanup()
	T.ok(w.props.count_for(1) == 0, "request_cleanup removes my props")
	w.combat = null
	fake.free()
