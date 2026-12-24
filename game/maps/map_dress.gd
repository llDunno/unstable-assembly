class_name MapDress
extends RefCounted
## Calm map dressing (polish wave 6): pieces of the CC0 kits baked to one palette (tools_dev/dress_bake.gd, assets/dress/*.res, credits in
## CREDITS.md) placed from shared source meshes. Every piece shares one material (the palette is in the vertex colours), so all pieces of a
## 32 m cell are merged into ONE mesh: a map costs at most a dozen draw calls, shadows only for big pieces (none on Low), a visibility range
## (shorter on Low). Collision ONLY for the few items that stand where a player can walk, as box shapes from the baked size, so the dedicated
## server loads no mesh at all: it reads assets/dress/dress_index.gd only. Everything is deterministic: both sides rebuild it from the same list.
##   item = [piece, Vector3 base (middle of the bottom), yaw radians, scale (float or Vector3, optional), {"solid": true, "box": 0.7 (collision box width factor), "pitch": radians, "tint": Color, "shadow": true, "air": true (floats on purpose: tests skip it)} (optional)]
const DIR := "res://assets/dress/"
const CELL := 32.0
static var _index := {}
static var _meshes := {}
static var _mat: StandardMaterial3D
## Items placed in the last call that were solid; the maps' tests read these.
static var stats := {"items": 0, "solid": 0, "groups": 0}
## [piece, base position, options, scale] of the last call, for tests/pl1d_dress.gd.
static var placed_log: Array = []

## Measuring switch of the tests: `off` (set by tests/pl1d_dress.gd) or the environment variable DRESS_OFF, which counts only in a test run (--test=...): a
## player's machine with the variable set builds the same world as every other, so a client can never disagree with its server about the voxels.
static var off := false
static func enabled() -> bool: return not off and not (Config.args.has("test") and OS.has_environment("DRESS_OFF"))

static func _load_index() -> void:
	if _index.is_empty(): _index = preload("res://assets/dress/dress_index.gd").INDEX

static func has(piece: String) -> bool:
	_load_index(); return _index.has(piece)

## Box size of a piece at scale 1.
static func size_of(piece: String) -> Vector3:
	_load_index()
	var d: Dictionary = _index.get(piece, {})
	if d.is_empty(): return Vector3.ZERO
	return Vector3(d.max[0] - d.min[0], d.max[1] - d.min[1], d.max[2] - d.min[2])

static func _material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true; _mat.vertex_color_is_srgb = true
		_mat.roughness = 0.88; _mat.metallic = 0.0
		_mat.resource_name = "dress"
	return _mat

## The piece's arrays (positions, normals, vertex colours, indices), loaded once and shared by every map.
static func _arrays(piece: String) -> Array:
	if not _meshes.has(piece):
		var m: Mesh = load(DIR + piece + ".res")
		_meshes[piece] = m.surface_get_arrays(0) if m != null else []
	return _meshes[piece]

static func _item_scale(it: Array) -> Vector3:
	if it.size() > 3 and it[3] != null:
		return it[3] if it[3] is Vector3 else Vector3.ONE * float(it[3])
	return Vector3.ONE

static func _opts(it: Array) -> Dictionary: return it[4] if it.size() > 4 and it[4] is Dictionary else {}

