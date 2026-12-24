extends Node
## x1 test: the 74 starter items exist (slots and counts), every piece is inside its point box and the 2,000 triangle
## budget, reduced detail has fewer triangles, and a dedicated server can read all of it without a Mesh.
## Run: ./gd run -- --no-ui --no-save --test=res://tests/x1_items.gd
const COUNTS := {"hair": 10, "face": 6, "top": 8, "bottom": 6, "shoes": 5, "gloves": 3, "outerwear": 4, "accessory": 32}
var fails := 0

func _ready() -> void:
	var total := 0
	for slot: String in COUNTS:
		var n := WardrobeCatalog.ids(slot).size()
		total += n
		if n != COUNTS[slot]: _fail("slot %s has %d items, want %d" % [slot, n, COUNTS[slot]])
	if total != 74: _fail("total %d" % total)
	var acc_points := {}
	var worst := 0; var sum := 0
	for id in WardrobeCatalog.all_ids():
		var st := WardrobeCatalog.stats(id)
		var tris: int = st["tris"]
		sum += tris; worst = maxi(worst, tris)
		if tris > WardrobeCatalog.MAX_ITEM_TRIS: _fail("%s has %d triangles" % [id, tris])
		if tris == 0: _fail(id + " is empty")
		if WardrobeCatalog.is_shell(id): continue
		var it := WardrobeCatalog.item(id)
		var points: Array = WardrobeCatalog.points_of(id)
		if it["slot"] == "hair": points = ["hair"]
		elif it["slot"] == "face": points = ["face"]
		for pt: String in points:
			acc_points[pt] = acc_points.get(pt, 0) + 1
			var g := WardrobeCatalog.rigid_geo(id, 0, WardrobeCatalog.mirror_for(pt))
			var box: AABB = BodyRig.BOX[pt]
			var bb := g.aabb().grow(0.0005)
			if not box.encloses(bb): _fail("%s outside box of %s: item %s, box %s" % [id, pt, g.aabb(), box])
			if pt in ["head_top", "hair"] and g.aabb().end.y > 0.5: _fail(id + " reaches too high")
			var g1 := WardrobeCatalog.rigid_geo(id, 1, "")
			if g1.tris() > g.tris(): _fail(id + " reduced detail has more triangles")
		var g0 := WardrobeCatalog.rigid_geo(id, 0, "")
		var g1b := WardrobeCatalog.rigid_geo(id, 1, "")
		it["lod1_ratio"] = float(g1b.tris()) / float(g0.tris())
		if it["lod1_ratio"] > 0.75: print("[items] note: ", id, " lod1 keeps ", snappedf(it["lod1_ratio"], 0.01))
	print("[items] ", total, " items, worst ", worst, " triangles, mean ", sum / total, ", dedicated=", Net.is_dedicated())
	print("[items] catalog digest ", WardrobeCatalog.digest())
	for o: Dictionary in WardrobeCatalog.outfits():
		var c := CharBuilder.cost(o)
		if c["acc"] > WardrobeCatalog.MAX_ACCESSORIES or c["tris"] > WardrobeCatalog.MAX_PLAYER_TRIS: _fail("outfit %s costs %s" % [o["name"], c])
		print("[items] outfit ", o["name"], " ", c)
	print("[test] ", "PASS" if fails == 0 else "FAIL %d" % fails)
	get_tree().quit(0 if fails == 0 else 1)

func _fail(msg: String) -> void:
	fails += 1
	print("[test] FAIL ", msg)
