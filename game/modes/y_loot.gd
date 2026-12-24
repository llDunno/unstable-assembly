class_name YLoot
extends RefCounted
## OWNER Y. Loot tables by kind of place (Deadlands) and by tier (Last Zone). A table row is [item, weight, min, max].
## Weapons are rare in Deadlands and common in Last Zone; ammo is always short.
const TABLES := {
	"house": [["food:can", 10, 1, 2], ["drink:bottle", 10, 1, 2], ["heal:bandage", 8, 1, 2], ["mat:plank", 8, 2, 6], ["mat:scrap", 5, 1, 3], ["weapon:bat", 4, 1, 1], ["weapon:knife", 4, 1, 1],
		["weapon:blaster", 2, 1, 1], ["ammo:light", 5, 6, 14]],
	"store": [["food:can", 14, 1, 3], ["drink:bottle", 14, 1, 3], ["heal:bandage", 6, 1, 2], ["heal:medkit", 1, 1, 1], ["ammo:light", 3, 6, 12], ["mat:scrap", 6, 1, 3],
		["mat:plank", 2, 2, 4], ["weapon:axe", 2, 1, 1], ["weapon:knife", 3, 1, 1]],
	"medical": [["heal:bandage", 16, 2, 4], ["heal:medkit", 8, 1, 1], ["food:can", 3, 1, 1], ["drink:bottle", 8, 1, 2], ["weapon:blaster", 1, 1, 1]],
	"garage": [["mat:scrap", 16, 2, 5], ["mat:plank", 6, 2, 5], ["weapon:axe", 5, 1, 1], ["weapon:bat", 4, 1, 1], ["weapon:smg", 1, 1, 1], ["ammo:light", 5, 8, 16], ["drink:bottle", 3, 1, 1]],
	"gas": [["drink:bottle", 10, 1, 2], ["food:can", 8, 1, 2], ["mat:scrap", 8, 1, 3], ["ammo:shell", 3, 3, 6], ["weapon:shotgun", 2, 1, 1], ["weapon:blaster", 3, 1, 1], ["heal:bandage", 4, 1, 1]],
	"farm": [["food:can", 8, 1, 2], ["drink:bottle", 8, 1, 2], ["mat:plank", 10, 3, 8], ["weapon:axe", 6, 1, 1], ["weapon:bat", 4, 1, 1], ["weapon:shotgun", 4, 1, 1], ["ammo:shell", 8, 3, 8], ["weapon:knife", 3, 1, 1]],
	"industrial": [["ammo:heavy", 8, 8, 20], ["weapon:rifle", 4, 1, 1], ["weapon:smg", 4, 1, 1], ["weapon:repeater", 4, 1, 1], ["armor:plate", 6, 1, 1], ["heal:medkit", 4, 1, 1],
		["weapon:grenade", 2, 1, 1], ["mat:scrap", 8, 2, 4], ["weapon:shotgun", 4, 1, 1], ["ammo:shell", 5, 4, 8], ["ammo:light", 6, 10, 24]],
	"crash": [["weapon:marksman", 2, 1, 1], ["weapon:launcher", 1.5, 1, 1], ["ammo:boom", 3, 1, 3], ["ammo:heavy", 6, 8, 20], ["armor:plate", 6, 1, 1], ["heal:medkit", 5, 1, 1],
		["weapon:grenade", 3, 1, 1], ["weapon:rifle", 3, 1, 1], ["weapon:smg", 3, 1, 1]],
	"tower": [["weapon:marksman", 3, 1, 1], ["weapon:rifle", 3, 1, 1], ["ammo:heavy", 8, 8, 20], ["armor:plate", 4, 1, 1], ["heal:medkit", 3, 1, 1]],
	"street": [["food:can", 6, 1, 2], ["drink:bottle", 6, 1, 2], ["mat:scrap", 8, 1, 3], ["mat:plank", 6, 2, 5], ["heal:bandage", 6, 1, 2], ["weapon:bat", 2, 1, 1], ["ammo:light", 3, 6, 12]],
	"wild": [["food:can", 4, 1, 1], ["drink:bottle", 4, 1, 1], ["mat:scrap", 6, 1, 3], ["mat:plank", 4, 2, 4], ["heal:bandage", 3, 1, 1], ["weapon:knife", 2, 1, 1], ["ammo:light", 2, 6, 10]],
	"camp": [["heal:bandage", 6, 1, 2], ["food:can", 4, 1, 1], ["drink:bottle", 4, 1, 1], ["weapon:bat", 3, 1, 1]],
	# Last Zone tiers: guns and ammo everywhere, better ones in better places
	"tier1": [["weapon:blaster", 8, 1, 1], ["weapon:smg", 3, 1, 1], ["weapon:bat", 3, 1, 1], ["weapon:knife", 2, 1, 1], ["ammo:light", 12, 10, 24], ["heal:bandage", 8, 1, 3],
		["armor:plate", 1.5, 1, 1], ["weapon:shotgun", 2, 1, 1], ["ammo:shell", 5, 3, 8], ["mat:plank", 4, 4, 10]],
	"tier2": [["weapon:repeater", 6, 1, 1], ["weapon:shotgun", 5, 1, 1], ["weapon:smg", 5, 1, 1], ["weapon:rifle", 3, 1, 1], ["ammo:light", 10, 12, 30], ["ammo:heavy", 6, 8, 20],
		["ammo:shell", 6, 4, 10], ["heal:bandage", 6, 2, 4], ["heal:medkit", 3, 1, 1], ["armor:plate", 5, 1, 1], ["weapon:grenade", 2, 1, 1], ["mat:plank", 3, 4, 10]],
	"tier3": [["weapon:marksman", 5, 1, 1], ["weapon:rifle", 6, 1, 1], ["weapon:launcher", 3, 1, 1], ["weapon:smg", 4, 1, 1], ["armor:plate", 8, 1, 2], ["heal:medkit", 6, 1, 2],
		["ammo:heavy", 10, 12, 28], ["ammo:boom", 3, 1, 3], ["weapon:grenade", 4, 1, 2], ["ammo:light", 5, 12, 30]],
}
## Last Zone: which tier each kind of place counts as.
const TIER_OF := {"house": "tier1", "store": "tier1", "medical": "tier2", "garage": "tier1", "gas": "tier1", "farm": "tier1", "street": "tier1", "wild": "tier1", "camp": "tier1",
	"industrial": "tier2", "crash": "tier3", "tower": "tier3"}
