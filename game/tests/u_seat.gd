extends Node
## Seats (docs/DEPTH.md items 234, 248, 279): chairs, couches, benches, stools, beds and rugs seat players with a pose and
## an exit, a second sitter is refused, vehicles carry passengers. ./gd run -- --host --map=void --port=27301 --no-ui --no-save --test=res://tests/u_seat.gd
const T := preload("res://tests/b_util.gd")
const U := preload("res://tests/u_util.gd")
var w: World
var me: PlayerInfo

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "u_seat"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	me = T.player(1, Vector3(0, 0.05, 0))
	await _data()
	await _chair()
	await _couch()
	await _poses()
	await _exit_and_carry()
	await _vehicle()
	T.finish(get_tree(), "u_seat")

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func _data() -> void:
	var ids := Seats.seatable()
	var furniture := ids.filter(func(i: String) -> bool: return not Registry.prop(i).get("vehicle", false))
	T.ok(furniture.size() >= 30, "%d chairs, couches, benches, beds and rugs seat players" % furniture.size())
	var bad := []
	for id: String in furniture:
		var d := Registry.prop(id)
		var seats: Array = d.get("seats", [])
		var size := Registry.prop_size(id)
		for s: Array in seats:
			if absf(s[0]) > size.x * 0.5 + 0.6 or absf(s[2]) > size.z * 0.5 + 0.6 or s[1] < -size.y * 0.5 - 0.3 or s[1] > size.y * 0.5: bad.append(id)
		if (d.seat_pose as Array).size() != seats.size() or seats.is_empty(): bad.append(id)
	T.ok(bad.is_empty(), "every seat is inside its prop and has a pose %s" % [bad.slice(0, 3)])
	T.ok(Registry.prop("furniture_couch").seats.size() == 3 and Registry.prop("city_bench").seats.size() == 3 and Registry.prop("furniture_chair_a").seats.size() == 1, "couch and bench seat three, a chair one")
	T.ok(Seats.is_floor("furniture_rug_oval_a", 0) and Seats.is_lie("furniture_bed_single_a", 0) and not Seats.is_floor("furniture_bed_single_a", 0) and not Seats.is_floor("furniture_chair_a", 0), "rugs use the floor pose, beds lie down, chairs the chair pose")
	T.ok(Registry.prop("vehicle_car_sedan").seats.size() == 4 and Registry.prop("vehicle_truck_red").seats.size() == 4 and Registry.prop("vehicle_motorcycle").seats.size() == 2, "cars carry 4, trucks 2 plus the bed, motorcycles 2")
	T.ok(Registry.prop("vehicle_car_sedan").seats[0] == [Registry.prop("vehicle_car_sedan").seat[0], Registry.prop("vehicle_car_sedan").seat[1], Registry.prop("vehicle_car_sedan").seat[2], 0.0], "the first seat of a vehicle is still the driver's")

func _chair() -> void:
	var chair := U.prop(w, "furniture_chair_a", Vector3(0, 0.5, -2.2), 0.0)
	await get_tree().physics_frame
	U.aim_at(w, me, Vector3(0, 0.05, 0), chair.global_position)
	var verb := w.verbs.verb_for(w.aim(w.players.eye(me), w.players.look(me), 7.0, Layers.WORLD | Layers.PROPS))
	T.ok(verb.get("label", "") == "Sit" and verb.get("noun", "") == "Chair A", "the prompt says Sit on the chair (%s)" % [verb.get("label", "")])
	U.press_e(w, me)
	T.ok(me.vehicle == chair.pid and me.seat == 0 and w.vehicles.occupant(chair, 0) == 1, "E on the chair sits down")
	await wait(0.2)
	var seat := w.vehicles.seat_transform(chair, 0)
	T.ok(me.position.distance_to(seat.origin) < 0.01, "the sitter is at the seat transform")
	var face := seat.basis * Vector3.FORWARD
	T.ok(absf(me.yaw - atan2(-face.x, -face.z)) < 0.01, "and faces the way the seat faces (others see it)")
	var v2 := w.verbs.verb_for(w.aim(Vector3(0, 1.6, 0), (chair.global_position - Vector3(0, 1.6, 0)).normalized(), 7.0, Layers.WORLD | Layers.PROPS))
	T.ok(v2.get("dim", false) and v2.get("why", "") == "Seat taken", "the prompt of a taken chair says so")
	var p2 := U.fake(w, 3002, Vector3(0.4, 0.05, -0.4))
	U.aim_at(w, p2, Vector3(0.4, 0.05, -0.4), chair.global_position)
	U.press_e(w, p2)
	T.ok(p2.vehicle == 0 and w.vehicles.occupant(chair, 0) == 1, "a second sitter is refused")
	U.press_e(w, me)
	T.ok(me.vehicle == 0 and w.vehicles.occupant(chair, 0) == 0, "E again stands up")
	var out := me.position - chair.global_position
	T.ok(out.z > 0.4 and out.z < 1.4 and absf(me.position.y - 0.05) < 0.2, "standing up steps out in front of the chair (%s)" % [out])
	U.drop_fake(w, 3002)
	w.props.remove(chair.pid)

