class_name X1ItemsDef
extends RefCounted
## Dev (x1): the 74 starter items as primitive lists. x1_gen_items.gd validates them and writes wardrobe/items/starter.json.
## Coordinates are metres in the item's attachment point frame (+Y up, +Z forward, +X the character's left); shells and
## bone-bound primitives of clothing slots use the anchors of BodyGen.anchor.

static func _m(base: Dictionary, extra: Dictionary) -> Dictionary:
	var d := base.duplicate()
	d.merge(extra, true)
	return d

static func B(p: Array, s: Array, c: int = 0, x: Dictionary = {}) -> Dictionary:
	return _m({"t": "box", "p": p, "s": s, "c": c}, x)
static func C(p: Array, s: Array, c: int = 0, x: Dictionary = {}) -> Dictionary:
	return _m({"t": "cyl", "p": p, "s": s, "c": c}, x)
static func S(p: Array, s: Array, c: int = 0, x: Dictionary = {}) -> Dictionary:
	return _m({"t": "sph", "p": p, "s": s, "c": c}, x)
static func D(p: Array, s: Array, c: int = 0, x: Dictionary = {}) -> Dictionary:
	return _m({"t": "sph", "p": p, "s": s, "c": c, "a1": 0.5, "n": 12}, x)
static func T(p: Array, rr: Array, c: int = 0, x: Dictionary = {}) -> Dictionary:
	return _m({"t": "torus", "p": p, "s": [rr[0], rr[1], 0], "c": c, "n": 12}, x)
static func W(p: Array, s: Array, c: int = 0, x: Dictionary = {}) -> Dictionary:
	return _m({"t": "wedge", "p": p, "s": s, "c": c}, x)

static func item(id: String, name: String, slot: String, point: String, regions: Array, prims: Array, extra: Dictionary = {}) -> Dictionary:
	return _m({"id": id, "name": name, "slot": slot, "point": point, "regions": regions, "prims": prims}, extra)

static func cover(ch: String, a: float, b: float, g: float = 0.014, c: int = 0, hem: bool = true) -> Dictionary:
	return {"ch": ch, "a": a, "b": b, "g": g, "c": c, "hem": hem}

static func shell(id: String, name: String, slot: String, regions: Array, cov: Array, prims: Array = [], extra: Dictionary = {}) -> Dictionary:
	var spec := {"cover": cov, "prims": prims}
	var ex := extra.duplicate()
	if ex.has("feet"): spec["feet"] = ex["feet"]; ex.erase("feet")
	return _m({"id": id, "name": name, "slot": slot, "point": "", "regions": regions, "shell": spec}, ex)

static func BP(bone: String, p: Array, s: Array, c: int = 0, mirror: bool = true, t: String = "box", x: Dictionary = {}) -> Dictionary:
	return _m({"t": t, "bone": bone, "p": p, "s": s, "c": c, "mirror": mirror}, x)

const HR := ["hair", "second", "trim"]
const CL := ["main", "second", "trim"]

static func hair() -> Array:
	var cur: Array = []
	var tilt := {"r": [-22, 0, 0]}
	cur.append(item("hair_crop", "Short crop", "hair", "hair", HR, [D([0, 0.004, 0.003], [0.226, 0.306, 0.264], 0, tilt)]))
	cur.append(item("hair_side", "Side part", "hair", "hair", HR, [D([0, 0.004, 0.003], [0.228, 0.308, 0.268], 0, tilt),
		W([0.025, 0.1, 0.095], [0.15, 0.05, 0.07], 0, {"r": [0, 0, -8]}), B([-0.082, 0.07, 0.07], [0.02, 0.06, 0.05], 0, {"fine": true})]))
	cur.append(item("hair_swept", "Swept back", "hair", "hair", HR, [D([0, 0.012, -0.012], [0.228, 0.314, 0.268], 0, {"r": [-26, 0, 0]}),
		S([0, 0.03, -0.085], [0.19, 0.2, 0.16], 0, {"n": 10})]))
	var curls: Array = []
	for i in 12:
		var a := TAU * i / 12.0
		curls.append(S([sin(a) * 0.075, 0.07 + (i % 3) * 0.02, cos(a) * 0.07 - 0.01], [0.085, 0.085, 0.085], 0, {"n": 7}))
	curls.append(S([0, 0.13, -0.01], [0.1, 0.09, 0.1], 0, {"n": 7}))
	curls.append(S([0.045, 0.1, 0.05], [0.07, 0.07, 0.07], 0, {"n": 6, "fine": true}))
	curls.append(S([-0.045, 0.1, 0.05], [0.07, 0.07, 0.07], 0, {"n": 6, "fine": true}))
	curls.append(D([0, 0.0, -0.01], [0.222, 0.3, 0.246], 0, {"a1": 0.5}))
	cur.append(item("hair_curls", "Curls", "hair", "hair", HR, curls))
	cur.append(item("hair_bun", "Bun", "hair", "hair", HR, [D([0, 0.004, 0.003], [0.226, 0.306, 0.264], 0, tilt), S([0, 0.155, -0.05], [0.1, 0.09, 0.1], 0, {"n": 9}),
		T([0, 0.125, -0.05], [0.04, 0.01], 1, {"fine": true})]))
	cur.append(item("hair_ponytail", "Ponytail", "hair", "hair", HR, [D([0, 0.004, 0.003], [0.226, 0.306, 0.264], 0, tilt), S([0, 0.07, -0.125], [0.07, 0.07, 0.07], 1, {"n": 7}),
		C([0, -0.04, -0.15], [0.065, 0.24, 0.05], 0, {"tp": 0.35, "r": [28, 0, 0], "n": 8})]))
	var br: Array = [D([0, 0.004, 0.003], [0.226, 0.306, 0.264], 0, tilt)]
	for sd in [1.0, -1.0]:
		for j in 4:
			br.append(S([0.085 * sd, -0.04 - j * 0.052, -0.02 - j * 0.004], [0.062 - j * 0.004, 0.062, 0.062], 0, {"n": 7}))
		br.append(S([0.085 * sd, -0.26, -0.03], [0.04, 0.04, 0.04], 1, {"n": 6, "fine": true}))
	cur.append(item("hair_braids", "Braids", "hair", "hair", HR, br))
	cur.append(item("hair_afro", "Afro", "hair", "hair", HR, [S([0, 0.055, -0.015], [0.31, 0.31, 0.32], 0, {"a0": 0.0, "a1": 0.82, "n": 12})]))
	cur.append(item("hair_buzz", "Buzz cut", "hair", "hair", HR, [D([0, 0.002, 0.003], [0.214, 0.296, 0.252], 0, {"r": [-14, 0, 0], "a1": 0.5})]))
	cur.append(item("hair_long", "Long straight", "hair", "hair", HR, [D([0, 0.004, 0.003], [0.228, 0.308, 0.268], 0, tilt),
		B([0, -0.14, -0.098], [0.215, 0.36, 0.06], 0, {"tx": 0.85}), B([0.1, -0.1, -0.03], [0.03, 0.3, 0.13], 0), B([-0.1, -0.1, -0.03], [0.03, 0.3, 0.13], 0)]))
	return cur

