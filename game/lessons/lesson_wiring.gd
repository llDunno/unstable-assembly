extends LessonMap
## Lesson 2, Wiring. Bay 1: a button and a lamp on a table. Bay 2: a toggle switch and a locked treasure room with a door.
## Bay 3: a timer and a screen. All are the game's own gadgets; the player makes every wire with the Wire tool.
const TOP := 0.75        ## the height of a table top above the floor

func lesson_id() -> String: return "wiring"
func kit() -> Array: return ["tool:wire", "tool:physgun", "tool:remover", "tool:gravgun"]

func _build(v: VoxelWorld) -> void:
	# the treasure room in bay 2: closed on three sides, the doorway in z = 37 is shut by a door gadget
	MapKit.f(v, Vector3i(69, 16, 28), Vector3i(78, 19, 37), "metal")
	MapKit.f(v, Vector3i(70, 16, 28), Vector3i(77, 19, 36), "air")
	MapKit.f(v, Vector3i(73, 16, 37), Vector3i(74, 18, 37), "air")
	MapKit.f(v, Vector3i(69, 20, 28), Vector3i(78, 20, 37), "yellow")
	MapKit.f(v, Vector3i(70, 15, 28), Vector3i(77, 15, 36), "planks")
	MapKit.f(v, Vector3i(71, 19, 32), Vector3i(76, 19, 32), "lamp")
	MapKit.f(v, Vector3i(72, 15, 38), Vector3i(75, 15, 40), "red")             # a mat in front of the door

func _props() -> Array:
	var out := []
	out.append(["furniture_table_medium_long", Vector3(CX[0], G, 46.0), 0.0, true, ""])
	out.append(["gadget_button", Vector3(CX[0] - 1.1, G + TOP, 46.0), 0.0, true, "button"])
	out.append(["gadget_lamp", Vector3(CX[0] + 1.1, G + TOP, 46.0), 0.0, true, "lamp"])
	out.append(["gadget_door", Vector3(74.0, G, 38.13), 0.0, false, "door"])
	out.append(["dungeon_chest_gold", Vector3(73.5, G + 0.0, 31.5), 0.3, false, ""])
	out.append(["furniture_table_medium_long", Vector3(CX[1] - 8.0, G, 50.0), 0.0, true, ""])
	out.append(["gadget_toggle", Vector3(CX[1] - 8.0, G + TOP, 50.0), 0.0, true, "toggle"])
	out.append(["furniture_table_medium_long", Vector3(CX[2], G, 46.0), 0.0, true, ""])
	out.append(["gadget_timer", Vector3(CX[2] - 1.1, G + TOP, 46.0), 0.0, true, "timer"])
	out.append(["gadget_screen", Vector3(CX[2] + 0.9, G + TOP, 46.0), 0.0, true, "screen"])
	return out

func _wire(world: World, tags: Dictionary) -> void:
	var b: Gadget = world.logic.gadgets.get(tags.get("button", 0))
	if b != null: b.cfg["duration"] = 1.0

func check(g: LessonGuide) -> void:
	if not g.done[0]:
		var lamp := g.gadget("lamp")
		if lamp != null and float(lamp.ins.get("On", 0.0)) > 0.5: g.finish(0)
	if not g.done[1]:
		var door := g.gadget("door")
		if door != null and float(door.ins.get("Open", 0.0)) > 0.5: g.finish(1)
	if not g.done[2]:
		var screen := g.gadget("screen")
		if screen != null and float(screen.ins.get("Value", 0.0)) >= 2.0: g.finish(2)

func _signs() -> Array:
	return [["TREASURE ROOM\nshut", Vector3(74.0, G + 4.4, 39.6), 0.0, 3.6, 1.2], ["SWITCH", Vector3(CX[1] - 8.0, G + 2.4, 50.0), 0.0, 1.6, 0.6]]
