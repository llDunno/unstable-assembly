class_name RegionStore
extends RefCounted
## On-disk store of edited world columns for streamed (large) worlds. A column is 16 x 16 blocks over the full
## height. 8 x 8 columns share one region file `r.<rx>.<rz>.byr` (magic, format, height in chunks, block key table, an
## offset table, one zstd blob per column). Only columns that differ from the generator are stored. Writes go to a
## temporary file that replaces the old one (the old one is kept as `.bak` until the swap is done and is used when the
## main file is missing), so a crash never leaves a half-written region. All methods are thread safe.

const MAGIC := "BYRG"
const FORMAT := 1
const REG := 8
const ENTRIES := 64
const CB := VoxelCodec.CHUNK_BYTES

var dir := ""
var ny := 3
var cols_x := 1               ## columns along x, for the column key ck = cz * cols_x + cx
var keys: Array = []
var _mutex := Mutex.new()
var _pending := {}            ## ck -> encoded column not yet written
var _remap := PackedByteArray()
var _identity := true
var writes := 0

func _init(p_dir: String, p_ny: int, p_cols_x: int) -> void:
	dir = p_dir; ny = p_ny; cols_x = p_cols_x
	DirAccess.make_dir_recursive_absolute(dir)
	for b in Registry.blocks: keys.append(b.key)

func path_of(rx: int, rz: int) -> String: return dir.path_join("r.%d.%d.byr" % [rx, rz])

func _region_of(ck: int) -> Vector2i:
	var cx := ck % cols_x; var cz := ck / cols_x
	return Vector2i(cx >> 3, cz >> 3)

func _entry_of(ck: int) -> int:
	var cx := ck % cols_x; var cz := ck / cols_x
	return (cz & 7) * REG + (cx & 7)

# --- column codec ----------------------------------------------------------------------------------

## chunks: ny data arrays with their palettes (empty = identity), extras: other systems' data for this region.
## Blob: u32 raw size, u32 extras size (0 = none), u32 length of the zstd chunk data, zstd chunk data, zstd extras.
static func encode_column(chunks: Array, pals: Array, extras := {}) -> PackedByteArray:
	var raw := PackedByteArray()
	for i in chunks.size(): VoxelCodec.pack(raw, chunks[i], pals[i] if i < pals.size() else PackedInt32Array())
	var z := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var ex := var_to_bytes(extras) if not extras.is_empty() else PackedByteArray()
	var out := PackedByteArray()
	out.resize(12); out.encode_u32(0, raw.size()); out.encode_u32(4, ex.size()); out.encode_u32(8, z.size())
	out.append_array(z)
	if not ex.is_empty(): out.append_array(ex.compress(FileAccess.COMPRESSION_ZSTD))
	return out

## Inverse; remap translates stored block ids to the current catalog (empty = identity).
## Returns {chunks, pals, extras} or null when malformed.
static func decode_column(blob: PackedByteArray, count: int, remap := PackedInt32Array()) -> Variant:
	if blob.size() < 13: return null
	var raw_size := blob.decode_u32(0); var ex_size := blob.decode_u32(4); var zlen := blob.decode_u32(8)
	if raw_size == 0 or raw_size > count * (CB + 600) or 12 + zlen > blob.size() or ex_size > 1 << 24: return null
	var raw := blob.slice(12, 12 + zlen).decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != raw_size: return null
	var chunks: Array = []; var pals: Array = []
	var p := 0
	for i in count:
		var r: Variant = VoxelCodec.unpack(raw, p, remap)
		if r == null: return null
		chunks.append(r[0]); pals.append(r[1]); p = r[2]
	var extras := {}
	if ex_size > 0:
		var eb := blob.slice(12 + zlen).decompress(ex_size, FileAccess.COMPRESSION_ZSTD)
		var v: Variant = bytes_to_var(eb) if eb.size() == ex_size else null
		if v is Dictionary: extras = v
	return {"chunks": chunks, "pals": pals, "extras": extras}

# --- files ------------------------------------------------------------------------------------------

func _file_for(rx: int, rz: int) -> String:
	var p := path_of(rx, rz)
	if FileAccess.file_exists(p): return p
	if FileAccess.file_exists(p + ".bak"): return p + ".bak"
	return ""

## Reads the header; returns {entries: Array of [off, len] (64), remap: PackedByteArray} or {}.
func _header(f: FileAccess) -> Dictionary:
	if f.get_buffer(4).get_string_from_utf8() != MAGIC: return {}
	if f.get_16() > FORMAT: return {}
	if f.get_16() != ny: return {}
	var fk: Variant = JSON.parse_string(f.get_pascal_string())
	if not fk is Array: return {}
	var ent: Array = []
	for i in ENTRIES: ent.append([f.get_32(), f.get_32()])
	var remap := PackedInt32Array(); remap.resize(maxi((fk as Array).size(), 1))
	var ident := true
	for i in (fk as Array).size():
		remap[i] = Registry.block_id(str(fk[i]))
		if remap[i] != i: ident = false
	return {"entries": ent, "remap": PackedInt32Array() if ident else remap}

