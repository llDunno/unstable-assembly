extends Node
## J1: the item format with Forge recipes: ids of old items, remix and credit, the sanitiser's fixed point, hostile and random recipes.
##   ./gd run -- --no-ui --no-save --test=res://tests/j1_items.gd
const X3U := preload("res://tests/x3_util.gd")
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[j1] ", "ok   " if ok else "FAIL ", what)

func _ready() -> void:
	_old_items()
	_remix()
	_fixed_point()
	_hostile()
	_random()
	print("[j1] j1_items: %d failed" % fails)
	print("[test] PASS j1_items" if fails == 0 else "[test] FAIL j1_items")
	get_tree().quit(1 if fails > 0 else 0)

func _old_items() -> void:
	## j1_old_ids.json: the ids these items had on main before the Forge baker (computed there with tools/j1_ids.gd): old items keep their ids.
	var known: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/j1_old_ids.json"))
	var items := {"hat1": X3U.hat1(), "loud": X3U.loud(), "evil": X3U.evil(), "heavy": X3U.heavy(), "plain": X3U.plain(3)}
	for name: String in known:
		var item: Dictionary = items[name]
		var r := ItemCodec.from_variant(item)
		check(r.ok and r.id == known[name].id, "old item %s keeps its id %s (%s)" % [name, str(known[name].id).left(12), r.get("reason", "")])
		check(r.ok and r.tris == int(known[name].tris) and not ForgeWear.is_forge(r.item.recipe) and Wardrobe.validate(r.item).ok, "and stays valid with the same %d triangles, baked by the built-in baker" % int(known[name].tris))

func _remix() -> void:
	var hat := J1Util.hat_item()
	var id := ItemCodec.id_of(hat)
	var plain := ItemCodec.from_variant(hat)
	check(plain.ok, "the hat is a valid item")
	var no := hat.duplicate(true); no["noremix"] = true
	var s := WardrobeItem.sanitize(no)
	check(s.get("noremix", false) == true and ItemCodec.id_of(s) != id, "noremix is part of the item and of its id")
	check(ItemCodec.from_variant(s).ok and ItemCodec.decode(ItemCodec.encode(s)).item.get("noremix", false) == true, "it survives file and codec")
	var off := hat.duplicate(true); off["noremix"] = false
	check(not WardrobeItem.sanitize(off).has("noremix") and ItemCodec.id_of(WardrobeItem.sanitize(off)) == id, "noremix false is the same item as none")
	var remix := hat.duplicate(true); remix["based_on"] = id; remix["credit"] = "Ada Works"; remix["name"] = "Taller Hat"
	var r := WardrobeItem.sanitize(remix)
	check(r.get("credit", "") == "Ada Works" and r.based_on == id, "a remix carries the original's id and its maker's name")
	check(ItemCodec.from_variant(r).ok, "and passes the exact-form check")
	var no_base := hat.duplicate(true); no_base["credit"] = "Ada Works"
	check(not WardrobeItem.sanitize(no_base).has("credit"), "a credit without an original is dropped")
	var bad := r.duplicate(true); bad["credit"] = "Ada<script>"
	check(not ItemCodec.from_variant(bad).ok, "a credit with odd characters is refused")
	var bad2 := r.duplicate(true); bad2["noremix"] = "yes"
	check(not ItemCodec.from_variant(bad2).ok, "noremix must be true or false")
	check(ForgeEdit.may_remix(hat) and not ForgeEdit.may_remix(s) and ForgeEdit.may_remix(s, "made"), "a remix is allowed unless its maker said no (the maker may always edit)")
	var o := ForgeEdit.wear_opts(hat, "kept")
	check(o.based_on == id and o.credit == "Unsigned" and not o.own, "remixing an unsigned item credits it as unsigned")
	check(ForgeEdit.wear_opts(hat, "made").own and not ForgeEdit.wear_opts(hat, "made").has("credit"), "editing your own item again is a new version, not a remix")

func _fixed_point() -> void:
	var item := J1Util.hat_item()
	check(ItemCodec.canonical(WardrobeItem.sanitize(item)) == ItemCodec.canonical(item), "the sanitiser is a fixed point on the hat")
	# numbers are rounded the way the canonical form rounds them, so what is hashed is what is baked
	var rec := J1Util.hat_recipe()
	rec.features[2].p["r"] = 0.0123456789
	var it := J1Util.item_of(rec)
	check(absf(float(it.recipe.features[2].p.r) - 0.0123) < 1e-9, "numbers are rounded to 4 decimals before they are hashed (%s)" % str(it.recipe.features[2].p.r))
	var json := JSON.new()
	json.parse(ItemCodec.canonical(it))
	check(ItemCodec.canonical(WardrobeItem.sanitize(json.data)) == ItemCodec.canonical(it), "a decoded copy is the same item")