## Builds the pieces under `parent`. `reach` is the visibility range of small pieces; pieces taller than 2.5 m are seen from further away.
static func place(parent: Node3D, items: Array, reach := 95.0) -> void:
	if not enabled(): return
	_load_index()
	var groups := {}
	var solids := []
	stats = {"items": items.size(), "solid": 0, "groups": 0}
	placed_log = []
	for it: Array in items:
		var piece: String = it[0]
		if not _index.has(piece): push_error("MapDress: unknown piece " + piece); continue
		var o := _opts(it)
		var sc := _item_scale(it)
		placed_log.append([piece, it[1], o, sc])
		var pos: Vector3 = it[1]; var yaw := float(it[2]) if it.size() > 2 else 0.0
		var d: Dictionary = _index[piece]
		var mn := Vector3(d.min[0], d.min[1], d.min[2]); var mx := Vector3(d.max[0], d.max[1], d.max[2])
		# the piece's own origin is not its foot: lift so that the bottom of its box rests on `pos`, and centre it over `pos`
		var foot := Vector3((mn.x + mx.x) * 0.5, mn.y, (mn.z + mx.z) * 0.5)
		var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, float(o.get("pitch", 0.0))) * Basis.from_scale(sc)   # pitch PI/2: the top face turns to +z, the back plane rests on `pos` (wall mounts)
		var xf := Transform3D(basis, pos - basis * foot)
		if bool(o.get("solid", false)):
			solids.append([xf, mn, mx, float(o.get("box", 1.0))])
		if Net.is_dedicated(): continue
		var big := bool(o.get("shadow", false)) or (mx.y - mn.y) * sc.y > 2.5
		var solid := bool(o.get("solid", false))
		# solid pieces get a mesh of their own: they stop bullets and bodies at every quality level, so they must be seen as far as everybody else's (below)
		var key := "%d|%d|%s%s" % [floori(pos.x / CELL), floori(pos.z / CELL), "s" if big else "n", "k" if solid else ""]
		if not groups.has(key): groups[key] = {"shadow": big, "items": [], "solid": solid}
		groups[key].items.append([piece, xf, o.get("tint", Color.WHITE)])
	for k: String in groups:
		var g: Dictionary = groups[k]
		# one mesh per cell (and per shadow class): every piece shares the palette material, so a whole cell is one draw call
		var pos_a := PackedVector3Array(); var nor_a := PackedVector3Array(); var col_a := PackedColorArray(); var idx_a := PackedInt32Array()
		for gi: Array in g.items:
			var arr := _arrays(gi[0])
			if arr.is_empty(): continue
			var xf: Transform3D = gi[1]; var tint: Color = gi[2]
			var base := pos_a.size()
			pos_a.append_array(xf * (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array))
			nor_a.append_array(Transform3D(xf.basis, Vector3.ZERO) * (arr[Mesh.ARRAY_NORMAL] as PackedVector3Array))
			var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
			if tint != Color.WHITE:
				cols = cols.duplicate()
				for i in cols.size(): cols[i] = cols[i] * tint
			col_a.append_array(cols)
			var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var off := PackedInt32Array(); off.resize(ix.size())
			for i in ix.size(): off[i] = ix[i] + base
			idx_a.append_array(off)
		if pos_a.is_empty(): continue
		var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = pos_a; arrays[Mesh.ARRAY_NORMAL] = nor_a; arrays[Mesh.ARRAY_COLOR] = col_a; arrays[Mesh.ARRAY_INDEX] = idx_a
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		am.surface_set_material(0, _material())
		var mi := MeshInstance3D.new()
		mi.mesh = am; mi.name = "dress_" + k.replace("|", "_")
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if g.shadow and Quality.level() > 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # Low form: no dress shadows
		mi.visibility_range_end = reach * (1.7 if g.shadow else 1.0) * (0.6 if Quality.level() == 0 and not g.solid else 1.0)   # Low shortens only what cannot be hit
		mi.visibility_range_end_margin = 8.0
		parent.add_child(mi)
	stats.groups = groups.size()
	if OS.has_environment("DRESS_LOG"): print("[dress] items %d groups %d solid %d" % [items.size(), groups.size(), solids.size()])
	if solids.is_empty(): return
	var body := StaticBody3D.new()
	body.collision_layer = Layers.WORLD; body.collision_mask = 0
	body.set_meta("kind", "decor"); body.name = "DressBody"
	for s: Array in solids:
		var xf: Transform3D = s[0]; var mn: Vector3 = s[1]; var mx: Vector3 = s[2]; var bf: float = s[3]
		var cs := CollisionShape3D.new(); var bs := BoxShape3D.new()
		var sz := (mx - mn) * Vector3(xf.basis.x.length(), xf.basis.y.length(), xf.basis.z.length())
		bs.size = (sz * Vector3(bf, 1.0, bf)).max(Vector3.ONE * 0.05)   # natural pieces get a box a bit smaller than their bounds
		cs.shape = bs
		var centre := (mn + mx) * 0.5
		cs.transform = Transform3D(xf.basis.orthonormalized(), xf * centre)
		body.add_child(cs)
	stats.solid = solids.size()
	parent.add_child(body)

## `items` without the pieces (other than those named in `keep`) whose base is within `r` metres (on the ground plane) of one of `spots`.
static func clear_of(items: Array, spots: Array, r: float, keep := []) -> Array:
	var out := []
	for it: Array in items:
		var near := false
		if not (it[0] in keep):
			for s: Vector3 in spots:
				if Vector2((it[1] as Vector3).x - s.x, (it[1] as Vector3).z - s.z).length() < r: near = true; break
		if not near: out.append(it)
	return out

## Flat or long pieces (floor lines, kerbs, wall panels) laid end to end from `a` to `b`. `len_` is the piece's length along its own
## axis (z for lines and walls; pass `axis_x` for pieces that lie along x, like the dashes); the last stretch is scaled so the run ends exactly at `b`.
static func tile(piece: String, a: Vector3, b: Vector3, len_: float, opts := {}, axis_x := false, width_scale := 1.0) -> Array:
	var out := []
	var d := b - a; var l := d.length()
	if l < 0.01: return out
	var n := maxi(1, int(round(l / len_)))
	var k := l / (n * len_)
	var yaw := atan2(-d.z, d.x) if axis_x else atan2(d.x, d.z)
	var sc := Vector3(k, 1.0, width_scale) if axis_x else Vector3(width_scale, 1.0, k)
	for i in n: out.append([piece, a + d * ((i + 0.5) / n), yaw, sc, opts])
	return out