static func faces() -> Array:
	var cur: Array = []
	var R := ["hair", "skin", "trim"]
	var K := {"k": 30}
	var base: Array = []
	for sd in [1.0, -1.0]:
		base.append(B([0.036 * sd, 0.022, -0.004], [0.03, 0.02, 0.012], 0, {"k": 24, "sh": 1.0}))
		base.append(B([0.036 * sd, 0.021, 0.0], [0.014, 0.016, 0.012], 0, K))
	var brow := func(sd: float, y: float, rz: float, w: float = 0.042) -> Dictionary: return B([0.038 * sd, y, -0.003], [w, 0.009, 0.012], 0, {"r": [0, 0, rz * sd]})
	var mouth := func(y: float, w: float, rz: float = 0.0) -> Dictionary: return B([0, y, -0.006], [w, 0.007, 0.012], 2, {"r": [0, 0, rz]})
	cur.append(item("face_neutral", "Neutral", "face", "face", R, base + [brow.call(1.0, 0.056, 0.0), brow.call(-1.0, 0.056, 0.0), mouth.call(-0.05, 0.05)]))
	cur.append(item("face_wry", "Wry", "face", "face", R, base + [brow.call(1.0, 0.064, 14.0), brow.call(-1.0, 0.054, -4.0), mouth.call(-0.05, 0.05, 12.0)]))
	var tired: Array = []
	for sd in [1.0, -1.0]:
		tired.append(B([0.036 * sd, 0.018, -0.004], [0.03, 0.01, 0.012], 0, {"k": 24}))
		tired.append(B([0.036 * sd, 0.018, 0.0], [0.016, 0.008, 0.012], 0, K))
		tired.append(B([0.036 * sd, -0.002, -0.006], [0.034, 0.008, 0.012], 1, {"sh": 0.78}))
	cur.append(item("face_tired", "Tired", "face", "face", R, tired + [brow.call(1.0, 0.045, -8.0), brow.call(-1.0, 0.045, 8.0), mouth.call(-0.052, 0.04)]))
	cur.append(item("face_grin", "Grin", "face", "face", R, base + [brow.call(1.0, 0.058, 6.0), brow.call(-1.0, 0.058, -6.0),
		B([0, -0.046, -0.007], [0.07, 0.018, 0.012], 2, {"k": 30}), B([0, -0.043, -0.004], [0.06, 0.009, 0.012], 2, {"k": 24})]))
	cur.append(item("face_stern", "Stern", "face", "face", R, base + [brow.call(1.0, 0.05, -18.0, 0.046), brow.call(-1.0, 0.05, 18.0, 0.046), mouth.call(-0.054, 0.04, 0.0)]))
	cur.append(item("face_scarred", "Scarred", "face", "face", R, base + [brow.call(1.0, 0.056, 0.0), brow.call(-1.0, 0.056, 0.0), mouth.call(-0.05, 0.05),
		B([-0.05, 0.012, -0.007], [0.008, 0.075, 0.012], 1, {"r": [0, 0, 18], "sh": 1.18}), B([-0.052, 0.025, -0.006], [0.026, 0.006, 0.012], 1, {"r": [0, 0, 18], "sh": 1.18, "fine": true})]))
	return cur

