class_name VehicleItem
extends ItemHandler
## Client handler for "vehicle:<id>" hotbar items: LMB asks the server to spawn the vehicle in front of you.
## The item may name the prop id with or without the "vehicle_" prefix.
const REACH := 12.0

static func prop_id(item: String) -> String:
	var id := item.get_slice(":", 1)
	return id if Registry.has_prop(id) else "vehicle_" + id

func handles(item: String) -> bool: return item.begins_with("vehicle:")

func primary(pressed: bool) -> void:
	if not pressed or Game.world == null: return
	var id := prop_id(Game.item())
	if not Registry.has_prop(id): return
	var aim := Game.world.players.local_aim()
	if aim.is_empty(): return
	var dir: Vector3 = aim.dir
	var hit: Dictionary = aim.get("hit", {})
	var spot: Vector3 = hit.pos if not hit.is_empty() and hit.dist < REACH else (aim.from as Vector3) + dir * REACH
	var size := Registry.prop_size(id)
	var flat := Vector3(dir.x, 0, dir.z)
	var yaw := atan2(flat.x, flat.z) if flat.length() > 0.01 else 0.0
	Game.world.props.request_spawn(id, spot + Vector3.UP * (size.y * 0.5 + 0.35), yaw)
	Sfx.play("spawn")

func hint(_item: String) -> String: return "LMB spawn vehicle   E drive"