## The stored column ck as {chunks, pals, extras}, or null when it was never saved (generate it instead).
func read_column(ck: int) -> Variant:
	_mutex.lock()
	var pend: Variant = _pending.get(ck)
	if pend != null:
		_mutex.unlock()
		return decode_column(pend, ny)
	var r := _region_of(ck)
	var fp := _file_for(r.x, r.y)
	var out: Variant = null
	if fp != "":
		var f := FileAccess.open(fp, FileAccess.READ)
		if f != null:
			var h := _header(f)
			if not h.is_empty():
				var e: Array = h.entries[_entry_of(ck)]
				if e[1] > 0:
					f.seek(e[0])
					var blob := f.get_buffer(e[1])
					out = decode_column(blob, ny, h.remap)
			f.close()
	_mutex.unlock()
	return out

## Queue a column for the next flush (it stays readable meanwhile).
func put_column(ck: int, chunks: Array, pals: Array, extras := {}) -> void:
	var blob := encode_column(chunks, pals, extras)
	_mutex.lock(); _pending[ck] = blob; _mutex.unlock()

func pending_count() -> int:
	_mutex.lock(); var n := _pending.size(); _mutex.unlock(); return n

## Writes pending columns, at most `max_regions` region files per call. Returns the regions written.
func flush(max_regions := 1000000) -> int:
	_mutex.lock()
	var groups := {}
	for ck: int in _pending:
		var r := _region_of(ck)
		var g: Dictionary = groups.get_or_add(r, {})
		g[ck] = _pending[ck]
	var done := 0
	for r: Vector2i in groups:
		if done >= max_regions: break
		if _write_region(r, groups[r]):
			for ck: int in groups[r]: _pending.erase(ck)
			done += 1
	_mutex.unlock()
	return done

func _write_region(r: Vector2i, updates: Dictionary) -> bool:
	var blobs: Array = []
	for i in ENTRIES: blobs.append(PackedByteArray())
	var fp := _file_for(r.x, r.y)
	var old_remap := PackedInt32Array()
	if fp != "":
		var f := FileAccess.open(fp, FileAccess.READ)
		if f != null:
			var h := _header(f)
			if not h.is_empty():
				for i in ENTRIES:
					var e: Array = h.entries[i]
					if e[1] > 0:
						f.seek(e[0]); blobs[i] = f.get_buffer(e[1])
				if not h.remap.is_empty():  # stored under an older block catalog: decode and re-encode below
					old_remap = h.remap
			f.close()
	if not old_remap.is_empty():
		for i in ENTRIES:
			if blobs[i].is_empty(): continue
			var d: Variant = decode_column(blobs[i], ny, old_remap)
			blobs[i] = encode_column(d.chunks, d.pals, d.extras) if d != null else PackedByteArray()
	for ck: int in updates: blobs[_entry_of(ck)] = updates[ck]
	var path := path_of(r.x, r.y)
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null: return false
	f.store_buffer(MAGIC.to_utf8_buffer())
	f.store_16(FORMAT); f.store_16(ny)
	var ks := JSON.stringify(keys)
	f.store_pascal_string(ks)
	var off := 4 + 2 + 2 + 4 + ks.to_utf8_buffer().size() + ENTRIES * 8
	for i in ENTRIES:
		f.store_32(off if not blobs[i].is_empty() else 0); f.store_32(blobs[i].size())
		off += blobs[i].size()
	for i in ENTRIES: if not blobs[i].is_empty(): f.store_buffer(blobs[i])
	f.flush()
	f.close()
	var bak := path + ".bak"
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(bak): DirAccess.remove_absolute(bak)
		DirAccess.rename_absolute(path, bak)
	if DirAccess.rename_absolute(tmp, path) != OK: return false
	if FileAccess.file_exists(bak): DirAccess.remove_absolute(bak)
	writes += 1
	return true

# --- world meta ---------------------------------------------------------------------------------------

func read_meta() -> Dictionary:
	var p := dir.path_join("meta.json")
	if not FileAccess.file_exists(p): return {}
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	return v if v is Dictionary else {}

func write_meta(m: Dictionary) -> void:
	var f := FileAccess.open(dir.path_join("meta.json"), FileAccess.WRITE)
	if f != null: f.store_string(JSON.stringify(m)); f.close()