static func tops() -> Array:
	var cur: Array = []
	var tor := func(a: float, g: float = 0.016, c: int = 0) -> Dictionary: return cover("torso", a, 0.64, g, c)
	var collar := cover("torso", 0.64, 0.668, 0.02, 2, false)
	cur.append(shell("top_tee", "Tee", "top", CL, [tor.call(0.14), cover("arm", 0.0, 0.17, 0.014), collar]))
	var pockets := [BP("chest", [0.06, 0.1, 0.108], [0.052, 0.06, 0.012], 1, true)]
	cur.append(shell("top_work_shirt", "Work shirt", "top", CL, [tor.call(0.10), cover("arm", 0.0, 0.5, 0.014), cover("arm", 0.47, 0.52, 0.02, 2), collar,
		cover("torso", 0.10, 0.14, 0.02, 2)], pockets))
	cur.append(shell("top_hoodie", "Hoodie", "top", CL, [tor.call(0.08, 0.024), cover("arm", 0.0, 0.52, 0.02), cover("arm", 0.48, 0.52, 0.026, 2), cover("torso", 0.08, 0.12, 0.028, 2)],
		[BP("chest", [0, 0.28, -0.075], [0.2, 0.13, 0.16], 0, false, "sph", {"n": 9}), BP("chest", [0, -0.2, 0.12], [0.2, 0.09, 0.03], 1, false)]))
	cur.append(shell("top_jumper", "Jumper", "top", CL, [tor.call(0.09, 0.02), cover("arm", 0.0, 0.52, 0.018), cover("arm", 0.47, 0.52, 0.024, 2), cover("torso", 0.09, 0.14, 0.024, 2),
		cover("torso", 0.635, 0.668, 0.028, 2, false)], [], {"pattern": 2}))
	cur.append(shell("top_vest", "Vest", "top", CL, [tor.call(0.14), cover("torso", 0.14, 0.18, 0.02, 2), cover("arm", 0.0, 0.05, 0.016, 2)]))
	cur.append(shell("top_flannel", "Flannel", "top", CL, [tor.call(0.11), cover("arm", 0.0, 0.5, 0.014), cover("arm", 0.46, 0.5, 0.019, 1), collar], pockets, {"pattern": 8}))
	cur.append(shell("top_boiler", "Boiler suit top", "top", CL, [tor.call(0.0, 0.016), cover("arm", 0.0, 0.5, 0.015), cover("arm", 0.47, 0.5, 0.02, 2), collar],
		[BP("chest", [0, 0.0, 0.112], [0.012, 0.44, 0.01], 2, false), BP("chest", [0.07, 0.1, 0.112], [0.05, 0.05, 0.01], 1, false)]))
	cur.append(shell("top_jersey", "Jersey", "top", CL, [tor.call(0.12), cover("arm", 0.0, 0.2, 0.015), cover("arm", 0.17, 0.2, 0.02, 2), collar, cover("torso", 0.12, 0.15, 0.02, 2)], [], {"pattern": 20}))
	return cur

static func bottoms() -> Array:
	var cur: Array = []
	var legs := func(b: float, g: float = 0.014) -> Dictionary: return cover("leg", 0.0, b, g)
	var belt := cover("torso", 0.14, 0.2, 0.02, 2)
	cur.append(shell("bot_jeans", "Jeans", "bottom", CL, [cover("torso", 0.0, 0.2, 0.014), legs.call(0.84), belt, cover("leg", 0.8, 0.84, 0.018, 1)]))
	cur.append(shell("bot_cargo", "Cargo trousers", "bottom", CL, [cover("torso", 0.0, 0.2, 0.014), legs.call(0.84, 0.018), belt],
		[BP("upperleg", [0.078, -0.2, 0.0], [0.04, 0.12, 0.12], 1, true), BP("upperleg", [0.0, -0.18, 0.0], [0.03, 0.01, 0.01], 2, true, "box", {"fine": true})]))
	cur.append(shell("bot_shorts", "Shorts", "bottom", CL, [cover("torso", 0.0, 0.2, 0.014), legs.call(0.32, 0.018), belt, cover("leg", 0.3, 0.32, 0.022, 1)]))
	cur.append(shell("bot_work", "Work trousers", "bottom", CL, [cover("torso", 0.0, 0.2, 0.014), legs.call(0.84, 0.016), belt],
		[BP("lowerleg", [0.0, -0.03, 0.066], [0.1, 0.11, 0.04], 1, true, "sph", {"n": 7}), BP("upperleg", [0.0, -0.04, 0.095], [0.1, 0.1, 0.012], 2, true, "box", {"fine": true})]))
	cur.append(shell("bot_skirt", "Skirt", "bottom", CL, [cover("torso", 0.0, 0.2, 0.014), belt],
		[BP("hips", [0, -0.09, 0.0], [0.36, 0.24, 0.27], 0, false, "cyl", {"tp": 0.62, "n": 12}), BP("hips", [0, -0.2, 0.0], [0.4, 0.02, 0.3], 1, false, "cyl", {"tp": 1.0, "n": 12})]))
	cur.append(shell("bot_track", "Track bottoms", "bottom", CL, [cover("torso", 0.0, 0.2, 0.016), legs.call(0.84, 0.02), cover("torso", 0.15, 0.2, 0.022, 2), cover("leg", 0.79, 0.84, 0.026, 2)]))
	return cur

