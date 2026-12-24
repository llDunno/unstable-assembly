class_name ChunkMesher
extends RefCounted
## Turns one 16^3 chunk (plus a one-block border from its neighbours) into render surfaces and collision
## triangles. Pure data in, pure data out, no scene access: safe to run on WorkerThreadPool threads.
## Surfaces: 0 opaque, 1 cutout (leaves), 2 blended (glass, ice). Faces between blocks are culled and every
## vertex carries a simple ambient occlusion term in COLOR.

const P := 18                 ## padded edge
const PP := 324               ## padded layer
const AO_LEVEL := [0.5, 0.68, 0.84, 1.0]
const WATER_TOP := 0.88       ## height of a water surface inside its cell

class Buf:
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var col := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()

	func arrays() -> Array:
		var a := []; a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = pos; a[Mesh.ARRAY_NORMAL] = nrm; a[Mesh.ARRAY_COLOR] = col
		a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_TEX_UV2] = uv2; a[Mesh.ARRAY_INDEX] = idx
		return a

static var _ready_tables := false
static var _nb := PackedInt32Array()        ## face -> padded index delta of the neighbour
static var _normal: Array[Vector3] = []
static var _off := PackedFloat32Array()     ## (face * 4 + vertex) * 3 -> corner offset inside the cell
static var _ao := PackedInt32Array()        ## (face * 4 + vertex) * 3 -> index deltas of side1, side2, corner
static var _uv := PackedFloat32Array()      ## (face * 4 + vertex) * 2
static var _zero16 := PackedByteArray()
static var _solid := PackedByteArray()

static func init_tables() -> void:
	if _ready_tables: return
	var axes := [Vector3i(1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, 0, 1)]
	# face: normal axis, sign, u axis, v axis (u x v = normal), right axis/sign and up axis/sign for the texture
	var faces := [
		[0, 1, 1, 2, 2, -1, 1, 1], [0, -1, 2, 1, 2, 1, 1, 1],
		[1, 1, 2, 0, 0, 1, 2, -1], [1, -1, 0, 2, 0, 1, 2, 1],
		[2, 1, 0, 1, 0, 1, 1, 1], [2, -1, 1, 0, 0, -1, 1, 1]]
	var corners := [[-1, -1], [-1, 1], [1, 1], [1, -1]]
	_nb.resize(6); _off.resize(72); _ao.resize(72); _uv.resize(48)
	for f in 6:
		var d: Array = faces[f]
		var n: Vector3i = axes[d[0]] * d[1]
		var u: Vector3i = axes[d[2]]; var v: Vector3i = axes[d[3]]
		_normal.append(Vector3(n))
		_nb[f] = n.x + n.z * P + n.y * PP
		for vi in 4:
			var su: int = corners[vi][0]; var sv: int = corners[vi][1]
			var o := Vector3(0.5, 0.5, 0.5) + 0.5 * Vector3(n + su * u + sv * v)
			var s1 := n + su * u; var s2 := n + sv * v; var c := n + su * u + sv * v
			var k := (f * 4 + vi) * 3
			_off[k] = o.x; _off[k + 1] = o.y; _off[k + 2] = o.z
			_ao[k] = s1.x + s1.z * P + s1.y * PP; _ao[k + 1] = s2.x + s2.z * P + s2.y * PP; _ao[k + 2] = c.x + c.z * P + c.y * PP
			var rf: float = o[d[4]] if d[5] > 0 else 1.0 - o[d[4]]
			var uf: float = o[d[6]] if d[7] > 0 else 1.0 - o[d[6]]
			_uv[(f * 4 + vi) * 2] = rf; _uv[(f * 4 + vi) * 2 + 1] = 1.0 - uf
	_zero16.resize(16)
	_solid.resize(4096); _solid.fill(Registry.block_id("bedrock"))
	_ready_tables = true

## src: 27 chunk arrays, index (dy + 1) * 9 + (dz + 1) * 3 + (dx + 1); an empty array is all air. An entry is a
## PackedByteArray of block ids (4096) or a PackedInt32Array of ids (a chunk with a palette, already expanded).
## Returns an 18^3 array of block ids: the chunk with a one-block border.
static func make_pad(src: Array) -> PackedInt32Array:
	var pad := PackedInt32Array()
	pad.resize(P * P * P)
	var w := 0
	for py in P:
		var ly := py - 1
		var dy := 0 if ly < 0 else (2 if ly > 15 else 1)
		var cy := posmod(ly, 16)
		for pz in P:
			var lz := pz - 1
			var dz := 0 if lz < 0 else (2 if lz > 15 else 1)
			var o := cy * 256 + posmod(lz, 16) * 16
			var row := dy * 9 + dz * 3
			var l = src[row]; var m = src[row + 1]; var r = src[row + 2]
			if l.size() > 0: pad[w] = l[o + 15]
			if m.size() > 0:
				for i in 16: pad[w + 1 + i] = m[o + i]
			if r.size() > 0: pad[w + 17] = r[o]
			w += P
	return pad

static func solid_fill() -> PackedByteArray:
	init_tables()
	return _solid

