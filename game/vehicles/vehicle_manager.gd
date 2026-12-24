class_name VehicleManager
extends Node
## OWNER E. Driving for props whose def has vehicle = true. Server: one VehicleSim per vehicle prop, driver
## input at 30 Hz, enter/exit. Clients: wheel spin and steering from replicated speed and steer, engine and
## skid sounds, E to enter or leave, the "vehicle:" item that spawns a vehicle. See docs in the E report:
## C must stop moving the local body while my_vehicle() != null and follow seat_transform(); the server must
## treat PlayerInfo.vehicle != 0 as "position is the seat".
## Seats: a prop has a seat list (`seats_of`): a vehicle's first seat is the driver's, the others are passengers; any
## other prop with "seats" in its def (chairs, couches) seats players who do not drive. PlayerInfo.seat is the index.
const STATE_HZ := 15.0
const ENTER_REACH := 4.5
const INPUT_TIMEOUT := 0.4
const FAR_WHEELS := 70.0   ## beyond this the wheels turn without dust
var world: World
var _sims := {}            ## server: pid -> VehicleSim
var _plain := {}           ## server: def id -> true for props that are no vehicle (looked up once, not every step)
var _occ := {}             ## server: pid -> Array[int] peer id per seat, 0 = free
var machines: MachineSpawn
var _state_t := 0.0
var _nudge := {}           ## server: pid -> true while a vehicle is still reported as moving
# client
var _my_pid := 0
var _my_seat := 0
var _views := {}           ## pid -> {speed, steer, driver, skid, spin, wheels: Array, retry, sound_t, skid_t}
var _input_t := 0.0
var _scan_t := 0.0
var _last_input := Vector3.ZERO
var _flip_latch := false   ## R was pressed since the last input message

func setup(w: World) -> void:
	world = w
	Net.on_server(EMsg.VEH_INPUT, _sv_input, [Proto.F, Proto.F, Proto.I], 45.0)
	Net.on_server(EMsg.VEH_USE, _sv_use, [Proto.I], 6.0)
	Net.on_server(EMsg.VEH_SWAP, _sv_swap, [], 4.0)
	Net.on_client(EMsg.VEH_SEAT, func(d: Array): _my_pid = d[0]; _my_seat = d[1])
	Net.on_client(EMsg.VEH_STATE, _cl_state)
	if not Net.is_dedicated(): world.add_handler(VehicleItem.new())
	machines = MachineSpawn.new(world)   # the Machines tab of the spawn menu asks for zoo machines here

# --- public API --------------------------------------------------------------
## Prop id of the vehicle the local player drives, 0 if none (client).
func my_pid() -> int: return _my_pid
func my_vehicle() -> Prop: return world.props.get_prop(_my_pid) if _my_pid != 0 else null
## Signed speed (m/s) of the vehicle the local player drives, as last replicated (client).
func my_speed() -> float: return float(_views.get(_my_pid, {}).get("speed", 0.0))
## Seat index of the local player in my_vehicle() (client).
func my_seat() -> int: return _my_seat

## The seat list of a prop: [{"offset": Vector3 (feet, prop space), "yaw": float (radians, 0 = faces the prop's +Z)}].
## From "seats": [[x, y, z, yaw_degrees], ...] in the def; a vehicle without that list has one seat, its "seat" offset.
## Empty for props nobody can sit on.
func seats_of(prop: Prop) -> Array[Dictionary]:
	var d := Registry.prop(prop.def_id)
	var out: Array[Dictionary] = []
	for s: Array in d.get("seats", []):
		out.append({"offset": Vector3(s[0], s[1], s[2]), "yaw": deg_to_rad(float(s[3])) if s.size() > 3 else 0.0})
	if out.is_empty() and d.get("vehicle", false): out.append({"offset": seat_offset(prop, 0), "yaw": 0.0})
	return out

