extends Node
## Team P2: pictures of the race modes: a car in its pit bay, the grid, the circuit with the HUD while driving, the downhill.
## ./gd shot 100 -- --host --map=race_ring --mode=racecircuit --port=32559 --no-save --test=res://tests/p2_race_shot.gd --tag=ring
var w: World
var m: RaceMode
var me: PlayerInfo
var cam: Camera3D
var tag := "ring"

func _ready() -> void:
	tag = str(Config.args.get("tag", "ring"))
	await get_tree().create_timer(3.0).timeout
	w = Game.world; m = w.mode as RaceMode; me = Game.me()
	m.solo = true
	cam = Camera3D.new(); cam.fov = 62.0; cam.far = 600.0; w.add_child(cam)
	await _scenes()
	get_tree().quit(0)

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_p2_race_%s_%s.png" % [tag, n])

func look(from: Vector3, at: Vector3) -> void:
	cam.global_position = from; cam.look_at(at, Vector3.UP); cam.current = true

func _steer(c: Prop) -> float:
	var tr := m.track
	var si := tr.nearest(c.global_position)
	var target := tr.samples[posmod(si + 7, tr.samples.size()) if tr.closed else mini(si + 7, tr.samples.size() - 1)].pos
	var fwd := c.global_transform.basis.z; fwd.y = 0.0
	var to := target - c.global_position; to.y = 0.0
	return clampf(fwd.signed_angle_to(to, Vector3.UP) * 2.0, -1.0, 1.0)

func _scenes() -> void:
	m.force_phase(GameMode.Phase.BUILD)
	await wait(1.0)
	var c := m.chassis_of(me)
	var bay := m._bay_of(me)
	# a built car: barrels on the back, a crate, a thruster
	var b1 := w.props.spawn("proto_barrel_a", Transform3D(c.global_transform.basis, c.global_position + c.global_transform.basis * Vector3(0.0, 0.7, -0.9)), 1)
	var b2 := w.props.spawn("kitchen_crate", Transform3D(c.global_transform.basis, c.global_position + c.global_transform.basis * Vector3(0.0, 0.6, 0.9)), 1)
	w.constraints.add("weld", b1.pid, c.pid, {"pos": b1.global_position}, 1)
	w.constraints.add("weld", b2.pid, c.pid, {"pos": b2.global_position}, 1)
	w.constraints.add("thruster", c.pid, 0, {"pos": Vector3(0, 0.0, -1.1), "dir": Vector3(0, 0, 1), "power": 0.6}, 1)
	await wait(1.5)
	look(c.global_position + Vector3(4.0, 2.6, 5.0), c.global_position + Vector3(0, 0.2, 0))
	await snap("cart")
	look(c.global_position + Vector3(-3.0, 1.6, 3.0), c.global_position + Vector3(0, 0.2, 0))
	await snap("cart2")
	cam.current = false
	await wait(0.3)
	await snap("build_hud")
	m.force_phase(GameMode.Phase.PLAY)
	await wait(0.1)
	await wait(1.5)
	for k in 3:   # other cars on the grid, for the picture
		var xf := m.track.grid_slot(k + 1)
		w.props.spawn("vehicle_car_hatchback" if k % 2 == 0 else "vehicle_car_taxi", Transform3D(xf.basis, xf.origin), 0)
	await wait(2.0)
	cam.current = false
	await snap("grid")
	while not m.go: await wait(0.1)
	var sim := w.vehicles.sim_of(c)
	var shots := 0
	var t := 0.0
	while t < 22.0 and shots < 4:
		for i in 30:
			sim.set_input(1.0, _steer(c), false)
			await get_tree().physics_frame
		t += 0.5
		if int(t * 2) % 8 == 0 and t > 2.0:
			await snap("drive%d" % shots); shots += 1