static func shoes() -> Array:
	var cur: Array = []
	var sole := BP("foot", [0, 0.011, 0.075], [0.106, 0.022, 0.292], 2, true, "cyl", {"k": 29, "n": 10})
	cur.append(shell("shoe_boots", "Boots", "shoes", CL, [cover("leg", 0.62, 0.84, 0.018), cover("leg", 0.6, 0.64, 0.024, 2)], [sole], {"feet": [{"c": 0, "g": 0.014}]}))
	cur.append(shell("shoe_trainers", "Trainers", "shoes", CL, [cover("leg", 0.78, 0.84, 0.012)], [BP("foot", [0, 0.014, 0.078], [0.112, 0.028, 0.3], 1, true, "cyl", {"k": 24, "n": 10}), BP("foot", [0, 0.08, 0.0], [0.11, 0.02, 0.03], 2, true, "box", {"fine": true})], {"feet": [{"c": 0, "g": 0.01}]}))
	cur.append(shell("shoe_work", "Work boots", "shoes", CL, [cover("leg", 0.66, 0.84, 0.02)], [sole, BP("foot", [0, 0.05, 0.17], [0.1, 0.08, 0.1], 1, true, "sph", {"n": 7})], {"feet": [{"c": 0, "g": 0.016}]}))
	cur.append(shell("shoe_sandals", "Sandals", "shoes", CL, [], [BP("foot", [0, 0.01, 0.075], [0.104, 0.02, 0.29], 0, true, "cyl", {"n": 10}), BP("foot", [0, 0.045, 0.02], [0.11, 0.012, 0.03], 1, true), BP("foot", [0, 0.05, 0.12], [0.11, 0.012, 0.03], 1, true)]))
	cur.append(shell("shoe_wellies", "Wellingtons", "shoes", CL, [cover("leg", 0.4, 0.84, 0.022)], [sole], {"feet": [{"c": 0, "g": 0.018}]}))
	return cur

static func gloves() -> Array:
	var cur: Array = []
	cur.append(shell("glove_work", "Work gloves", "gloves", CL, [cover("arm", 0.545, 0.78, 0.01), cover("arm", 0.51, 0.56, 0.018, 2)]))
	cur.append(shell("glove_fingerless", "Fingerless gloves", "gloves", CL, [cover("arm", 0.545, 0.68, 0.01), cover("arm", 0.51, 0.56, 0.016, 2)]))
	cur.append(shell("glove_rubber", "Rubber gloves", "gloves", CL, [cover("arm", 0.36, 0.78, 0.012), cover("arm", 0.34, 0.4, 0.018, 2)]))
	return cur

static func outerwear() -> Array:
	var cur: Array = []
	var zip := BP("chest", [0, 0.0, 0.126], [0.014, 0.5, 0.01], 2, false)
	cur.append(shell("out_rain", "Rain jacket", "outerwear", CL, [cover("torso", 0.06, 0.645, 0.032), cover("arm", 0.0, 0.54, 0.03), cover("arm", 0.5, 0.54, 0.036, 2), cover("torso", 0.06, 0.1, 0.036, 2)],
		[BP("chest", [0, 0.27, -0.06], [0.22, 0.14, 0.19], 0, false, "sph", {"n": 9}), zip]))
	cur.append(shell("out_bomber", "Bomber", "outerwear", CL, [cover("torso", 0.14, 0.645, 0.03), cover("arm", 0.0, 0.54, 0.028), cover("arm", 0.49, 0.54, 0.034, 2),
		cover("torso", 0.14, 0.19, 0.035, 2), cover("torso", 0.64, 0.668, 0.038, 2, false)], [zip]))
	cur.append(shell("out_labcoat", "Lab coat", "outerwear", CL, [cover("torso", 0.0, 0.645, 0.028), cover("arm", 0.0, 0.54, 0.026), cover("torso", 0.64, 0.668, 0.034, 1, false)],
		[BP("hips", [0, -0.2, 0.0], [0.38, 0.5, 0.28], 0, false, "cyl", {"tp": 0.78, "n": 12, "cap": 0}), BP("chest", [0.075, -0.1, 0.13], [0.07, 0.07, 0.01], 1, false), zip]))
	cur.append(shell("out_hivis", "Hi-vis vest", "outerwear", CL, [cover("torso", 0.12, 0.64, 0.028)], [], {"pattern": 12}))
	return cur

