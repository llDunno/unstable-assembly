class_name WardrobeSource
extends RefCounted
## One place to ask for a piece of the wardrobe. Built-in pieces come from WardrobeCatalog (wardrobe/items, made by script);
## a piece has a number (1 + its place in the catalogue) in an Outfit and a name in the catalogue. Player-made items come from
## the item bank. This file also turns an Outfit into the dictionary CharBuilder draws, which is how every character is made.
const PLAIN_ROLE := "main"
static var _ids: Array[String] = []
static var _by_name := {}
static var _cache := {}
static var _team_idx := {}

static func _load() -> void:
	if not _ids.is_empty(): return
	_ids = WardrobeCatalog.all_ids()
	for i in _ids.size(): _by_name[_ids[i]] = i + 1

## Catalogue name of a built-in piece number ("" when there is none).
static func name_of(id: int) -> String:
	_load()
	return _ids[id - 1] if id >= 1 and id <= _ids.size() else ""

static func number_of(piece_name: String) -> int:
	_load()
	return int(_by_name.get(piece_name, 0))

## Catalogue form of a built-in piece: {id, key, name, slot, point, mesh, tris, aabb, regions, roles}. Empty when unknown.
static func item(id: int) -> Dictionary:
	var key := name_of(id)
	if key == "": return {}
	if _cache.has(id): return _cache[id]
	var c := WardrobeCatalog.item(key)
	if c.is_empty(): return {}
	var roles: Array = []
	for r: int in c.roles: roles.append(WardrobePalette.ROLE_NAMES[r] if r < WardrobePalette.ROLE_NAMES.size() else PLAIN_ROLE)
	var out := {"id": id, "key": key, "name": c.name, "slot": c.slot, "point": c.point, "mesh": c.mesh, "tris": c.tris, "aabb": c.aabb,
		"regions": c.regions, "roles": roles}
	if not Config.is_dedicated(): _cache[id] = out
	return out

## Accessory pieces a player can pick, as numbers.
static func accessory_ids() -> Array[int]:
	_load()
	var out: Array[int] = []
	for k in WardrobeCatalog.accessories(): out.append(number_of(k))
	return out

## Built-in clothing parts of a slot (face, hair, top, ...), as numbers.
static func part_ids(slot: String) -> Array[int]:
	_load()
	var out: Array[int] = []
	for k in WardrobeCatalog.ids(slot): out.append(number_of(k))
	return out

## The piece worn by an accessory entry, built-in or player-made. Empty while the item is unknown or does not bake.
static func resolve(a: Outfit.Acc) -> Dictionary:
	if a.is_custom(): return WardrobeStore.baked(Wardrobe.hex(a.key))
	return item(a.id)

## Points an item may be worn on besides its own: shoulders and waist can be mirrored.
static func points_for(it: Dictionary) -> Array[String]:
	var p := str(it.get("point", ""))
	var out: Array[String] = [p]
	match p:
		"shoulder_l": out.append("shoulder_r")
		"shoulder_r": out.append("shoulder_l")
		"waist_front": out.append("waist_back")
		"waist_back": out.append("waist_front")
	return out

## Ready outfits: [{name, outfit}], made from the catalogue's own ready looks.
static func presets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d: Dictionary in HumanChar.presets():          # the eight looks of the human bodies come first
		var o := from_x1(d)
		if o != null: out.append({"name": str(d.get("name", "Look")), "outfit": o})
	for d: Dictionary in WardrobeCatalog.outfits():    # the same names on the classic characters
		var o := from_x1(d)
		if o != null: out.append({"name": "%s (classic)" % str(d.get("name", "Look")), "outfit": o})
	return out

static func body_available(_body: int) -> bool: return true
static func body_or_fallback(body: int) -> int: return clampi(body, 0, Wardrobe.BODY_NAMES.size() - 1)

# --- Outfit <-> CharBuilder ------------------------------------------------------------------------------------------
static func x1_body(body: int) -> int:
	if body >= HumanChar.FIRST: return body          # the human bodies keep their number
	return body - Wardrobe.CLASSIC if body >= Wardrobe.CLASSIC else body + BodyRig.CLASSIC_FIRST

static func _x1_slot(v: Variant) -> Dictionary:
	return {"id": str(v)} if v is String else (v as Dictionary)

## The palette index nearest to a team colour (the team role is one of the 64 colours).
static func team_index(c: Color) -> int:
	var k := c.to_html(false)
	if _team_idx.has(k): return _team_idx[k]
	var best := 56
	var best_d := 1.0e9
	for i in WardrobePalette.COUNT:
		var p := WardrobePalette.color(i)
		var d := (p.r - c.r) * (p.r - c.r) + (p.g - c.g) * (p.g - c.g) + (p.b - c.b) * (p.b - c.b)
		if d < best_d: best_d = d; best = i
	_team_idx[k] = best
	return best

