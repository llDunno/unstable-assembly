extends RefCounted
## Test items shared by the X3 tests, in the Forge's recipe format (features with p: pos, size, rot and c, the colour region 1 to 3).
static func prim(id: int, type: String, pos: Array, size: Array, region := 1, rot: Array = [0, 0, 0]) -> Dictionary:
	return {"id": id, "type": type, "p": {"pos": pos, "size": size, "rot": rot, "c": 1 + (region - 1) % 3}}

static func item(item_name: String, point: String, feats: Array) -> Dictionary:
	return {"v": 1, "name": item_name, "point": point, "recipe": {"v": 1, "vars": {}, "mat": 2, "nid": feats.size() + 1, "features": feats},
		"roles": ["main", "trim"], "wobble": 0, "based_on": ""}

static func hat1() -> Dictionary:
	return item("Ada Hat", "head_top", [prim(1, "cylinder", [0, 0.05, 0], [0.4, 0.2, 0.4], 1), prim(2, "box", [0, -0.05, 0.1], [0.3, 0.02, 0.3], 2)])

static func loud(size := 0.6) -> Dictionary:
	return item("Loud Hat", "head_top", [prim(1, "box", [0, 0, 0], [size, 0.5, size], 1)])

static func evil() -> Dictionary:
	return item("Evil Hat", "head_top", [prim(1, "cone", [0, 0.1, 0], [0.5, 0.4, 0.5], 1)])

static func heavy() -> Dictionary:
	return item("Heavy Ball", "head_top", [prim(1, "sphere", [0, 0, 0], [0.4, 0.4, 0.4], 1)])

static func plain(n: int) -> Dictionary:
	return item("Plain %d" % n, "back", [prim(1, "box", [0, 0, 0], [0.2 + n * 0.01, 0.3, 0.1], 1)])

static func res(d: Dictionary) -> Dictionary: return ItemCodec.from_variant(d)