static func head_items() -> Array:
	var cur: Array = []
	cur.append(item("head_hardhat", "Hard hat", "accessory", "head_top", CL, [D([0, -0.035, 0.0], [0.245, 0.19, 0.27], 0, {"a1": 0.6}), C([0, -0.085, 0.02], [0.28, 0.016, 0.32], 0, {"n": 12}),
		B([0, 0.03, 0.0], [0.03, 0.03, 0.2], 1), C([0, -0.088, 0.17], [0.15, 0.012, 0.1], 0, {"fine": true})]))
	cur.append(item("head_beanie", "Beanie", "accessory", "head_top", CL, [D([0, -0.05, 0.0], [0.225, 0.2, 0.245], 0, {"a1": 0.68}), C([0, -0.105, 0.0], [0.23, 0.05, 0.25], 1, {"n": 12}), S([0, 0.055, 0.0], [0.05, 0.05, 0.05], 2, {"n": 6})]))
	cur.append(item("head_cap", "Cap", "accessory", "head_top", CL, [D([0, -0.04, 0.0], [0.215, 0.15, 0.237], 0, {"a1": 0.64}), B([0, -0.085, 0.145], [0.17, 0.012, 0.11], 1, {"tx": 0.8, "r": [8, 0, 0]}), C([0, -0.092, 0.0], [0.21, 0.02, 0.232], 2, {"n": 12})]))
	cur.append(item("head_welding", "Welding mask", "accessory", "head_top", CL, [D([0, -0.04, 0.0], [0.245, 0.24, 0.27], 0, {"a1": 0.7}), B([0, -0.16, 0.11], [0.24, 0.2, 0.05], 0, {"tx": 0.9}),
		B([0, -0.11, 0.138], [0.15, 0.04, 0.012], 2, {"k": 29}), B([0, -0.19, 0.0], [0.225, 0.16, 0.225], 0, {"fine": true})]))
	cur.append(item("head_widebrim", "Wide brim", "accessory", "head_top", CL, [C([0, -0.08, 0.0], [0.52, 0.018, 0.54], 1, {"n": 14}), C([0, -0.02, 0.0], [0.245, 0.12, 0.26], 0, {"tp": 0.82, "n": 12}), C([0, -0.065, 0.0], [0.25, 0.03, 0.265], 2, {"n": 12})]))
	cur.append(item("head_cone", "Traffic cone", "accessory", "head_top", CL, [C([0, 0.085, 0.0], [0.27, 0.4, 0.27], 0, {"tp": 0.14, "n": 12}), C([0, 0.095, 0.0], [0.19, 0.07, 0.19], 1, {"tp": 0.8, "n": 12, "cap": 0}), B([0, -0.1, 0.0], [0.3, 0.02, 0.3], 0)]))
	cur.append(item("head_headlamp", "Headlamp", "accessory", "head_top", CL, [T([0, -0.1, 0.0], [0.1, 0.012], 2, {"n": 12}), B([0, -0.095, 0.1], [0.06, 0.045, 0.04], 0), C([0, -0.095, 0.125], [0.034, 0.01, 0.034], 1, {"r": [90, 0, 0], "k": 24})]))
	cur.append(item("head_bucket", "Bucket hat", "accessory", "head_top", CL, [C([0, -0.045, 0.0], [0.245, 0.09, 0.265], 0, {"tp": 0.86, "n": 12}), C([0, -0.09, 0.0], [0.36, 0.012, 0.38], 0, {"tp": 1.0, "n": 14, "sh": 0.94}), D([0, -0.005, 0.0], [0.21, 0.07, 0.23], 0, {"a1": 0.5})]))
	return cur

static func face_items() -> Array:
	var cur: Array = []
	var glass := {"k": 51}
	cur.append(item("face_goggles", "Safety goggles", "accessory", "face", CL, [T([0, 0.015, -0.108], [0.108, 0.009], 2, {"n": 14}),
		B([0.04, 0.02, -0.004], [0.072, 0.052, 0.03], 0), B([-0.04, 0.02, -0.004], [0.072, 0.052, 0.03], 0), B([0.04, 0.02, 0.012], [0.058, 0.04, 0.01], 0, glass), B([-0.04, 0.02, 0.012], [0.058, 0.04, 0.01], 0, glass)]))
	cur.append(item("face_glasses", "Glasses", "accessory", "face", CL, [T([0.037, 0.022, 0.002], [0.026, 0.0035], 0, {"r": [90, 0, 0], "n": 10}), T([-0.037, 0.022, 0.002], [0.026, 0.0035], 0, {"r": [90, 0, 0], "n": 10}),
		B([0, 0.025, 0.002], [0.02, 0.006, 0.006], 0), B([0.09, 0.022, -0.045], [0.006, 0.006, 0.1], 0), B([-0.09, 0.022, -0.045], [0.006, 0.006, 0.1], 0)]))
	cur.append(item("face_respirator", "Respirator", "accessory", "face", CL, [S([0, -0.05, 0.0], [0.13, 0.11, 0.1], 0, {"n": 10}), C([0.045, -0.06, 0.04], [0.05, 0.045, 0.05], 1, {"r": [90, 0, 0], "n": 8}),
		C([-0.045, -0.06, 0.04], [0.05, 0.045, 0.05], 1, {"r": [90, 0, 0], "n": 8}), T([0, 0.0, -0.108], [0.105, 0.006], 2, {"n": 12, "fine": true})]))
	cur.append(item("face_bandana", "Bandana", "accessory", "face", CL, [C([0, -0.06, -0.099], [0.21, 0.085, 0.226], 0, {"tp": 0.9, "n": 12}), B([0, -0.05, 0.002], [0.17, 0.075, 0.014], 0, {"tx": 0.7}), S([0.04, -0.07, -0.2], [0.05, 0.05, 0.05], 1, {"n": 6, "fine": true})]))
	cur.append(item("face_eyepatch", "Eye patch", "accessory", "face", CL, [B([0.036, 0.02, 0.0], [0.05, 0.044, 0.012], 0, {"k": 29}), B([0, 0.047, -0.025], [0.2, 0.008, 0.012], 0, {"r": [0, 0, -14], "k": 29}), B([0, 0.043, -0.1], [0.2, 0.01, 0.2], 0, {"fine": true, "k": 29, "sh": 0.01})]))
	return cur

