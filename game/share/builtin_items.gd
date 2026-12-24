class_name BuiltinItems
extends RefCounted
## The starter shelf: a small set of free sample items made for this project, written as recipes in the Forge's format
## (box, cylinder, cone and sphere features), so each one can be worn, copied, remixed and shared like any item a player
## makes. Players' own made items go through exactly the same checks. (The wardrobe's built-in clothes and accessories are
## meshes made by script, not recipes; they live in WardrobeCatalog and the wardrobe's Accessories tab.)
static var _list: Array[Dictionary] = []
static var _by_id := {}
static var _res := {}

## A feature in the Forge's recipe format. `region` is 1 to 3 and names the item's role at that position.
static func _p(id: int, type: String, pos: Array, size: Array, region: int, rot: Array = [0, 0, 0]) -> Dictionary:
	return {"id": id, "type": type, "p": {"pos": pos, "size": size, "rot": rot, "c": region}}

static func _item(item_name: String, point: String, feats: Array, roles: Array, wobble := 0.0) -> Dictionary:
	return {"v": 1, "name": item_name, "point": point, "recipe": {"v": 1, "vars": {}, "mat": 2, "nid": feats.size() + 1, "features": feats},
		"roles": roles, "wobble": wobble, "based_on": ""}

static func _make() -> Array[Dictionary]:
	var s: Array[Dictionary] = []
	s.append(_item("Hard Hat", "head_top", [_p(1, "sphere", [0, 0.09, 0], [0.37, 0.28, 0.37], 1), _p(2, "cylinder", [0, 0.0, 0], [0.48, 0.03, 0.48], 1), _p(3, "box", [0, 0.2, 0], [0.04, 0.04, 0.3], 2)], ["main", "trim"]))
	s.append(_item("Beanie", "head_top", [_p(1, "sphere", [0, 0.08, 0], [0.38, 0.3, 0.38], 1), _p(2, "cylinder", [0, 0.0, 0], [0.4, 0.05, 0.4], 2), _p(3, "sphere", [0, 0.24, 0], [0.07, 0.07, 0.07], 2)], ["main", "trim"]))
	s.append(_item("Wide Brim", "head_top", [_p(1, "cylinder", [0, 0.1, 0], [0.3, 0.2, 0.3], 1), _p(2, "cylinder", [0, 0.0, 0], [0.66, 0.02, 0.66], 1), _p(3, "cylinder", [0, 0.03, 0], [0.32, 0.04, 0.32], 2)], ["main", "trim"]))
	s.append(_item("Traffic Cone Hat", "head_top", [_p(1, "cone", [0, 0.12, 0], [0.3, 0.34, 0.3], 1), _p(2, "box", [0, -0.04, 0], [0.34, 0.03, 0.34], 1), _p(3, "cylinder", [0, 0.08, 0], [0.2, 0.05, 0.2], 2)], ["main", "trim"]))
	s.append(_item("Headlamp", "head_top", [_p(1, "cylinder", [0, 0.02, 0], [0.5, 0.05, 0.5], 1), _p(2, "cylinder", [0, 0.02, 0.24], [0.1, 0.06, 0.1], 2, [90, 0, 0]), _p(3, "box", [0, 0.02, 0.22], [0.12, 0.1, 0.04], 1)], ["main", "trim"]))
	s.append(_item("Safety Goggles", "face", [_p(1, "cylinder", [0.08, 0, 0.06], [0.12, 0.05, 0.12], 2, [90, 0, 0]), _p(2, "cylinder", [-0.08, 0, 0.06], [0.12, 0.05, 0.12], 2, [90, 0, 0]), _p(3, "box", [0, 0, 0.0], [0.38, 0.03, 0.14], 1)], ["main", "trim"]))
	s.append(_item("Scarf", "neck", [_p(1, "cylinder", [0, 0, 0], [0.46, 0.05, 0.42], 1), _p(2, "box", [0.1, -0.08, 0.17], [0.1, 0.2, 0.03], 1)], ["main"], 0.4))
	s.append(_item("Backpack", "back", [_p(1, "box", [0, 0, -0.07], [0.42, 0.52, 0.2], 1), _p(2, "box", [0, -0.12, 0.05], [0.3, 0.2, 0.08], 2), _p(3, "cylinder", [0, 0.27, -0.07], [0.2, 0.42, 0.2], 2, [0, 0, 90])], ["main", "second"]))
	s.append(_item("Antenna Pack", "back", [_p(1, "box", [0, -0.1, -0.05], [0.3, 0.3, 0.16], 1), _p(2, "cylinder", [0.12, 0.25, -0.05], [0.02, 0.6, 0.02], 1), _p(3, "sphere", [0.12, 0.55, -0.05], [0.06, 0.06, 0.06], 2)], ["main", "trim"], 0.6))
	s.append(_item("Plate Cape", "back", [_p(1, "box", [0, -0.1, -0.08], [0.7, 0.8, 0.03], 1), _p(2, "box", [0, 0.3, -0.06], [0.74, 0.06, 0.06], 2)], ["main", "trim"], 0.7))
	s.append(_item("Shoulder Plate", "shoulder_l", [_p(1, "sphere", [0, 0.08, 0], [0.32, 0.16, 0.32], 1), _p(2, "cylinder", [0, 0.0, 0], [0.34, 0.03, 0.34], 2)], ["main", "trim"]))
	s.append(_item("Tool Belt", "waist_front", [_p(1, "box", [0, 0, 0.05], [0.56, 0.07, 0.1], 1), _p(2, "box", [0.17, -0.1, 0.1], [0.14, 0.16, 0.08], 2), _p(3, "box", [-0.17, -0.1, 0.1], [0.14, 0.16, 0.08], 2), _p(4, "box", [0, 0, 0.11], [0.08, 0.08, 0.02], 1)], ["main", "second"]))
	s.append(_item("Tool Bib", "chest", [_p(1, "box", [0, 0.05, 0.0], [0.42, 0.42, 0.05], 1), _p(2, "box", [0.1, -0.02, 0.04], [0.14, 0.12, 0.03], 2), _p(3, "box", [-0.1, -0.02, 0.04], [0.14, 0.12, 0.03], 2)], ["main", "second"]))
	s.append(_item("Blank Badge", "chest", [_p(1, "cylinder", [0.15, 0.15, 0.04], [0.1, 0.02, 0.1], 1, [90, 0, 0]), _p(2, "cylinder", [0.15, 0.15, 0.05], [0.06, 0.02, 0.06], 2, [90, 0, 0])], ["main", "trim"]))
	return s

static func all() -> Array[Dictionary]:
	if _list.is_empty():
		for it in _make():
			var r := ItemCodec.from_variant(it)
			if r.ok:
				_list.append(r.item)
				_by_id[r.id] = r.item
				_res[r.id] = r
			else: push_error("starter item %s is invalid: %s" % [it.name, r.reason])
	return _list

static func find(id: String) -> Dictionary:
	all()
	return _by_id.get(id, {})

## The checked result of a starter item ({ok, item, id, tris, ...}), or an empty dictionary.
static func result(id: String) -> Dictionary:
	all()
	return _res.get(id, {})
