class_name ItemCodec
extends RefCounted
## Items as bytes, files and text codes (docs/WARDROBE.md section 4). Only this decoder ever reads an item: never
## Godot resource loading and never bytes_to_var.
##
## Canonical JSON: sorted keys, no whitespace, numbers rounded to 4 decimals and written without a trailing zero.
## Item id = SHA-256 of the canonical JSON of everything except maker_name, maker_key and sig.
## File: "WEAR" | format u8 | raw size u32 LE | zstd(canonical JSON with maker fields) | CRC-32 (big endian) of all before it.
## Code: "W1:" + base64url (no padding) of the file bytes.
const MAGIC := "WEAR"
const FORMAT := 1
const MAX_PACKED := 16384        ## compressed payload
const MAX_RAW := 131072          ## unpacked JSON
const CODE_PREFIX := "W1:"
const MAX_CODE_CHARS := 24000
const CODE_ADVISE := 1800        ## longer codes suggest a file instead
const MAKER_FIELDS: Array[String] = ["maker_name", "maker_key", "sig"]

static var _crc_table: PackedInt64Array

# --- canonical form and id ------------------------------------------------------------------------
static func canonical(v: Variant) -> String:
	var out := PackedStringArray()
	_canon(v, out)
	return "".join(out)

static func _canon(v: Variant, out: PackedStringArray) -> void:
	if v is Dictionary:
		var norm := {}
		for k: Variant in (v as Dictionary).keys(): norm[str(k)] = v[k]     ## text and StringName keys are the same key
		var keys: Array = norm.keys()
		keys.sort()
		out.append("{")
		for i in keys.size():
			if i > 0: out.append(",")
			out.append(JSON.stringify(keys[i]))
			out.append(":")
			_canon(norm[keys[i]], out)
		out.append("}")
	elif v is Array:
		out.append("[")
		for i in v.size():
			if i > 0: out.append(",")
			_canon(v[i], out)
		out.append("]")
	elif v is bool: out.append("true" if v else "false")
	elif v is int or v is float: out.append(number_text(float(v)))
	else: out.append(JSON.stringify(str(v)))

## 4 decimals, trailing zeros removed: 1.5 -> "1.5", 2.0 -> "2", -0.00001 -> "0".
static func number_text(x: float) -> String:
	var r := roundi(clampf(x, -1.0e9, 1.0e9) * 10000.0)
	if r == 0: return "0"
	var whole := absi(r) / 10000
	var frac := absi(r) % 10000
	var s := "-" if r < 0 else ""
	s += str(whole)
	if frac != 0: s += "." + ("%04d" % frac).rstrip("0")
	return s

static func without_maker(item: Dictionary) -> Dictionary:
	var d := item.duplicate(true)
	for k in MAKER_FIELDS: d.erase(k)
	return d

static func id_bytes_of(item: Dictionary) -> PackedByteArray:
	return canonical(without_maker(item)).sha256_buffer()

static func id_of(item: Dictionary) -> String: return id_bytes_of(item).hex_encode()

# --- encode -----------------------------------------------------------------------------------------
## Item dictionary (already checked) to file bytes; empty when over the size caps.
static func encode(item: Dictionary) -> PackedByteArray:
	var raw := canonical(item).to_utf8_buffer()
	if raw.size() > MAX_RAW: return PackedByteArray()
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	if packed.is_empty() or packed.size() > MAX_PACKED: return PackedByteArray()
	var out := PackedByteArray()
	out.append_array(MAGIC.to_ascii_buffer())
	out.append(FORMAT)
	out.resize(9)
	out.encode_u32(5, raw.size())
	out.append_array(packed)
	var crc := crc32(out)
	out.append((crc >> 24) & 255); out.append((crc >> 16) & 255); out.append((crc >> 8) & 255); out.append(crc & 255)
	return out

static func to_code(item: Dictionary) -> String:
	var b := encode(item)
	if b.is_empty(): return ""
	return CODE_PREFIX + Marshalls.raw_to_base64(b).replace("+", "-").replace("/", "_").trim_suffix("=").trim_suffix("=")

# --- decode -----------------------------------------------------------------------------------------
static func fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "item": {}, "id": "", "tris": 0, "aabb": AABB(), "signed": false}

## File bytes to {ok, reason, item, id, tris, aabb, signed}. Hostile input only ever yields ok = false.
static func decode(bytes: PackedByteArray, geometry := true) -> Dictionary:
	if bytes.size() < 14: return fail("not an item file")
	if bytes.size() > MAX_PACKED + 16: return fail("item file is larger than %d KB" % (MAX_PACKED / 1024))
	if bytes.slice(0, 4).get_string_from_ascii() != MAGIC: return fail("not an item file")
	if bytes[4] != FORMAT: return fail("this item file needs a newer game version")
	var n := bytes.size()
	var crc := (bytes[n - 4] << 24) | (bytes[n - 3] << 16) | (bytes[n - 2] << 8) | bytes[n - 1]
	if crc32(bytes.slice(0, n - 4)) != crc: return fail("the item file is damaged (checksum)")
	var raw_size := bytes.decode_u32(5)
	if raw_size < 2 or raw_size > MAX_RAW: return fail("unpacked size outside 2 bytes to %d KB" % (MAX_RAW / 1024))
	var raw := bytes.slice(9, n - 4).decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != raw_size: return fail("the item file is damaged (data)")
	return from_json_bytes(raw, geometry)

