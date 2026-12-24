class_name ZStore
extends RefCounted
## OWNER Z. The Barricade store: the catalog (data/barricade_store.json for text, ZTune for every price and rule),
## price rules per role, and weapon slots. Pure functions of data; the server decides every purchase, clients use the same
## functions to grey out what you cannot buy.
const PATH := "res://data/barricade_store.json"
static var _data := {}

static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if parsed is Dictionary: _data = parsed
		else: push_error("Could not read " + PATH)
	return _data

static func tabs() -> Array: return data().tabs

static func role_text(role: String) -> Dictionary: return data().roles.get(role, {})
static func role_ids() -> Array: return data().roles.keys()

static func slot_of(tune: ZTune, key: String) -> String: return str(tune.v.weapons.get(key, {}).get("slot", ""))
static func tier_of(tune: ZTune, key: String) -> int: return int(tune.v.weapons.get(key, {}).get("tier", 0))
static func tier_price(tune: ZTune, tier: int) -> int: return int(tune.v.tiers[str(tier)].price)
static func tier_wave(tune: ZTune, tier: int) -> int: return int(tune.v.tiers[str(tier)].from_wave)
static func weapon_price(tune: ZTune, key: String) -> int: return tier_price(tune, tier_of(tune, key))

## Price of the next Mk level (2 or 3) of a weapon.
static func mk_price(tune: ZTune, key: String, level: int) -> int:
	var t := tier_of(tune, key)
	if t == 0: return int(tune.v["mk2_tier0_price" if level == 2 else "mk3_tier0_price"])
	return roundi(weapon_price(tune, key) * float(tune.v["mk2_price_mult" if level == 2 else "mk3_price_mult"]))

## Coins put into a weapon so far (its price plus the Mk levels): what a sale pays half of.
static func invested(tune: ZTune, key: String, mk: int) -> int:
	var s := weapon_price(tune, key)
	if mk >= 1: s += mk_price(tune, key, 2)
	if mk >= 2: s += mk_price(tune, key, 3)
	return s

## Every catalog entry: {id, tab, name, desc, icon, price, tier, from_wave}. Prices here are the base prices (see price_for).
static func catalog(tune: ZTune) -> Array:
	var out: Array = []
	for key: String in tune.v.weapons:
		var w: Dictionary = Registry.weapons.get(key, {})
		if w.is_empty(): continue
		var t := tier_of(tune, key)
		out.append({"id": "weapon:" + key, "tab": "weapons", "name": str(w.name), "tier": t, "from_wave": tier_wave(tune, t), "price": weapon_price(tune, key),
			"icon": "weapon:" + key, "desc": _weapon_desc(w, slot_of(tune, key))})
	for k in ["light", "shell", "heavy", "boom", "grenade"]:
		var d: Dictionary = data().items["ammo:" + k]
		out.append({"id": "ammo:" + k, "tab": "ammo", "name": d.name, "desc": d.desc, "icon": d.icon, "price": int(tune.v.ammo_price[k]), "tier": 0, "from_wave": 1})
	var b: Dictionary = data().items["heal:bandage"]
	out.append({"id": "heal:bandage", "tab": "ammo", "name": b.name, "desc": b.desc, "icon": b.icon, "price": int(b.price), "tier": 0, "from_wave": 1})
	for id: String in data().items:
		var d: Dictionary = data().items[id]
		if d.tab in ["weapons", "ammo"]: continue
		out.append({"id": id, "tab": d.tab, "name": d.name, "desc": d.desc, "icon": d.icon, "price": base_price(tune, id), "tier": 0, "from_wave": 1})
	return out

static func _weapon_desc(w: Dictionary, slot: String) -> String:
	var s := "%s. %d damage" % [slot.capitalize(), int(w.dmg)]
	if int(w.pellets) > 1: s += " x %d" % int(w.pellets)
	if int(w.mag) > 0: s += ", magazine %d" % int(w.mag)
	return s

## Price before role discounts for every non-weapon id.
static func base_price(tune: ZTune, id: String) -> int:
	var kind := id.get_slice(":", 0)
	var name := id.get_slice(":", 1)
	match kind:
		"ammo": return int(tune.v.ammo_price[name])
		"heal": return int(data().items[id].price)
		"build": return int(tune.v[name + "_price"])
		"gadget":
			if name in ["chip", "ranger", "timer", "button"]: return int(tune.v.gadget_price)
			return int(tune.v[name + "_price"])
		"power": return int(tune.v.powerup_price[name])
		"team": return int(tune.v.team_price[name])
	return 0

## What this role pays for an id (gunners pay half for ammunition, engineers a quarter less for gadgets).
static func price_for(tune: ZTune, id: String, role: String) -> int:
	var p := base_price(tune, id)
	if id.begins_with("weapon:"): p = weapon_price(tune, id.get_slice(":", 1))
	if role == "gunner" and id.begins_with("ammo:"): p = roundi(p * float(tune.v.roles.gunner.ammo_cost))
	if role == "engineer" and id.begins_with("gadget:"): p = roundi(p * (1.0 - float(tune.v.roles.engineer.gadget_discount)))
	return p

static func is_team(id: String) -> bool: return id.begins_with("team:")