## Server: the peer in seat `seat` of `prop`, 0 when free or when there is no such seat. The client only knows the
## driver (seat 0 of a vehicle).
func occupant(prop: Prop, seat: int) -> int:
	if _occ.has(prop.pid):
		var o: Array = _occ[prop.pid]
		return int(o[seat]) if seat >= 0 and seat < o.size() else 0
	return driver_of(prop) if seat == 0 else 0

## A vehicle with a driver's seat (seat 0), as opposed to a chair or a couch.
func drivable(prop: Prop) -> bool: return prop != null and is_instance_valid(prop) and Registry.prop(prop.def_id).get("vehicle", false) and not seats_of(prop).is_empty()

## Server: the lowest free seat index of `prop`, -1 when it is full or has no seats.
func free_seat(prop: Prop) -> int:
	for i in seats_of(prop).size(): if occupant(prop, i) == 0: return i
	return -1

## Peer driving this vehicle (both sides), 0 if empty.
func driver_of(prop: Prop) -> int:
	if _sims.has(prop.pid): return (_sims[prop.pid] as VehicleSim).driver
	return _views.get(prop.pid, {}).get("driver", 0)

## How far a seated human driver is lowered into the cabin so that the head stays under the roof: the seated head top is HEAD_SEATED above the feet (which are at the
## seat), the cabin is as high as the top of the vehicle's hulls above the seat. Open vehicles (a motorcycle) only sink a little. Measured by tests/h0_seat.gd.
const HEAD_SEATED := 1.42
const HEAD_MARGIN := 0.12
const ROOF_SIGN := {"vehicle_car_police": 0.18, "vehicle_car_taxi": 0.27}   ## light bar and taxi sign: part of the hull, not of the cabin
static func seat_drop_for(def: Dictionary) -> float:
	var seat: Array = def.get("seat", [0, 0, 0])
	var roof := -9.0
	for h: Variant in def.get("hulls", []):
		var a: Array = h
		for i in range(1, a.size(), 3): roof = maxf(roof, float(a[i]))
	if roof < -8.0: return 0.22
	if str(def.get("name", "")) == "Motorcycle": return 0.12
	for id: String in ROOF_SIGN: if str(def.get("path", "")).ends_with(id.trim_prefix("vehicle_") + ".gltf"): roof -= float(ROOF_SIGN[id])
	return clampf(HEAD_SEATED - (roof - float(seat[1]) - HEAD_MARGIN), 0.0, 0.5)

## The drop for whoever sits: from the cabin for the driver and passengers of a vehicle, the chair value everywhere else.
func seat_drop_of(peer: int) -> float:
	if world == null: return HumanMotion.CHAIR_DROP
	var p: PlayerInfo = Game.players.get(peer)
	var pid: int = p.vehicle if p != null else 0
	if pid == 0: pid = int(world.players.seat_of.get(peer, 0))   # only the server fills PlayerInfo.vehicle
	if pid == 0:                                                 # joined after the driver got in
		for k: int in _views: if int((_views[k] as Dictionary).get("driver", 0)) == peer: pid = k; break
	if pid == 0: return HumanMotion.CHAIR_DROP
	var prop := world.props.get_prop(pid)
	if prop == null or not is_instance_valid(prop): return HumanMotion.CHAIR_DROP
	var def := Registry.prop(prop.def_id)
	return seat_drop_for(def) if def.get("vehicle", false) else HumanMotion.CHAIR_DROP

## Client: where the seat of another player is on the picture of his vehicle (`seat` from the SEAT bits of his snapshot flags), or null when he sits on something
## that is not a vehicle or the vehicle is not here yet. His own client reports the position of its mirror of the car, which is drawn about 0.1 s behind, and the
## snapshots add another 0.1 s of delay: at 19 m/s that put the driver 7 m behind the car. The body goes where the car is drawn instead.
func shown_seat_of(peer: int, seat: int) -> Variant:
	if world == null: return null
	var p: PlayerInfo = Game.players.get(peer)
	var pid: int = p.vehicle if p != null else 0
	if pid == 0: pid = int(world.players.seat_of.get(peer, 0))
	if pid == 0:
		for k: int in _views: if int((_views[k] as Dictionary).get("driver", 0)) == peer: pid = k; break
	if pid == 0: return null
	var prop := world.props.get_prop(pid)
	if prop == null or not is_instance_valid(prop) or not Registry.prop(prop.def_id).get("vehicle", false): return null
	return prop.shown_xf() * (prop.global_transform.affine_inverse() * seat_transform(prop, seat))

