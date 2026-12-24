class_name WardrobeCatalog
extends RefCounted
## The built-in items (wardrobe/items/starter.json, made by tools_dev/x1_gen_items.gd): 42 pieces for the seven body
## slots and 32 accessories. Everything here is plain data until `mesh` is asked for, so a dedicated server can
## measure triangles and boxes without ever creating a Mesh.

const SLOTS := ["face", "hair", "top", "bottom", "shoes", "gloves", "outerwear"]
const SHELL_SLOTS := ["top", "bottom", "shoes", "gloves", "outerwear"]
const ACCESSORY_POINTS := ["head_top", "face", "neck", "shoulder_l", "shoulder_r", "chest", "back", "waist_front", "waist_back"]
const MAX_ACCESSORIES := 10
const MAX_PER_POINT := 3
const MAX_ITEM_TRIS := 2000
const MAX_PLAYER_TRIS := 12000
const BOX := BodyRig.BOX
const PATTERN_COUNT := CharLook.PATTERN_COUNT
const DATA := "res://wardrobe/items/starter.json"

static var _items := {}
static var _order: Array[String] = []
static var _stats := {}
static var _outfits: Array = []
static var _runtime: Array[String] = []   ## ids of made items registered for drawing, oldest first
const MAX_RUNTIME := 400

## Makes a player-made item drawable like a built-in accessory under `id` ("w:" + hex). `rec`: {name, point, regions: [role names],
## prims: [WGeo primitives in the point frame] or geo: a baked WGeo in the point frame, points: [points it may be worn on]}. The oldest ones are forgotten beyond MAX_RUNTIME.
static func add_runtime(id: String, rec: Dictionary) -> void:
	_load()
	if _items.has(id): return
	if _runtime.size() >= MAX_RUNTIME:
		var old: String = _runtime.pop_front()
		_items.erase(old); _stats.erase(old)
	rec["slot"] = "accessory"
	_items[id] = rec
	_runtime.append(id)

## Forgets a made item's drawing data so that the next look that wears it registers it again (its baked mesh was replaced).
static func remove_runtime(id: String) -> void:
	if not _runtime.has(id): return
	_runtime.erase(id); _items.erase(id); _stats.erase(id)

static func is_runtime(id: String) -> bool: return _items.has(id) and _runtime.has(id)

static func _load() -> void:
	if not _items.is_empty(): return
	var f := FileAccess.open(DATA, FileAccess.READ)
	assert(f != null, "starter.json missing: run tools_dev/x1_gen_items.gd")
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	for it: Dictionary in d["items"]:
		_items[it["id"]] = it
		_order.append(it["id"])
	_outfits = d["outfits"]

## The 64 palette colours (see WardrobePalette for the roles).
static func palette() -> Array[Color]:
	return WardrobePalette.all()

static func has(id: String) -> bool:
	_load()
	return _items.has(id)

static func all_ids() -> Array[String]:
	_load()
	return _order.duplicate()

static func ids(slot: String) -> Array[String]:
	_load()
	var out: Array[String] = []
	for id in _order:
		if _items[id]["slot"] == slot: out.append(id)
	return out

## Item ids wearable as accessories (any point).
static func accessories() -> Array[String]:
	return ids("accessory")

static func points_of(id: String) -> Array:
	_load()
	var it: Dictionary = _items[id]
	if it.has("points"): return it["points"]
	if it["point"] == "shoulder_l": return ["shoulder_l", "shoulder_r"]
	return [it["point"]]

static func outfits() -> Array:
	_load()
	return _outfits

## Region index -> role index (WardrobePalette.Role) of an item.
static func roles_of(id: String) -> Array[int]:
	_load()
	var out: Array[int] = []
	for r: String in _items[id]["regions"]: out.append(WardrobePalette.role_of(r))
	return out

## Item record for the interface and the validators: {id, name, slot, point, mesh, tris, regions, roles, aabb, pattern}.
## `mesh` is null on dedicated servers and for slots that need a skeleton to be shaped.
static func item(id: String) -> Dictionary:
	_load()
	if not _items.has(id): return {}
	var it: Dictionary = _items[id]
	var st := stats(id)
	var out := {"id": id, "name": it["name"], "slot": it["slot"], "point": it["point"], "regions": it["regions"], "roles": roles_of(id),
		"tris": st["tris"], "aabb": st["aabb"], "pattern": it.get("pattern", 0), "mesh": null}
	if not it.has("shell") and not Net.is_dedicated():
		var g := rigid_geo(id, 0, "")
		g.paint(default_map(id))
		out["mesh"] = CharLook.to_mesh(g, false)
	return out