const KINDS := ["house", "store", "medical", "garage", "gas", "farm", "industrial", "crash", "tower", "street", "wild", "camp"]

## One roll from a table: [item, count].
static func roll(table: String, rng: RandomNumberGenerator) -> Array:
	var rows: Array = TABLES.get(table, [])
	var total := 0.0
	for r: Array in rows: total += float(r[1])
	var x := rng.randf() * total
	for r: Array in rows:
		x -= float(r[1])
		if x <= 0.0: return [r[0], rng.randi_range(int(r[2]), int(r[3]))]
	return [rows[0][0], 1]

static func kind_of(item: String) -> String:
	if item.begins_with("weapon:"): return "weapon"
	return item.get_slice(":", 0)

## Drops loot for every point of every kind. `chance` is the share of points that get something. Returns the number of items.
static func scatter(world: World, rng: RandomNumberGenerator, chance: float, tiered: bool, tier_bias := 0) -> int:
	var n := 0
	for kind: String in KINDS:
		var table: String = TIER_OF[kind] if tiered else kind
		if tiered and tier_bias > 0 and table == "tier1" and rng.randf() < 0.25 * tier_bias: table = "tier2"
		for p: Vector3 in world.map.points("loot:" + kind):
			if rng.randf() > chance: continue
			var r := roll(table, rng)
			var jitter := Vector3(rng.randf_range(-0.3, 0.3), 0.3, rng.randf_range(-0.3, 0.3))
			if world.items.drop(r[0], r[1], p + jitter) > 0: n += 1
	return n

static func spill(world: World, rng: RandomNumberGenerator, table: String, pos: Vector3, count: int) -> void:
	for i in count:
		var r := roll(table, rng)
		var a := rng.randf() * TAU
		world.items.drop(r[0], r[1], pos + Vector3(0, 0.6, 0), -1, Vector3(cos(a) * 2.5, 4.0, sin(a) * 2.5))
