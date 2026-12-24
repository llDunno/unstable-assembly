class_name X2Util
extends RefCounted
## Helpers shared by the wardrobe tests: sample items and outfits, check counting.
static var fails := 0
static var checks := 0

static func check(name: String, ok: bool, detail := "") -> void:
	checks += 1
	if ok: print("[x2] ok   ", name)
	else:
		fails += 1
		print("[x2] FAIL ", name, "  ", detail)

## A small player-made item in the Forge recipe format: a flat cap with a visor.
static func sample_item(name := "Test cap", point := "head_top", scale := 1.0) -> Dictionary:
	var feats := [
		{"id": 1, "type": "sphere", "name": "Crown", "p": {"pos": [0, 0, 0], "size": [0.4 * scale, 0.3 * scale, 0.4 * scale], "c": 1}, "sup": false},
		{"id": 2, "type": "box", "name": "Peak", "p": {"pos": [0, -0.06 * scale, 0.22 * scale], "size": [0.3 * scale, 0.02, 0.2 * scale], "c": 2}, "sup": false}]
	return {"v": 1, "name": name, "point": point, "recipe": {"v": 1, "vars": {}, "mat": 2, "nid": 3, "features": feats},
		"roles": ["main", "trim"], "wobble": 0.0, "based_on": ""}

static func item_key(item: Dictionary) -> PackedByteArray:
	return WardrobeItem.id_of(WardrobeItem.sanitize(item))

static func acc(id: int, point: String) -> Outfit.Acc:
	var a := Outfit.Acc.new(); a.id = id; a.point = Wardrobe.point_index(point)
	return a

static func custom_acc(key: PackedByteArray, point: String) -> Outfit.Acc:
	var a := Outfit.Acc.new(); a.key = key; a.point = Wardrobe.point_index(point)
	return a

static func finish(tree: SceneTree, tag: String) -> void:
	print("[x2] %s: %d checks, %d failed" % [tag, checks, fails])
	tree.quit(0 if fails == 0 else 1)
