class_name OutfitClean
extends RefCounted
## Turns anything a client sent into an outfit dictionary CharBuilder can build, and reports what was dropped.
## Pieces are replaced one by one: a bad accessory never costs the player the rest of the look. Pure data, safe on a
## dedicated server. (The binary codec and the host policies belong to the wardrobe code; this is the content check.)

const SLIDER_RANGE := {"height": [0.92, 1.08], "width": [0.92, 1.08], "shoulders": [0.92, 1.08], "legs": [0.92, 1.08], "head": [0.9, 1.1]}
const DEFAULT_COLORS := [3, 14, 49, 24, 26, 56]

static func default_outfit() -> Dictionary:
	return {"body": 0, "sliders": {}, "colors": DEFAULT_COLORS.duplicate(), "parts": {"face": {"id": "face_neutral"}, "hair": {"id": "hair_crop"}}, "acc": [], "style": 0}

static func _int(v: Variant, lo: int, hi: int, fallback: int) -> int:
	if typeof(v) == TYPE_INT or (typeof(v) == TYPE_FLOAT and is_finite(v)): return clampi(int(v), lo, hi)
	return fallback

static func _float(v: Variant, lo: float, hi: float, fallback: float) -> float:
	if (typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT) and is_finite(float(v)): return clampf(float(v), lo, hi)
	return fallback

static func _colors3(v: Variant) -> Array:
	var out: Array = []
	if typeof(v) != TYPE_ARRAY: return out
	for x: Variant in (v as Array).slice(0, 3): out.append(_int(x, -1, WardrobePalette.COUNT - 1, -1))
	return out

## Returns {outfit, rejects: [{piece, why}], tris, acc}. `max_tris` counts items only (the body is the same for everyone).
static func clean(raw: Variant, max_tris: int = WardrobeCatalog.MAX_PLAYER_TRIS, max_acc: int = WardrobeCatalog.MAX_ACCESSORIES) -> Dictionary:
	var rej: Array = []
	var o := default_outfit()
	if typeof(raw) != TYPE_DICTIONARY:
		rej.append({"piece": "outfit", "why": "not a dictionary"})
		return {"outfit": o, "rejects": rej, "tris": 0, "acc": 0}
	var r: Dictionary = raw
	o["body"] = _int(r.get("body"), 0, BodyRig.BUILD_NAMES.size() - 1, 0)
	o["style"] = _int(r.get("style"), 0, CharBuilder.STYLES.size() - 1, 0)
	if typeof(r.get("sliders")) == TYPE_DICTIONARY:
		for k: String in SLIDER_RANGE:
			if (r["sliders"] as Dictionary).has(k):
				o["sliders"][k] = _float(r["sliders"][k], SLIDER_RANGE[k][0], SLIDER_RANGE[k][1], 1.0)
	var cols: Array = DEFAULT_COLORS.duplicate()
	if typeof(r.get("colors")) == TYPE_ARRAY and (r["colors"] as Array).size() == 6:
		for i in 6: cols[i] = _int(r["colors"][i], 0, WardrobePalette.COUNT - 1, DEFAULT_COLORS[i])
		if cols[0] >= WardrobePalette.SKIN_COUNT: cols[0] = DEFAULT_COLORS[0]; rej.append({"piece": "skin colour", "why": "not a skin tone"})
		if cols[1] < WardrobePalette.HAIR_FIRST or cols[1] >= WardrobePalette.HAIR_FIRST + WardrobePalette.HAIR_COUNT:
			cols[1] = DEFAULT_COLORS[1]; rej.append({"piece": "hair colour", "why": "not a hair colour"})
	o["colors"] = cols
	var tris := 0
	if typeof(r.get("parts")) == TYPE_DICTIONARY and o["body"] < BodyRig.CLASSIC_FIRST:
		o["parts"] = {}
		for slot: String in WardrobeCatalog.SLOTS:
			if not (r["parts"] as Dictionary).has(slot): continue
			var p := _piece(r["parts"][slot], slot, rej)
			if p.is_empty(): continue
			var t: int = int(WardrobeCatalog.stats(p["id"])["tris"])
			if tris + t > max_tris: rej.append({"piece": p["id"], "why": "over the triangle budget"}); continue
			tris += t
			o["parts"][slot] = p
	var per_point := {}
	var kept: Array = []
	if typeof(r.get("acc")) == TYPE_ARRAY:
		for a: Variant in r["acc"]:
			if kept.size() >= max_acc: rej.append({"piece": "accessory", "why": "more than %d accessories" % max_acc}); break
			var p := _piece(a, "accessory", rej)
			if p.is_empty(): continue
			var id: String = p["id"]
			var ad: Dictionary = a if typeof(a) == TYPE_DICTIONARY else {"id": id}
			var pv: Variant = ad.get("point")
			var point: String = String(pv) if typeof(pv) == TYPE_STRING else String(WardrobeCatalog.points_of(id)[0])
			if not (point in WardrobeCatalog.points_of(id)): rej.append({"piece": id, "why": "cannot be worn at " + point}); continue
			if per_point.get(point, 0) >= WardrobeCatalog.MAX_PER_POINT: rej.append({"piece": id, "why": "three items already at " + point}); continue
			var t: int = int(WardrobeCatalog.stats(id)["tris"])
			if tris + t > max_tris: rej.append({"piece": id, "why": "over the triangle budget"}); continue
			p["point"] = point
			var off: Array = []
			var rot: Array = []
			for i in 3:
				off.append(_float((ad.get("off", []) as Array)[i] if typeof(ad.get("off")) == TYPE_ARRAY and (ad["off"] as Array).size() > i else 0.0, -0.1, 0.1, 0.0))
				rot.append(_float((ad.get("rot", []) as Array)[i] if typeof(ad.get("rot")) == TYPE_ARRAY and (ad["rot"] as Array).size() > i else 0.0, -180.0, 180.0, 0.0))
			p["off"] = off; p["rot"] = rot; p["scl"] = _float(ad.get("scl"), 0.8, 1.2, 1.0)
			per_point[point] = per_point.get(point, 0) + 1
			tris += t
			kept.append(p)
	o["acc"] = kept
	return {"outfit": o, "rejects": rej, "tris": tris, "acc": kept.size()}

## One piece: {id, c, pat, c2} (or a bare id string) checked against the catalog slot.
static func _piece(v: Variant, slot: String, rej: Array) -> Dictionary:
	var d: Dictionary = {}
	if typeof(v) == TYPE_STRING: d = {"id": v}
	elif typeof(v) == TYPE_DICTIONARY: d = v
	else:
		rej.append({"piece": slot, "why": "not an item"}); return {}
	var id: Variant = d.get("id")
	if typeof(id) != TYPE_STRING or not WardrobeCatalog.has(id):
		rej.append({"piece": slot, "why": "unknown item"}); return {}
	var it := WardrobeCatalog.item(id)
	if it["slot"] != slot:
		rej.append({"piece": String(id), "why": "wrong slot"}); return {}
	var out := {"id": String(id)}
	var c := _colors3(d.get("c"))
	if not c.is_empty(): out["c"] = c
	if d.has("pat"): out["pat"] = _int(d["pat"], 0, CharLook.PATTERN_COUNT - 1, 0)
	if d.has("c2"): out["c2"] = _int(d["c2"], 0, WardrobePalette.COUNT - 1, 24)
	return out
