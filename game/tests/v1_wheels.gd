extends Node
## V1 machine parts: wheels welded to any prop (a pallet, a sofa) with the real Weld tool path, driven and steered by wires; a control seat on
## the machine drives it; a lever on a hinge. Listen host.
## ./gd run -- --host --map=void --port=33600 --no-ui --no-save --test=res://tests/v1_wheels.gd
const T := preload("res://tests/b_util.gd")
var w: World
var lm: LogicManager
var me: PlayerInfo

func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "v1_wheels"))
	await get_tree().process_frame
	w = Game.world; lm = w.logic
	T.add_floor(w)
	w.players.process_mode = Node.PROCESS_MODE_DISABLED
	if w.players.get("local") is Node: w.players.local.process_mode = Node.PROCESS_MODE_DISABLED
	me = T.player(1, Vector3(0, 0.05, 8))
	me.admin = true
	me.yaw = 0.0; me.pitch = 0.0
	await _pallet()
	await _sofa_seat()
	await _lever()
	T.finish(get_tree(), "v1_wheels")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func spawn(id: String, pos: Vector3, yaw := 0.0) -> Prop:
	return w.props.spawn(id, Transform3D(Basis(Vector3.UP, yaw), pos), 1, false)

func req(tool: String, action: String, prop: Prop = null, pos := Vector3.ZERO, normal := Vector3.UP) -> void:
	Net.to_server(PropNet.TOOL_REQ, [tool, action, prop.pid if prop else 0, pos if pos != Vector3.ZERO or prop == null else prop.global_position, normal, 1.0])

func wire(a: Prop, out: String, b: Prop, inn: String) -> void:
	var e := lm.add_wire(a.pid, out, b.pid, inn)
	T.ok(e == "", "wire %d.%s -> %d.%s %s" % [a.pid, out, b.pid, inn, e])

func weld_wheels(body: Prop, spots: Array) -> Array[Prop]:
	var out: Array[Prop] = []
	for s: Vector3 in spots:
		var wh := spawn("gadget_wheel", s)
		out.append(wh)
		req("weld", "primary", wh)
		req("weld", "primary", body)
	return out