static func neck_items() -> Array:
	var cur: Array = []
	cur.append(item("neck_scarf", "Scarf", "accessory", "neck", CL, [T([0, -0.04, 0.0], [0.075, 0.03], 0, {"n": 12}), B([0.03, -0.075, 0.09], [0.07, 0.12, 0.03], 1, {"r": [-6, 0, 4]}), S([0.04, -0.045, 0.075], [0.07, 0.06, 0.06], 0, {"n": 7})]))
	cur.append(item("neck_lanyard", "Lanyard", "accessory", "neck", CL, [B([0.04, -0.065, 0.065], [0.012, 0.1, 0.008], 0, {"r": [-12, 0, 22]}), B([-0.04, -0.065, 0.065], [0.012, 0.1, 0.008], 0, {"r": [-12, 0, -22]}),
		T([0, -0.03, 0.0], [0.067, 0.006], 0, {"n": 12, "fine": true}), B([0, -0.1, 0.09], [0.06, 0.07, 0.008], 1)]))
	cur.append(item("neck_headphones", "Headphones", "accessory", "neck", CL, [T([0, 0.14, 0.0], [0.108, 0.01], 2, {"r": [90, 0, 0], "a0": 0.0, "a1": 0.5, "n": 14}),
		C([0.108, 0.14, 0.0], [0.07, 0.04, 0.085], 0, {"r": [0, 0, 90]}), C([-0.108, 0.14, 0.0], [0.07, 0.04, 0.085], 0, {"r": [0, 0, 90]}),
		C([0.092, 0.14, 0.0], [0.05, 0.03, 0.06], 1, {"r": [0, 0, 90], "fine": true}), C([-0.092, 0.14, 0.0], [0.05, 0.03, 0.06], 1, {"r": [0, 0, 90], "fine": true})]))
	return cur

static func shoulder_items() -> Array:
	var cur: Array = []
	cur.append(item("sh_plate", "Shoulder plate", "accessory", "shoulder_l", CL, [S([0.03, 0.01, 0.0], [0.19, 0.2, 0.17], 0, {"a1": 0.5, "r": [0, 0, -14], "n": 10}), T([0.03, 0.01, 0.0], [0.09, 0.01], 2, {"r": [0, 0, -14], "n": 12}),
		S([0.04, 0.085, 0.0], [0.025, 0.025, 0.025], 1, {"n": 5, "fine": true})]))
	cur.append(item("sh_radio", "Radio", "accessory", "shoulder_l", CL, [B([0.0, 0.07, 0.07], [0.055, 0.11, 0.04], 0), B([0.0, 0.07, 0.092], [0.04, 0.03, 0.008], 1, {"k": 31}), C([0.02, 0.19, 0.07], [0.008, 0.14, 0.008], 2, {"n": 5, "k": 29}), B([0.0, 0.03, 0.0], [0.17, 0.014, 0.01], 2, {"fine": true})]))
	cur.append(item("sh_rope", "Rope coil", "accessory", "shoulder_l", CL, [T([0.02, 0.045, 0.0], [0.075, 0.018], 0, {"r": [0, 0, -12], "n": 12}), T([0.025, 0.085, 0.0], [0.07, 0.018], 0, {"r": [0, 0, -12], "n": 12}), T([0.03, 0.125, 0.0], [0.065, 0.018], 1, {"r": [0, 0, -12], "n": 12})]))
	return cur

static func chest_items() -> Array:
	var cur: Array = []
	cur.append(item("chest_bib", "Tool bib", "accessory", "chest", CL, [B([0, -0.02, 0.002], [0.22, 0.24, 0.016], 0, {"tx": 1.0}), B([0.055, -0.07, 0.016], [0.07, 0.07, 0.02], 1), B([-0.055, -0.07, 0.016], [0.07, 0.07, 0.02], 1),
		B([0.075, 0.19, -0.02], [0.03, 0.28, 0.012], 2, {"r": [0, 0, 8]}), B([-0.075, 0.19, -0.02], [0.03, 0.28, 0.012], 2, {"r": [0, 0, -8]})]))
	cur.append(item("chest_rig", "Chest rig", "accessory", "chest", CL, [B([-0.07, -0.06, 0.016], [0.06, 0.09, 0.04], 0), B([0.0, -0.06, 0.016], [0.06, 0.09, 0.04], 0), B([0.07, -0.06, 0.016], [0.06, 0.09, 0.04], 0),
		B([0.08, 0.1, 0.0], [0.028, 0.4, 0.012], 1, {"r": [0, 0, 30]}), B([-0.08, 0.1, 0.0], [0.028, 0.4, 0.012], 1, {"r": [0, 0, -30]}), B([0, -0.15, 0.0], [0.26, 0.03, 0.02], 2, {"fine": true})]))
	cur.append(item("chest_badge", "Blank badge", "accessory", "chest", CL, [B([0.09, 0.08, 0.004], [0.075, 0.055, 0.01], 0), B([0.09, 0.115, 0.004], [0.02, 0.012, 0.012], 1)]))
	return cur

