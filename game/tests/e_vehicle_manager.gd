extends Node
## VehicleManager on a dedicated server with fake props: enter, drive through the input message, exit.
## ./gd run -- --server --port=25560 --no-save --test=res://tests/e_vehicle_manager.gd
const Fakes := preload("res://tests/e_fakes.gd")
var failures := 0

func _check(ok: bool, msg: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", msg)
	if not ok: failures += 1

func _ready() -> void:
	get_tree().create_timer(40.0).timeout.connect(func(): _check(false, "timeout"); _end())
	_run()

func _end() -> void:
	print("[test] ", "PASS" if failures == 0 else "FAIL", " vehicle manager")
	get_tree().quit(0 if failures == 0 else 1)

func _run() -> void:
	for i in 3: await get_tree().process_frame
	var world := Game.world
	var fp := Fakes.FakePlayers.new(); fp.name = "P2"; world.remove_child(world.players); world.add_child(fp); world.players = fp
	var props := Fakes.FakeProps.new(); props.name = "Props2"; world.remove_child(world.props); world.add_child(props); world.props = props
	var fl := StaticBody3D.new(); fl.collision_layer = Layers.WORLD
	var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(300, 2, 300); cs.shape = bx; cs.position.y = -1; fl.add_child(cs); world.add_child(fl)
	var id := "vehicle_truck_red"
	var d := Registry.prop(id)
	var car := props.spawn(id, Transform3D(Basis(), Vector3(0, float(d.wheels[0].radius) - float(d.wheels[0].pos[1]) + 0.05, 0)), 0)
	car.freeze = false
	for s in Registry.prop_shapes(id):
		var c := CollisionShape3D.new(); c.shape = s; car.add_child(c)
	car.collision_layer = Layers.PROPS; car.collision_mask = Layers.WORLD
	var p := PlayerInfo.new(); p.id = 3001; p.name = "Driver"; p.ready = true; p.alive = true; p.position = Vector3(3, 0, 0)
	Game.players[p.id] = p
	var vm := world.vehicles
	await get_tree().create_timer(1.0).timeout
	_check(not vm.enter(p, null), "cannot enter nothing")
	p.position = Vector3(60, 0, 0)
	_check(not vm.enter(p, car), "too far to enter")
	p.position = Vector3(3, 0, 0)
	_check(vm.enter(p, car) and p.vehicle == car.pid and vm.driver_of(car) == p.id, "enter")
	var q := Game.players.duplicate(); var p2 := PlayerInfo.new(); p2.id = 3002; p2.ready = true; p2.alive = true; p2.position = Vector3(3, 0, 1)
	Game.players[p2.id] = p2
	_check(not vm.enter(p2, car, 0), "the driver's seat is taken")
	_check(vm.enter(p2, car) and p2.seat > 0 and vm.driver_of(car) == p.id, "a second rider takes a passenger seat and the driver keeps driving")
	vm.exit(p2)
	fp.log.clear()
	_check(vm.seat_transform(car).origin.distance_to(car.global_position) < 3.0, "seat is inside the vehicle")
	for i in 5:
		vm._sv_input(p.id, [1.0, 0.0, 0])
		await get_tree().create_timer(0.3).timeout
	var v: float = vm.sim_of(car).speed
	_check(v > 4.0, "drives forward (%.1f m/s)" % v)
	_check(p.position.distance_to(car.global_position) < 3.0, "driver follows the vehicle")
	car.global_transform = Transform3D(Basis(Vector3.BACK, PI), car.global_position + Vector3.UP * 2.0)
	car.linear_velocity = Vector3.ZERO; car.angular_velocity = Vector3.ZERO
	vm._sv_input(p.id, [0.0, 0.0, 2])
	await get_tree().create_timer(1.0).timeout
	_check(vm.sim_of(car).upright() > 0.9, "flip key rights the vehicle")
	vm._sv_use(p.id, [0])
	_check(p.vehicle == 0 and vm.driver_of(car) == 0 and fp.count("teleport") == 1, "exit teleports the driver out")
	vm.enter(p, car)   # the seat message needs a clear view of the vehicle, see u_review.gd
	_check(p.vehicle == car.pid, "enter")
	vm.player_left(p.id)
	_check(p.vehicle == 0 and vm.driver_of(car) == 0, "leaving the game frees the seat")
	_end()