func seat_offset(prop: Prop, seat := 0) -> Vector3:
	var d := Registry.prop(prop.def_id)
	var list: Array = d.get("seats", [])
	if seat >= 0 and seat < list.size(): return Vector3(list[seat][0], list[seat][1], list[seat][2])
	var s: Array = d.get("seat", [0, 0, 0])
	return Vector3(s[0], s[1], s[2])

## Where the feet of whoever sits in `seat` are, both sides. The avatar faces -Z, vehicles +Z, hence the half turn.
func seat_transform(prop: Prop, seat := 0) -> Transform3D:
	var yaw := 0.0
	var list := seats_of(prop)
	if seat >= 0 and seat < list.size(): yaw = list[seat].yaw
	return prop.global_transform * Transform3D(Basis(Vector3.UP, PI + yaw), seat_offset(prop, seat))

## A chase camera transform behind and above the vehicle, for the driver's view.
func chase_camera(prop: Prop) -> Transform3D:
	var size := Registry.prop_size(prop.def_id)
	var fwd := Vector3(prop.global_transform.basis.z.x, 0, prop.global_transform.basis.z.z).normalized()
	var eye := prop.global_position - fwd * (size.z * 0.5 + 4.0) + Vector3.UP * (size.y * 0.5 + 2.4)
	return Transform3D(Basis.looking_at(prop.global_position + fwd * 3.0 + Vector3.UP * 0.5 - eye, Vector3.UP), eye)

## Server: seat the player in seat `seat` of the prop (-1 = the lowest free one, the driver's first). Seat 0 of a
## vehicle drives it. False when too far, no free seat, dead, held by a tool or the prop has no seats.
func enter(p: PlayerInfo, prop: Prop, seat := -1) -> bool:
	if prop == null or not is_instance_valid(prop) or p.vehicle != 0 or not p.alive or prop.held_by != 0: return false
	var seats := seats_of(prop)
	if seat < 0: seat = free_seat(prop)
	if seat < 0 or seat >= seats.size() or occupant(prop, seat) != 0: return false
	if not world.mode.can_use_verb(p, "sit", prop): return false   # Prop Hunt hiders keep E for the disguise
	var size := Registry.prop_size(prop.def_id)
	if p.position.distance_to(prop.global_position) > size.length() * 0.5 + ENTER_REACH: return false
	var sim := _sim_for(prop)
	world.tools.release(p.id)
	var occ: Array = _occ.get_or_add(prop.pid, [])
	while occ.size() < seats.size(): occ.append(0)
	occ[seat] = p.id
	if sim != null:
		if seat == 0: sim.driver = p.id; sim.set_input(0.0, 0.0, false)
		prop.can_sleep = false; prop.sleeping = false; prop.last_toucher = p.id
	p.vehicle = prop.pid; p.seat = seat
	world.players.set_seated(p.id, true)   # before the proxy is chased into the seat
	p.position = seat_transform(prop, seat).origin
	Net.send(p.id, EMsg.VEH_SEAT, [prop.pid, seat])
	return true

