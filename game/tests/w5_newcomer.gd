extends Node
## Wave 5, item 7: a newcomer's first minutes with a machine, by script, over the network: a dedicated server in the Yard, a client (the newcomer) and
## another client (who watches). The newcomer opens the Machines tab, clicks a cart, flips its switch (E), changes one wheel's setting (Reverse), takes a car
## and drives. The watcher must see all of it: the machine's props, the cart moving, the wheels turning, the car driving with its wheels turning and steering.
## Run through tests/w5_newcomer.sh. --role=server | newcomer | watcher
const T := preload("res://tests/b_util.gd")
var role := "server"
var _done := false
var _left := 0
var _fails := 0

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(100.0).timeout.connect(func() -> void: _check(false, "timeout"); _finish())
	if role == "server":
		Game.player_removed.connect(func(_p) -> void: _left += 1; if _left >= 2: _server_report.call_deferred())
	else:
		Game.session_ready.connect(func() -> void: (_newcomer if role == "newcomer" else _watcher).call_deferred())
		Game.session_ended.connect(func(r: String) -> void: if not _done: _check(false, "session ended: " + r); _finish())

func _check(ok: bool, what: String) -> void:
	print("[w5net:", role, "] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _finish() -> void:
	if _done: return
	_done = true
	print("[w5net:", role, "] RESULT ", "PASS" if _fails == 0 else "FAIL")
	get_tree().quit(0 if _fails == 0 else 1)

func _wait(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call(): return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return false

func _mine(w: World, def: String, owner: int) -> Array[Prop]:
	var out: Array[Prop] = []
	for p: Prop in w.props.props.values(): if p.def_id == def and p.owner_peer == owner and is_instance_valid(p): out.append(p)
	return out

func _flat(a: Vector3, b: Vector3) -> float: return Vector2(a.x - b.x, a.z - b.z).length()

## Walks the player towards `target` until it is within `reach` m on the flat (the position is what counts, not the time). A player who stands still in the
## way of something (the Yard has a car and a stack of boxes about) steps to the side and goes on, as a person would. False when it did not get there.
func _walk_to(lc: LocalController, target: Vector3, reach: float, secs: float) -> bool:
	var t := 0.0
	var checked := lc.global_position
	var detour := 0.0
	var side := 1.0
	var ticks := 0
	while t < secs:
		if _flat(lc.global_position, target) < reach: break
		var d := target - lc.global_position
		var move := Vector2(0, -1)
		if detour > 0.0: move = Vector2(side, -0.35); detour -= 0.1
		lc.bot = {"yaw": atan2(-d.x, -d.z), "pitch": 0.0, "move": move, "jump": detour > 0.0}
		await get_tree().create_timer(0.1).timeout
		t += 0.1; ticks += 1
		if ticks % 6 == 0:
			if detour <= 0.0 and lc.global_position.distance_to(checked) < 0.3: detour = 1.2; side = -side   # no way forward: round the other side this time
			checked = lc.global_position
	lc.bot = {"yaw": lc.yaw, "pitch": 0.0}
	await get_tree().create_timer(0.3).timeout
	return _flat(lc.global_position, target) < reach + 0.4

## The direction (of sixteen, on the flat) in which the ground is most open: the point 12 m that way has the greatest distance to any prop and no block in it.
func _open_direction(w: World, from: Vector3) -> Vector3:
	var best := Vector3(0, 0, -1); var best_room := -1.0
	for i in 16:
		var d := Vector3(cos(TAU * i / 16.0), 0.0, sin(TAU * i / 16.0))
		var room := 99.0
		for k: float in [6.0, 9.0, 12.0]:
			var c := from + d * k
			for p: Prop in w.props.props.values(): room = minf(room, Vector2(p.global_position.x - c.x, p.global_position.z - c.z).length())
			if w.voxels.is_solid(Vector3i((c + Vector3(0, 0.5, 0)).floor())) or w.voxels.is_solid(Vector3i((c + Vector3(0, 1.5, 0)).floor())): room = 0.0
		if room > best_room: best_room = room; best = d
	return best

## A point `dist` m from `from` on the flat, in the direction (of eight) with the most room: no prop near it, no block in the way.
func _free_spot(w: World, from: Vector3, dist: float) -> Vector3:
	var best := from + Vector3(dist, 0, 0); var best_room := -1.0
	for i in 8:
		var c := from + Vector3(cos(TAU * i / 8.0), 0.0, sin(TAU * i / 8.0)) * dist
		var room := 99.0
		for p: Prop in w.props.props.values(): room = minf(room, Vector2(p.global_position.x - c.x, p.global_position.z - c.z).length())
		if w.voxels.is_solid(Vector3i((c + Vector3(0, 1.5, 0)).floor())) or w.voxels.is_solid(Vector3i((c + Vector3(0, 0.5, 0)).floor())): room = 0.0
		if room > best_room: best_room = room; best = c
	return best

func _look_at(lc: LocalController, target: Vector3) -> void:
	var d := target - lc.eye_pos()
	lc.bot = {"yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length())}

# --- the server only reports what it holds at the end -------------------------------------------------------------------------------
func _server_report() -> void:
	var w := Game.world
	var carts := w.props.props.values().filter(func(p: Prop) -> bool: return p.def_id == "gadget_wheel")
	_check(carts.size() >= 4, "the server holds the cart's wheels (%d)" % carts.size())
	var chips := w.logic.gadgets.values().filter(func(g: Gadget) -> bool: return g.kind == "chip")
	_check(not chips.is_empty() and chips.all(func(g: Gadget) -> bool: return g.state == Gadget.S_RUN), "and its chips run (%d)" % chips.size())
	_finish()

# --- the newcomer -------------------------------------------------------------------------------------------------------------------------
func _newcomer() -> void:
	var w := Game.world
	var me := Game.me()
	var lc: LocalController = w.players.local
	await _wait(func() -> bool: return lc != null and me.ready and lc.is_on_floor(), 20.0)
	await get_tree().create_timer(1.0).timeout
	# 1. open the tab, click the cart
	var sm := SpawnMenu.new(); add_child(sm); sm.visible = true; sm._select("machines")
	await get_tree().create_timer(0.6).timeout
	var tile: Button = null
	for b: Node in sm._grid.get_children():
		if b is Button and (b as Button).tooltip_text.begins_with("Pallet cart"): tile = b
	_check(tile != null, "the Machines tab has the Pallet cart")
	if tile == null: _finish(); return
	# the Yard has a car and a stack of boxes about: the newcomer walks out to the open part first and looks that way (a machine put beside the car hides its switch)
	var dir := _open_direction(w, lc.global_position)
	_check(await _walk_to(lc, lc.global_position + dir * 5.0, 1.0, 10.0), "the newcomer walks out onto open ground")
	lc.bot = {"yaw": atan2(-dir.x, -dir.z), "pitch": -0.2}
	await get_tree().create_timer(0.8).timeout
	tile.pressed.emit()
	_check(await _wait(func() -> bool: return _mine(w, "gadget_wheel", me.id).size() >= 4, 8.0), "the cart appears: four wheels of mine")
	var wheels := _mine(w, "gadget_wheel", me.id)
	var body: Prop = null
	for p: Prop in _mine(w, "proto_pallet_small", me.id): body = p
	var toggles := _mine(w, "gadget_toggle", me.id)
	_check(body != null and toggles.size() == 1, "with its pallet and its switch")
	if body == null or toggles.is_empty(): _finish(); return
	print("[w5net:newcomer] cart at ", body.global_position, " switch at ", toggles[0].global_position)
	_check(await _wait(func() -> bool: return wheels.all(func(p: Prop) -> bool: return p.linear_velocity.length() < 0.2) and body.linear_velocity.length() < 0.2, 8.0), "the cart settles on its wheels")
	# 2. walk up to the switch (a newcomer does), until the position is reached, not for a fixed time
	_check(await _walk_to(lc, toggles[0].global_position, 2.2, 15.0), "the newcomer walks up to the switch (%.1f m away)" % _flat(lc.global_position, toggles[0].global_position))
	# 3. swap a wheel: take one off (remove tool), put a new one where it was, weld it (hinge through its axle), wire the switch to it
	var old: Prop = wheels[3]
	var old_pid := old.pid   # (the prop is freed by the removal: the wait must not hold on to it)
	var at := old.global_position
	var yaw := body.global_rotation.y
	var n_before := _mine(w, "gadget_wheel", me.id).size()
	Net.to_server(PropNet.TOOL_REQ, ["remover", "primary", old_pid, at, Vector3.UP, 1.0])
	_check(await _wait(func() -> bool: return w.props.get_prop(old_pid) == null, 4.0), "a wheel comes off (remover tool)")
	var known := _mine(w, "gadget_wheel", me.id).map(func(p: Prop) -> int: return p.pid)
	w.props.request_spawn("gadget_wheel", at + Vector3(0, 0.05, 0), yaw)
	var F := {"fresh": null}   # (a lambda gets its own copy of a plain variable)
	await _wait(func() -> bool:
		for p: Prop in _mine(w, "gadget_wheel", me.id): if not known.has(p.pid): F.fresh = p
		return F.fresh != null, 5.0)
	var fresh: Prop = F.fresh
	_check(fresh != null, "a new wheel is put where it was")
	if fresh != null:
		await get_tree().create_timer(0.5).timeout
		Net.to_server(PropNet.TOOL_REQ, ["weld", "primary", fresh.pid, fresh.global_position, Vector3.UP, 1.0])
		Net.to_server(PropNet.TOOL_REQ, ["weld", "primary", body.pid, body.global_position, Vector3.UP, 1.0])
		Net.to_server(LogicManager.WIRE_ADD, [toggles[0].pid, "Out", fresh.pid, "Drive"])
		_check(await _wait(func() -> bool: return w.constraints.constraints_of(fresh.pid).size() >= 1 and w.logic.wires.any(func(x: Array) -> bool: return x[2] == fresh.pid), 5.0), "it is welded to the pallet and wired to the switch")
		wheels = _mine(w, "gadget_wheel", me.id)
		_check(wheels.size() == n_before, "the cart has four wheels again (%d)" % wheels.size())
	await get_tree().create_timer(1.0).timeout
	# flip the switch (E)
	_look_at(lc, toggles[0].global_position)
	await get_tree().create_timer(0.6).timeout
	var start := body.global_position
	var yaw0 := body.global_rotation.y
	Net.to_server(PMsg.USE)
	_check(await _wait(func() -> bool: return body.global_position.distance_to(start) > 2.0, 8.0), "flipping the switch (E) sets the cart off (%.1f m), with the new wheel in it" % body.global_position.distance_to(start))
	# 4. change one wheel's setting
	var w1: Prop = wheels[0]
	Net.to_server(LogicManager.CFG_SET, [w1.pid, "reverse", "1"])
	await get_tree().create_timer(4.0).timeout
	var turn := absf(rad_to_deg(angle_difference(yaw0, body.global_rotation.y)))
	_check(turn > 15.0, "with one wheel reversed the cart turns (%.0f degrees)" % turn)
	# the switch also steers: its Out goes to every wheel's Steer, so the front wheels swing into the bend (the watcher looks at their pictures)
	for wh: Prop in _mine(w, "gadget_wheel", me.id): Net.to_server(LogicManager.WIRE_ADD, [toggles[0].pid, "Out", wh.pid, "Steer"])
	await get_tree().create_timer(2.5).timeout
	var own := 0.0
	for wh: Prop in _mine(w, "gadget_wheel", me.id):
		var v: GadgetView = w.logic.client.views.get(wh.pid)
		if v != null and v.pivot != null: own = maxf(own, absf(v.pivot.angle))
	_check(own > 0.2, "the front wheels of the cart are drawn pivoted into the bend (%.2f rad)" % own)
	# 5. a car, put within reach; walk to it if the newcomer is further away; get in and drive
	var spot := _free_spot(w, lc.global_position, 4.5)   # open ground a few steps away, clear of the cart and of the Yard's own car and boxes
	w.props.request_spawn("vehicle_car_sedan", spot + Vector3(0, 1.2, 0), atan2(-(spot.x - lc.global_position.x), -(spot.z - lc.global_position.z)) + PI * 0.5)
	_check(await _wait(func() -> bool: return not _mine(w, "vehicle_car_sedan", me.id).is_empty(), 6.0), "a car appears in front of the newcomer")
	if _mine(w, "vehicle_car_sedan", me.id).is_empty(): _finish(); return
	var car: Prop = _mine(w, "vehicle_car_sedan", me.id)[0]
	_check(await _wait(func() -> bool: return car.linear_velocity.length() < 0.2 and car.global_position.y < lc.global_position.y + 1.0, 6.0), "the car settles")
	_check(await _walk_to(lc, car.global_position, 3.0, 12.0), "the newcomer walks up to the car (%.1f m away)" % _flat(lc.global_position, car.global_position))
	_look_at(lc, car.global_position)
	await get_tree().create_timer(0.5).timeout
	Net.to_server(EMsg.VEH_USE, [car.pid])
	_check(await _wait(func() -> bool: return w.vehicles.my_pid() == car.pid, 4.0), "E gets the newcomer into the car")
	var p0 := car.global_position
	var t := 0.0
	var drawn := 0.0   # the most the front wheels were drawn turned while steering (the lock shrinks with speed: one last look could fall on a moment of little)
	while t < 4.0:
		Net.to_server(EMsg.VEH_INPUT, [1.0, 0.0 if t < 1.5 else 0.7, 0], Proto.CH_INPUT)
		await get_tree().create_timer(1.0 / 30.0).timeout
		t += 1.0 / 30.0
		var r: WheelRig = w.vehicles._views.get(car.pid, {}).get("rig")
		if r != null and r.ready(): drawn = maxf(drawn, absf(r.drawn_steer()))
	_check(car.global_position.distance_to(p0) > 8.0, "and drives it (%.1f m in four seconds)" % car.global_position.distance_to(p0))
	_check(drawn > 0.1, "its own front wheels are drawn steering (%.2f rad at most)" % drawn)
	print("[w5net:newcomer] done")
	await get_tree().create_timer(6.0).timeout   # the watcher still looks
	_finish()

# --- the watcher --------------------------------------------------------------------------------------------------------------------------
func _watcher() -> void:
	var w := Game.world
	var me := Game.me()
	var S := {"newcomer": 0}   # (a lambda gets its own copy of a plain variable: what it finds goes into a dictionary)
	await _wait(func() -> bool:
		for id: int in Game.players: if id != me.id and Game.players[id].ready: S.newcomer = id
		return S.newcomer != 0, 15.0)
	_check(await _wait(func() -> bool: return _mine(w, "gadget_wheel", S.newcomer).size() >= 4, 40.0), "the watcher sees the newcomer's cart arrive")
	await _wait(func() -> bool: return not _mine(w, "proto_pallet_small", S.newcomer).is_empty(), 5.0)
	if _mine(w, "proto_pallet_small", S.newcomer).is_empty() or _mine(w, "gadget_wheel", S.newcomer).is_empty(): _check(false, "the cart's pallet and wheels"); _finish(); return
	var body: Prop = _mine(w, "proto_pallet_small", S.newcomer)[0]
	var wheel: Prop = _mine(w, "gadget_wheel", S.newcomer)[0]
	var p0 := body.global_position
	var spun := {"rad": 0.0, "up": wheel.global_basis.y}
	var watch := func() -> void:
		var up := wheel.global_basis.y
		spun.rad += (spun.up as Vector3).angle_to(up); spun.up = up
	_check(await _wait(func() -> bool: watch.call(); return body.global_position.distance_to(p0) > 2.0, 40.0), "the watcher sees the cart drive off (%.1f m)" % body.global_position.distance_to(p0))
	await _wait(func() -> bool: watch.call(); return false, 1.5)
	_check(spun.rad > 2.0, "and its wheel has turned on his screen (%.1f rad)" % spun.rad)
	var piv := {"max": 0.0}   # once the newcomer wires the switch to the wheels' Steer, the front wheels swing on this screen too (the wheel gadget sends its inputs)
	await _wait(func() -> bool:
		for wh: Prop in _mine(w, "gadget_wheel", S.newcomer):
			var v: GadgetView = w.logic.client.views.get(wh.pid)
			if v != null and v.pivot != null: piv.max = maxf(piv.max, absf(v.pivot.angle))
		return piv.max > 0.2, 30.0)
	_check(piv.max > 0.2, "and its front wheels are drawn pivoted into the bend on his screen (%.2f rad)" % piv.max)
	_check(await _wait(func() -> bool: return not _mine(w, "vehicle_car_sedan", S.newcomer).is_empty(), 40.0), "the watcher sees the car")
	if _mine(w, "vehicle_car_sedan", S.newcomer).is_empty(): _finish(); return
	var car: Prop = _mine(w, "vehicle_car_sedan", S.newcomer)[0]
	var c0 := car.global_position
	var st := {"rig": false, "steer": 0.0, "spin": 0.0, "last": -99.0}
	await _wait(func() -> bool:
		var rig: WheelRig = w.vehicles._views.get(car.pid, {}).get("rig")
		if rig != null and rig.ready():
			st.rig = true
			st.steer = maxf(st.steer, absf(rig.drawn_steer()))
			if st.last > -90.0: st.spin += absf(wrapf(rig.spin - st.last, -PI, PI))
			st.last = rig.spin
		return car.global_position.distance_to(c0) > 8.0 and st.steer > 0.05 and st.spin > 4.0, 30.0)
	_check(car.global_position.distance_to(c0) > 8.0, "the watcher sees the car drive (%.1f m)" % car.global_position.distance_to(c0))
	_check(st.rig and st.spin > 4.0, "its wheels turn on the watcher's screen (%.1f rad)" % st.spin)
	_check(st.steer > 0.05, "and its front wheels steer (%.2f rad)" % st.steer)
	_finish()
