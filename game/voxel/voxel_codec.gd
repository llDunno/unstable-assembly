class_name VoxelCodec
extends RefCounted
## Chunk encoding for the network and the save file. A chunk is 4096 bytes (16^3 cells, index y * 256 + z * 16 + x)
## plus an optional palette: without a palette a byte is the block id; with one, a byte indexes `pal` (global 16 bit
## ids, pal[0] is always air, at most 256 entries). An empty array means all air.

const CHUNK_BYTES := 4096
const MAGIC := "BYVX"
const FORMAT := 2          ## 1 = byte ids only (still readable, still written when no chunk needs a palette)

enum {EMPTY, UNIFORM, PACKED, PALETTE, UNIFORM16}

## Appends one chunk to `out` (used by the wire form, region files and save files).
static func pack(out: PackedByteArray, data: PackedByteArray, pal: PackedInt32Array) -> void:
	if data.is_empty() or data.count(0) == CHUNK_BYTES:
		out.append(EMPTY); return
	if data.count(data[0]) == CHUNK_BYTES:
		var id := data[0] if pal.is_empty() else pal[data[0]]
		if id < 256: out.append(UNIFORM); out.append(id)
		else: out.append(UNIFORM16); out.append(id & 255); out.append(id >> 8)
		return
	if pal.is_empty():
		out.append(PACKED)
	else:
		out.append(PALETTE); out.append(pal.size() - 1)
		for id in pal: out.append(id & 255); out.append(id >> 8)
	out.append_array(data)

## Reads one chunk at raw[p]. Returns [data, pal, next position] or null. remap: stored id -> current id (empty = same).
static func unpack(raw: PackedByteArray, p: int, remap := PackedInt32Array()) -> Variant:
	if p >= raw.size(): return null
	var t := raw[p]; p += 1
	var data := PackedByteArray()
	var pal := PackedInt32Array()
	match t:
		EMPTY: return [data, pal, p]
		UNIFORM, UNIFORM16:
			var id := 0
			if t == UNIFORM:
				if p >= raw.size(): return null
				id = raw[p]; p += 1
			else:
				if p + 2 > raw.size(): return null
				id = raw[p] | (raw[p + 1] << 8); p += 2
			if not remap.is_empty(): id = remap[id] if id < remap.size() else 0
			if id == 0: return [data, pal, p]
			data.resize(CHUNK_BYTES)
			if id < 256: data.fill(id)
			else: data.fill(1); pal = PackedInt32Array([0, id])
			return [data, pal, p]
		PACKED:
			if p + CHUNK_BYTES > raw.size(): return null
			data = raw.slice(p, p + CHUNK_BYTES); p += CHUNK_BYTES
			if not remap.is_empty():
				var top := 0
				for b in data: if b > top: top = b
				pal.resize(top + 1)
				for i in top + 1: pal[i] = remap[i] if i < remap.size() else 0
				pal[0] = 0
			return [data, pal, p]
		PALETTE:
			if p >= raw.size(): return null
			var n := raw[p] + 1; p += 1
			if p + n * 2 + CHUNK_BYTES > raw.size(): return null
			pal.resize(n)
			for i in n:
				var id := raw[p] | (raw[p + 1] << 8); p += 2
				pal[i] = (remap[id] if id < remap.size() else 0) if not remap.is_empty() else id
			pal[0] = 0
			data = raw.slice(p, p + CHUNK_BYTES); p += CHUNK_BYTES
			return [data, pal, p]
	return null

## Wire form of one chunk: the packed chunk, deflated when it carries data.
static func encode(data: PackedByteArray, pal := PackedInt32Array()) -> PackedByteArray:
	var raw := PackedByteArray()
	pack(raw, data, pal)
	if raw.size() <= 3: return raw
	var out := PackedByteArray()
	out.append(raw[0] | 0x80)   # high bit: the rest is deflated
	out.append_array(raw.slice(1).compress(FileAccess.COMPRESSION_DEFLATE))
	return out

## Inverse of encode(): [data, pal], or null when the bytes are malformed.
static func decode_full(bytes: PackedByteArray) -> Variant:
	if bytes.is_empty(): return null
	var raw := bytes
	if bytes[0] & 0x80:
		var inflated := bytes.slice(1).decompress_dynamic(CHUNK_BYTES + 520, FileAccess.COMPRESSION_DEFLATE)
		if inflated.is_empty(): return null
		raw = PackedByteArray([bytes[0] & 0x7f])
		raw.append_array(inflated)
	var r: Variant = unpack(raw, 0)
	if r == null: return null
	return [r[0], r[1]]

