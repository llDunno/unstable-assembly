class_name StockBlueprints
extends RefCounted
## Integration N0. The blueprints that come with the game, put into every player's library once (BlueprintLibrary.seed_stock): the three house robots of the
## robot league. They are ordinary blueprints: paste them anywhere, take them apart, change them, delete them (they do not come back).
## The robots carry the programs for the Robot Arena (they steer by its map coordinates).
const ROBOT_CX := 64.5
const ROBOT_CZ := 48.5

## True for the slug of a blueprint that comes with the game (cheap: no blueprint is built). The library lists these after the player's own.
static func is_stock_slug(slug: String) -> bool:
	if slug.begins_with("robot_"): return slug.substr(6) in RobotExamples.IDS
	if slug.begins_with("zoo_"): return slug.substr(4) in ZooMachines.IDS
	return false

## [{slug, bp}], each already normalized.
static func all() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in RobotExamples.IDS:
		var bp := RobotExamples.blueprint(id, ROBOT_CX, ROBOT_CZ)
		if bp.is_empty(): continue
		bp["name"] = "Robot: " + str(RobotExamples.NAMES[id])
		out.append({"slug": "robot_" + id, "bp": bp})
	for id: String in ZooMachines.IDS:
		var zb := ZooMachines.blueprint(id)
		if not zb.is_empty(): out.append({"slug": "zoo_" + id, "bp": zb})
	return out