static func back_items() -> Array:
	var cur: Array = []
	cur.append(item("back_pack", "Backpack", "accessory", "back", CL, [B([0, -0.08, -0.09], [0.3, 0.38, 0.14], 0, {"tx": 0.92}), B([0, 0.06, -0.095], [0.3, 0.1, 0.15], 1, {"tx": 0.92}), B([0.16, -0.14, -0.08], [0.03, 0.14, 0.09], 1), B([-0.16, -0.14, -0.08], [0.03, 0.14, 0.09], 1),
		B([0.09, 0.05, 0.0], [0.04, 0.012, 0.18], 2, {"fine": true}), B([-0.09, 0.05, 0.0], [0.04, 0.012, 0.18], 2, {"fine": true})]))
	cur.append(item("back_toolbox", "Toolbox pack", "accessory", "back", CL, [B([0, -0.12, -0.1], [0.38, 0.26, 0.17], 0), B([0, 0.03, -0.1], [0.3, 0.035, 0.06], 1), T([0, 0.03, -0.1], [0.07, 0.01], 1, {"r": [0, 0, 90], "a0": 0.0, "a1": 0.5, "n": 10}),
		B([0.12, -0.04, -0.19], [0.04, 0.05, 0.015], 2), B([-0.12, -0.04, -0.19], [0.04, 0.05, 0.015], 2), B([0.1, 0.12, 0.0], [0.04, 0.012, 0.18], 2, {"fine": true})]))
	cur.append(item("back_tank", "Gas tanks", "accessory", "back", CL, [C([0.085, -0.06, -0.11], [0.13, 0.5, 0.13], 0, {"n": 10}), C([-0.085, -0.06, -0.11], [0.13, 0.5, 0.13], 0, {"n": 10}),
		S([0.085, 0.19, -0.11], [0.13, 0.08, 0.13], 1, {"n": 10, "a1": 0.5}), S([-0.085, 0.19, -0.11], [0.13, 0.08, 0.13], 1, {"n": 10, "a1": 0.5}), B([0, 0.2, -0.11], [0.1, 0.035, 0.035], 2), B([0, 0.08, -0.11], [0.2, 0.02, 0.03], 2, {"fine": true})]))
	cur.append(item("back_antenna", "Antenna", "accessory", "back", CL, [B([0.1, -0.03, -0.085], [0.12, 0.15, 0.08], 0), C([0.1, 0.22, -0.085], [0.014, 0.5, 0.014], 2, {"n": 5, "k": 29}), S([0.1, 0.47, -0.085], [0.04, 0.04, 0.04], 1, {"n": 6}), B([0.1, 0.02, -0.14], [0.05, 0.05, 0.02], 1)]))
	cur.append(item("back_tube", "Blueprint tube", "accessory", "back", CL, [C([0, 0.0, -0.1], [0.095, 0.62, 0.095], 0, {"r": [0, 0, 34], "n": 10}), C([-0.17, 0.24, -0.1], [0.1, 0.03, 0.1], 1, {"r": [0, 0, 34], "n": 10}), C([0.17, -0.24, -0.1], [0.1, 0.03, 0.1], 1, {"r": [0, 0, 34], "n": 10}),
		B([0, 0.0, -0.06], [0.26, 0.03, 0.01], 2, {"r": [0, 0, 0], "fine": true})]))
	cur.append(item("back_cape", "Plate cape", "accessory", "back", CL, [B([0, 0.16, -0.07], [0.42, 0.2, 0.02], 0, {"r": [6, 0, 0]}), B([0, 0.0, -0.085], [0.38, 0.2, 0.02], 0, {"r": [9, 0, 0]}), B([0, -0.16, -0.1], [0.33, 0.2, 0.02], 0, {"r": [12, 0, 0]}),
		B([0, -0.32, -0.118], [0.27, 0.2, 0.02], 0, {"r": [15, 0, 0]}), B([0, 0.265, -0.062], [0.44, 0.02, 0.026], 2)]))
	return cur

static func waist_items() -> Array:
	var cur: Array = []
	cur.append(item("waist_belt", "Tool belt", "accessory", "waist_front", CL, [C([0, -0.03, -0.1], [0.34, 0.05, 0.225], 1, {"cap": 0, "n": 14}), B([0.13, -0.09, 0.0], [0.06, 0.09, 0.05], 0), B([-0.13, -0.08, 0.0], [0.05, 0.07, 0.045], 0),
		B([0.0, -0.035, 0.006], [0.05, 0.04, 0.012], 2), B([-0.2, -0.1, -0.05], [0.02, 0.14, 0.02], 2, {"fine": true})], {"points": ["waist_front", "waist_back"]}))
	cur.append(item("waist_pouch", "Pouch", "accessory", "waist_front", CL, [B([0.12, -0.06, 0.0], [0.1, 0.11, 0.06], 0), B([0.12, -0.02, 0.032], [0.1, 0.05, 0.012], 1), C([0, -0.03, -0.1], [0.335, 0.028, 0.222], 2, {"cap": 0, "n": 14})], {"points": ["waist_front", "waist_back"]}))
	cur.append(item("waist_tape", "Tape measure", "accessory", "waist_front", CL, [C([0.13, -0.05, 0.01], [0.075, 0.05, 0.075], 0, {"r": [90, 0, 0], "n": 10}), B([0.13, -0.01, 0.0], [0.03, 0.025, 0.03], 2), C([0, -0.03, -0.1], [0.335, 0.028, 0.222], 1, {"cap": 0, "n": 14}), B([0.13, -0.05, 0.05], [0.03, 0.012, 0.016], 1, {"fine": true})], {"points": ["waist_front", "waist_back"]}))
	var links: Array = [C([0, -0.03, -0.1], [0.335, 0.028, 0.222], 1, {"cap": 0, "n": 14}), T([-0.1, -0.1, 0.04], [0.032, 0.005], 0, {"r": [90, 0, 0], "n": 8})]
	for i in 4: links.append(T([-0.1 + i * 0.0, -0.045 - i * 0.032, 0.02 + i * 0.006], [0.014, 0.0035], 2, {"r": [90 * (i % 2), 90 * ((i + 1) % 2), 0], "n": 6}))
	cur.append(item("waist_chain", "Carabiner chain", "accessory", "waist_front", CL, links, {"points": ["waist_front", "waist_back"]}))
	return cur

