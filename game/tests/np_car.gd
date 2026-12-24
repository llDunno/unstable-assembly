extends Node
## NX_play: every way into a car, as a client of a server that answers 100 ms late (50 ms each way, every message both ways).
## Run through tests/np_car.sh: a dedicated server, a client "Bee" that only sits there (the other player), and the client "Ann" (windowed on the
## invisible desktop, so the pictures are real) who walks up to a car, aims at a part of it, presses E and is watched: seat, camera, body, controls.
## The server also takes test orders (ids 9100 and up) to place the player and the cars, and to make Bee drive or leave.
const TP := 9100            ## C->S [pos, yaw]
const MAKE := 9101          ## C->S [def, pos, yaw, owner: 0 none, 1 the sender, 2 Bee, replace: 1 remove the earlier test car of this kind]
const BEE := 9102           ## C->S [action: 1 Bee drives the test car, 2 Bee leaves, 3 Bee rides in seat 1]
const MADE := 9103          ## S->C [pid, kind]
const CAR := "vehicle_car_sedan"
var OUT := ProjectSettings.globalize_path("res://").path_join("../scratch/np_car").simplify_path()
var lag := 0.05
var role := ""
var w: World
var l: LocalController
var fails := 0
var checks := 0
var made_at := {}
var made := {}              ## kind -> pid, as the server told
var _car_pid := 0

func _ready() -> void:
	lag = float(Config.args.get("lag", 100)) * 0.0005
	role = "server" if Config.is_dedicated() else str(Config.args.get("role", "ann"))
	if role == "ann": get_tree().create_timer(float(Config.args.get("deadline", 400))).timeout.connect(func(): _ok(false, "deadline"); _finish())
	if role == "server":
		Net.on_server(TP, _sv_tp, [Proto.V3, Proto.F], 50.0)
		Net.on_server(MAKE, _sv_make, [Proto.S, Proto.V3, Proto.F, Proto.I, Proto.I], 50.0)
		Net.on_server(BEE, _sv_bee, [Proto.I], 50.0)
		_delay_server()
	elif role == "ann":
		Net.on_client(MADE, func(d: Array): made[str(d[1])] = int(d[0]); made_at[str(d[1])] = Time.get_ticks_msec())
		Game.session_ready.connect(func(): _go.call_deferred(), CONNECT_ONE_SHOT)
		DirAccess.make_dir_recursive_absolute(OUT)

# ------------------------------------------------------------------------------------------------ delay
func _delay_server() -> void:
	for msg: int in Net._server_h.keys():
		var h: Array = Net._server_h[msg]
		var orig: Callable = h[0]
		h[0] = func(peer: int, d: Array) -> void:
			await get_tree().create_timer(lag).timeout
			if orig.is_valid(): orig.call(peer, d)

func _delay_client() -> void:
	for msg: int in Net._client_h.keys():
		if msg == MADE: continue
		var orig: Callable = Net._client_h[msg]
		Net._client_h[msg] = func(d: Array) -> void:
			await get_tree().create_timer(lag).timeout
			if orig.is_valid(): orig.call(d)

# ------------------------------------------------------------------------------------------------ server
func _player(name_: String) -> PlayerInfo:
	for p: PlayerInfo in Game.players.values(): if p.name == name_: return p
	return null

