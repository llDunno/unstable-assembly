class_name PickItem
extends RefCounted
## Middle click (docs/DEPTH.md item 260): copy the aimed block or prop into the hotbar. If the hotbar already holds that
## item its slot is selected; otherwise the item goes into the selected slot. The hotbar is the client's own choice (the spawn
## menu does the same), so nothing is asked of the server, which still validates every placement and spawn.

## The hotbar item for a World.aim() hit: "block:<key>", "prop:<id>", "vehicle:<id>", or "" when the thing cannot be picked.
static func item_for(world: World, hit: Dictionary) -> String:
	match str(hit.get("kind", "")):
		"block":
			var id := world.voxels.get_block(hit.cell)
			if id == 0 or BlockTable.hidden[id] == 1: return ""
			return "block:" + str(Registry.block(id).get("alt", Registry.block(id).key))   # the lit or turned variant of a signal block picks its base
		"prop":
			var prop: Prop = world.props.get_prop(int(hit.ref))
			if prop == null or not Registry.has_prop(prop.def_id): return ""
			return ("vehicle:" if prop.def.get("vehicle", false) else "prop:") + prop.def_id
	return ""

## Picks what the local player aims at. Returns the item, "" when there was nothing to pick (a notice says so).
static func pick(world: World) -> String:
	var hit: Dictionary = (world.players.local_aim() as Dictionary).get("hit", {})
	var item := item_for(world, hit)
	if item == "":
		world.ping.local_notice("Nothing to pick there")
		return ""
	to_hotbar(item)
	Sfx.play("click")
	world.ping.local_notice("Picked: %s" % Registry.item_name(item), IMsg.NOTE_GOOD)
	return item

## Selects the slot that holds `item`, or puts it into the selected slot.
static func to_hotbar(item: String) -> void:
	var at := Game.hotbar.find(item)
	if at >= 0: Game.select(at)
	else: Game.set_slot(Game.selected, item)