func _couch() -> void:
	var couch := U.prop(w, "furniture_couch", Vector3(6, 0.5, -3), 0.0)
	await get_tree().physics_frame
	var sitters: Array[PlayerInfo] = []
	var xs := [-0.7, 0.0, 0.7]
	for i in 3:
		var p: PlayerInfo = me if i == 0 else U.fake(w, 3010 + i, Vector3(6, 0.05, 0))
		var from := Vector3(6 + xs[i], 0.05, -0.6)
		U.aim_at(w, p, from, couch.global_position + Vector3(xs[i], 0.1, 0.1))
		U.press_e(w, p)
		sitters.append(p)
	var seats := sitters.map(func(p: PlayerInfo) -> int: return p.seat if p.vehicle == couch.pid else -1)
	seats.sort()
	T.ok(seats == [0, 1, 2], "three players take the three cushions of the couch (%s)" % [seats])
	var p4 := U.fake(w, 3020, Vector3(6, 0.05, -0.6))
	U.aim_at(w, p4, Vector3(6, 0.05, -0.6), couch.global_position)
	U.press_e(w, p4)
	T.ok(p4.vehicle == 0, "the fourth finds the couch full")
	var origins := []
	for i in 3: origins.append(w.vehicles.seat_transform(couch, i).origin)
	T.ok(origins[0].distance_to(origins[1]) > 0.5 and origins[1].distance_to(origins[2]) > 0.5, "the seats are a cushion apart")
	for p in sitters: U.press_e(w, p)
	T.ok(sitters.all(func(p: PlayerInfo) -> bool: return p.vehicle == 0), "all three stand up again")
	U.drop_fake(w, 3020)
	for i in 3: if i > 0: U.drop_fake(w, 3010 + i)
	w.props.remove(couch.pid)

func _poses() -> void:
	# snapshot flags: the floor pose and the seated flag reach everybody
	var rug := U.prop(w, "furniture_rug_oval_a", Vector3(-6, 0.04, -3), 0.0)
	await get_tree().physics_frame
	U.aim_at(w, me, Vector3(-6, 0.05, -1.2), rug.global_position)
	U.press_e(w, me)
	T.ok(me.vehicle == rug.pid, "E on a rug sits on it")
	T.ok(Seats.is_floor(rug.def_id, me.seat), "with the floor pose")
	var seat := w.vehicles.seat_transform(rug, me.seat)
	T.ok(absf(seat.origin.y - 0.07) < 0.05, "feet origin on the rug surface (y %.2f)" % seat.origin.y)
	U.press_e(w, me)
	T.ok(me.vehicle == 0, "and E gets up")
	w.props.remove(rug.pid)