## The look as CharBuilder wants it. `team_color` (alpha > 0) replaces the team role. Made items are registered for drawing here.
static func to_x1(o: Outfit, team_color := Color(0, 0, 0, 0)) -> Dictionary:
	var cols: Array = o.colours.duplicate()
	if team_color.a > 0.0: cols[5] = team_index(team_color)
	var sliders := {"height": Wardrobe.slider_value(0, o.sliders[0]), "width": Wardrobe.slider_value(1, o.sliders[1]),
		"head": Wardrobe.slider_value(2, o.sliders[2]), "shoulders": Wardrobe.slider_value(3, o.sliders[3]), "legs": Wardrobe.slider_value(4, o.sliders[4])}
	var out := {"body": x1_body(o.body), "sliders": sliders, "colors": cols, "style": 0, "parts": {}, "acc": []}
	if o.body >= Wardrobe.CLASSIC:
		for s in Wardrobe.SLOTS.size():
			var p: Dictionary = o.parts[s]
			var key := name_of(int(p.id))
			if key == "": continue
			var d := {"id": key}
			var c: Array = []
			for v: int in p.c: c.append(-1 if v == 255 else v)
			if c.any(func(v): return v >= 0): d["c"] = c
			if int(p.pat) > 0: d["pat"] = int(p.pat)
			out.parts[Wardrobe.SLOTS[s]] = d
	for a in o.acc:
		var point: String = Wardrobe.POINTS[clampi(a.point, 0, Wardrobe.POINTS.size() - 1)]
		var id := ""
		if a.is_custom():
			id = register_item(Wardrobe.hex(a.key))
		else:
			id = name_of(a.id)
		if id == "": continue
		out.acc.append({"id": id, "point": point, "off": [a.ox / 127.0 * 0.1, a.oy / 127.0 * 0.1, a.oz / 127.0 * 0.1],
			"rot": [(a.tilt - 128) / 128.0 * 45.0, a.yaw * 360.0 / 256.0, 0.0], "scl": 0.8 + a.sc / 255.0 * 0.4})
	return out

## Registers a made item (by hex id) with the character builder. Returns its builder id, or "" when the item is unknown or does not bake.
static func register_item(hex: String) -> String:
	if WardrobeCatalog.has("w:" + hex): return "w:" + hex
	return register_dict(WardrobeStore.item_of(hex), hex)

## The same for an item held as a dictionary (the Store's preview of an item that is not kept).
static func register_dict(item: Dictionary, hex := "") -> String:
	if item.is_empty(): return ""
	if hex == "": hex = ItemCodec.id_of(item)
	var id := "w:" + hex
	if WardrobeCatalog.has(id): return id
	var roles: Array = []
	for i in Wardrobe.ITEM_REGIONS: roles.append(str((item.roles as Array)[mini(i, (item.roles as Array).size() - 1)]))
	var rec := {"name": item.name, "point": item.point, "points": points_for({"point": item.point}), "regions": roles}
	if ForgeWear.is_forge(item.recipe):
		## A Forge item is drawn from its baked mesh. While the bake is still on its worker thread the item shows nothing (ItemBaker
		## asks again through the hub when it is done), exactly like an item that has not arrived yet.
		var r := ItemBaker.cached(item.recipe, {"max_tris": Wardrobe.ITEM_TRIS})
		if r.is_empty():
			ItemBaker.request(item.recipe, {"max_tris": Wardrobe.ITEM_TRIS}, func(_r: Dictionary): WardrobeHub.refresh_looks())
			return ""
		if not r.get("ok", false) or r.get("geo") == null: return ""
		rec["geo"] = r.geo
	else:
		var sh := WardrobeBake.shapes_of(item.recipe)
		if not sh.ok: return ""
		var prims: Array = []
		for s: Dictionary in sh.shapes: prims.append(WardrobeBake.prim_of(s))
		rec["prims"] = prims
	WardrobeCatalog.add_runtime(id, rec)
	return id

## The Outfit of one of the catalogue's ready looks (an X1 outfit dictionary); null when it cannot be read.
static func from_x1(d: Dictionary) -> Outfit:
	_load()
	var o := Outfit.new()
	var b := int(d.get("body", 0))
	o.body = b if b >= HumanChar.FIRST else (Wardrobe.CLASSIC + b if b < 2 else b - BodyRig.CLASSIC_FIRST)
	var cols: Array = d.get("colors", [3, 14, 49, 24, 26, 56])
	for i in 6: o.colours[i] = int(cols[i])
	var sl: Dictionary = d.get("sliders", {})      # slider values (0.92..1.08) of a ready look, stored as the nearest step
	for k in Wardrobe.SLIDERS.size():
		if not sl.has(Wardrobe.SLIDERS[k]): continue
		var best := 8
		for st in 16:
			if absf(Wardrobe.slider_value(k, st) - float(sl[Wardrobe.SLIDERS[k]])) < absf(Wardrobe.slider_value(k, best) - float(sl[Wardrobe.SLIDERS[k]])): best = st
		o.sliders[k] = best
	var parts: Dictionary = d.get("parts", {})
	for s in Wardrobe.SLOTS.size():
		var v: Variant = parts.get(Wardrobe.SLOTS[s])
		if v == null: continue
		var pd := _x1_slot(v)
		o.parts[s].id = number_of(str(pd.get("id", "")))
		var c: Array = pd.get("c", [])
		for k in mini(3, c.size()): o.parts[s].c[k] = 255 if int(c[k]) < 0 else int(c[k])
		o.parts[s].pat = int(pd.get("pat", 0))
	for a: Variant in d.get("acc", []):
		var ad := _x1_slot(a)
		var id := number_of(str(ad.get("id", "")))
		var it := item(id)
		if it.is_empty(): continue
		var acc := Outfit.Acc.new()
		acc.id = id; acc.point = Wardrobe.point_index(str(it.point))
		o.acc.append(acc)
	return o
