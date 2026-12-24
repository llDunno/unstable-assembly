extends LessonMap
## Lesson 1, Physics tools. Bay 1: a crate and a platform two blocks high (physgun, freeze). Bay 2: a pallet and two barrels
## (weld). Bay 3: a finished cart on a lane with a finish line (thruster).
const PLATFORM := Rect2i(29, 33, 8, 8)
const FINISH_X := 110.2

func lesson_id() -> String: return "physics"
func kit() -> Array: return ["tool:physgun", "tool:weld", "tool:thruster", "tool:gravgun", "tool:remover", "tool:paint"]

func _build(v: VoxelWorld) -> void:
	var p := PLATFORM
	MapKit.f(v, Vector3i(p.position.x, 16, p.position.y), Vector3i(p.end.x - 1, 17, p.end.y - 1), "concrete")
	MapKit.f(v, Vector3i(p.position.x + 1, 17, p.position.y + 1), Vector3i(p.end.x - 2, 17, p.end.y - 2), "green")
	for c: Vector2i in [Vector2i(p.position.x, p.position.y), Vector2i(p.end.x - 1, p.position.y), Vector2i(p.position.x, p.end.y - 1), Vector2i(p.end.x - 1, p.end.y - 1)]: MapKit.put(v, c.x, 17, c.y, "lamp")
	for z in [43, 48]:                                                                                                                         # a lane just wider than the cart, so it cannot spin
		MapKit.f(v, Vector3i(86, 16, z), Vector3i(112, 17, z), "white"); MapKit.f(v, Vector3i(86, 18, z), Vector3i(112, 18, z), "yellow")
	MapKit.f(v, Vector3i(88, 15, 44), Vector3i(88, 15, 47), "orange")                                                                          # the start line
	for z in range(44, 48): for x in [110, 111]: MapKit.put(v, x, 15, z, "white" if (z + x) % 2 == 0 else "black")                           # the finish line
	MapKit.f(v, Vector3i(86, 16, 43), Vector3i(86, 17, 48), "white")
	for z in [43, 48]: MapKit.lamp_post(v, 113, 16, z, 3)

func _props() -> Array:
	return [
		["city_box_a", Vector3(22.0, G, 46.0), 0.3, false, "crate"], ["city_box_a", Vector3(24.2, G, 49.0), 1.2, false, "crate_b"],
		["proto_pallet_large", Vector3(62.0, G, 46.0), 0.2, false, "pallet"], ["proto_barrel_a", Vector3(57.0, G, 44.0), 0.0, false, "bar_a"], ["proto_barrel_a", Vector3(68.0, G, 50.0), 0.0, false, "bar_b"],
		["proto_pallet_large", Vector3(92.0, G, 46.0), 0.0, false, "cart"], ["proto_barrel_a", Vector3(91.1, G + 0.4, 46.0), 0.0, false, "cart_a"], ["proto_barrel_a", Vector3(92.9, G + 0.4, 46.0), 0.0, false, "cart_b"]]

func _wire(world: World, tags: Dictionary) -> void:
	for t: String in ["cart_a", "cart_b"]:
		if world.constraints.add("weld", tags.get("cart", 0), tags.get(t, 0), {}, 0) == 0: push_error("lesson physics: cart weld failed")

func check(g: LessonGuide) -> void:
	var w := g.world
	if not g.done[0]:
		for tag: String in ["crate", "crate_b"]:
			var c := g.prop(tag)
			if c != null and c.user_frozen and c.global_position.y > G + 1.7 and PLATFORM.has_point(Vector2i(int(c.global_position.x), int(c.global_position.z))): g.finish(0)
	if not g.done[1]:
		var pallet := g.prop("pallet")
		if pallet != null:
			var group := w.constraints.connected_props(pallet.pid)
			if group.has(g.tags.get("bar_a", -1)) and group.has(g.tags.get("bar_b", -1)): g.finish(1)
	if not g.done[2]:
		var cart := g.prop("cart")
		if cart != null and cart.global_position.x > FINISH_X:
			var group := w.constraints.connected_props(cart.pid)
			for c: ConstraintManager.Con in w.constraints.cons.values():
				if c.kind == "thruster" and group.has(c.a): g.finish(2)

func _signs() -> Array:
	return [["FINISH", Vector3(110.5, G + 3.4, 46.0), -PI / 2, 3.0, 1.0], ["GREEN PLATFORM\nright mouse freezes", Vector3(23.0, G + 2.3, 36.0), 0.0, 4.4, 1.3]]
