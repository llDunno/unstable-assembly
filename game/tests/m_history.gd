extends SceneTree
## M2: history. Edit step 2 of 10; later steps follow, are flagged, or stay valid. `./gd run -s res://tests/m_history.gd`
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[m] ", "ok   " if ok else "FAIL ", what)

func _init() -> void:
	var r := ForgeRecipe.new_recipe()
	ForgeRecipe.apply(r, {"o": "var", "k": "w", "v": "0.8"})
	var base := ForgeRecipe.add_feature(r, "box", {"size": ["w", 0.3, "w"]})                              # 1
	var tower := ForgeRecipe.add_feature(r, "box", {"size": [0.3, 0.5, 0.3], "pos": [0.0, 0.4, 0.0]})  # 2: the step we edit
	ForgeRecipe.add_feature(r, "push_pull", {"face": {"n": [0, 1, 0], "c": [0.0, 0.65, 0.0], "p": true, "ar": 0.09}, "d": 0.1})   # 3: pulls out the top of the tower
	ForgeRecipe.add_feature(r, "cylinder", {"size": [0.1, 1.2, 0.1], "pos": [0.0, 0.5, 0.0], "op": "cut"})            # 4: bores through everything
	ForgeRecipe.add_feature(r, "hole", {"pos": [0.3, 0.15, 0.0], "dir": [0, 1, 0], "d": 0.05, "depth": 0.2})         # 5
	for i in 3: ForgeRecipe.add_feature(r, "sphere", {"size": [0.08, 0.08, 0.08], "pos": [0.25 + 0.05 * i, 0.15, 0.25]})     # 6-8
	ForgeRecipe.add_feature(r, "paint", {"face": {"n": [0, 1, 0], "c": [0.0, 0.75, 0.0], "p": true}, "c": 3})          # 9
	ForgeRecipe.add_feature(r, "round", {"r": 0.01})                                                                   # 10
	var cache := {}
	var a := ForgeEval.build(r, {"cache": cache})
	check(r.features.size() == 10 and a.errors.is_empty() and a.ok(), "ten steps build: %s" % a.summary())
	var v0 := a.solid.volume(); var h0 := a.solid.bounds().size.y
	# edit step 2: make the tower taller. Step 3 (pull the top face) must still find the top face and move with it.
	ForgeRecipe.apply(r, {"o": "set", "id": tower, "p": {"size": [0.3, 0.9, 0.3], "pos": [0.0, 0.6, 0.0]}})
	var b := ForgeEval.build(r, {"cache": cache})
	check(b.errors.is_empty() and b.solid.bounds().size.y > h0 + 0.3, "taller tower: later steps follow (height %.2f -> %.2f, %s)" % [h0, b.solid.bounds().size.y, str(b.errors)])
	check(b.cached == 1 and b.computed == 9, "only steps 2..10 were recomputed (%d cached, %d computed)" % [b.cached, b.computed])
	# a face that moves with its object is still found (the tower slides sideways)
	ForgeRecipe.apply(r, {"o": "set", "id": tower, "p": {"pos": [0.3, 0.6, 0.0]}})
	var slid := ForgeEval.build(r, {"cache": cache})
	check(slid.ok() and not slid.errors.has(r.features[2].id), "a face that slid with its object is still found")
	# hide step 2 so that step 3 cannot find its face any more
	ForgeRecipe.apply(r, {"o": "sup", "id": tower, "v": true})
	var c := ForgeEval.build(r, {"cache": cache})
	check(c.ok() and c.errors.size() >= 1, "a step whose face is gone is flagged and the model survives (%s)" % str(c.errors.values()))
	check(c.errors.size() < 6, "flags stay local: %d of 10 steps flagged" % c.errors.size())
	# restore and reorder: moving the bore before the tower changes the result but stays valid
	ForgeRecipe.apply(r, {"o": "sup", "id": tower, "v": false}); ForgeRecipe.apply(r, {"o": "set", "id": tower, "p": {"pos": [0.0, 0.6, 0.0]}})
	var d := ForgeEval.build(r, {"cache": cache})
	check(d.errors.is_empty(), "restoring the value clears every flag")
	ForgeRecipe.apply(r, {"o": "move", "id": r.features[3].id, "at": 1})
	var e := ForgeEval.build(r, {"cache": cache})
	check(e.ok(), "reordering a cut ahead of its target stays valid (%d flagged)" % e.errors.size())
	# delete a step that later steps use
	ForgeRecipe.apply(r, {"o": "del", "id": base})
	var f := ForgeEval.build(r, {"cache": cache})
	check(f.ok() or not f.errors.is_empty(), "deleting the base does not crash the evaluator (%s)" % f.summary())
	# suppress step 4
	var r2 := ForgeRecipe.new_recipe()
	var bx := ForgeRecipe.add_feature(r2, "box", {"size": [1.0, 1.0, 1.0]})
	var cut := ForgeRecipe.add_feature(r2, "cylinder", {"size": [0.3, 2.0, 0.3], "op": "cut"})
	var full := ForgeEval.build(r2).solid.volume()
	ForgeRecipe.apply(r2, {"o": "sup", "id": cut, "v": true})
	check(absf(ForgeEval.build(r2).solid.volume() - 1.0) < 1e-4 and full < 1.0, "suppressing a cut restores the volume")
	# timeline scrubber
	var up := ForgeEval.build(r2, {"upto": 0})
	check(up.ok() and absf(up.solid.volume() - 1.0) < 1e-4, "scrubbing the timeline to step 1 shows only the box")
	check(bx > 0 and v0 > 0.0, "ok")
	print("[m] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(0 if fails == 0 else 1)
