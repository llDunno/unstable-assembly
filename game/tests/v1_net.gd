extends Node
## V1 over the network: a dedicated server on the Machine Zoo, a client that drives the sofa car from its control seat (keys travel to the wheels, the rider stays with the
## machine) and runs the lift through its exhibit stand panel, and a late joiner that finds the zoo, the wheels' hinges, the pixel screens and a modelled wheel
## in place. Run through tests/v1_net.sh. --role=server | client | late
var role := "server"
var _done := false
var _client_peer := 0
var _checks := 0
var _forged := ""

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(110.0).timeout.connect(func(): _finish(false, "timeout"))
	if role == "server":
		Game.player_changed.connect(_on_player)
		Game.player_removed.connect(_on_removed)
		_make_forged.call_deferred()
	else:
		Game.session_ready.connect(func(): _client.call_deferred())
		Game.session_ended.connect(func(r: String): if role == "client": _finish(true, "server closed (%s)" % r) else: _finish(false, "session ended: " + r))

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func _until(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call(): return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return false

func _check(ok: bool, what: String) -> bool:
	_checks += 1
	print("[v1_net:", role, "] ", "ok   " if ok else "FAIL ", what)
	if not ok: _finish(false, what)
	return ok

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	print("[v1_net:", role, "] ", "PASS" if ok else "FAIL", " ", why, " (", _checks, " checks)")
	get_tree().quit(0 if ok else 1)

func _zoo_pid(w: World, plot: String, def: String) -> int:
	var zoo: ZooWorld = w.get_meta("zoo")
	for pid: int in zoo.plots[plot].pids:
		var p := w.props.get_prop(pid)
		if p != null and p.def_id == def: return pid
	return 0

# --- server ----------------------------------------------------------------------------------------------------
## A modelled wheel (a cylinder with a tagged cap) baked on the server: every client must learn that it is a wheel.
func _make_forged() -> void:
	await wait(1.0)
	var r := ForgeRecipe.new_recipe()
	ForgeRecipe.add_feature(r, "cylinder", {"size": [0.6, 0.2, 0.6], "seg": 24})
	var pt := ForgeEval.build(r).solid.patches(ForgeEval.PATCH_DEG)
	for i in pt.normals.size():
		if pt.normals[i].dot(Vector3.UP) > 0.99 and pt.planar[i] == 1:
			var n: Vector3 = pt.normals[i]; var c: Vector3 = pt.centers[i]
			ForgeRecipe.add_feature(r, "tag", {"face": {"n": [n.x, n.y, n.z], "c": [c.x, c.y, c.z], "p": true, "ar": maxf(float(pt.areas[i]), 0.0001)}, "kind": "axle"})
			break
	var bk := ForgeBake.bake(r, {"name": "Net wheel"})
	if not bk.ok: print("[v1_net:server] FAIL forged wheel: ", bk.err); return
	Game.world.forge._add_def(bk.def, bk.mesh, bk.ids, r)
	_forged = bk.def.id
	print("[v1_net:server] forged wheel ", _forged, " gadget ", Registry.prop(_forged).get("gadget"))

func _on_player(p: PlayerInfo) -> void:
	if not p.ready or not p.alive: return
	if p.name.begins_with("V1Late") or _client_peer != 0: return
	_client_peer = p.id
	var w := Game.world
	while w.get_meta("zoo", null) == null: await wait(0.3)
	await wait(1.0)
	# 1. the exhibit stand: the visitor's panel runs the lift (the world's colliders only exist near a player: stay near what is being tested)
	var stand_pid := _zoo_pid(w, "exhibit_lift", "gadget_exhibit")
	var stand := w.props.get_prop(stand_pid)
	var pallet := w.props.get_prop(_zoo_pid(w, "exhibit_lift", "proto_pallet_small"))
	var y0 := pallet.global_position.y
	w.players.teleport(p, Transform3D(Basis(), stand.global_position + Vector3(0, -0.5, 1.8)))
	await wait(0.6)
	print("[v1_net:server] E on the stand: ", w.logic.on_use(p, {"kind": "prop", "ref": stand_pid}))
	var rose := await _until(func(): return pallet.global_position.y - y0 > 1.4, 14.0)
	print("[v1_net:server] ", "ok   " if rose else "FAIL ", "the visitor's panel raised the lift %.1f m" % (pallet.global_position.y - y0))
	if not rose: _finish(false, "lift"); return
	print("[v1_net:server] panel part done")
	# 2. the sofa car: the client's keys drive it, the rider stays with it
	await wait(2.0)
	var seat_pid := _zoo_pid(w, "sofa_car", "gadget_controlseat")
	var seat := w.props.get_prop(seat_pid)
	var couch := w.props.get_prop(_zoo_pid(w, "sofa_car", "furniture_couch"))
	var z0 := couch.global_position
	w.players.teleport(p, Transform3D(Basis(), seat.global_position + Vector3(0, -0.3, 1.0)))
	await wait(0.5)
	print("[v1_net:server] seats the client on the sofa: ", w.vehicles.enter(p, seat))
	var moved := await _until(func(): return couch.global_position.distance_to(z0) > 3.0, 14.0)
	print("[v1_net:server] ", "ok   " if moved else "FAIL ", "the sofa drove %.1f m on the client's keys" % couch.global_position.distance_to(z0))
	await wait(0.5)
	var near := p.position.distance_to(w.vehicles.seat_transform(seat).origin)
	print("[v1_net:server] ", "ok   " if near < 3.0 else "FAIL ", "the rider is with the machine (%.1f m from the seat)" % near)
	if not moved or near >= 3.0: _finish(false, "sofa"); return
	var gs: Gadget = w.logic.gadgets[seat_pid]
	await _until(func(): return float(gs.outs.get("Y", 1.0)) == 0.0, 8.0)
	w.vehicles.exit(p)
	await wait(1.0)
	print("[v1_net:server] client part done; props ", w.props.props.size(), " wires ", w.logic.wires.size())

func _on_removed(p: PlayerInfo) -> void:
	if p.name.begins_with("V1Late"): _finish(true, "late joiner left")

# --- clients ---------------------------------------------------------------------------------------------------
func _client() -> void:
	var w := Game.world
	var lm := w.logic
	if role == "late":
		var want := 0
		for id: String in ZooMachines.IDS: want += (ZooMachines.blueprint(id).wires as Array).size()
		want += ZooBlocks.WIRES
		var hinge_count := func() -> int: return w.constraints.cons.values().filter(func(c: ConstraintManager.Con) -> bool: return c.kind == "axis").size()
		await _until(func(): return lm.wires.size() >= want and w.props.props.size() > 150 and hinge_count.call() >= 19, 25.0)
		_check(w.props.props.size() > 150 and lm.wires.size() == want, "the late joiner sees the zoo: %d props, %d of %d wires" % [w.props.props.size(), lm.wires.size(), want])
		_check(hinge_count.call() >= 19, "and the hinges of the wheels, the levers and the fan (%d)" % hinge_count.call())
		_check(await _until(func(): return lm.arcade.pics.size() >= 1, 10.0), "a pixel screen arrived")
		_check(await _until(func(): var any := false; for b: PixelBuffer in lm.arcade.pics.values(): any = any or b.drawn; return any, 10.0), "and it shows what its chip drew")
		var wheel := 0
		for pr: Prop in w.props.props.values(): if str(pr.def.get("gadget", "")) == "wheel": wheel += 1
		_check(wheel >= 12, "the wheels are wheels on this side too (%d)" % wheel)
		_check(await _until(func(): return Registry.props.values().any(func(d: Dictionary) -> bool: return d.get("name", "") == "Net wheel" and d.get("gadget", "") == "wheel" and d.has("mount")), 10.0), "the modelled wheel arrived as a wheel with its axle")
		var lever_views := 0
		for pr: Prop in w.props.props.values(): if str(pr.def.get("gadget", "")) == "lever" and pr.get_node_or_null("GadgetView") != null: lever_views += 1
		_check(lever_views >= 2, "the levers have views (%d)" % lever_views)
		await wait(0.5)
		_finish(true, "late join shows the same zoo"); return
	var panel := lm.exhibit.panel
	_check(await _until(func(): return panel != null and panel.visible, 40.0), "the exhibit panel opened on this client")
	_check(panel._in_names == ["Height"], "it has the lift's input: %s" % [panel._in_names])
	lm.exhibit.send_set(panel.pid, "Height", "0.8", false)
	_check(await _until(func(): return panel._outs.text.contains("Extend 0.8"), 10.0), "the lift's output came back to the panel: %s" % panel._outs.text)
	panel.close_panel()
	print("[v1_net:client] panel done")
	_check(await _until(func(): return w.vehicles.my_pid() != 0, 40.0), "the server seated this client on the control seat of the sofa")
	var car := w.vehicles.my_vehicle()
	_check(car != null and car.def_id == "gadget_controlseat", "the seat is a prop of the zoo, not a vehicle")
	lm.arcade.set_process(false)            # no keyboard in a headless client: send the keys by hand, like the real reader does
	var couch: Prop = null
	for pr: Prop in w.props.props.values(): if pr.def_id == "furniture_couch" and pr.global_position.distance_to(car.global_position) < 3.0: couch = pr
	_check(couch != null, "the sofa is on this side")
	var c0 := couch.global_position
	for i in 70:
		Net.to_server(ArcadeHub.SEAT_IN, [minf(1.0, i * 0.2), minf(1.0, i * 0.2), 0, 20.0, 5.0], Proto.CH_INPUT)
		await wait(0.05)
	_check(couch.global_position.distance_to(c0) > 2.0, "the sofa moves on this client too (%.1f m): wheels, hinges and mirrors agree" % couch.global_position.distance_to(c0))
	_check(w.vehicles.my_seat() == 0, "still seated")
	for i in 20:
		Net.to_server(ArcadeHub.SEAT_IN, [0.0, 0.0, 16, 0.0, 0.0], Proto.CH_INPUT)
		await wait(0.05)
	print("[v1_net:client] driven, waiting")
	await get_tree().create_timer(40.0).timeout
	_finish(true, "client done")
