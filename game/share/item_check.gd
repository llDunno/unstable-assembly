class_name ItemCheck
extends RefCounted
## Strict validation of a wearable item dictionary (docs/WARDROBE.md section 4). Pure data: no files, no network, no
## engine resources. check() returns {ok, reason, tris, aabb}; the reason names the field and the limit that failed.
const VERSION := 1
const POINTS: Array[String] = ["head_top", "hair", "face", "neck", "chest", "back", "shoulder_l", "shoulder_r", "waist_front", "waist_back"]
const RESERVED: Array[String] = ["hand_l", "hand_r"]
const ROLES: Array[String] = ["skin", "hair", "main", "second", "trim", "team"]
## Size box in metres per attachment point, centred on the anchor.
const BOX := Wardrobe.BOX
const TOP_KEYS: Array[String] = ["v", "name", "point", "recipe", "roles", "wobble", "based_on", "noremix", "credit", "maker_name", "maker_key", "sig"]
const CORE_KEYS: Array[String] = ["v", "name", "point", "recipe", "roles", "wobble", "based_on"]
const MAX_FEATURES := WardrobeItem.MAX_FEATURES
const MAX_DEPTH := WardrobeItem.MAX_DEPTH
const MAX_NAME := 24
const MAX_TRIS := 2000
const MAX_ABS := 10000.0

static func ok_result(tris: int, aabb: AABB) -> Dictionary: return {"ok": true, "reason": "", "tris": tris, "aabb": aabb}
static func fail(reason: String) -> Dictionary: return {"ok": false, "reason": reason, "tris": 0, "aabb": AABB()}

## Letters, digits and single spaces, 1 to 24 characters. Used for item names and maker names.
static func clean_name(s: String) -> bool:
	if s.length() < 1 or s.length() > MAX_NAME or s != s.strip_edges() or "  " in s: return false
	for c in s:
		var u := c.unicode_at(0)
		var good := (u >= 48 and u <= 57) or (u >= 65 and u <= 90) or (u >= 97 and u <= 122) or u == 32
		if not good: return false
	return true

## Display text from an untrusted peer: printable ASCII only, no markup, at most `max_len` characters.
static func safe_text(s: String, max_len := 32) -> String:
	var out := ""
	for c in s:
		var u := c.unicode_at(0)
		if u >= 32 and u < 127 and c not in "[]<>": out += c
		if out.length() >= max_len: break
	return out.strip_edges()

static func is_hex_id(s: String) -> bool:
	if s.length() != 64: return false
	for c in s:
		if c not in "0123456789abcdef": return false
	return true

static func is_num(v: Variant) -> bool:
	return (v is float and is_finite(v) and absf(v) <= MAX_ABS) or (v is int and absi(v) <= int(MAX_ABS))

## Full check of an item dictionary as decoded from JSON (all numbers floats) or built in code. The recipe rules and the
## geometry are the wardrobe's (WardrobeItem.sanitize, Wardrobe.validate); an item that those rules would change is refused,
## so the id of what arrives is always the id of what it was offered under. On success `item` is the clean item with its maker fields.
## With `geometry` false a shape made in the Forge is not built (tris and aabb stay empty): used before a worker thread builds it.
static func check(d: Variant, geometry := true) -> Dictionary:
	if not d is Dictionary: return fail("an item must be an object")
	var item: Dictionary = d
	for k in item.keys():
		if not _is_text(k): return fail("keys must be text")
		if k not in TOP_KEYS: return fail("unknown key '%s'" % safe_text(k, 20))
	for k in CORE_KEYS:
		if not item.has(k): return fail("missing '%s'" % k)
	if not (item.v is int or item.v is float) or int(item.v) != VERSION or float(item.v) != float(VERSION): return fail("unsupported item version")
	if not item.name is String or not clean_name(item.name): return fail("name must be 1 to 24 letters, digits and single spaces")
	if not item.point is String: return fail("point must be text")
	if item.point in RESERVED: return fail("hand points are reserved for held tools")
	if item.point not in POINTS: return fail("unknown attachment point")
	if not item.wobble is float and not item.wobble is int: return fail("wobble must be a number")
	if not is_finite(float(item.wobble)) or float(item.wobble) < 0.0 or float(item.wobble) > 1.0: return fail("wobble must be between 0 and 1")
	if not item.based_on is String or (item.based_on != "" and not is_hex_id(item.based_on)): return fail("based_on must be empty or an item id")
	var roles := _roles(item.roles)
	if roles != "": return fail(roles)
	for k in ["maker_name", "maker_key", "sig"]:
		if item.has(k) and not item[k] is String: return fail("%s must be text" % k)
	if item.has("maker_name") and not clean_name(item.maker_name): return fail("maker name must be 1 to 24 letters, digits and single spaces")
	if item.has("maker_key") != item.has("sig"): return fail("a signature needs both maker_key and sig")
	if item.has("maker_name") and not item.has("maker_key"): return fail("a maker name needs a signature")
	if item.has("maker_key") and not item.has("maker_name"): return fail("a signature needs a maker name")
	if item.has("noremix") and not item.noremix is bool: return fail("noremix must be true or false")
	if item.has("credit") and (not item.credit is String or not clean_name(item.credit) or item.based_on == ""): return fail("a credit needs a name of 1 to 24 letters, digits and single spaces and an item it was remixed from")
	var core := {}
	for k in CORE_KEYS: core[k] = item[k]
	for k in ["noremix", "credit"]: if item.has(k): core[k] = item[k]
	var why := []
	var clean := WardrobeItem.sanitize(core, why)
	if clean.is_empty(): return fail(str(why[0]) if not why.is_empty() else "not an item")
	if ItemCodec.canonical(clean) != ItemCodec.canonical(core): return fail("the recipe holds labels, extra fields or values the item rules would change")
	var g := ok_result(0, AABB())
	if geometry or not ForgeWear.is_forge(clean.recipe):   ## geometry false: Forge shapes wait for a worker thread (ItemBaker.decode_async); primitives are instant
		g = Wardrobe.validate(clean)
		if not g.get("ok", false): return fail(safe_text(str(g.get("reason", "the shape was refused")), 200))
	for k in ["maker_name", "maker_key", "sig"]:
		if item.has(k): clean[k] = item[k]
	var out := ok_result(int(g.tris), g.aabb)
	out["item"] = clean
	return out

static func _roles(r: Variant) -> String:
	if not r is Array: return "roles must be a list"
	if (r as Array).is_empty() or (r as Array).size() > Wardrobe.ITEM_REGIONS: return "between 1 and %d colour roles" % Wardrobe.ITEM_REGIONS
	for e in r:
		if not _is_text(e) or str(e) not in ROLES: return "unknown colour role"
	return ""

static func _is_text(k: Variant) -> bool: return k is String or k is StringName
