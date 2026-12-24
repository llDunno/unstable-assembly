class_name GarmentClip
extends RefCounted
## Cuts a garment's triangles on the planes of the cells of the garments worn over it and drops what lies inside (HumanChar._garment_under).
## A triangle that crosses a plane is split there (new vertices on the plane), so the lower cloth ends on a straight line exactly where the
## upper cloth has its hem, neckline or sleeve end, instead of in the teeth of whole triangles.
## Cells are lists of planes [nx, ny, nz, d] (inside when n.p + d >= 0, all planes of the cell). Attributes of new vertices: positions, normals
## and pattern coordinates are interpolated, bones and weights come from the nearer end of the edge.

const EPS := 0.0003      ## a vertex this close to a plane counts as lying on it

var v := PackedVector3Array()
var vs := PackedVector3Array()
var n := PackedVector3Array()
var uv := PackedVector2Array()
var reg := PackedInt32Array()
var b := PackedInt32Array()
var w := PackedFloat32Array()
var idx := PackedInt32Array()
var _cache := {}

func _init(g: Dictionary) -> void:
	v = (g.v as PackedVector3Array).duplicate(); vs = (g.vs as PackedVector3Array).duplicate(); n = (g.n as PackedVector3Array).duplicate()
	uv = (g.uv as PackedVector2Array).duplicate(); reg = (g.reg as PackedInt32Array).duplicate()
	b = (g.b as PackedInt32Array).duplicate(); w = (g.w as PackedFloat32Array).duplicate()

func result() -> Dictionary:
	return {"v": v, "vs": vs, "n": n, "uv": uv, "reg": reg, "b": b, "w": w, "idx": idx}

func _dist(q: Array, p: Vector3) -> float:
	return float(q[0]) * p.x + float(q[1]) * p.y + float(q[2]) * p.z + float(q[3])

## The vertex on the edge i-j where the plane `uid` (distances di, dj) cuts it; shared by the triangles on both sides of the edge.
func _cut(i: int, j: int, di: float, dj: float, uid: int) -> int:
	var lo := i; var hi := j; var dlo := di; var dhi := dj
	if i > j: lo = j; hi = i; dlo = dj; dhi = di
	var key := Vector3i(lo, hi, uid)
	if _cache.has(key): return _cache[key]
	var t := dlo / (dlo - dhi)
	var k := v.size()
	v.append(v[lo].lerp(v[hi], t)); vs.append(vs[lo].lerp(vs[hi], t))
	var nn := n[lo].lerp(n[hi], t)
	n.append(nn.normalized() if nn.length() > 1e-6 else n[lo])
	uv.append(uv[lo].lerp(uv[hi], t))
	var src := lo if t < 0.5 else hi
	reg.append(reg[src])
	for q in 4:
		b.append(b[src * 4 + q]); w.append(w[src * 4 + q])
	_cache[key] = k
	return k

## Removes the part of triangle (a, b, c) that lies inside `cell`, appending what is left to `out`.
func _clip(a: int, bb: int, c: int, cell: Array, cid: int, out: PackedInt32Array) -> void:
	var inside: Array = [[a, bb, c]]
	for pi in cell.size():
		var q: Array = cell[pi]
		var nxt: Array = []
		for poly: Array in inside:
			var m := poly.size()
			var d := PackedFloat32Array(); d.resize(m)
			var any_out := false; var any_in := false
			for i in m:
				d[i] = _dist(q, v[poly[i]])
				if d[i] < -EPS: any_out = true
				if d[i] > EPS: any_in = true
			if not any_out:
				nxt.append(poly)               # wholly inside this plane
				continue
			if not any_in:
				for k in range(1, m - 1): out.append_array(PackedInt32Array([poly[0], poly[k], poly[k + 1]]))     # wholly outside: kept
				continue
			var pin: Array = []; var pout: Array = []
			var uid := cid * 64 + pi
			for i in m:
				var j := (i + 1) % m
				if d[i] >= -EPS: pin.append(poly[i])
				if d[i] <= EPS: pout.append(poly[i])
				if (d[i] > EPS and d[j] < -EPS) or (d[i] < -EPS and d[j] > EPS):
					var mid := _cut(poly[i], poly[j], d[i], d[j], uid)
					pin.append(mid); pout.append(mid)
			if pout.size() >= 3:
				for k in range(1, pout.size() - 1): out.append_array(PackedInt32Array([pout[0], pout[k], pout[k + 1]]))
			if pin.size() >= 3: nxt.append(pin)
		inside = nxt
		if inside.is_empty(): return

## Drops the part of every triangle that lies inside any of `cells`; returns the arrays of the clipped garment.
## `split` false: crossing triangles are kept whole (the far level has no triangles to spare).
static func remove_inside(g: Dictionary, cells: Array, split := true) -> Dictionary:
	var gc := GarmentClip.new(g)
	var cur: PackedInt32Array = g.idx
	for cid in cells.size():
		var cell: Array = cells[cid]
		var np := cell.size()
		# per vertex: the planes it is outside of (bit mask), so that most triangles are decided without clipping
		var nv := gc.v.size()
		var mask := PackedInt32Array(); mask.resize(nv)
		for i in nv:
			var mk := 0
			for pi in np:
				if gc._dist(cell[pi], gc.v[i]) < -EPS: mk |= (1 << pi)
			mask[i] = mk
		var out := PackedInt32Array()
		for t in cur.size() / 3:
			var a := cur[t * 3]; var bb := cur[t * 3 + 1]; var c := cur[t * 3 + 2]
			var ma := mask[a]; var mb := mask[bb]; var mc := mask[c]
			if (ma & mb & mc) != 0:
				out.append_array(PackedInt32Array([a, bb, c]))        # outside one plane entirely: kept
			elif (ma | mb | mc) == 0:
				continue                                              # inside the cell (or on its planes): dropped
			elif split:
				gc._clip(a, bb, c, cell, cid, out)
			else:
				out.append_array(PackedInt32Array([a, bb, c]))
		cur = out
	gc.idx = cur
	return gc.result()