## Chunk bytes only; null for palette chunks (use decode_full).
static func decode(bytes: PackedByteArray) -> Variant:
	var r: Variant = decode_full(bytes)
	if r == null or not (r[1] as PackedInt32Array).is_empty(): return null
	return r[0]

## Number of non-air cells.
static func solid_count(data: PackedByteArray) -> int:
	return 0 if data.is_empty() else CHUNK_BYTES - data.count(0)

## Save file: magic, format, size, block keys (so ids survive catalog changes), compressed cells.
## chunks: Array of chunk byte arrays in index order (y, z, x); pals: matching palettes (or empty array).
static func write_file(path: String, size: Vector3i, keys: Array, chunks: Array, pals := []) -> Error:
	var any_pal := false
	for p in pals: if not (p as PackedInt32Array).is_empty(): any_pal = true
	var raw := PackedByteArray()
	if any_pal:
		for i in chunks.size(): pack(raw, chunks[i], pals[i] if i < pals.size() else PackedInt32Array())
	else:
		var zero := PackedByteArray(); zero.resize(CHUNK_BYTES)
		for c: PackedByteArray in chunks: raw.append_array(zero if c.is_empty() else c)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null: return FileAccess.get_open_error()
	f.store_buffer(MAGIC.to_utf8_buffer())
	f.store_16(2 if any_pal else 1); f.store_16(size.x); f.store_16(size.y); f.store_16(size.z)
	f.store_pascal_string(JSON.stringify(keys))
	f.store_32(raw.size())
	f.store_buffer(raw.compress(FileAccess.COMPRESSION_ZSTD))
	f.close()
	return OK

## Returns {chunks: Array[PackedByteArray], pals: Array[PackedInt32Array]} with ids remapped to the current catalog,
## or {error: Error}. Reads formats 1 and 2.
static func read_file(path: String, size: Vector3i) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return {"error": FileAccess.get_open_error()}
	if f.get_buffer(4).get_string_from_utf8() != MAGIC: return {"error": ERR_FILE_UNRECOGNIZED}
	var fmt := f.get_16()
	if fmt > FORMAT or fmt < 1: return {"error": ERR_FILE_UNRECOGNIZED}
	if Vector3i(f.get_16(), f.get_16(), f.get_16()) != size: return {"error": ERR_INVALID_DATA}
	var keys: Variant = JSON.parse_string(f.get_pascal_string())
	var raw_size := f.get_32()
	if not keys is Array or f.eof_reached(): return {"error": ERR_FILE_CORRUPT}
	if fmt == 1 and raw_size % CHUNK_BYTES != 0: return {"error": ERR_FILE_CORRUPT}
	var raw := f.get_buffer(f.get_length() - f.get_position()).decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != raw_size: return {"error": ERR_FILE_CORRUPT}
	var remap := PackedInt32Array(); remap.resize(maxi(keys.size(), 1))
	var identity := true
	for i in keys.size():
		remap[i] = Registry.block_id(str(keys[i]))
		if remap[i] != i: identity = false
	if identity: remap = PackedInt32Array()
	var chunks: Array[PackedByteArray] = []
	var pals: Array[PackedInt32Array] = []
	if fmt == 1:
		for i in raw_size / CHUNK_BYTES:
			var c := raw.slice(i * CHUNK_BYTES, (i + 1) * CHUNK_BYTES)
			var pal := PackedInt32Array()
			if c.count(0) == CHUNK_BYTES: c = PackedByteArray()
			elif not identity:
				var top := 0
				for b in c: if b > top: top = b
				pal.resize(top + 1)
				for j in top + 1: pal[j] = remap[j] if j < remap.size() else 0
				pal[0] = 0
			chunks.append(c); pals.append(pal)
	else:
		var p := 0
		while p < raw.size():
			var r: Variant = unpack(raw, p, remap)
			if r == null: return {"error": ERR_FILE_CORRUPT}
			chunks.append(r[0]); pals.append(r[1]); p = r[2]
	return {"chunks": chunks, "pals": pals}
