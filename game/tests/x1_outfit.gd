extends Node
## x1 test: hostile and sloppy outfits are cleaned piece by piece and the result always builds.
## Run: ./gd run -- --no-ui --no-save --test=res://tests/x1_outfit.gd
var fails := 0

func _ready() -> void:
	var junk: Array = [null, 5, "x", [], {}, {"body": "a", "parts": 7, "acc": {"a": 1}},
		{"body": 99, "sliders": {"height": 9.0, "head": NAN, "width": "wide"}, "colors": [99, -3, 1, 2, 3, 4], "style": 77},
		{"parts": {"top": {"id": "hair_crop"}, "bottom": {"id": 12}, "shoes": {"id": "nope"}, "hair": {"id": "hair_afro", "c": [999, -9, "x", 4, 5], "pat": 99, "c2": -5}}},
		{"acc": ["head_hardhat", {"id": "head_hardhat", "point": "chest"}, {"id": "head_hardhat", "point": "head_top", "off": [9, NAN, "a"], "rot": [1000], "scl": 50}]}]
	var many: Array = []
	for i in 14: many.append({"id": "head_cap", "point": "head_top"})
	junk.append({"acc": many})
	var heavy := {"acc": []}
	for i in 12: heavy["acc"].append({"id": ["back_pack", "back_toolbox", "back_tank", "back_cape"][i % 4], "point": "back"})
	junk.append(heavy)
	for j in junk.size():
		var r := OutfitClean.clean(junk[j])
		var o: Dictionary = r["outfit"]
		if (o["acc"] as Array).size() > WardrobeCatalog.MAX_ACCESSORIES: _fail("case %d keeps %d accessories" % [j, o["acc"].size()])
		var per := {}
		for a: Dictionary in o["acc"]: per[a["point"]] = per.get(a["point"], 0) + 1
		for k in per: if per[k] > WardrobeCatalog.MAX_PER_POINT: _fail("case %d has %d at %s" % [j, per[k], k])
		var node := CharBuilder.build(o, 0, false)
		if node == null or not node.has_meta("tris"): _fail("case %d did not build" % j)
		else: node.free()
		print("[outfit] case %d: %d rejects, %d accessories, %s" % [j, (r["rejects"] as Array).size(), r["acc"], (r["rejects"] as Array).slice(0, 2)])
	var a := OutfitClean.clean({"acc": [{"id": "head_hardhat", "point": "head_top", "off": [9, 0, 0], "rot": [1000, 0, 0], "scl": 50}]})
	var p: Dictionary = (a["outfit"]["acc"] as Array)[0]
	if absf(p["off"][0] - 0.1) > 1e-6 or p["scl"] != 1.2 or p["rot"][0] != 180.0: _fail("placement not clamped: " + str(p))
	for pv: Variant in [null, 5, [1], {}, true, 1.5e30, "nowhere"]:   # a point that is not a known string never aborts the cleaner
		var rp := OutfitClean.clean({"acc": [{"id": "head_hardhat", "point": pv}]})
		if not rp.has("outfit") or not (rp["outfit"] as Dictionary).has("acc"): _fail("point %s lost the outfit" % str(pv))
		elif (rp["outfit"]["acc"] as Array).size() > 1: _fail("point %s kept too many" % str(pv))
	for k in 40:   # many slider values never grow the geometry cache past its limit, equal snapped looks share entries
		var ro := OutfitClean.clean({"sliders": {"shoulders": 0.9 + k * 0.005, "legs": 1.1 - k * 0.005}, "parts": {"top": "top_tee"}})
		CharBuilder.build(ro["outfit"], 0, false).free()
	if CharBuilder.cache_size() > CharBuilder.CACHE_MAX: _fail("geometry cache holds %d entries" % CharBuilder.cache_size())
	if CharBuilder.snap_slider(1.0042) != CharBuilder.snap_slider(1.0049): _fail("sliders do not snap")
	for o: Dictionary in WardrobeCatalog.outfits():   # the ready outfits pass untouched
		var r := OutfitClean.clean(CharBuilder.normalize(o))
		if not (r["rejects"] as Array).is_empty(): _fail("ready outfit %s rejected: %s" % [o["name"], r["rejects"]])
	print("[test] ", "PASS" if fails == 0 else "FAIL %d" % fails)
	get_tree().quit(0 if fails == 0 else 1)

func _fail(msg: String) -> void:
	fails += 1
	print("[test] FAIL ", msg)