## The four sides of a floor rectangle, drawn with `line_straight` (amber, 4 m, 14 cm wide) just above the surface.
static func floor_rect(x0: float, z0: float, x1: float, z1: float, y: float, piece := "line_straight", opts := {}) -> Array:
	var out := []
	out.append_array(tile(piece, Vector3(x0, y, z0), Vector3(x1, y, z0), 4.0, opts)); out.append_array(tile(piece, Vector3(x1, y, z0), Vector3(x1, y, z1), 4.0, opts))
	out.append_array(tile(piece, Vector3(x1, y, z1), Vector3(x0, y, z1), 4.0, opts)); out.append_array(tile(piece, Vector3(x0, y, z1), Vector3(x0, y, z0), 4.0, opts))
	return out

## A low hall wall round the whole world: one block thick (two at the pilasters and the cap), `h` high above the floor `f`, with pilasters every 12 blocks, a dark window band (blocks, not glass: a glass band adds a transparent draw pass to every chunk it touches), an
## amber line under the cap. It hides the bare horizon of the flat party maps and makes them rooms. Voxel only: no collision beyond the blocks
## themselves, nothing inside the world's play area (the wall stands on the outermost two blocks).
static func hall(v: VoxelWorld, f: int, h: int, wall := "concrete", pilaster := "metal", glass := "black", cap := "stone", trim := "orange") -> void:
	var top := f + h
	var last := 127
	for side in 4:
		_run(v, side, 0, last, 0, 0, f + 1, top, wall)   # one block thick (fewer blocks to generate and mesh), pilasters and the cap are two
		_run(v, side, 0, last, 0, 0, f + 1, f + 1, "black")
		_run(v, side, 0, last, 0, 1, top + 1, top + 1, cap)
		_run(v, side, 0, last, 0, 0, top - 1, top - 1, trim)   # the amber line under the cap; the pilasters stand in front of it
		# window band and pilasters: the pattern counts from both ends, so a mirror-symmetric map stays symmetric
		var t := 2
		while t <= last - 2:
			var d := mini(t, last - t)
			var t1 := t
			if d % 12 < 3:
				while t1 + 1 <= last - 2 and mini(t1 + 1, last - t1 - 1) % 12 < 3: t1 += 1
				_run(v, side, t, t1, 0, 1, f + 2, top, pilaster)
			else:
				while t1 + 1 <= last - 2 and mini(t1 + 1, last - t1 - 1) % 12 >= 3: t1 += 1
				_run(v, side, t, t1, 0, 0, top - 4, top - 3, glass)
			t = t1 + 1

## A box of the hall wall: along the wall from t0 to t1, k0..k1 blocks deep from the world's edge, y0..y1 high. `side` 0 = z 0, 1 = z 127, 2 = x 0, 3 = x 127.
static func _run(v: VoxelWorld, side: int, t0: int, t1: int, k0: int, k1: int, y0: int, y1: int, key: String) -> void:
	var id := MapUtil.b(key)
	match side:
		0: v.gen_fill(Vector3i(t0, y0, k0), Vector3i(t1, y1, k1), id)
		1: v.gen_fill(Vector3i(t0, y0, 127 - k1), Vector3i(t1, y1, 127 - k0), id)
		2: v.gen_fill(Vector3i(k0, y0, t0), Vector3i(k1, y1, t1), id)
		3: v.gen_fill(Vector3i(127 - k1, y0, t0), Vector3i(127 - k0, y1, t1), id)

## 5 x 7 pixel digits 0-9, rows from the top; "x" is a lit pixel.
const DIGITS := {
	"1": ["..x..", ".xx..", "..x..", "..x..", "..x..", "..x..", ".xxx."], "2": [".xxx.", "x...x", "....x", "...x.", "..x..", ".x...", "xxxxx"],
	"3": [".xxx.", "x...x", "....x", "..xx.", "....x", "x...x", ".xxx."], "4": ["...x.", "..xx.", ".x.x.", "x..x.", "xxxxx", "...x.", "...x."],
	"5": ["xxxxx", "x....", "xxxx.", "....x", "....x", "x...x", ".xxx."], "6": [".xxx.", "x....", "x....", "xxxx.", "x...x", "x...x", ".xxx."],
	"7": ["xxxxx", "....x", "...x.", "..x..", ".x...", ".x...", ".x..."], "8": [".xxx.", "x...x", "x...x", ".xxx.", "x...x", "x...x", ".xxx."]}

## Writes a digit into a wall of blocks that runs along x (face at z, facing `dz` = +1 or -1 into the room): flush, no change of the shape.
static func digit_x(v: VoxelWorld, d: int, x0: int, y0: int, z: int, key: String) -> void:
	var rows: Array = DIGITS.get(str(d), [])
	for r in rows.size():
		for c in 5:
			if rows[r][c] == "x": v.gen_set(Vector3i(x0 + c, y0 + rows.size() - 1 - r, z), MapUtil.b(key))
