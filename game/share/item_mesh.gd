class_name ItemMesh
extends RefCounted
## What an item looks like and how big it is, for primitive recipes: a preview node for the store, the 16x16x16 shape
## signature that block lists compare (so a one-number edit of a blocked item is still caught), and the anchor positions
## of the attachment points on the mannequin. The mesh comes from Wardrobe.bake, the same baker the server uses.
const GRID := 16
## Anchor of each point on a 1.8 m mannequin (feet at y = 0, facing +Z).
const ANCHORS := {"head_top": Vector3(0, 1.62, 0), "hair": Vector3(0, 1.58, 0), "face": Vector3(0, 1.57, 0.12), "neck": Vector3(0, 1.46, 0),
	"chest": Vector3(0, 1.2, 0.12), "back": Vector3(0, 1.2, -0.13), "shoulder_l": Vector3(0.26, 1.4, 0), "shoulder_r": Vector3(-0.26, 1.4, 0),
	"waist_front": Vector3(0, 0.9, 0.1), "waist_back": Vector3(0, 0.9, -0.1)}

static var _pop: PackedByteArray

## True when this build can draw the item (the built-in baker's shapes, or a Forge baker registered with Wardrobe.set_baker).
static func can_preview(item: Dictionary) -> bool:
	return bool(Wardrobe.bake(item.recipe, {"roles": item.roles, "mesh": false}).get("ok", false))

## Node3D with the item's mesh, in anchor space (the item's own origin is its attachment point), coloured from its roles.
static func build(item: Dictionary) -> Node3D:
	var root := Node3D.new()
	var r := Wardrobe.bake(item.recipe, {"roles": item.roles, "mesh": true})
	if not r.get("ok", false) or r.get("mesh") == null: return root
	var mi := MeshInstance3D.new()
	mi.mesh = r.mesh
	root.add_child(mi)
	return root

## A real character (adult build A in plain clothes, no animations) facing +Z, about 1.8 m tall, wearing `item` when one is given.
## Used by the store preview.
static func mannequin(item: Dictionary = {}) -> Node3D:
	var look := {"body": 0, "colors": [3, 14, 28, 25, 26, 56], "parts": {"face": "face_neutral", "hair": "hair_crop", "top": "top_tee", "bottom": "bot_jeans", "shoes": "shoe_trainers"}, "acc": []}
	if not item.is_empty():
		var id := WardrobeSource.register_dict(item)
		if id != "": look["acc"] = [{"id": id, "point": item.point}]
	return CharBuilder.build(look, 0, false)

static func anchor(point: String) -> Vector3: return ANCHORS.get(point, Vector3(0, 1.2, 0))