## Server: a passenger moves over to the empty driver's seat (the driver left or was never there). False when that is not possible.
func take_wheel(p: PlayerInfo) -> bool:
	if p == null or not p.alive or p.vehicle == 0 or p.seat == 0: return false
	var prop := world.props.get_prop(p.vehicle)
	if not drivable(prop) or occupant(prop, 0) != 0: return false
	var sim := _sim_for(prop)
	if sim == null: return false
	var occ: Array = _occ.get_or_add(prop.pid, [])
	while occ.size() < seats_of(prop).size(): occ.append(0)
	if p.seat < occ.size() and occ[p.seat] == p.id: occ[p.seat] = 0
	occ[0] = p.id
	sim.driver = p.id; sim.set_input(0.0, 0.0, false)
	prop.can_sleep = false; prop.sleeping = false; prop.last_toucher = p.id
	p.seat = 0
	p.position = seat_transform(prop, 0).origin
	Net.send(p.id, EMsg.VEH_SEAT, [prop.pid, 0])
	return true

func _sv_swap(peer: int, _d: Array) -> void: take_wheel(Game.players.get(peer))

## Client: may the local player move over to the driver's seat now (a passenger of a vehicle whose driver's seat is empty)?
func can_take_wheel() -> bool:
	if _my_pid == 0 or _my_seat == 0: return false
	var prop := my_vehicle()
	if not drivable(prop): return false
	var o: Array = world.verbs.occ_cl.get(_my_pid, [])
	return o.is_empty() or int(o[0]) == 0

## Server: leave the seat, stepping out on the side of the seat (or on the roof when that is blocked).
func exit(p: PlayerInfo) -> void:
	var prop := world.props.get_prop(p.vehicle) if p.vehicle != 0 else null
	var sim: VehicleSim = _sims.get(p.vehicle)
	var seat := p.seat
	_free_seat(p)
	world.players.set_seated(p.id, false)
	Net.send(p.id, EMsg.VEH_SEAT, [0, 0])
	if sim and seat == 0: sim.driver = 0; sim.set_input(0.0, 0.0, false)
	if prop == null or not is_instance_valid(prop): return
	if sim != null and not _any_seated(prop.pid): prop.can_sleep = true
	if sim == null:   # a chair or a couch: step out in front of it
		var out: Variant = Seats.exit_transform(world, prop, seat)
		if out != null:
			world.players.teleport(p, out); return
	var size := Registry.prop_size(prop.def_id)
	var b := prop.global_transform.basis
	var space := world.get_world_3d().direct_space_state
	var spot := prop.global_position + Vector3.UP * (size.y * 0.5 + 1.5)
	var sides: Array[Vector3] = [b.x, -b.x, -b.z, b.z]
	if seat_offset(prop, seat).x < 0.0: sides = [-b.x, b.x, -b.z, b.z]
	for side: Vector3 in sides:
		var flat := Vector3(side.x, 0, side.z).normalized()
		var from := prop.global_position + flat * (size.x * 0.5 + 0.9) + Vector3.UP * 2.0
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * (size.y + 6.0), Layers.WORLD | Layers.PROPS, [prop.get_rid()]))
		if not hit.is_empty() and hit.normal.y > 0.7:
			spot = hit.position + Vector3.UP * 0.05; break
	var yaw := atan2(-b.z.x, -b.z.z)
	world.players.teleport(p, Transform3D(Basis(Vector3.UP, yaw), spot))

func player_left(peer: int) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null: return
	var sim: VehicleSim = _sims.get(p.vehicle)
	var seat := p.seat
	_free_seat(p)
	if sim and seat == 0: sim.driver = 0; sim.set_input(0.0, 0.0, false)

## Server: forget the player's seat (p.vehicle and p.seat go back to 0).
func _free_seat(p: PlayerInfo) -> void:
	var occ: Array = _occ.get(p.vehicle, [])
	if p.seat >= 0 and p.seat < occ.size() and occ[p.seat] == p.id: occ[p.seat] = 0
	if not occ.is_empty() and not occ.any(func(o: int) -> bool: return o != 0): _occ.erase(p.vehicle)
	p.vehicle = 0; p.seat = 0

func _any_seated(pid: int) -> bool:
	return _occ.has(pid)

