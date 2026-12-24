extends TrailerShot
## E3 (1.5 s): Town, the road at x 88-99. Planks and glass, a wall 12 wide and 6 high across the street. Impact breaks (host rule level 2) are real, but a hit breaks at most 6
## blocks, so a volley of five crates goes in first (hole), then the car, let go from the physgun beam of a player up the street, comes through the hole toward the lens.
## The crates are spawned in flight (staged throw), the car release is the real physgun release with a staged velocity.
const X0 := 88
const Z_WALL := 64
const G := 16
var thrower: TrailerPuppet
var runner: TrailerPuppet
var car: Prop


var crates: Array[Prop] = []
var _volley := false


var _let_go := false
var _ran := false
var _dir0 := Vector3.ZERO
var _dist := 4.6
var _broke0 := 0

func setup() -> void:
	Config.args["impact_blocks"] = "2"
	rig.park_local(Vector3(60, 16, 20))
	rig.sun(38.0, 150.0)
	var planks := Registry.block_id("planks"); var glass := Registry.block_id("glass"); var brick := Registry.block_id("brick")
	for x in range(X0, X0 + 12):
		for y in 6:
			var id := planks
			if (y == 3 or y == 4) and (x - X0) % 4 != 3: id = glass
			rig.w.voxels.set_block(Vector3i(x, G + y, Z_WALL), id, 0)
	for x in range(X0, X0 + 12): rig.w.voxels.set_block(Vector3i(x, G + 6, Z_WALL), brick, 0)
	thrower = rig.puppet(1, Vector3(93.0, G, 88.0), 0.0, 5)
	runner = rig.puppet(2, Vector3(95.0, G, 58.5), PI, 3)
	runner.face(Vector3(95.0, G, 70.0))
	var eye := thrower.eye()
	var hold_at := Vector3(93.0, G + 2.2, 83.4)
	_dir0 = (hold_at - eye).normalized(); _dist = eye.distance_to(hold_at)
	car = rig.w.props.spawn("vehicle_car_hatchback", Transform3D(Basis(Vector3.UP, PI * 0.5), hold_at), 0, false)
	await rig.wait(0.6)
	car.global_transform = Transform3D(Basis(Vector3.UP, PI), hold_at); car.linear_velocity = Vector3.ZERO; car.angular_velocity = Vector3.ZERO
	thrower.grab(car, _dir0, _dist)
	await rig.wait(2.0)
	print("[e3] car ", car.global_position, " held ", thrower.is_holding())
	_broke0 = rig.w.impacts.broken_total

func _count() -> int:
	var n := 0
	for x in range(X0, X0 + 12): for y in 7: if rig.w.voxels.get_block(Vector3i(x, G + y, Z_WALL)) != 0: n += 1
	return n

func camera() -> void:
	cam = rig.path().dolly(Vector3(90.6, 17.1, 54.0), Vector3(91.4, 17.3, 55.4)).look_path(Vector3(93.2, 18.0, 64.0), Vector3(93.4, 17.8, 61.0)).lens(62.0, 58.0)
	rig.dof(40.0, 40.0, 0.06)

func play() -> void:
	await rig.until(0.0)

func frame(t: float, _dt: float) -> void:
	if car == null or not rig.recording: return
	if not _volley and t >= 0.0:
		_volley = true
		var i := 0
		for lane: float in [90.6, 92.4, 94.6, 96.4, 98.2]:
			var c := rig.w.props.spawn("city_box_a", Transform3D(Basis(Vector3.UP, 0.4 * i), Vector3(lane, G + 1.6 + 1.4 * float(i % 2), 72.0 + 0.6 * i)), 0, false)
			if c != null: c.linear_velocity = Vector3(0.0, 1.0, -24.0); c.impact_grace = 0.0; crates.append(c)
			i += 1
	if not _ran and t >= -0.2:
		_ran = true
		runner.walk([Vector3(105.0, G, 58.0)], 5.5)
	if not _let_go:
		car.angular_velocity = Vector3.ZERO
		if t >= -0.05:
			_let_go = true
			thrower.release(Vector3(0.0, 3.4, -29.0)); car.impact_grace = 0.0