func _sv_tp(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null: return
	Game.world.players.teleport(p, Transform3D(Basis(Vector3.UP, d[1]), d[0]))

func _sv_make(peer: int, d: Array) -> void:
	var bee := _player("Bee")
	var own: int = peer if d[3] == 1 else (bee.id if d[3] == 2 and bee != null else 0)
	var kind := str(d[0])
	if d[4] == 1:
		for pr: Prop in Game.world.props.props.values():
			if pr.has_meta("np_kind") and pr.get_meta("np_kind") == kind: Game.world.props.remove(pr.pid)
	var pr := Game.world.props.spawn(kind, Transform3D(Basis(Vector3.UP, d[2]), d[1]), own, false)
	if pr == null: return
	pr.set_meta("np_kind", kind)
	print("[np_car] server made ", kind, " pid ", pr.pid, " at ", pr.global_position, " owner ", own)
	Net.send(peer, MADE, [pr.pid, kind])

func _sv_bee(_peer: int, d: Array) -> void:
	var bee := _player("Bee")
	var car: Prop = null
	for pr: Prop in Game.world.props.props.values(): if pr.has_meta("np_kind") and pr.get_meta("np_kind") == CAR: car = pr
	if bee == null or car == null: print("[np_car] server: no Bee or no car"); return
	var vm := Game.world.vehicles
	match int(d[0]):
		1:
			Game.world.players.teleport(bee, Transform3D(Basis(), car.global_position + Vector3(0, 0.5, 6)))
			print("[np_car] server: Bee drives: ", vm.enter(bee, car, 0))
		2: vm.exit(bee)
		3: print("[np_car] server: Bee rides: ", vm.enter(bee, car, 1))

# ------------------------------------------------------------------------------------------------ the client
func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ok(good: bool, what: String) -> void:
	checks += 1
	if not good: fails += 1
	print("[np_car] ", "ok   " if good else "FAIL ", what)

func _finish() -> void:
	print("[np_car] RESULT ", "PASS" if fails == 0 else "FAIL", " (%d checks, %d failed)" % [checks, fails])
	get_tree().quit(0 if fails == 0 else 1)

func _shot(name_: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [OUT, name_])

func _aim_at(target: Vector3) -> void:
	var d := (target - l.eye_pos()).normalized()
	l.yaw = atan2(-d.x, -d.z); l.pitch = asin(d.y)

## A key event as the keyboard makes it: it reaches the game at the start of a frame, like a real press.
func _key(action: String, down: bool) -> void:
	var e := InputEventAction.new(); e.action = action; e.pressed = down
	Input.parse_input_event(e)

func _car() -> Prop: return w.props.get_prop(_car_pid)

## Waits until the car stands still on this client (a busy machine settles it later than a quiet one), 6 s at most.
func _settle(c: Prop) -> void:
	var still := 0
	for i in 60:
		var y0 := c.global_position.y
		await _wait(0.1)
		still = still + 1 if absf(c.global_position.y - y0) < 0.005 and c.linear_velocity.length() < 0.05 else 0
		if still >= 4: return

## A fresh car at the test spot, facing +Z, and Ann put at `stand` (car space).
func _setup(stand: Vector3, owner := 1, def := CAR, yaw := 0.0) -> void:
	made.erase(def)
	var at := Vector3(64.0, 17.1, 64.0)
	Net.to_server(MAKE, [def, at, yaw, owner, 1])
	for i in 60:
		await _wait(0.1)
		if made.has(def): break
	_car_pid = int(made.get(def, 0))
	await _wait(1.2)       # the car settles on its wheels
	var c := _car()
	if c == null: _ok(false, "the car is here"); return
	await _settle(c)
	var spot := c.global_transform * stand
	spot.y = 17.0 + maxf(0.0, stand.y)
	Net.to_server(TP, [spot, 0.0])
	await _wait(0.9)

## Ann looks at `aim` (car space), taps E, waits for the answer. Returns the seat she ended in (-1: none).
func _press_e(aim: Vector3, label: String, look_first := true) -> int:
	var c := _car()
	if look_first: _aim_at(c.global_transform * aim)
	await _wait(0.45)    # the server must have seen where she looks (100 ms round trip and a state every 33 ms)
	w.verbs.use_pressed()
	await _wait(0.05)
	w.verbs.use_released()
	await _wait(1.0)
	var seat := -1
	if l.seat != null and w.vehicles.my_pid() == _car_pid: seat = w.vehicles.my_seat()
	var on_chair := l.seat != null and l.seat.def_id != CAR
	print("[np_car] %s: seat=%d (on something else: %s) third=%s" % [label, seat, str(on_chair), str(l.is_third())])
	return seat

func _leave() -> void:
	if l.seat == null: return
	w.verbs.use_pressed(); await _wait(0.05); w.verbs.use_released()
	await _wait(1.2)

func _go() -> void:
	_delay_client()
	await _wait(1.5)
	w = Game.world; l = w.players.local
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	l.bot = {"move": Vector2.ZERO}
	for i in 9: Game.set_slot(i, "")
	await _wait(1.0)
	l.third = false
	var cases := [
		# label, stand (car space; +Z is the front, +X the driver's side), aim at (car space)
		["door_driver", Vector3(2.2, 0, 0.2), Vector3(0.82, 0.45, 0.2)],
		["door_passenger", Vector3(-2.2, 0, 0.2), Vector3(-0.82, 0.45, 0.2)],
		["door_rear_passenger", Vector3(-2.2, 0, -0.9), Vector3(-0.82, 0.45, -0.9)],
		["hood", Vector3(0, 0, 3.6), Vector3(0, 0.3, 1.5)],
		["boot", Vector3(0, 0, -3.8), Vector3(0, 0.45, -1.7)],
		["roof_from_side", Vector3(2.4, 0, -0.2), Vector3(0.1, 0.75, -0.2)],
		["wheel_front_right", Vector3(-2.2, 0, 1.3), Vector3(-0.8, -0.2, 1.25)],
		["wheel_rear_left", Vector3(2.2, 0, -1.2), Vector3(0.8, -0.2, -1.2)],
	]
	var only := str(Config.args.get("only", ""))
	for cs: Array in cases:
		if only != "" and only != "doors": break
		await _setup(cs[1])
		var seat := await _press_e(cs[2], str(cs[0]))
		_ok(seat == 0, "%s: E puts the first player in the driver's seat (got %d)" % [cs[0], seat])
		if seat >= 0:
			await _shot(str(cs[0])); await _leave()
	for s: String in ["roof", "holding", "fresh", "chair", "other", "rider", "drive"]:
		if only != "" and only != "doors" and only != s: continue
		if only == "doors": break
		await call("_scenario_" + {"roof": "standing_on", "holding": "holding", "fresh": "fresh", "chair": "chair", "other": "other_owner", "rider": "rider", "drive": "drive"}[s])
	_finish()

func _scenario_standing_on() -> void:
	await _setup(Vector3(0, 0, -0.2))
	var c := _car()
	# the car must stand still on its wheels before she is put on it, and she must really stand on the roof (feet well above the ground) before E is judged: try again a few times
	var on_roof := false
	var roof_h := 0.0
	for attempt in 5:
		await _settle(c)
		var roof := c.global_transform * Vector3(0.0, 1.5, -0.2)
		Net.to_server(TP, [roof, 0.0])
		await _wait(1.2)
		on_roof = l.is_on_floor() and l.global_position.y > c.global_position.y + 0.5
		roof_h = l.global_position.y - c.global_position.y
		print("[np_car]   attempt %d: feet y %.2f, car origin y %.2f, on roof %s" % [attempt + 1, l.global_position.y, c.global_position.y, str(on_roof)])
		if on_roof: break
	_aim_at(c.global_transform * Vector3(0.0, 0.74, -0.75))   # the roof under her, towards the back
	for i in 3:
		print("[np_car]   t=%.1f feet y %.2f floor %s vel.y %.2f car y %.2f car freeze %s sleeping %s layer %d mask %d shapes %d" % [i * 0.1, l.global_position.y, str(l.is_on_floor()), l.velocity.y, c.global_position.y, str(c.freeze), str(c.sleeping), c.collision_layer, c.collision_mask, c.get_child_count()])
		await _wait(0.1)
	print("[np_car] on the roof: feet y %.2f, car origin y %.2f, roof (hull top) y %.2f, on floor %s" % [l.global_position.y, c.global_position.y, c.global_position.y + 0.74, str(l.is_on_floor())])
	await _wait(0.45)
	w.verbs.use_pressed(); await _wait(0.05); w.verbs.use_released(); await _wait(1.0)
	var seat := w.vehicles.my_seat() if l.seat != null and w.vehicles.my_pid() == _car_pid else -1
	print("[np_car] standing on the roof, looking down: seat=%d, feet at %.2f above the car origin" % [seat, l.global_position.y - c.global_position.y])
	_ok(on_roof, "she stands on the roof (feet %.2f above the car origin)" % roof_h)
	_ok(seat == 0, "standing on the roof and pressing E: driver's seat (got %d)" % seat)
	if seat == 0:
		await _shot("standing_on_roof"); await _leave()

func _scenario_holding() -> void:
	await _setup(Vector3(2.4, 0, 0.2))
	Game.set_slot(0, "tool:physgun"); Game.select(0)
	made.erase("proto_box_a")
	Net.to_server(MAKE, ["proto_box_a", l.global_position + Vector3(0.0, 0.6, 2.2), 0.0, 1, 1])
	for i in 40:
		await _wait(0.1)
		if made.has("proto_box_a"): break
	print("[np_car] box made: ", made.get("proto_box_a", "none"), " props here: ", w.props.props.keys())
	await _wait(2.5)
	var box := w.props.get_prop(int(made.get("proto_box_a", 0)))
	if box == null: _ok(false, "the box to hold"); return
	_aim_at(box.global_position)
	await _wait(0.45)
	l.bot = {"move": Vector2.ZERO, "primary": true}
	await _wait(1.2)
	_ok(box.held_by == Net.my_id(), "the physgun holds a box")
	_aim_at(_car().global_transform * Vector3(0.82, 0.45, 0.2))   # the held box follows the aim and hangs between the eye and the car
	await _wait(0.9)
	w.verbs.use_pressed(); await _wait(0.05); w.verbs.use_released(); await _wait(1.0)
	var seat := w.vehicles.my_seat() if l.seat != null and w.vehicles.my_pid() == _car_pid else -1
	print("[np_car] holding a prop with the physgun, E at the driver's door: seat=%d" % seat)
	_ok(seat == 0, "holding a prop: E on the door still gets the driver's seat (got %d)" % seat)
	if seat == 0:
		await _shot("holding_prop"); await _leave()
	l.bot = {"move": Vector2.ZERO}
	await _wait(0.5)
	Game.set_slot(0, ""); Game.select(0)

func _scenario_fresh() -> void:
	made.erase(CAR)
	Net.to_server(TP, [Vector3(64, 17, 54), 0.0])
	await _wait(1.0)
	Net.to_server(MAKE, [CAR, Vector3(64, 17.1, 58.5), 0.0, 1, 1])
	var t0 := Time.get_ticks_msec()
	var c: Prop = null
	while Time.get_ticks_msec() - t0 < 6000:
		await get_tree().process_frame
		if made.has(CAR) and w.props.get_prop(int(made[CAR])) != null:
			c = w.props.get_prop(int(made[CAR])); break
	_car_pid = int(made.get(CAR, 0))
	print("[np_car] the server answered after %d ms, the car was on this client after %d ms" % [int(made_at.get(CAR, 0)) - t0, Time.get_ticks_msec() - t0])
	if c == null: _ok(false, "a car that has just been spawned arrives"); return
	_aim_at(c.global_transform * Vector3(0.0, 0.5, -1.5))
	w.verbs.use_pressed(); await _wait(0.05); w.verbs.use_released()
	await _wait(1.3)
	var seat := w.vehicles.my_seat() if l.seat != null and w.vehicles.my_pid() == _car_pid else -1
	print("[np_car] E in the first moments of a car: seat=%d, after %d ms" % [seat, Time.get_ticks_msec() - t0])
	_ok(seat == 0 or seat == -1, "a car spawned a moment ago: no wrong seat (got %d)" % seat)
	if seat == 0: await _leave()
	else:
		await _wait(1.0)
		var s2 := await _press_e(Vector3(0.0, 0.5, -1.5), "fresh car, second try")
		_ok(s2 == 0, "the same car a second later: driver's seat (got %d)" % s2)
		if s2 == 0: await _leave()

func _scenario_chair() -> void:
	await _setup(Vector3(2.4, 0, 0.2))
	made.erase("furniture_chair_a")
	var c := _car()
	Net.to_server(MAKE, ["furniture_chair_a", c.global_transform * Vector3(1.55, 0.0, 0.2) + Vector3(0, 0.5, 0), 0.0, 0, 1])
	for i in 40:
		await _wait(0.1)
		if made.has("furniture_chair_a"): break
	await _wait(1.2)
	var seat := await _press_e(Vector3(0.82, 0.62, 0.2), "chair between her and the car")
	print("[np_car] chair near the door: seat=%d (on a chair? %s)" % [seat, str(l.seat != null and l.seat.def_id != CAR)])
	if l.seat != null:
		await _shot("chair_near"); await _leave()

func _scenario_other_owner() -> void:
	await _setup(Vector3(2.2, 0, 0.2), 2)
	var seat := await _press_e(Vector3(0.82, 0.45, 0.2), "a car somebody else spawned")
	_ok(seat == 0, "a car of another player: driver's seat (got %d)" % seat)
	if seat == 0: await _leave()

func _scenario_rider() -> void:
	await _setup(Vector3(-2.2, 0, 0.2), 2)
	Net.to_server(BEE, [1])          # Bee gets in and drives
	await _wait(1.5)
	Net.to_server(TP, [_car().global_transform * Vector3(-2.2, 0, 0.2), 0.0])
	await _wait(1.0)
	var seat := await _press_e(Vector3(-0.82, 0.45, 0.2), "E at the passenger door while Bee drives")
	_ok(seat > 0, "somebody drives: the second player rides (seat %d)" % seat)
	if seat > 0:
		await _shot("rider_seat")
		_ok(not w.vehicles.can_take_wheel(), "no take-the-wheel offer while Bee drives")
		Net.to_server(BEE, [2])      # Bee leaves
		await _wait(1.5)
		_ok(w.vehicles.can_take_wheel(), "the driver left: the passenger is offered the wheel")
		await _shot("rider_offer")
		_key("reload", true); await _wait(0.12); _key("reload", false)
		await _wait(1.2)
		_ok(w.vehicles.my_seat() == 0 and l.seat != null, "R moves the passenger to the driver's seat (seat %d)" % w.vehicles.my_seat())
		await _drive_check("after moving over")
		await _leave()

func _drive_check(label: String) -> void:
	var c := _car()
	var start := c.global_position
	Input.action_press("forward")
	await _wait(2.5)
	var moved := c.global_position.distance_to(start)
	Input.action_release("forward")
	var cam := w.players.camera()
	var cam_d := cam.global_position.distance_to(c.global_position) if cam != null else -1.0
	print("[np_car] %s: the car moved %.1f m in 2.5 s with W held; camera %.1f m from the car; body %.2f m from its seat" % [label, moved, cam_d, l.global_position.distance_to(w.vehicles.seat_transform(c, w.vehicles.my_seat()).origin)])
	_ok(moved > 3.0, "%s: W drives the car" % label)
	_ok(cam_d > 0.5 and cam_d < 12.0, "%s: the camera stays near the car (%.1f m)" % [label, cam_d])
	await _shot("driving_" + label.replace(" ", "_"))
	Input.action_press("back"); await _wait(2.0); Input.action_release("back")

func _scenario_drive() -> void:
	await _setup(Vector3(2.2, 0, 0.2))
	var seat := await _press_e(Vector3(0.82, 0.45, 0.2), "drive")
	if seat == 0:
		await _drive_check("first driver")
		await _leave()
		_ok(l.seat == null, "E leaves the car")