## One water cell: faces toward air only, the surface sits at WATER_TOP unless water is above. COLOR.r marks top faces
## for the water shader. Water has no collision.
static func _water_cell(pad: PackedInt32Array, i: int, base: Vector3, buf: Buf) -> void:
	var id := pad[i]
	var low := pad[i + PP] != id
	for f in 6:
		var nid := pad[i + _nb[f]]
		if nid == id or (BlockTable.solid[nid] == 1 and BlockTable.kind[nid] != BlockTable.CUTOUT): continue
		var start := buf.pos.size()
		for vi in 4:
			var q := (f * 4 + vi) * 3
			var o := Vector3(_off[q], _off[q + 1], _off[q + 2])
			if low and o.y > 0.5: o.y = WATER_TOP
			buf.pos.append(base + o)
			buf.nrm.append(_normal[f])
			buf.col.append(Color(1.0 if f == 2 else 0.0, o.y, 0.0))
			buf.uv.append(Vector2(_uv[(f * 4 + vi) * 2], _uv[(f * 4 + vi) * 2 + 1]))
			buf.uv2.append(Vector2.ZERO)
		buf.idx.append(start); buf.idx.append(start + 1); buf.idx.append(start + 2)
		buf.idx.append(start); buf.idx.append(start + 2); buf.idx.append(start + 3)

## want_mesh = false builds collision only (dedicated server).
## Returns {"col": PackedVector3Array triangles of solid blocks, "pick": triangles of ray-only blocks (ladders),
## "bufs": Array[Buf]} (bufs empty without want_mesh). Non-solid blocks (water, ladders) never enter "col".
static func build(pad: PackedInt32Array, want_mesh: bool) -> Dictionary:
	var kind := BlockTable.kind; var tile := BlockTable.tile; var glow := BlockTable.glow; var occ := BlockTable.occ
	var solid := BlockTable.solid; var coll := BlockTable.coll
	var col := PackedVector3Array()
	var pick := PackedVector3Array()
	var bufs: Array[Buf] = []
	if want_mesh: bufs = [Buf.new(), Buf.new(), Buf.new(), Buf.new()]   # opaque, cutout, blended, water
	var ao := [0, 0, 0, 0]
	for y in 16:
		for z in 16:
			var i0 := ((y + 1) * P + (z + 1)) * P + 1
			for x in 16:
				var i := i0 + x
				var id := pad[i]
				if id == 0: continue
				if BlockTable.fluid[id] == 1:
					if want_mesh: _water_cell(pad, i, Vector3(x, y, z), bufs[3])
					continue
				var k := kind[id]
				var cs := coll[id]
				for f in 6:
					var nid := pad[i + _nb[f]]
					var face_col := (cs == BlockTable.COL_SOLID and solid[nid] == 0) or (cs == BlockTable.COL_PICK and coll[nid] == BlockTable.COL_NONE)
					var vis := kind[nid] != BlockTable.OPAQUE and (k != BlockTable.BLEND or nid != id)
					if not vis and not face_col: continue
					var base := Vector3(x, y, z)
					if face_col:
						var q := (f * 4) * 3
						var a := base + Vector3(_off[q], _off[q + 1], _off[q + 2])
						var b := base + Vector3(_off[q + 3], _off[q + 4], _off[q + 5])
						var c := base + Vector3(_off[q + 6], _off[q + 7], _off[q + 8])
						var d := base + Vector3(_off[q + 9], _off[q + 10], _off[q + 11])
						if cs == BlockTable.COL_SOLID:
							col.append(a); col.append(b); col.append(c)
							col.append(a); col.append(c); col.append(d)
						else:
							pick.append(a); pick.append(b); pick.append(c)
							pick.append(a); pick.append(c); pick.append(d)
					if not want_mesh or not vis: continue
					var buf: Buf = bufs[k - 1]
					var t := 0 if f == 2 else (2 if f == 3 else 1)
					var layer := float(tile[id * 3 + t])
					var gl := glow[id]
					var start := buf.pos.size()
					var n := _normal[f]
					for vi in 4:
						var q := (f * 4 + vi) * 3
						var s1 := occ[pad[i + _ao[q]]]
						var s2 := occ[pad[i + _ao[q + 1]]]
						var av := 0 if s1 + s2 == 2 else 3 - (s1 + s2 + occ[pad[i + _ao[q + 2]]])
						ao[vi] = av
						var lv: float = AO_LEVEL[av]
						buf.pos.append(base + Vector3(_off[q], _off[q + 1], _off[q + 2]))
						buf.nrm.append(n)
						buf.col.append(Color(lv, lv, lv))
						buf.uv.append(Vector2(_uv[(f * 4 + vi) * 2], _uv[(f * 4 + vi) * 2 + 1]))
						buf.uv2.append(Vector2(layer, gl))
					if ao[0] + ao[2] >= ao[1] + ao[3]:
						buf.idx.append(start); buf.idx.append(start + 1); buf.idx.append(start + 2)
						buf.idx.append(start); buf.idx.append(start + 2); buf.idx.append(start + 3)
					else:
						buf.idx.append(start + 1); buf.idx.append(start + 2); buf.idx.append(start + 3)
						buf.idx.append(start + 1); buf.idx.append(start + 3); buf.idx.append(start)
	return {"col": col, "pick": pick, "bufs": bufs}
