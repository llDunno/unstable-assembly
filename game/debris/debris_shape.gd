class_name DebrisShape
extends RefCounted
## What a falling piece is made of: a box of `dims` cells holding block ids (0 = empty), x fastest, then z, then y.
## Helpers to ship it (run length bytes), to give it collision (cells merged into boxes), to draw it (the chunk mesher,
## so the tiles are those of the world) and to find the nearest grid orientation when it comes to rest.

const MAX_DIM := 255
const CHUNK := 16

static func index(c: Vector3i, dims: Vector3i) -> int: return c.x + dims.x * (c.z + dims.z * c.y)

## Cells (world cell -> block id) to a grid. Returns {lo, dims, ids}.
static func pack(cells: Dictionary) -> Dictionary:
	var lo := Vector3i(1 << 30, 1 << 30, 1 << 30)
	var hi := Vector3i(-(1 << 30), -(1 << 30), -(1 << 30))
	for c: Vector3i in cells:
		lo = lo.min(c); hi = hi.max(c)
	var dims := hi - lo + Vector3i.ONE
	var ids := PackedInt32Array()
	ids.resize(dims.x * dims.y * dims.z)
	for c: Vector3i in cells: ids[index(c - lo, dims)] = cells[c]
	return {"lo": lo, "dims": dims, "ids": ids}

## dims as three bytes, then (block id u16, run u16) pairs.
static func encode(dims: Vector3i, ids: PackedInt32Array) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u8(dims.x); b.put_u8(dims.y); b.put_u8(dims.z)
	var i := 0
	while i < ids.size():
		var id := ids[i]
		var j := i + 1
		while j < ids.size() and ids[j] == id and j - i < 65535: j += 1
		b.put_u16(id); b.put_u16(j - i)
		i = j
	return b.data_array

## Inverse of encode: {dims, ids}, or {} for bytes that make no sense.
static func decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 7: return {}
	var b := StreamPeerBuffer.new(); b.data_array = bytes
	var dims := Vector3i(b.get_u8(), b.get_u8(), b.get_u8())
	var total := dims.x * dims.y * dims.z
	if total <= 0 or total > 262144: return {}
	var ids := PackedInt32Array()
	ids.resize(total)
	var at := 0
	while b.get_available_bytes() >= 4:
		var id := b.get_u16(); var run := b.get_u16()
		if at + run > total: return {}
		for k in run: ids[at + k] = id
		at += run
	if at != total: return {}
	return {"dims": dims, "ids": ids}

## The occupied cells merged into boxes: [[min cell, size], ...]. Greedy: along x, then z, then y.
static func boxes(dims: Vector3i, ids: PackedInt32Array) -> Array:
	var used := PackedByteArray()
	used.resize(ids.size())
	var out := []
	for y in dims.y:
		for z in dims.z:
			for x in dims.x:
				var i0 := x + dims.x * (z + dims.z * y)
				if ids[i0] == 0 or used[i0] == 1: continue
				var nx := 1
				while x + nx < dims.x and ids[i0 + nx] != 0 and used[i0 + nx] == 0: nx += 1
				var nz := 1
				while z + nz < dims.z and _row_free(ids, used, dims, x, y, z + nz, nx): nz += 1
				var ny := 1
				while y + ny < dims.y and _slab_free(ids, used, dims, x, y + ny, z, nx, nz): ny += 1
				for yy in ny:
					for zz in nz:
						for xx in nx: used[index(Vector3i(x + xx, y + yy, z + zz), dims)] = 1
				out.append([Vector3i(x, y, z), Vector3i(nx, ny, nz)])
	return out

static func _row_free(ids: PackedInt32Array, used: PackedByteArray, dims: Vector3i, x: int, y: int, z: int, n: int) -> bool:
	var i := index(Vector3i(x, y, z), dims)
	for k in n: if ids[i + k] == 0 or used[i + k] == 1: return false
	return true

static func _slab_free(ids: PackedInt32Array, used: PackedByteArray, dims: Vector3i, x: int, y: int, z: int, nx: int, nz: int) -> bool:
	for zz in nz: if not _row_free(ids, used, dims, x, y, z + zz, nx): return false
	return true