## Server: the simulation of a vehicle prop (tests read speed and friends from it).
func sim_of(prop: Prop) -> VehicleSim: return _sim_for(prop)

# --- server ------------------------------------------------------------------------
func _sim_for(prop: Prop) -> VehicleSim:
	if _sims.has(prop.pid): return _sims[prop.pid]
	var d := Registry.prop(prop.def_id)
	if not d.get("vehicle", false): return null
	var s := VehicleSim.new(prop, d)
	_sims[prop.pid] = s
	return s

func _sv_input(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or p.vehicle == 0: return
	var sim: VehicleSim = _sims.get(p.vehicle)
	if sim == null or sim.driver != peer: return
	var bits: int = d[2]
	sim.set_input(d[0], d[1], bits & 1 != 0)
	if bits & 2 != 0 and sim.flip_cooldown <= 0.0: sim.recover()

func _sv_use(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null: return
	if d[0] == 0 or p.vehicle != 0:
		if p.vehicle != 0: exit(p)
		return
	if not p.alive: return
	var sp := world.players.server_player(peer)   # the same rule as E: the seat must be what the crosshair touches
	var skip: Array[RID] = []
	if sp != null: skip.append(sp.proxy.get_rid())
	var hit := world.aim(world.players.eye(p), world.players.look(p), 7.0, Layers.WORLD | Layers.PROPS, skip)
	if hit.get("kind", "") != "prop" or int(hit.ref) != int(d[0]): return
	enter(p, world.props.get_prop(d[0]))

func _physics_process(dt: float) -> void:
	if world == null: return
	if Net.is_server(): _server_step(dt)

func _server_step(dt: float) -> void:
	var space := world.get_world_3d().direct_space_state
	for pid: int in _occ.keys():   # seats of props that were removed or swapped for something with fewer seats
		var pr := world.props.get_prop(pid)
		var n := seats_of(pr).size() if pr != null and is_instance_valid(pr) else 0
		var occ: Array = _occ[pid]
		for seat in occ.size():
			var o: PlayerInfo = Game.players.get(int(occ[seat]))
			if seat >= n and o != null and o.vehicle == pid: exit(o)
		if n == 0: _occ.erase(pid)
	for prop: Prop in world.props.props.values():
		if not is_instance_valid(prop) or not prop.is_inside_tree(): continue
		var sim: VehicleSim = _sims.get(prop.pid)
		if sim == null:
			if _plain.has(prop.def_id): continue
			sim = _sim_for(prop)
			if sim == null: _plain[prop.def_id] = true; continue
		if sim.driver != 0:
			var p: PlayerInfo = Game.players.get(sim.driver)
			if p == null or not p.alive or p.vehicle != prop.pid:
				if p: exit(p)
				else: sim.driver = 0
				continue
			sim.input_age += dt
			if sim.input_age > INPUT_TIMEOUT: sim.set_input(0.0, 0.0, sim.handbrake)
			p.position = seat_transform(prop).origin
			prop.sleeping = false
		elif prop.sleeping: continue
		if sim.driver == 0 and not world.factory.runs_at(prop.global_position): continue   # nobody is near: a parked vehicle runs no engine
		sim.step(dt, space)
	for pid: int in _sims.keys():
		var pr := world.props.get_prop(pid)
		if pr == null or not is_instance_valid(pr): _sims.erase(pid)
	_state_t += dt
	if _state_t >= 1.0 / STATE_HZ:
		_state_t = 0.0
		_send_state()

func _send_state() -> void:
	var b := StreamPeerBuffer.new()
	var n := 0
	for pid: int in _sims:
		var s: VehicleSim = _sims[pid]
		var moving := s.driver != 0 or absf(s.speed) > 0.1 or absf(s.steer_angle) > 0.02
		if not moving and not _nudge.has(pid): continue
		if moving: _nudge[pid] = true
		else: _nudge.erase(pid)
		b.put_32(pid); b.put_16(clampi(roundi(s.speed * 100.0), -32000, 32000))
		b.put_16(clampi(roundi(s.steer_angle * 1000.0), -3000, 3000))
		b.put_u8((1 if s.skid else 0) | (2 if s.grounded > 0 else 0)); b.put_32(s.driver)
		n += 1
		if n >= 60: break
	if n > 0: Net.broadcast(EMsg.VEH_STATE, [b.data_array], Proto.CH_SNAP)

# --- client ----------------------------------------------------------------------------
func _cl_state(d: Array) -> void:
	var b := StreamPeerBuffer.new(); b.data_array = d[0]
	while b.get_available_bytes() >= 13:
		var pid := b.get_32()
		var v: Dictionary = _views.get_or_add(pid, {"sound_t": 0.0, "skid_t": 0.0, "speed": 0.0, "steer": 0.0, "driver": 0, "skid": false})
		v.speed = b.get_16() / 100.0
		v.steer = b.get_16() / 1000.0
		var flags := b.get_u8()
		v.skid = flags & 1 != 0
		v.driver = b.get_32()

func _process(dt: float) -> void:
	if world == null or not Net.is_client(): return
	if _my_pid != 0: _local_driver(dt)
	_scan_t -= dt
	if _scan_t <= 0.0:   # a parked vehicle with wheels of its own (def wheel_mesh) shows them before it ever moves
		_scan_t = 0.5
		for pr: Prop in world.props.props.values():
			if is_instance_valid(pr) and pr.def.get("wheel_mesh", false) and not _views.has(pr.pid): _views[pr.pid] = {"sound_t": 0.0, "skid_t": 0.0, "speed": 0.0, "steer": 0.0, "driver": 0, "skid": false}
	for pid: int in _views.keys():
		var v: Dictionary = _views[pid]
		var prop := world.props.get_prop(pid)
		if prop == null or not is_instance_valid(prop): _views.erase(pid); continue
		_animate(prop, v, dt)

## Sends driving input. Entering and leaving (E) goes through PlayerManager.
func _local_driver(dt: float) -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_action_just_pressed("reload"):   # a tap lasts one frame, the input goes out every second frame: keep it until it is sent
		if _my_seat == 0: _flip_latch = true
		elif can_take_wheel(): Net.to_server(EMsg.VEH_SWAP)
	_input_t += dt
	if _input_t < 1.0 / 30.0: return
	_input_t = 0.0
	var live := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var t := Input.get_axis("back", "forward") if live else 0.0
	var s := Input.get_axis("right", "left") if live else 0.0
	var bits := 0
	if live and Input.is_action_pressed("jump"): bits |= 1
	if _flip_latch: bits |= 2
	_flip_latch = false
	Net.to_server(EMsg.VEH_INPUT, [t, s, bits], Proto.CH_INPUT)

func _animate(prop: Prop, v: Dictionary, dt: float) -> void:
	var d := Registry.prop(prop.def_id)
	if not v.has("rig"): v.rig = WheelRig.new(prop, d)
	var pos := prop.global_position
	var near := true
	var far := false
	if world.players.camera() != null:
		var dist := pos.distance_to(world.players.camera().global_position)
		near = dist < 45.0; far = dist > FAR_WHEELS
	(v.rig as WheelRig).update(v.speed, v.steer, dt, far)
	if near and v.driver != 0 and not VehicleSound.live:   # the engine is a loop now (audio/vehicle_sound.gd)
		v.sound_t -= dt
		var rpm := clampf(absf(v.speed) / maxf(1.0, float(d.get("top_speed", 25.0))), 0.0, 1.0)
		if v.sound_t <= 0.0:
			Sfx.play("engine", pos, -8.0 + rpm * 4.0)
			v.sound_t = lerpf(0.34, 0.1, rpm)
	v.skid_t -= dt
	if v.skid and v.skid_t <= 0.0 and near:
		Sfx.play("skid", pos)
		v.skid_t = 0.35