func _exit_and_carry() -> void:
	var stool := U.prop(w, "furniture_chair_stool", Vector3(0, 0.3, -3), 0.0, false)
	await wait(0.5)
	U.aim_at(w, me, Vector3(0, 0.05, -1.2), stool.global_position)
	U.press_e(w, me)
	T.ok(me.vehicle == stool.pid, "sat on a loose stool")
	stool.sleeping = false
	stool.apply_central_impulse(Vector3(0, 0, -1.0) * stool.mass * 2.5)   # shoved by hand: the sitter's own body no longer helps
	await wait(0.5)
	T.ok(me.position.distance_to(w.vehicles.seat_transform(stool, 0).origin) < 0.3 and me.position.z < -3.1 and stool.global_position.z < -3.15, "a moved stool carries its sitter (stool z %.2f, sitter z %.2f)" % [stool.global_position.z, me.position.z])
	# a wall behind: the exit finds another side
	var blocker := U.prop(w, "dungeon_wall", stool.global_position + Vector3(0, 1.5, 0.9), 0.0)
	await get_tree().physics_frame
	U.press_e(w, me)
	T.ok(me.vehicle == 0, "stands up with a wall in front too")
	T.ok(me.position.distance_to(stool.global_position) > 0.3, "not inside the stool")
	w.props.remove(blocker.pid); w.props.remove(stool.pid)
	# removing the prop under a sitter stands them up
	var chair := U.prop(w, "kitchen_chair_a", Vector3(3, 0.4, -3), 0.0)
	await get_tree().physics_frame
	U.aim_at(w, me, Vector3(3, 0.05, -1.2), chair.global_position)
	U.press_e(w, me)
	T.ok(me.vehicle == chair.pid, "sat on a kitchen chair")
	w.props.remove(chair.pid)
	await wait(0.2)
	T.ok(me.vehicle == 0, "removing the chair stands the sitter up")

func _vehicle() -> void:
	var car := U.prop(w, "vehicle_car_sedan", Vector3(0, 1.3, -4), PI, true)   # faces -Z: its left (driver) side is world -X
	await wait(0.3)
	var p2 := U.fake(w, 3030, Vector3(2.5, 0.05, -4))
	U.aim_at(w, me, Vector3(-2.2, 0.05, -4), car.global_position + Vector3(-0.67, 0.2, -0.2))
	U.press_e(w, me)
	T.ok(me.vehicle == car.pid and w.vehicles.driver_of(car) == 1 and me.seat == 0, "E at the driver's side takes the driver's seat (seat %d)" % me.seat)
	U.aim_at(w, p2, Vector3(2.5, 0.05, -4), car.global_position + Vector3(0.67, 0.2, -0.2))
	U.press_e(w, p2)
	T.ok(p2.vehicle == car.pid and p2.seat == 1 and w.vehicles.driver_of(car) == 1, "a friend at the other door takes the front passenger seat (seat %d), the driver keeps driving" % p2.seat)
	var p3 := U.fake(w, 3031, Vector3(-2.2, 0.05, -3.2))
	var p4 := U.fake(w, 3032, Vector3(-2.2, 0.05, -3.0))
	for p: PlayerInfo in [p3, p4]:
		U.aim_at(w, p, p.position, car.global_position + Vector3(-0.67, 0.2, 0.9))
		U.press_e(w, p)
	var taken := [me, p2, p3, p4].filter(func(p: PlayerInfo) -> bool: return p.vehicle == car.pid).size()
	T.ok(taken == 4, "four ride in the car (%d)" % taken)
	var p5 := U.fake(w, 3033, Vector3(-2.2, 0.05, -4))
	U.aim_at(w, p5, p5.position, car.global_position)
	U.press_e(w, p5)
	T.ok(p5.vehicle == 0, "the fifth cannot get in")
	await wait(0.4)
	var positions := [me, p2, p3, p4].map(func(p: PlayerInfo) -> Vector3: return p.position)
	var apart := true
	for i in 4: for j in range(i + 1, 4): if positions[i].distance_to(positions[j]) < 0.4: apart = false
	T.ok(apart, "the four sit in four different places")
	U.press_e(w, p2)
	T.ok(p2.vehicle == 0 and w.vehicles.driver_of(car) == 1, "a passenger gets out without stopping the driver")
	for p: PlayerInfo in [me, p3, p4]: if p.vehicle != 0: w.vehicles.exit(p)
	for peer in [3030, 3031, 3032, 3033]: U.drop_fake(w, peer)
	w.props.remove(car.pid)
