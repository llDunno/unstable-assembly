extends TrailerShot
## E4 (55.0-57.0 s): everything at once in the Yard, the A4 crane run backwards (9 m down to 2 m) so the calm establishing shot and this are a matched pair.
## The shed roof burns, an explosive barrel stack goes off, the sofa car drives through and knocks over a tower of crates, three players run for it,
## and in the last frames a pumpkin, punted with the gravity gun by a fourth player, flies into the lens. Every piece is a real game mechanic; the catapult is
## not in this picture (it stands east of the frame), so the pumpkin comes from the gravity gun, not from the catapult.
const G1 = preload("res://trailer/takes/g1_common.gd")
const LANE_Z := 62.5
var car: Dictionary
var driver: TrailerPuppet
var rider: TrailerPuppet
var runners: Array[TrailerPuppet] = []
var puncher: TrailerPuppet
var barrels: Array[Prop] = []
var pumpkin: Prop
var tower: Array[Prop] = []
var _n := 0
var _clock := 0.0
var _lit := 0
var _punted := false
var _ran := false
var _log_t := -9.0

func setup() -> void:
	print("[e4] signs hidden ", G1.hide_signs(rig))
	rig.park_local(Vector3(108, 16, 112))
	rig.sun(34.0, -52.0)
	# the roof of the shed burns: lit along the front edge and in the middle, 10 s ahead
	var lit := 0
	for x in range(35, 49, 2):
		for z in [38, 43, 48, 49]:
			if rig.w.sim.ignite(Vector3i(x, 21, z), 0): lit += 1
	print("[e4] roof cells lit ", lit)
	# the tower of crates and the barrels
	for k in 9:
		tower.append(G1.put(rig, "kitchen_crate", Vector3(52.5, 16.0 + k * 0.49, LANE_Z + 0.2), 0.2 * k))
	for sp: Array in [[53.0, 16.0, 52.0], [54.0, 16.0, 52.6], [53.5, 16.8, 52.3], [52.0, 16.0, 52.8]]:
		var br := G1.put(rig, "proto_barrel_c", Vector3(sp[0], sp[1], sp[2]), 0.4)
		if br != null: barrels.append(br)
	# the sofa car, with its driver and a passenger
	car = G1.sofa_car(rig, Vector3(33.5, 16.02, LANE_Z), PI / 2.0)
	await rig.wait(1.0)
	driver = rig.puppet(1, car.seat.global_position, 0.0, 5)
	rider = rig.puppet(2, car.body.global_position, 0.0, 3)
	G1.seat_puppet(driver, car.seat, 0); G1.seat_puppet(rider, car.body, 2)
	# three more players, the gravity gun player ahead of the lens
	var specs := [[Vector3(43.0, 16.0, 70.0), Vector3(36.0, 16.0, 88.0), 0], [Vector3(47.0, 16.0, 56.0), Vector3(78.0, 16.0, 50.0), 2], [Vector3(38.0, 16.0, 56.0), Vector3(30.0, 16.0, 70.0), 4]]
	for i in specs.size():
		var rp := rig.puppet(3 + i, specs[i][0], 0.0, specs[i][2])
		rp.face(specs[i][0] + (specs[i][0] - specs[i][1]).normalized() * -1.0)
		runners.append(rp)
	puncher = rig.puppet(6, Vector3(47.5, 16.0, 71.5), 0.0, 1)
	puncher.hold("gravgun")
	pumpkin = G1.put(rig, "halloween_pumpkin_orange", Vector3(48.4, 17.0, 70.6), 0.0)
	await rig.wait(0.2)
	# the fire has been going for a while
	for i in 9:
		for _j in 60: G1.seated_follow(driver, 0); G1.seated_follow(rider, 2); await rig.get_tree().process_frame
	print("[e4] after fire ", rig.w.sim.fire.cells.size(), " burning cells; car at ", car.body.global_position)
	# the sofa starts driving; it has 3 s of run-up before the camera
	for i in 60:
		_pump(); await rig.get_tree().process_frame
	print("[e4] car at ", car.body.global_position)

func _pump() -> void:
	G1.seated_follow(driver, 0); G1.seated_follow(rider, 2)
	rig.w.logic.arcade._sv_seat_in(driver.info.id, [0.0, 1.0, 0, 0.0, 0.0])

func camera() -> void:
	# the A4 crane backwards
	cam = rig.path().spline([Vector3(47.0, 25.0, 67.5), Vector3(49.5, 21.0, 73.0), Vector3(52.0, 17.9, 78.0)]).look_path(Vector3(42.0, 18.0, 52.0), Vector3(44.5, 18.2, 55.0)).lens(58.0, 64.0).easing(CamPath.SMOOTH)
	rig.dof(70.0, 60.0, 0.05)

func frame(t: float, _dt: float) -> void:
	if car.is_empty(): return
	_pump()
	if not rig.recording:
		_n += 1; _clock = float(_n) / 60.0
	else:
		_clock = 1.5 + (t + 0.5)
	# barrels go off one after the other: the first one's fuse (2.5 s) runs out at about t = 0.4
	if _lit < barrels.size() and _clock >= 0.0 + 0.25 * float(_lit) - 0.0:
		var ok := rig.w.matter.ignite(barrels[_lit], 0)
		print("[e4] barrel ", _lit, " lit ", ok, " at clock ", _clock)
		_lit += 1
	if rig.recording and not _ran:
		_ran = true
		for i in runners.size():
			var from: Vector3 = runners[i].position
			var away := Vector3(from.x + [-6.0, 12.0, -10.0][i], 16.0, from.z + [14.0, 2.0, 10.0][i])
			runners[i].walk([away], 5.6)
	if rig.recording and t >= 1.54 and not _punted:
		_punted = true
		var aim_at: Vector3 = shot_cam_pos(t + 0.4)
		var from_p := pumpkin.global_position
		var T := from_p.distance_to(aim_at) / 18.0
		var dir := (aim_at + Vector3(0, 0.5 * 9.8 * T * T, 0) - from_p).normalized()
		puncher.info.position = puncher.position
		puncher.face(aim_at)
		puncher.avatar.shoot()
		rig.w.tools._sv_aim(puncher.info.id, [dir, 2.0])
		rig.w.tools._sv_req(puncher.info.id, ["gravgun", "primary", pumpkin.pid, from_p, Vector3.UP, 0.0])
		print("[e4] punt at t=", t, " pumpkin v ", pumpkin.linear_velocity, " target ", aim_at)
	if rig.recording and t - _log_t >= 0.5:
		_log_t = t; print("[e4] t=%.2f car %s burning %d pumpkin %s" % [t, car.body.global_position, rig.w.sim.fire.cells.size(), pumpkin.global_position])

func shot_cam_pos(tt: float) -> Vector3: return cam.eval(tt).pos