# --- shape signature -----------------------------------------------------------------------------------
## 512 bytes: one bit per cell of a 16x16x16 grid fitted to the item's own bounds (one scale for all three axes, so moving or
## resizing a whole item does not change it). Parts are thickened by half a cell so thin ones register.
## It does not follow rotation: an item turned by more than a few degrees only partly matches. Empty for
## recipes with nothing to sample. Safe to call from a worker thread.
static func occupancy(item: Dictionary) -> PackedByteArray:
	var out := PackedByteArray(); out.resize(GRID * GRID * GRID / 8)
	if ForgeWear.is_forge(item.recipe):   ## a Forge item: the signature of its baked mesh (worked out with the bake, cached with it)
		var r := ItemBaker.bake(item.recipe, {"max_tris": Wardrobe.ITEM_TRIS, "mesh": false})
		return r.get("occupancy", out)
	var sh := WardrobeBake.shapes_of(item.recipe)
	if not sh.ok: return out
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	var prims: Array = []
	for f: Dictionary in sh.shapes:
		var rot: Vector3 = f.rot
		var t := Transform3D(Basis.from_euler(Vector3(deg_to_rad(rot.x), deg_to_rad(rot.y), deg_to_rad(rot.z))), f.pos)
		var e := _half_extent(f.prim, t.basis, f.size)
		lo = lo.min(t.origin - e); hi = hi.max(t.origin + e)
		prims.append([f.prim, t, f.size])
	if prims.is_empty(): return out
	var span := maxf(hi.x - lo.x, maxf(hi.y - lo.y, hi.z - lo.z))
	if not span > 0.0001: return out
	var cell := span / (GRID - 1)   # the longest side fills 15 cells; the middle of the item is the middle of cell 7
	var origin := (lo + hi) * 0.5 - Vector3.ONE * cell * ((GRID - 1) * 0.5)
	for pr in prims:
		var t: Transform3D = pr[1]
		var s: Vector3 = (pr[2] as Vector3) + Vector3.ONE * cell * 0.5
		var e := _half_extent(pr[0], t.basis, s)
		var inv := t.affine_inverse()
		var inv_s := Vector3(1.0 / s.x, 1.0 / s.y, 1.0 / s.z)
		var c0 := ((t.origin - e - origin) / cell).floor().max(Vector3.ZERO)
		var c1 := ((t.origin + e - origin) / cell).floor().min(Vector3.ONE * (GRID - 1))
		for ix in range(int(c0.x), int(c1.x) + 1):
			for iy in range(int(c0.y), int(c1.y) + 1):
				for iz in range(int(c0.z), int(c1.z) + 1):
					var bit := (ix * GRID + iy) * GRID + iz
					if out[bit >> 3] & (1 << (bit & 7)) != 0: continue
					var q: Vector3 = (inv * (origin + (Vector3(ix, iy, iz) + Vector3.ONE * 0.5) * cell)) * inv_s
					if _inside(pr[0], q): out[bit >> 3] |= 1 << (bit & 7)
	if out.count(0) == out.size():
		for ix: int in [GRID / 2 - 1, GRID / 2]: for iy: int in [GRID / 2 - 1, GRID / 2]: for iz: int in [GRID / 2 - 1, GRID / 2]:
			var bit := (ix * GRID + iy) * GRID + iz
			out[bit >> 3] |= 1 << (bit & 7)
	return out

## Half size, along the world axes, of the box that holds a primitive turned by `b` and sized `s` (never too small).
static func _half_extent(type: String, b: Basis, s: Vector3) -> Vector3:
	var h := s * 0.5
	var ax := Vector3(absf(b.x.x), absf(b.x.y), absf(b.x.z)) * h.x
	var ay := Vector3(absf(b.y.x), absf(b.y.y), absf(b.y.z)) * h.y
	var az := Vector3(absf(b.z.x), absf(b.z.y), absf(b.z.z)) * h.z
	match type:
		"box": return ax + ay + az
		"sphere":
			return Vector3(sqrt(pow(b.x.x * h.x, 2) + pow(b.y.x * h.y, 2) + pow(b.z.x * h.z, 2)),
				sqrt(pow(b.x.y * h.x, 2) + pow(b.y.y * h.y, 2) + pow(b.z.y * h.z, 2)),
				sqrt(pow(b.x.z * h.x, 2) + pow(b.y.z * h.y, 2) + pow(b.z.z * h.z, 2)))
		_:
			return ay + Vector3(sqrt(pow(b.x.x * h.x, 2) + pow(b.z.x * h.z, 2)), sqrt(pow(b.x.y * h.x, 2) + pow(b.z.y * h.z, 2)), sqrt(pow(b.x.z * h.x, 2) + pow(b.z.z * h.z, 2)))

static func _inside(type: String, q: Vector3) -> bool:
	if absf(q.x) > 0.5 or absf(q.y) > 0.5 or absf(q.z) > 0.5: return false
	match type:
		"box": return true
		"cyl": return q.x * q.x + q.z * q.z <= 0.25
		"sphere": return q.length_squared() <= 0.25
		"cone": return sqrt(q.x * q.x + q.z * q.z) <= 0.5 * (0.5 - q.y)
		_: return false

## Jaccard similarity of two signatures, 0 to 1 (0 when both are empty).
static func similarity(a: PackedByteArray, b: PackedByteArray) -> float:
	if a.size() != b.size(): return 0.0
	if _pop.is_empty():
		_pop.resize(256)
		for i in 256:
			var n := 0
			for k in 8: n += (i >> k) & 1
			_pop[i] = n
	var inter := 0
	var union := 0
	for i in a.size():
		inter += _pop[a[i] & b[i]]
		union += _pop[a[i] | b[i]]
	return float(inter) / float(union) if union > 0 else 0.0