static func default_map(id: String) -> Dictionary:
	var m := {WGeo.REG_SKIN: WardrobePalette.color(3), WGeo.REG_HAIR: WardrobePalette.color(14), WGeo.REG_TEAM: WardrobePalette.color(56)}
	var cols := [26, 32, 29]
	var roles := roles_of(id)
	for i in roles.size():
		match roles[i]:
			WardrobePalette.Role.HAIR: m[i] = WardrobePalette.color(14)
			WardrobePalette.Role.SKIN: m[i] = WardrobePalette.color(3)
			WardrobePalette.Role.MAIN: m[i] = WardrobePalette.color(32)
			WardrobePalette.Role.SECOND: m[i] = WardrobePalette.color(25)
			_: m[i] = WardrobePalette.color(cols[i % 3])
	return m

static func _mirror_prim(d: Dictionary, axis: String) -> Dictionary:
	var m := d.duplicate()
	var p: Array = d["p"]
	var r: Array = d.get("r", [0, 0, 0])
	if axis == "x":
		m["p"] = [-float(p[0]), p[1], p[2]]; m["r"] = [r[0], -float(r[1]), -float(r[2])]
	elif axis == "z":
		m["p"] = [p[0], p[1], -float(p[2])]; m["r"] = [-float(r[0]), -float(r[1]), r[2]]
	return m

## Primitives of an accessory or hair/face item in its point frame. `mirror` is "", "x" (right shoulder) or "z" (waist back).
static func rigid_geo(id: String, lod: int, mirror: String) -> WGeo:
	_load()
	if _items[id].has("geo"):   ## a made item baked by the Forge: a ready mesh instead of primitives
		var made: WGeo = _items[id]["geo"]
		if mirror != "": return ForgeWear.mirrored(made, mirror)
		var copy := WGeo.new()
		copy.append(made, Transform3D.IDENTITY)
		return copy
	var g := WGeo.new()
	for d: Dictionary in _items[id]["prims"]:
		g.add_prim(_mirror_prim(d, mirror) if mirror != "" else d, lod)
	return g

static func mirror_for(point: String) -> String:
	if point == "shoulder_r": return "x"
	if point == "waist_back": return "z"
	return ""

static func is_shell(id: String) -> bool:
	_load()
	return _items[id].has("shell")

static func shell_spec(id: String) -> Dictionary:
	_load()
	return _items[id]["shell"]

static func _stat_skeleton() -> Skeleton3D:
	var sk := BodyRig.make_skeleton(BodyRig.BUILD_A)
	return sk

## Triangle count (full detail) and bounding box in the point frame (shells: in body rest space).
static func stats(id: String) -> Dictionary:
	_load()
	if _stats.has(id): return _stats[id]
	var it: Dictionary = _items[id]
	var g: WGeo
	if it.has("shell"):
		var sk := _stat_skeleton()
		g = BodyGen.shell(sk, BodyRig.BUILD_A, it["shell"], 0)
		sk.free()
	else:
		g = rigid_geo(id, 0, "")
	var st := {"tris": g.tris(), "aabb": g.aabb(), "digest": g.digest()}
	_stats[id] = st
	return st

## Whole-catalog fingerprint, equal on every machine running the same data.
static func digest() -> int:
	var h := 0
	for id in all_ids(): h = (h * 31 + int(stats(id)["digest"]) + int(stats(id)["tris"])) & 0x7fffffff
	return h

## Random coherent look: one of the ready outfits with a random body.
static func shuffle(rng: RandomNumberGenerator) -> Dictionary:
	_load()
	var o: Dictionary = (_outfits[rng.randi() % _outfits.size()] as Dictionary).duplicate(true)
	o["body"] = rng.randi() % 2
	o["colors"][0] = rng.randi() % WardrobePalette.SKIN_COUNT
	o["colors"][1] = WardrobePalette.HAIR_FIRST + rng.randi() % WardrobePalette.HAIR_COUNT
	return o
