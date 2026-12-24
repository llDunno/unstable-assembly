class_name Seats
extends RefCounted
## Seat lists for everything a player can sit on (docs/DEPTH.md items 234 and 248): chairs, stools, couches, benches, beds,
## rugs and the passenger seats of vehicles. `install()` writes `"seats"` and `"seat_pose"` into the definitions in
## Registry (the shape VehicleManager.seats_of reads) from data/use.json, so server and clients agree and the data stays
## in one file. The pose is "chair" (hips on a seat, legs hanging), "floor" (sitting on the surface, legs forward) or "lie" (beds: flat on the back,
## the feet at the seat and the head toward its back).
## Also: which free seat the player means (the nearest one to the crosshair), and where a sitter steps out.
const FEET_BEHIND := 0.29   ## the seated chair pose has the hips this far behind the feet origin (KayKit Sit_Chair_Idle, scaled)
const FLOOR_AHEAD := 0.09   ## the seated floor pose has the hips this far in front of the feet origin
const CAPSULE_R := 0.34
const CAPSULE_H := 1.7
static var _done := false
static var _seatable := {}   ## prop id -> true for every definition with a seat

## Writes the seat lists into Registry.props once per process.
static func install() -> void:
	if _done: return
	_done = true
	var d := UseData.data()
	var drop: Dictionary = d.get("seat_drop", {})
	var rows: Dictionary = d.get("seats", {})
	for id: String in rows:
		if not Registry.has_prop(id): continue
		var row: Dictionary = rows[id]
		var size := Registry.prop_size(id)
		var pose: String = row.get("pose", "chair")
		var n: int = int(row.get("n", 1))
		var gap: float = float(row.get("gap", 0.6))
		var yaw: float = float(row.get("yaw", 0.0))
		var f := Vector2(sin(deg_to_rad(yaw)), cos(deg_to_rad(yaw)))
		var lat := Vector2(f.y, -f.x)
		var seats: Array = []
		var poses: Array = []
		for i in n:
			var hip := Vector2(float(row.get("x", 0.0)), float(row.get("z", 0.0))) + lat * ((i - (n - 1) * 0.5) * gap)
			var feet := hip + f * (FEET_BEHIND if pose == "chair" else (0.0 if pose == "lie" else -FLOOR_AHEAD))
			var y := -size.y * 0.5 + float(row.top) - float(drop.get(pose, 0.2))
			seats.append([feet.x, y, feet.y, yaw]); poses.append(pose)
		Registry.props[id]["seats"] = seats
		Registry.props[id]["seat_pose"] = poses
		_seatable[id] = true
	var extra: Dictionary = d.get("vehicle_seats", {})
	for id: String in extra:
		if not Registry.has_prop(id): continue
		var def: Dictionary = Registry.props[id]
		var s: Array = def.seat
		var seats: Array = [[s[0], s[1], s[2], 0.0]]
		var poses: Array = ["chair"]
		for e: Array in extra[id]:
			seats.append([s[0] + e[0], s[1] + e[1], s[2] + e[2], e[3]]); poses.append(e[4])
		def["seats"] = seats; def["seat_pose"] = poses
		_seatable[id] = true

## Every definition (chairs, couches, benches, beds, rugs, vehicles) that seats someone.
static func seatable() -> Array[String]:
	install()
	var out: Array[String] = []
	for id: String in _seatable: out.append(id)
	return out

## "chair" or "floor": how the avatar sits in seat `seat` of the definition.
static func pose_of(def_id: String, seat: int) -> String:
	var poses: Array = Registry.prop(def_id).get("seat_pose", [])
	return poses[seat] if seat >= 0 and seat < poses.size() else "chair"

static func is_floor(def_id: String, seat: int) -> bool: return pose_of(def_id, seat) == "floor"

## True when the sitter lies down (beds): flat on the back with the feet where the seat is (DEPTH 235).
static func is_lie(def_id: String, seat: int) -> bool: return pose_of(def_id, seat) == "lie"

## Seat count of a definition (0 when nobody can sit on it).
static func count_of(def_id: String) -> int:
	var d := Registry.prop(def_id)
	if d.has("seats"): return (d.seats as Array).size()
	return 1 if d.get("vehicle", false) else 0

## The seat the player means: the free seat nearest to `point` (world space). -1 when every seat is taken.
## `occupied` maps seat index -> true for taken seats.
static func nearest_free(vm: VehicleManager, prop: Prop, point: Vector3, occupied: Callable) -> int:
	var best := -1
	var best_d := INF
	for i in vm.seats_of(prop).size():
		if occupied.call(i): continue
		var dd := vm.seat_transform(prop, i).origin.distance_squared_to(point)
		if dd < best_d: best_d = dd; best = i
	return best

## Where a sitter of seat `seat` steps out: in front of the seat, then beside it, then behind. Returns the feet
## transform, or null when the surroundings are blocked all round (the vehicle manager then uses the roof).
static func exit_transform(world: World, prop: Prop, seat: int) -> Variant:
	var vm := world.vehicles
	var st := vm.seat_transform(prop, seat)
	var face := st.basis * Vector3.FORWARD   # the avatar looks along -Z of the seat transform
	var f := Vector3(face.x, 0.0, face.z).normalized()
	var right := f.cross(Vector3.UP)
	var space := world.get_world_3d().direct_space_state
	var ex: Array[RID] = [prop.get_rid()]
	var shape := CapsuleShape3D.new(); shape.radius = CAPSULE_R; shape.height = CAPSULE_H
	var dirs: Array[Vector3] = [f * 0.6, f * 0.9 + right * 0.5, right * 0.8, -right * 0.8, f * 0.9 - right * 0.5, -f * 0.8]
	for off in dirs:
		var top := st.origin + off + Vector3.UP * 1.0
		var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 2.6, Layers.WORLD | Layers.PROPS, ex))
		if down.is_empty() or down.normal.y < 0.6: continue
		var feet: Vector3 = down.position + Vector3.UP * 0.05
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = shape; q.transform = Transform3D(Basis(), feet + Vector3.UP * (CAPSULE_H * 0.5 + 0.04))
		q.collision_mask = Layers.WORLD | Layers.PROPS; q.exclude = ex
		if not space.intersect_shape(q, 1).is_empty(): continue
		var yaw := atan2(-f.x, -f.z)
		return Transform3D(Basis(Vector3.UP, yaw), feet)
	return null
