extends TrailerShot
## C3 (2.5 s): the last crate onto the red pickup, then it drives off. Two crates already stand on the bed; a player lowers the third onto it
## with the physgun (real grab and release), walks to the cab, gets in, and the pickup drives west along the river road. The camera starts
## behind the tailgate, pulls back and rises, and ends front three-quarter. The driver input goes in through the same call a client uses.
const GY := 21
const G1Common := preload("res://trailer/takes/g1_common.gd")
const TRUCK_AT := Vector3(84.0, 21.95, 80.0)
var truck: Prop
var worker: TrailerPuppet
var crate: Prop
var _dir0 := Vector3.ZERO
var _dist := 3.0
var _hold_to := Vector3.ZERO
var _seated := false
var _released := false
var _door := Vector3.ZERO
var _first: Prop

func setup() -> void:
	rig.park_local(Vector3(60, 24, 60))
	rig.sun(46.0, 40.0)
	G2Line.flat(rig.w, 40, 100, 70, 90, GY, 77, 83)
	truck = rig.w.props.spawn("vehicle_truck_red", Transform3D(Basis(Vector3.UP, -PI * 0.5), TRUCK_AT), 1, false)
	await rig.wait(1.5)
	var xf := rig.w.vehicles.seat_transform(truck, 0)
	var side := signf(truck.global_transform.basis.x.dot(xf.origin - truck.global_position))
	var sdir: Vector3 = truck.global_transform.basis.x * (side if side != 0.0 else 1.0)
	_door = xf.origin + sdir * 1.2; _door.y = GY
	print("[c3] truck ", truck.global_position, " seat0 ", xf.origin, " door ", _door)
	var fm := rig.w.factory
	var fm0 := rig.w.factory
	var pre := fm0.make_crate("iron_plate", 20, TRUCK_AT + Vector3(0.15, 1.2, 0.0), 0)     # one crate is already on the bed (it settles during the wait)
	pre.linear_velocity = Vector3.ZERO
	await rig.wait(2.0)
	print("[c3] cargo crates ", fm.loose_crates())
	var tgt := TRUCK_AT + Vector3(0.95, 1.6, 0.0)
	var feet := Vector3(TRUCK_AT.x + 1.6, GY, TRUCK_AT.z + 2.6)
	worker = rig.puppet(1, feet, 0.0, 5)
	worker.info.position = feet
	worker.face(tgt)
	var eye := worker.eye()
	crate = fm.make_crate("iron_plate", 20, tgt, 0)
	crate.linear_velocity = Vector3.ZERO
	_hold_to = tgt + Vector3(0, 0.0, 0.0)
	_dir0 = (crate.global_position - eye).normalized(); _dist = eye.distance_to(crate.global_position)
	worker.grab(crate, _dir0, _dist)
	await rig.wait(1.0)
	print("[c3] holding ", worker.is_holding(), " crate at ", crate.global_position)

func play() -> void:
	await rig.until(0.05)
	crate.rotation = Vector3.ZERO; crate.angular_velocity = Vector3.ZERO
	if worker.is_holding(): worker.release(Vector3.ZERO)
	_released = true
	await rig.until(0.55)
	G1Common.weld(rig, worker, crate, crate.global_position, truck, truck.global_position + Vector3(0.9, 0.0, 0.0))
	await rig.until(0.6)
	worker.face_free()
	worker.hold("")
	worker.walk([Vector3(TRUCK_AT.x + 0.5, GY, TRUCK_AT.z + 2.6), Vector3(_door.x, GY, _door.z)], 2.4)
	await rig.until(0.95)
	worker.info.position = worker.position
	var ok := G2Drive.board(worker, truck, 0)
	print("[c3] board ", ok, " vehicle ", worker.info.vehicle, " alive ", worker.info.alive, " driver ", rig.w.vehicles.driver_of(truck), " held_by ", truck.held_by)
	_seated = true

func camera() -> void:
	if str(Config.args.get("cam", "")) == "cab":
		cam = rig.path().pos_fn(func(_u: float, _t: float) -> Vector3: return truck.global_position + Vector3(2.6, 1.6, 3.2)).look_at(Callable(self, "truck_pt")).lens(40.0, 40.0)
		return
	var tr := truck
	var f := func(u: float, _t: float) -> Vector3:
		var phi := deg_to_rad(lerpf(8.0, 148.0, CamPath.shape(u, CamPath.SMOOTH)))
		var r := lerpf(3.4, 9.0, CamPath.shape(u, CamPath.SMOOTH))
		var h := lerpf(1.6, 3.8, CamPath.shape(u, CamPath.SMOOTH))
		return tr.global_position + Vector3(r * cos(phi), h, -r * sin(phi))
	cam = rig.path().pos_fn(f).look_at(Callable(self, "truck_pt")).lens(52.0, 46.0)

func truck_pt() -> Vector3: return truck.global_position + Vector3(0.0, 1.0, 0.0)

func frame(t: float, _dt: float) -> void:
	if truck == null: return
	if worker != null and worker.is_holding() and not _released:
		var k := CamPath.shape((t + 0.5) / 0.5, CamPath.SMOOTH)
		var tgt := _hold_to + Vector3(0, -1.05 * k, 0)
		worker.aim_hold((tgt - worker.eye()).normalized(), worker.eye().distance_to(tgt))
		crate.rotation = Vector3.ZERO; crate.angular_velocity = Vector3.ZERO      # the crate rides level in the beam
	if rig.recording and int(t * 10.0) % 5 == 0 and absf(t * 10.0 - roundf(t * 10.0)) < 0.05: print("[c3] crate ", crate.global_position, " rot ", crate.rotation_degrees, " t ", snappedf(t, 0.01), " truck ", truck.global_position, " v ", truck.linear_velocity, " seated ", _seated, " worker ", worker.position, " vis ", worker.visible, " seat_prop ", worker.seat_prop)
	if _seated:
		G2Drive.follow(worker)
		G2Drive.input(worker, clampf((t - 1.0) * 0.9, 0.0, 0.8), 0.0)
