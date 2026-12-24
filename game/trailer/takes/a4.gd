extends TrailerShot
## A4 (5.5-8.0 s): the Yard at work. Four players at once, all through the real calls: one carries a beam in the physgun, one lays blocks on a
## half-built wall, one drives the car across the plaza, one types the code on the shed keypad (the door is wired to it first, as the Yard's lesson asks).
## Retake: the crane is closer (13 m from the wall instead of 22 m) and shorter, 2 m up to 6 m, looking at the shed and the wall.
## Crane up and forward, looking at the shed and the trees. Sun from the front left.
const G1 = preload("res://trailer/takes/g1_common.gd")
const WALL_Z := 58
const WALL_X0 := 44
const WALL_X1 := 52
var carrier: TrailerPuppet
var mason: TrailerPuppet
var driver: TrailerPuppet
var clerk: TrailerPuppet
var beam: Prop
var car: Prop
var keypad: Prop
var _next_cell := WALL_X0 + 5
var _next_t := -0.3
var _typed := false
var _dir_c := Vector3.ZERO

func setup() -> void:
	print("[a4] signs hidden ", G1.hide_signs(rig))
	rig.park_local(Vector3(108, 16, 112))
	rig.sun(34.0, -52.0)
	# the shed door: wire the keypad to it (the Yard's own lesson), keep it open a while after the code
	keypad = rig.prop_near("gadget_keypad", Vector3(39.6, 17.0, 48.1))
	var door := rig.prop_near("gadget_door", Vector3(41.5, 16.0, 48.1))
	var lm := rig.w.logic
	var err := lm.add_wire(keypad.pid, "Out", door.pid, "Open")
	(lm.gadgets[keypad.pid] as Gadget).cfg["duration"] = 12.0
	print("[a4] wire ", err)
	# the half-built wall: two full rows and a part of the third, the mason lays the rest
	G1.wall(rig, WALL_X0, WALL_X1, 16, 17, WALL_Z, "planks", 1, WALL_X0 + 5)
	mason = rig.puppet(1, Vector3(WALL_X0 + 6.5, 16.0, WALL_Z + 1.9), 0.0, 0)
	clerk = rig.puppet(2, Vector3(39.6, 16.0, 49.5), 0.0, 3)
	carrier = rig.puppet(3, Vector3(59.0, 16.0, 64.0), PI / 2.0, 5)
	driver = rig.puppet(4, Vector3(44, 16, 70), 0.0, 1)
	# the carrier lifts a beam
	beam = G1.put(rig, "proto_primitive_beam", Vector3(56.2, 16.6, 64.0), 1.57)
	var eye := carrier.eye()
	_dir_c = Vector3(-0.97, 0.18, 0.0).normalized()
	beam.global_position = eye + _dir_c * 3.0
	beam.rotation = Vector3(0, 0.0, 0)
	carrier.grab(beam, _dir_c, 3.0)
	carrier.face_free()
	# the car goes to the west end of the lane, facing east
	car = rig.prop_near("vehicle_car_hatchback", Vector3(76.5, 19.0, 75.5))
	car.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(40.5, 16.65, 70.0))
	car.linear_velocity = Vector3.ZERO; car.angular_velocity = Vector3.ZERO
	var crates := G1.pile(rig, Vector3(53.5, 16.0, 45.5))     # a prop pile by the shed so the plaza is not empty
	for i in range(crates.size() - 1, 12, -1): rig.w.props.remove(crates[i].pid)
	await rig.wait(1.2)
	print("[a4] beam held ", carrier.is_holding(), " car at ", car.global_position)
	driver.position = car.global_position + Vector3(-2.5, 0, 0)
	print("[a4] seat ", G1.seat_puppet(driver, car, 0))
	carrier.walk([Vector3(50.0, 16.0, 64.0)], 1.25)

func camera() -> void:
	cam = rig.path().spline([Vector3(54.0, 17.7, 74.5), Vector3(51.5, 19.5, 71.0), Vector3(49.0, 22.0, 67.5)]).look_path(Vector3(47.0, 17.6, 60.0), Vector3(44.0, 17.6, 56.0)).lens(60.0, 54.0).easing(CamPath.SMOOTH)
	rig.dof(70.0, 60.0, 0.05)

func frame(t: float, _dt: float) -> void:
	G1.seated_follow(driver)
	if rig.recording or t > -0.6:
		var th := clampf(0.5 + (t + 0.5) * 0.5, 0.0, 1.0)
		G1.drive(driver, th, 0.0)
	if rig.recording:
		if t >= _next_t and _next_cell <= WALL_X1:
			G1.place_block(rig, mason, Vector3i(_next_cell, 17, WALL_Z), "planks")
			mason.avatar.act(HumanMotion.ACT_INTERACT)
			_next_cell += 1; _next_t = t + 0.42
		if t >= 0.2 and not _typed:
			_typed = true
			clerk.avatar.act(HumanMotion.ACT_INTERACT)
			rig.w.logic._sv_input(clerk.info.id, [keypad.pid, "Code", "2468"])