func _hostile() -> void:
	var good := J1Util.hat_item()
	var cases := {}
	var deep := good.duplicate(true)
	deep.recipe.features[0].p["pos"] = [[[[[[[[[1]]]]]]]]]
	cases["a position nested nine deep"] = deep
	var expr := good.duplicate(true)
	expr.recipe.features[2].p["r"] = "(".repeat(60) + "1" + ")".repeat(60)
	cases["60 nested brackets"] = expr
	var longx := good.duplicate(true)
	longx.recipe.features[2].p["r"] = "1+".repeat(100) + "1"
	cases["an expression of 200 characters"] = longx
	var nan := good.duplicate(true)
	nan.recipe["vars"] = {"a": "nan", "b": "inf"}
	cases["nan and inf variables"] = nan
	var cyc := good.duplicate(true)
	cyc.recipe["vars"] = {"a": "b + 1", "b": "a + 1"}
	cases["variables that call each other"] = cyc
	var dup := good.duplicate(true)
	(dup.recipe.features as Array).append((dup.recipe.features[0] as Dictionary).duplicate(true))
	cases["a repeated feature id"] = dup
	var badref := good.duplicate(true)
	badref.recipe.features[1].p["sketch"] = 4000000
	cases["a sketch that does not exist"] = badref
	var big := good.duplicate(true)
	big.recipe.features[0].p["pts"] = []
	for i in 500: (big.recipe.features[0].p.pts as Array).append([i * 0.001, 0.0])
	cases["500 sketch points"] = big
	var t0 := Time.get_ticks_msec()
	var worst := 0
	for k: String in cases:
		var t1 := Time.get_ticks_msec()
		var s := WardrobeItem.sanitize(cases[k])
		var verdict := "refused"
		if not s.is_empty():
			var r := ItemCodec.from_variant(s)
			verdict = "accepted" if r.ok else "refused later (%s)" % str(r.reason).left(40)
		worst = maxi(worst, Time.get_ticks_msec() - t1)
		print("[j1]   %s: %s, %d ms" % [k, verdict, Time.get_ticks_msec() - t1])
	check(worst < 3000 and Time.get_ticks_msec() - t0 < 15000, "hostile recipes are dealt with within the budgets (slowest %d ms)" % worst)
	check(WardrobeItem.sanitize(deep).is_empty(), "nesting deeper than a Forge recipe needs is refused")

func _random() -> void:
	var rnd := RandomNumberGenerator.new(); rnd.seed = 2024
	var types := ForgeSchema.SPECS.keys()
	var ok_n := 0
	var refused := 0
	var slow := 0
	var broken := 0
	for i in 40:
		var r := ForgeRecipe.new_recipe()
		for k in rnd.randi_range(1, 5):
			var t: String = types[rnd.randi() % types.size()]
			var f := ForgeSchema.default_feature(t)
			for key: String in (ForgeSchema.SPECS[t] as Dictionary).keys():
				var spec: Array = ForgeSchema.SPECS[t][key]
				match spec[0]:
					"v3": f.p[key] = [rnd.randf_range(-0.2, 0.2), rnd.randf_range(-0.2, 0.2), rnd.randf_range(-0.2, 0.2)]
					"n": if spec.size() > 3: f.p[key] = rnd.randf_range(float(spec[2]), minf(float(spec[3]), 0.3))
			if t == "box" or t == "cylinder" or t == "sphere" or t == "cone" or t == "torus" or t == "wedge": f.p["size"] = [rnd.randf_range(0.05, 0.4), rnd.randf_range(0.05, 0.4), rnd.randf_range(0.05, 0.4)]
			r.features.append(f)
			f.id = r.features.size()
		r.nid = r.features.size() + 1
		var item := J1Util.item_of(r, "Random %d" % i, "back")
		if item.is_empty(): refused += 1; continue
		var again := WardrobeItem.sanitize(item)
		if ItemCodec.canonical(again) != ItemCodec.canonical(item): broken += 1
		var t0 := Time.get_ticks_msec()
		var v := Wardrobe.validate(item)
		if Time.get_ticks_msec() - t0 > 4000: slow += 1
		if v.ok:
			ok_n += 1
			if v.tris > 2000: broken += 1
	check(broken == 0, "40 random Forge recipes: the sanitiser is a fixed point and nothing exceeds 2,000 triangles (%d built, %d refused as items)" % [ok_n, refused])
	check(slow == 0, "and none took longer than the budgets allow")
