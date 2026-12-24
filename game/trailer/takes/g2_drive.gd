class_name G2Drive
extends RefCounted
## Group 2 helper: scripted drivers for the real vehicles. A puppet sits in a seat (the real seat code), its body follows the seat every frame,
## and the throttle and steering go in through the same input call a client sends (VehicleManager._sv_input).
static func board(pup: TrailerPuppet, prop: Prop, seat := 0) -> bool:
	var ok := pup.sit(prop, seat)
	pup.seat_prop = prop
	pup.set_meta("g2_seat", seat)
	return ok

## Call every frame: the body follows its seat.
static func follow(pup: TrailerPuppet) -> void:
	var prop := pup.seat_prop
	if prop == null or not is_instance_valid(prop): return
	var seat := int(pup.get_meta("g2_seat", 0))
	var xf := pup.world.vehicles.seat_transform(prop, seat)
	pup.position = xf.origin; pup.pos = xf.origin
	pup.info.position = xf.origin
	pup.avatar.seat_drop = pup.world.vehicles.seat_drop_of(pup.info.id)
	var fwd := -prop.global_transform.basis.z
	pup.yaw = atan2(-fwd.x, -fwd.z)

static func input(pup: TrailerPuppet, throttle: float, steer: float, brake := false) -> void:
	pup.world.vehicles._sv_input(pup.info.id, [throttle, steer, 2 if false else (1 if brake else 0)])