static func all() -> Array:
	var out: Array = []
	for f: Array in [hair(), faces(), tops(), bottoms(), shoes(), gloves(), outerwear(), head_items(), face_items(), neck_items(), shoulder_items(), chest_items(), back_items(), waist_items()]:
		out.append_array(f)
	return out

## Ready outfits: part ids with their three region colours (palette indices), role colours and accessories.
static func _p(id: String, c: Array = [], pat: int = -1) -> Dictionary:
	var d := {"id": id}
	if not c.is_empty(): d["c"] = c
	if pat >= 0: d["pat"] = pat
	return d

static func outfits() -> Array:
	return [
		{"name": "Site foreman", "body": 0, "colors": [5, 13, 49, 24, 26, 56], "parts": {"face": "face_stern", "hair": "hair_crop", "top": _p("top_work_shirt", [51, 24, 49]),
			"bottom": _p("bot_work", [61, 28, 31]), "shoes": _p("shoe_work", [31, 37, 29]), "gloves": _p("glove_work", [63, 31, 28]), "outerwear": _p("out_hivis", [63, 26, 29])},
			"acc": [_p("head_hardhat", [62, 26, 29]), _p("waist_belt", [31, 37, 27]), _p("face_goggles", [27, 51, 26])]},
		{"name": "Weekend", "body": 1, "colors": [2, 19, 49, 24, 26, 57], "parts": {"face": "face_grin", "hair": "hair_ponytail", "top": _p("top_hoodie", [56, 24, 26]),
			"bottom": _p("bot_jeans", [49, 31, 26]), "shoes": _p("shoe_trainers", [24, 63, 26])}, "acc": [_p("back_pack", [52, 24, 29]), _p("neck_headphones", [29, 63, 26])]},
		{"name": "Lab", "body": 1, "colors": [6, 21, 49, 24, 26, 58], "parts": {"face": "face_wry", "hair": "hair_swept", "top": _p("top_jumper", [53, 24, 26]),
			"bottom": _p("bot_cargo", [26, 28, 31]), "shoes": _p("shoe_boots", [28, 37, 29]), "outerwear": _p("out_labcoat", [24, 52, 26])},
			"acc": [_p("face_glasses", [29]), _p("neck_lanyard", [63, 24]), _p("chest_badge", [24, 52])]},
		{"name": "Wasteland", "body": 0, "colors": [8, 12, 49, 24, 26, 59], "parts": {"face": "face_scarred", "hair": "hair_buzz", "top": _p("top_vest", [61, 31, 37]),
			"bottom": _p("bot_cargo", [47, 37, 31]), "shoes": _p("shoe_boots", [37, 31, 29]), "gloves": _p("glove_fingerless", [31, 37, 29])},
			"acc": [_p("face_bandana", [33]), _p("back_tank", [41, 26, 29]), _p("sh_plate", [27, 63, 29]), _p("waist_chain", [26, 28, 27])]},
		{"name": "Rainy day", "body": 0, "colors": [1, 15, 49, 24, 26, 56], "parts": {"face": "face_tired", "hair": "hair_side", "top": _p("top_jumper", [56, 24, 26]),
			"bottom": _p("bot_jeans", [49, 31, 26]), "shoes": _p("shoe_wellies", [41, 29, 31]), "outerwear": _p("out_rain", [62, 26, 29])},
			"acc": [_p("head_bucket", [62, 26, 29]), _p("neck_scarf", [32, 24])]},
		{"name": "Courier", "body": 1, "colors": [9, 12, 49, 24, 26, 60], "parts": {"face": "face_neutral", "hair": "hair_braids", "top": _p("top_jersey", [63, 24, 29]),
			"bottom": _p("bot_track", [29, 63, 24]), "shoes": _p("shoe_trainers", [63, 24, 29]), "outerwear": _p("out_bomber", [44, 29, 24])},
			"acc": [_p("head_cap", [29, 63, 24]), _p("back_tube", [60, 31, 29]), _p("waist_pouch", [31, 37, 27])]},
		{"name": "Workshop", "body": 0, "colors": [4, 12, 49, 24, 26, 57], "parts": {"face": "face_wry", "hair": "hair_afro", "top": _p("top_boiler", [55, 26, 29]),
			"bottom": _p("bot_work", [55, 31, 28]), "shoes": _p("shoe_work", [31, 37, 29]), "gloves": _p("glove_rubber", [62, 26, 29])},
			"acc": [_p("head_welding", [27, 29, 26]), _p("chest_bib", [61, 31, 37]), _p("waist_tape", [62, 26, 29]), _p("sh_radio", [26, 62, 27])]},
		{"name": "Field trip", "body": 1, "colors": [0, 18, 49, 24, 26, 62], "parts": {"face": "face_grin", "hair": "hair_curls", "top": _p("top_flannel", [32, 24, 33]),
			"bottom": _p("bot_shorts", [60, 61, 31]), "shoes": _p("shoe_sandals", [37, 31, 29])},
			"acc": [_p("head_widebrim", [61, 31, 37]), _p("back_antenna", [26, 63, 27]), _p("chest_rig", [44, 31, 29]), _p("sh_rope", [60, 24, 31])]}]
