extends RefCounted
## Looks for the bandwidth and frame time tests: number n is always the same look, a different build, clothes, colours, sliders and
## accessories each; every fourth one also wears an item it made itself.
const C := preload("res://tests/x2_util.gd")

static func look(n: int) -> Outfit:
	var rng := RandomNumberGenerator.new(); rng.seed = 1000 + n
	var o := Outfit.random(rng)
	o.set_body([5, 6, 0, 1, 2, 3, 4][n % 7])
	o.colours = [rng.randi_range(0, 11), rng.randi_range(12, 23), rng.randi_range(24, 63), rng.randi_range(24, 63), rng.randi_range(24, 63), 56]
	for i in 5: o.sliders[i] = rng.randi_range(2, 13)
	if o.body >= Wardrobe.CLASSIC:
		for slot in ["face", "hair", "top", "bottom", "shoes", "gloves", "outerwear"]:
			var ids := WardrobeSource.part_ids(slot)
			o.parts[Wardrobe.SLOTS.find(slot)].id = ids[rng.randi() % ids.size()] if (slot in ["face", "hair", "top", "bottom", "shoes"] or rng.randf() < 0.5) else 0
	var pool := WardrobeSource.accessory_ids()
	var used := {}
	o.acc.clear()
	for k in 40:
		if o.acc.size() >= 6 + n % 5: break
		var id: int = pool[rng.randi() % pool.size()]
		var it := WardrobeSource.item(id)
		var pt := Wardrobe.point_index(str(it.point))
		if int(used.get(pt, 0)) >= 2: continue
		used[pt] = int(used.get(pt, 0)) + 1
		var a := Outfit.Acc.new(); a.id = id; a.point = pt
		o.acc.append(a)
	if n % 4 == 0:
		var made := C.sample_item("Bot cap %d" % n, "head_top")
		made.recipe.features[0].p.size = [0.4 + n * 0.005, 0.3, 0.4]
		var key := Wardrobe.keep(made)
		if key.size() == 32 and o.acc_at(Wardrobe.point_index("head_top")).size() < 3:
			var a := Outfit.Acc.new(); a.key = key; a.point = Wardrobe.point_index("head_top"); o.acc.append(a)
	return o
