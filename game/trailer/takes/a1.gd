extends TrailerShot
## A1 (0-2 s): the Yard at midday. A player holds the red car four metres up in the physgun beam, it turns slowly against the sky;
## on the second beat (1.0 s) the player swings and lets go and the car leaves frame right. Low camera behind the right shoulder,
## pushing in and tilting up, then a whip pan right with the throw. Real physgun grab and release, the throw velocity is staged.
const FEET := Vector3(60, 16, 70)
const HOLD_AT := Vector3(60.8, 21.0, 64.0)
const RELEASE_T := 1.0
var player: TrailerPuppet
var car: Prop
var _dir0 := Vector3.ZERO
var _dist := 6.0
var _let_go := false

func setup() -> void:
	rig.park_local(Vector3(108, 16, 112))
	rig.sun(44.0, -28.0)
	player = rig.puppet(1, FEET, 0.0, 5)       # preset 5: the workshop outfit
	var eye := player.eye()
	_dir0 = (HOLD_AT - eye).normalized(); _dist = eye.distance_to(HOLD_AT)
	car = rig.prop_near("vehicle_car_hatchback", Vector3(76.5, 19.0, 75.5))
	car.global_transform = Transform3D(Basis(Vector3.UP, 0.6), HOLD_AT + Vector3(2.0, -1.0, 2.0))      # lifted from the ramp, upright, then the beam takes it
	car.linear_velocity = Vector3.ZERO; car.angular_velocity = Vector3.ZERO
	player.grab(car, _dir0, _dist)
	await rig.wait(3.0)
	print("[a1] car at ", car.global_position, " wanted ", HOLD_AT, " held ", player.is_holding())

func camera() -> void:
	cam = rig.path().dolly(Vector3(61.5, 16.5, 72.6), Vector3(61.1, 16.8, 71.5)).look_path(HOLD_AT + Vector3(-0.3, -1.8, 0.0), HOLD_AT + Vector3(-0.1, -1.0, 0.0)).lens(58.0, 52.0)
	rig.dof(9.0, 25.0, 0.12)
	cam.whip(1.7, 2.15, -34.0)

func frame(t: float, _dt: float) -> void:
	if car == null: return
	if not _let_go:
		car.angular_velocity = Vector3(0.0, 0.55, 0.0)      # the slow turn in the beam
		var k := CamPath.shape((t - 0.55) / 0.42, CamPath.SMOOTH)
		var throw_dir := Vector3(0.93, 0.3, -0.2).normalized()
		player.aim_hold(_dir0.slerp(throw_dir, k), _dist)
		if t >= RELEASE_T and rig.recording:
			_let_go = true
			player.release(Vector3(17.0, 6.2, -1.4))
