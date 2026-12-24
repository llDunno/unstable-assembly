class_name Looks
extends RefCounted
## What the server you are on allows for custom looks (docs/WARDROBE.md sections 5 and 11).
##   off      built-in parts only
##   shelf    only items the host pinned to the shelf (and items by makers the host trusts); default for publicly listed servers
##   settled  any item, once the player has been on this server for `settle` minutes
##   open     any item; default for LAN and join-code servers
const LEVELS: Array[String] = ["off", "shelf", "settled", "open"]
const DEFAULT := {"level": "open", "item_tris": ItemCheck.MAX_TRIS, "player_tris": 12000, "accessories": 10, "uniform": "none", "settle": 30.0}

static var _remote := {}

## The policy in force: this server's own settings when hosting, the one the server sent otherwise.
static func policy() -> Dictionary:
	if Net.is_server(): return local_policy()
	return _remote if not _remote.is_empty() else DEFAULT.duplicate()

static func local_policy() -> Dictionary:
	var listed: bool = str(Config.sv("master_url", "")) != ""
	var level := str(Config.sv("custom_looks", "shelf" if listed else "open")).to_lower()
	if level not in LEVELS: level = "open"
	return {"level": level, "item_tris": clampi(int(Config.sv("looks_item_tris", ItemCheck.MAX_TRIS)), 100, ItemCheck.MAX_TRIS),
		"player_tris": clampi(int(Config.sv("looks_player_tris", 12000)), 1000, 100000), "accessories": 10, "uniform": WardrobeHub.uniform_now(),
		"settle": clampf(float(Config.sv("custom_looks_settle", 30.0)), 0.0, 600.0)}

## Client side: accepts a policy message from a server, whatever it contains.
static func set_remote(d: Array) -> void:
	if d.size() != 5 or not d[0] is String or not d[1] is int or not d[2] is int or not d[3] is int or not d[4] is String: return
	var level: String = d[0] if d[0] in LEVELS else "open"
	_remote = {"level": level, "item_tris": clampi(d[1], 100, ItemCheck.MAX_TRIS), "player_tris": clampi(d[2], 1000, 100000),
		"accessories": clampi(d[3], 0, 10), "uniform": ItemCheck.safe_text(d[4], 8), "settle": 30.0}

static func reset() -> void: _remote = {}

static func to_message(p: Dictionary) -> Array:
	return [p.level, p.item_tris, p.player_tris, p.accessories, p.uniform]

static func describe(level: String) -> String:
	match level:
		"off": return "This server uses built-in looks only."
		"shelf": return "This server allows items from its shelf only."
		"settled": return "Items you bring unlock after a while on this server."
		_: return "Any item is welcome on this server."