## Collision shapes for a body whose origin is the centre of the grid.
static func shapes(dims: Vector3i, ids: PackedInt32Array) -> Array[CollisionShape3D]:
	var out: Array[CollisionShape3D] = []
	var half := Vector3(dims) * 0.5
	for bx: Array in boxes(dims, ids):
		var lo: Vector3i = bx[0]; var sz: Vector3i = bx[1]
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new(); box.size = Vector3(sz)
		cs.shape = box
		cs.position = Vector3(lo) + Vector3(sz) * 0.5 - half
		out.append(cs)
	return out

## The material that most cells have, and the mass in kg (a fifth of the solid mass: pieces are rubble, not ingots).
static func material_of(ids: PackedInt32Array) -> Dictionary:
	var count := {}
	var kg := 0.0
	var n := 0
	for id in ids:
		if id == 0: continue
		var m: int = BlockTable.mat[id]
		count[m] = int(count.get(m, 0)) + 1
		kg += Materials.density[m]
		n += 1
	var best := 0; var best_n := -1
	for m: int in count:
		if int(count[m]) > best_n: best = m; best_n = int(count[m])
	return {"mat": best, "mass": clampf(kg * 0.2, 20.0, 30000.0), "cells": n}

## The render mesh of the grid, built by the chunk mesher so tiles, ambient occlusion and glass match the world. Positions
## start at the grid's minimum corner (the body shifts it by half the dims). Surfaces: opaque, cutout, blended.
static func mesh(dims: Vector3i, ids: PackedInt32Array) -> ArrayMesh:
	var grid := Vector3i((dims.x + 15) / 16, (dims.y + 15) / 16, (dims.z + 15) / 16)
	var chunks := {}
	for y in dims.y:
		for z in dims.z:
			for x in dims.x:
				var id := ids[x + dims.x * (z + dims.z * y)]
				if id == 0: continue
				var key := Vector3i(x >> 4, y >> 4, z >> 4)
				var arr: PackedInt32Array = chunks.get(key, PackedInt32Array())
				if arr.is_empty(): arr.resize(VoxelCodec.CHUNK_BYTES)
				arr[(y & 15) * 256 + (z & 15) * 16 + (x & 15)] = id
				chunks[key] = arr
	var merged: Array[ChunkMesher.Buf] = [ChunkMesher.Buf.new(), ChunkMesher.Buf.new(), ChunkMesher.Buf.new()]
	for key: Vector3i in chunks:
		var src := []
		for dy in range(-1, 2):
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					var k := key + Vector3i(dx, dy, dz)
					src.append(chunks.get(k, PackedInt32Array()) if k.x >= 0 and k.y >= 0 and k.z >= 0 and k.x < grid.x and k.y < grid.y and k.z < grid.z else PackedInt32Array())
		var out := ChunkMesher.build(ChunkMesher.make_pad(src), true)
		var origin := Vector3(key * CHUNK)
		for k in 3:
			var b: ChunkMesher.Buf = out.bufs[k]
			if b.pos.is_empty(): continue
			var m := merged[k]
			var at := m.pos.size()
			for p in b.pos: m.pos.append(p + origin)
			m.nrm.append_array(b.nrm); m.col.append_array(b.col); m.uv.append_array(b.uv); m.uv2.append_array(b.uv2)
			for i in b.idx: m.idx.append(i + at)
	var mats: Array[ShaderMaterial] = BlockAtlas.materials()
	var am := ArrayMesh.new()
	for k in 3:
		if merged[k].pos.is_empty(): continue
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, merged[k].arrays())
		am.surface_set_material(am.get_surface_count() - 1, mats[k])
	return am

## The grid orientation nearest to `b` (each column becomes a signed axis), or null when it is tilted more than
## `max_deg` from it or two columns pick the same axis.
static func nearest_grid(b: Basis, max_deg := 22.0) -> Variant:
	var cols := [b.x.normalized(), b.y.normalized(), b.z.normalized()]
	var axes: Array[Vector3] = []
	var used := {}
	var cos_min := cos(deg_to_rad(max_deg))
	for c: Vector3 in cols:
		var ax := 0
		for i in 3: if absf(c[i]) > absf(c[ax]): ax = i
		if used.has(ax) or absf(c[ax]) < cos_min: return null
		used[ax] = true
		var v := Vector3.ZERO
		v[ax] = 1.0 if c[ax] > 0.0 else -1.0
		axes.append(v)
	var r := Basis(axes[0], axes[1], axes[2])
	return r if absf(r.determinant() - 1.0) < 0.01 else null