## Unpacked UTF-8 JSON to a checked item.
static func from_json_bytes(raw: PackedByteArray, geometry := true) -> Dictionary:
	if not utf8_ok(raw): return fail("not valid UTF-8 text")
	var text := raw.get_string_from_utf8()
	if not _depth_ok(text): return fail("nested deeper than %d levels" % ItemCheck.MAX_DEPTH)
	var json := JSON.new()
	if json.parse(text) != OK: return fail("not valid JSON")
	return from_variant(json.data, geometry)

## Any parsed value (from a file, a code or a network message) to a checked, normalised item.
static func from_variant(v: Variant, geometry := true) -> Dictionary:
	var chk := ItemCheck.check(v, geometry)
	if not chk.ok: return fail(chk.reason)
	var json := JSON.new()
	if json.parse(canonical(chk.item)) != OK: return fail("not valid JSON")
	chk = ItemCheck.check(json.data, geometry)
	if not chk.ok: return fail(chk.reason)
	var item: Dictionary = chk.item
	var id := id_of(item)
	var signed := item.has("sig")
	if signed and not MakerKey.verify(id, str(item.maker_name), str(item.maker_key), str(item.sig)): return fail("the maker's signature does not match this item")
	return {"ok": true, "reason": "", "item": item, "id": id, "tris": chk.tris, "aabb": chk.aabb, "signed": signed}

## Cheap scan before parsing: array and object nesting outside strings.
static func _depth_ok(text: String) -> bool:
	var depth := 0
	var in_str := false
	var esc := false
	for i in text.length():
		var c := text.unicode_at(i)
		if in_str:
			if esc: esc = false
			elif c == 92: esc = true
			elif c == 34: in_str = false
		elif c == 34: in_str = true
		elif c == 91 or c == 123:
			depth += 1
			if depth > ItemCheck.MAX_DEPTH + 2: return false
		elif c == 93 or c == 125: depth -= 1
	return true

static func from_code(text: String, geometry := true) -> Dictionary:
	var t := text.strip_edges()
	if t.length() > MAX_CODE_CHARS * 2: return fail("that text is too long to be an item code")
	t = t.replace(" ", "").replace("\n", "").replace("\r", "").replace("\t", "")
	if t.length() > MAX_CODE_CHARS: return fail("that text is too long to be an item code")
	if not t.begins_with(CODE_PREFIX): return fail("item codes start with W1:")
	var b64 := t.substr(CODE_PREFIX.length())
	if b64.length() < 8 or b64.length() % 4 == 1: return fail("the code is cut off or damaged")
	for c in b64:
		if c not in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_": return fail("the code holds a character that does not belong")
	b64 = b64.replace("-", "+").replace("_", "/")
	while b64.length() % 4 != 0: b64 += "="
	return decode(Marshalls.base64_to_raw(b64), geometry)

# --- CRC-32 (IEEE) -----------------------------------------------------------------------------------
static func crc32(data: PackedByteArray) -> int:
	if _crc_table.is_empty():
		_crc_table.resize(256)
		for i in 256:
			var c := i
			for _k in 8: c = (c >> 1) ^ 0xEDB88320 if (c & 1) == 1 else c >> 1
			_crc_table[i] = c
	var crc := 0xFFFFFFFF
	for b in data: crc = _crc_table[(crc ^ b) & 255] ^ (crc >> 8)
	return crc ^ 0xFFFFFFFF

static func sha256(data: PackedByteArray) -> PackedByteArray:
	var h := HashingContext.new(); h.start(HashingContext.HASH_SHA256)
	h.update(data)
	return h.finish()

## Strict UTF-8 check (no overlong forms, no surrogates, nothing above U+10FFFF), so the engine never prints a decode warning.
static func utf8_ok(b: PackedByteArray) -> bool:
	var i := 0
	var n := b.size()
	while i < n:
		var c := b[i]
		if c < 0x80: i += 1; continue
		var need := 0
		var min_cp := 0
		var cp := 0
		if c >= 0xC2 and c <= 0xDF: need = 1; min_cp = 0x80; cp = c & 0x1F
		elif c >= 0xE0 and c <= 0xEF: need = 2; min_cp = 0x800; cp = c & 0x0F
		elif c >= 0xF0 and c <= 0xF4: need = 3; min_cp = 0x10000; cp = c & 0x07
		else: return false
		if i + need >= n: return false
		for k in need:
			var d := b[i + 1 + k]
			if d & 0xC0 != 0x80: return false
			cp = (cp << 6) | (d & 0x3F)
		if cp < min_cp or cp > 0x10FFFF or (cp >= 0xD800 and cp <= 0xDFFF): return false
		i += need + 1
	return true
