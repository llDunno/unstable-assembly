class_name BodyLoad
extends RefCounted
## Team P2 tool. What the own body in third person needs to look like another player's: how heavy the held prop is (the lean and strain of the
## carry pose) and how the wheel is turned (the hands on the wheel or bars). RemotePlayer works these out for the others; LocalController asks here.

## 0..1 from the mass of the prop the own physgun or gravity gun holds (1 kg and less: 0, 500 kg and more: 1); 0 when nothing is carried.
static func carry(world: World, flags: int) -> float:
	if flags & PMsg.F_CARRY == 0 or world == null or world.tools == null: return 0.0
	var p := world.props.get_prop(world.tools.local_hold)
	return clampf(log(maxf(p.mass, 1.0)) / log(500.0), 0.0, 1.0) if p != null else 0.3

## -1..1 steering of the vehicle the own body drives (the road wheels' angle against its 0.38 rad limit); sets steer_bars on the avatar for a motorcycle.
static func steer(world: World, avatar: Avatar, flags: int) -> float:
	if flags & PMsg.F_DRIVER == 0 or world == null or world.vehicles == null: return 0.0
	var views: Variant = world.vehicles.get("_views")
	if views is Dictionary:
		for k: Variant in views:
			var v: Variant = views[k]
			if v is Dictionary and int(v.get("driver", 0)) == Net.my_id():
				var pr := world.props.get_prop(int(k))
				avatar.steer_bars = pr != null and str(pr.def.get("name", "")) == "Motorcycle"
				return clampf(float(v.get("steer", 0.0)) / 0.38, -1.0, 1.0)
	return 0.0