func _pallet() -> void:
	var pal := spawn("proto_pallet_small", Vector3(0, 0.62, 0))
	var wheels := weld_wheels(pal, [Vector3(-0.95, 0.3, -0.5), Vector3(0.95, 0.3, -0.5), Vector3(-0.95, 0.3, 0.5), Vector3(0.95, 0.3, 0.5)])
	var axes := 0
	for c: ConstraintManager.Con in w.constraints.cons.values():
		if c.kind == "axis" and absf(absf(c.params.axis.x) - 1.0) < 0.01: axes += 1
	T.ok(axes == 4, "welding a wheel to a pallet makes a hinge through its axle: %d axes along X" % axes)
	T.ok(w.constraints.cons.values().all(func(c: ConstraintManager.Con) -> bool: return c.kind != "weld"), "no rigid weld was made")
	await wait(1.0)
	var btn := spawn("gadget_toggle", Vector3(3, 0.3, 0))
	var steer := spawn("gadget_toggle", Vector3(3, 0.3, 1))
	var brake := spawn("gadget_toggle", Vector3(3, 0.3, 2))
	for wh: Prop in wheels:
		wire(btn, "Out", wh, "Drive"); wire(steer, "Out", wh, "Steer"); wire(brake, "Out", wh, "Brake")
	var z0 := pal.global_position.z
	lm.set_out(lm.gadgets[btn.pid], "Out", 1.0)
	await wait(2.5)
	var dz := pal.global_position.z - z0
	T.ok(dz < -4.0 and absf(pal.global_position.x) < 0.8, "a button drives the pallet forward (-Z): %.1f m, sideways %.2f" % [dz, pal.global_position.x])
	var sp := float(lm.gadgets[wheels[0].pid].outs.get("Speed", 0.0))
	T.ok(sp > 2.0 and sp < 8.0, "the wheel reports the machine's speed (%.1f m/s)" % sp)
	var yaw0 := pal.global_rotation.y
	lm.set_out(lm.gadgets[steer.pid], "Out", 1.0)
	await wait(2.0)
	var turned := angle_difference(yaw0, pal.global_rotation.y)
	T.ok(absf(turned) > 0.5 and turned < 0.0, "Steer 1 turns it to the right (%.2f rad, negative = clockwise seen from above)" % turned)
	# the wheels at the leading end swing their picture into the bend (vehicles/wheel_pivot.gd), the others stay straight
	var yaw_of := func(wh: Prop) -> float:
		var ax: Vector3 = wh._visual.global_basis.x
		return angle_difference(atan2(-pal.global_basis.x.z, pal.global_basis.x.x), atan2(-ax.z, ax.x))
	var front_yaw := (float(yaw_of.call(wheels[0])) + float(yaw_of.call(wheels[1]))) * 0.5
	var rear_yaw := (absf(yaw_of.call(wheels[2])) + absf(yaw_of.call(wheels[3]))) * 0.5
	T.ok(front_yaw < -0.3 and front_yaw > -0.6 and rear_yaw < 0.05, "the front wheels are drawn pivoted into the right turn (%.2f rad), the rear ones straight (%.2f)" % [front_yaw, rear_yaw])
	lm.set_out(lm.gadgets[steer.pid], "Out", 0.0)
	lm.set_out(lm.gadgets[btn.pid], "Out", 0.0)
	lm.set_out(lm.gadgets[brake.pid], "Out", 1.0)
	await wait(2.0)
	T.ok(pal.linear_velocity.length() < 0.4, "Brake stops it (%.2f m/s)" % pal.linear_velocity.length())
	lm.set_out(lm.gadgets[brake.pid], "Out", 0.0)
	lm.set_out(lm.gadgets[btn.pid], "Out", -1.0)
	var fwd0 := -pal.global_basis.z
	var p0 := pal.global_position
	await wait(2.0)
	T.ok((pal.global_position - p0).dot(fwd0) < -2.0, "negative Drive reverses")
	lm.set_out(lm.gadgets[btn.pid], "Out", 0.0)
	await wait(0.5)
	# the wheels were made to work on any prop: they survive a blueprint round trip
	var cap := Blueprint.capture(w, [pal.pid] + wheels.map(func(p: Prop) -> int: return p.pid), Vector3i.ZERO, Vector3i(-1, -1, -1), 1)
	T.ok(cap.ok and (cap.bp.cons as Array).size() == 4 and (cap.bp.cons as Array).all(func(c: Dictionary) -> bool: return c.k == "axis"), "a blueprint of the cart keeps its four hinges")

func _sofa_seat() -> void:
	for p: Prop in w.props.props.values(): w.props.remove(p.pid)
	await wait(0.3)
	var couch := spawn("furniture_couch", Vector3(10, 0.75, 0))
	var wheels := weld_wheels(couch, [Vector3(8.9, 0.3, -0.4), Vector3(11.1, 0.3, -0.4), Vector3(8.9, 0.3, 0.4), Vector3(11.1, 0.3, 0.4)])
	var seat := spawn("gadget_controlseat", Vector3(10, 1.5, 0.2), PI)
	req("weld", "primary", seat)
	req("weld", "primary", couch)
	var rigid := 0
	for c: ConstraintManager.Con in w.constraints.cons.values():
		if c.kind == "weld": rigid += 1
	T.ok(rigid == 1, "a control seat welds to a sofa like any prop (%d welds)" % rigid)
	var gs: Gadget = lm.gadgets[seat.pid]
	for wh: Prop in wheels:
		wire(seat, "Y", wh, "Drive"); wire(seat, "X", wh, "Steer"); wire(seat, "Brake", wh, "Brake")
	await wait(1.0)
	lm.arcade.set_process(false)
	me.position = Vector3(10, 1.0, 1.5)
	T.ok(w.vehicles.enter(me, seat), "the player sits on the seat welded to the sofa")
	await wait(0.4)
	var z0 := couch.global_position.z
	Net.to_server(ArcadeHub.SEAT_IN, [0.0, 1.0, 0, 0.0, 0.0])
	for i in 60:
		Net.to_server(ArcadeHub.SEAT_IN, [0.0, 1.0, 0, 30.0, 10.0]); await wait(0.05)
	T.ok(couch.global_position.z - z0 < -3.0, "WASD in the seat drives the sofa: %.1f m" % (couch.global_position.z - z0))
	# full drive and full lock at the same time for four seconds: the machine may slide and lean, it must not come apart
	var parts: Array[Prop] = wheels.duplicate(); parts.append(seat)
	var lost := 0
	for i in 80:
		Net.to_server(ArcadeHub.SEAT_IN, [1.0, 1.0, 0, 30.0, 10.0]); await wait(0.05)
		for p: Prop in parts: if p.global_position.distance_to(couch.global_position) > 3.0: lost += 1
	T.ok(lost == 0 and w.constraints.cons.size() >= 5, "full drive with full lock does not tear the machine apart (%d samples of a part more than 3 m from the sofa)" % lost)
	T.ok(float(gs.outs.Yaw) == 30.0 and float(gs.outs.Pitch) == 10.0, "the rider's look arrives as Yaw and Pitch (%s, %s)" % [gs.outs.Yaw, gs.outs.Pitch])
	T.ok(seat.global_position.distance_to(couch.global_position) < 1.5 and absf(couch.global_rotation.x) < 0.3, "the seat stays on the sofa while it drives")
	for i in 30:
		Net.to_server(ArcadeHub.SEAT_IN, [1.0, 0.0, 16, 0.0, 0.0]); await wait(0.05)
	T.ok(float(gs.outs.Brake) == 1.0, "Ctrl reads as Brake")
	w.vehicles.exit(me)

func _lever() -> void:
	for p: Prop in w.props.props.values(): w.props.remove(p.pid)
	await wait(0.3)
	var base := spawn("proto_pallet_small", Vector3(-10, 0.2, 0))
	w.props.set_user_frozen(base, true)
	var lev := spawn("gadget_lever", Vector3(-10, 0.82, 0))
	req("weld", "primary", lev)
	req("weld", "primary", base)
	var hinges := w.constraints.cons.values().filter(func(c: ConstraintManager.Con) -> bool: return c.kind == "axis")
	T.ok(hinges.size() == 1 and float(hinges[0].params.get("limit", 0.0)) == 45.0, "a lever welded to a prop is a hinge with a 45 degree stop")
	var lamp := spawn("gadget_lamp", Vector3(-8, 0.3, 0))
	wire(lev, "Pulled", lamp, "On")
	var g: Gadget = lm.gadgets[lev.pid]
	await wait(0.6)
	T.ok(absf(float(g.outs.Pos)) < 0.1, "at rest the lever reads 0 (%s)" % g.outs.Pos)
	me.position = Vector3(-10, 0.05, 2)
	T.ok(lm.on_use(me, {"kind": "prop", "ref": lev.pid}), "E on a lever is handled")
	await wait(1.5)
	T.ok(float(g.outs.Angle) > 30.0 and float(g.outs.Angle) < 50.0 and float(g.outs.Pulled) == 1.0, "E throws it to the stop (angle %s, pos %s)" % [g.outs.Angle, g.outs.Pos])
	T.ok(float(lm.gadgets[lamp.pid].ins.On) == 1.0, "a wire carries Pulled to the lamp")
	T.ok(lm.on_use(me, {"kind": "prop", "ref": lev.pid}), "E again")
	await wait(1.5)
	T.ok(float(g.outs.Angle) < -30.0 and float(g.outs.Angle) > -50.0 and float(g.outs.Pulled) == 0.0, "and back to the other end (angle %s)" % g.outs.Angle)
	# a lever that is not on a hinge falls like any prop; welded, it hangs weightless
	var loose := spawn("gadget_lever", Vector3(-20, 3.0, 0))
	await wait(0.8)
	T.ok(loose.gravity_scale == 1.0 and loose.global_position.y < 2.6, "a loose lever falls (gravity %s, y %.2f)" % [loose.gravity_scale, loose.global_position.y])
	T.ok(g.scratch.get("hinged_mode", false) == true and lev.gravity_scale == 0.0, "the hinged lever hangs weightless")
	for c: ConstraintManager.Con in w.constraints.cons.values().duplicate(): w.constraints.remove(c.id)
	await wait(0.6)
	T.ok(lev.gravity_scale == 1.0, "unwelding it gives gravity back")
