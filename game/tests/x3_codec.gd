extends Node
## X3 codec, signatures, limits and hostile input. ./gd run -- --no-ui --no-save --test=res://tests/x3_codec.gd
var _fails := 0

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

static func hat() -> Dictionary:
	return {"v": 1, "name": "Test Hat", "point": "head_top", "wobble": 0, "based_on": "", "roles": ["main", "trim"],
		"recipe": {"v": 1, "vars": {}, "mat": 2, "nid": 3, "features": [{"id": 1, "type": "cylinder", "p": {"pos": [0, 0.05, 0], "size": [0.4, 0.2, 0.4], "c": 1}},
			{"id": 2, "type": "box", "p": {"pos": [0, -0.05, 0.1], "size": [0.3, 0.02, 0.3], "c": 2}}]}}

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): print("[test] FAIL timeout"); get_tree().quit(1))
	var item := hat()
	var r := ItemCodec.from_variant(item)
	_check(r.ok, "a simple hat validates (%s)" % r.reason)
	_check(r.tris == 60, "triangle count is 60 (%d)" % r.tris)
	var id1 := ItemCodec.id_of(r.item)
	var item2 := hat(); item2.recipe.features[0].p.size = [0.4, 0.2000001, 0.4]
	_check(ItemCodec.id_of(ItemCodec.from_variant(item2).item) == id1, "an edit below 4 decimals keeps the id")
	var item3 := hat(); item3.recipe.features[0].p.size = [0.4, 0.21, 0.4]
	_check(ItemCodec.id_of(ItemCodec.from_variant(item3).item) != id1, "a real edit changes the id")
	var bytes := ItemCodec.encode(r.item)
	_check(bytes.size() > 14 and bytes.size() < 1200, "file is %d bytes" % bytes.size())
	var back := ItemCodec.decode(bytes)
	_check(back.ok and back.id == id1, "file round trip keeps the id")
	var code := ItemCodec.to_code(r.item)
	_check(code.begins_with("W1:") and code.length() < ItemCodec.CODE_ADVISE, "code is %d characters" % code.length())
	var cb := ItemCodec.from_code(code)
	_check(cb.ok and cb.id == id1, "code round trip keeps the id")
	_check(ItemCodec.from_code("  " + code.substr(0, 20) + "\n  " + code.substr(20) + "\n").ok, "a code wrapped over lines still reads")
	_check(ItemCodec.number_text(0.1 + 0.2) == "0.3" and ItemCodec.number_text(2.0) == "2" and ItemCodec.number_text(-0.00001) == "0", "numbers are written the same way everywhere")

	# signatures
	_check(not MakerKey.has_key(), "no maker key yet")
	var t0 := Time.get_ticks_msec()
	_check(MakerKey.create(), "maker key created in %d ms" % (Time.get_ticks_msec() - t0))
	var signed := MakerKey.sign_item(r.item, "Ada Works")
	var sr := ItemCodec.from_code(ItemCodec.to_code(signed))
	_check(sr.ok and sr.signed and sr.id == id1, "a signed item decodes and keeps the id (%s)" % sr.reason)
	var scode := ItemCodec.to_code(signed)
	_check(scode.length() < 2500, "signed code is %d characters" % scode.length())
	var tag := MakerKey.tag_of(signed.maker_key)
	_check(tag.text.length() == 4, "maker tag %s" % tag.text)
	var tamper := signed.duplicate(true); tamper.maker_name = "Eve Works"
	_check(not ItemCodec.from_variant(tamper).ok, "changing the maker name breaks the signature")
	tamper = signed.duplicate(true); tamper.recipe.features[0].p.pos = [0, 0.06, 0]
	_check(not ItemCodec.from_variant(tamper).ok, "changing the shape breaks the signature")
	tamper = signed.duplicate(true); tamper.sig = tamper.sig.substr(0, 100) + "AAAA" + tamper.sig.substr(104)
	_check(not ItemCodec.from_variant(tamper).ok, "a damaged signature is refused")
	tamper = signed.duplicate(true); tamper.erase("sig")
	_check(not ItemCodec.from_variant(tamper).ok, "a maker key without a signature is refused")
	var other := without_keys(signed)
	_check(ItemCodec.from_variant(other).ok and ItemCodec.id_of(other) == id1, "removing the signature gives the same unsigned item")
	var remix := hat(); remix.based_on = id1
	_check(ItemCodec.from_variant(remix).ok and ItemCodec.id_of(remix) != id1, "a remix has its own id and keeps based_on")

	# rules, one by one
	var cases := {
		"unknown key": func(d): d.extra = 1,
		"unknown point": func(d): d.point = "elbow",
		"hand point": func(d): d.point = "hand_l",
		"bad name": func(d): d.name = "Bad<name>",
		"long name": func(d): d.name = "x".repeat(25),
		"empty recipe": func(d): d.recipe.features = [],
		"mesh_import": func(d): d.recipe.features[0].type = "mesh_import",
		"unknown type": func(d): d.recipe.features[0].type = "script",
		"too big for the box": func(d): d.recipe.features[0].p.size = [1.9, 0.2, 0.4],
		"huge number": func(d): d.recipe.features[0].p.pos = [0, 1.0e12, 0],
		"nan": func(d): d.recipe.features[0].p.pos = [0, NAN, 0],
		"bad color": func(d): d.recipe.features[0].p.c = 99,
		"bad role": func(d): d.roles = ["glow"],
		"role index": func(d): d.roles = ["main", "main", "main", "main"],
		"wobble": func(d): d.wobble = 2,
		"image text": func(d): d.recipe.features[0].p.image = "data:image/png;base64,AAAA",
		"version": func(d): d.v = 2,
		"based_on": func(d): d.based_on = "xyz",
		"too many triangles": func(d): d.recipe.features = range(9).map(func(i): return {"id": i, "type": "torus", "p": {"size": [0.1, 0.1, 0.1]}}),
		"too many features": func(d): d.recipe.features = range(65).map(func(i): return {"id": i, "type": "box", "p": {"size": [0.01, 0.01, 0.01]}}),
		"forge feature without a kernel": func(d): d.recipe.features.append({"id": 3, "type": "extrude", "p": {"depth": 0.1}}),
	}
	for k in cases:
		var d := hat()
		cases[k].call(d)
		var res := ItemCodec.from_variant(d)
		_check(not res.ok, "refused: %s -> %s" % [k, res.reason])

	# hostile files and codes
	var bomb := PackedByteArray(); bomb.resize(ItemCodec.MAX_RAW + 5000)
	var packed := bomb.compress(FileAccess.COMPRESSION_ZSTD)
	var evil := PackedByteArray(); evil.append_array("WEAR".to_ascii_buffer()); evil.append(1); evil.resize(9); evil.encode_u32(5, ItemCodec.MAX_RAW + 5000); evil.append_array(packed)
	evil = with_crc(evil)
	_check(not ItemCodec.decode(evil).ok, "a decompression bomb is refused: %s" % ItemCodec.decode(evil).reason)
	var lie := bytes.duplicate(); lie.encode_u32(5, 40); lie = with_crc(lie.slice(0, lie.size() - 4))
	_check(not ItemCodec.decode(lie).ok, "a file that lies about its size is refused")
	var flip := bytes.duplicate(); flip[12] ^= 0x55
	_check(not ItemCodec.decode(flip).ok, "a flipped byte fails the checksum")
	_check(not ItemCodec.decode(PackedByteArray()).ok and not ItemCodec.decode(PackedByteArray([1, 2, 3])).ok, "empty and tiny files are refused")
	var nest := "[".repeat(400) + "]".repeat(400)
	_check(not ItemCodec.from_json_bytes(nest.to_utf8_buffer()).ok, "deeply nested JSON is refused")
	_check(not ItemCodec.from_json_bytes(PackedByteArray([0xff, 0xfe, 0x7b])).ok, "invalid UTF-8 is refused")
	_check(not ItemCodec.from_json_bytes("{\"v\":1,".to_utf8_buffer()).ok, "truncated JSON is refused")
	_check(not ItemCodec.from_code("W1:" + "A".repeat(30000)).ok, "an over-long code is refused")
	_check(not ItemCodec.from_code("W1:!!!!").ok and not ItemCodec.from_code("hello").ok and not ItemCodec.from_code("").ok, "garbage codes are refused")
	_check(not ItemCodec.from_code(code.substr(0, code.length() - 9)).ok, "a cut-off code is refused")
	var big := hat(); big.name = "Big Hat"
	for i in 12: big.recipe.features.append({"id": 10 + i, "type": "box", "p": {"pos": [0, 0, 0], "size": [0.1 + i * 0.001, 0.1, 0.1], "c": 1}})
	_check(ItemCodec.from_variant(big).ok, "a bigger hat with 14 features validates")
	_check(BuiltinItems.all().size() == 14, "all 14 built-in items validate (%d)" % BuiltinItems.all().size())
	# shape signature
	var sa := ItemMesh.occupancy(r.item)
	var jiggle := hat(); jiggle.recipe.features[0].p.size = [0.402, 0.2, 0.4]
	var sb := ItemMesh.occupancy(ItemCodec.from_variant(jiggle).item)
	var far := hat(); far.point = "back"; far.recipe.features = [{"id": 1, "type": "box", "p": {"size": [0.9, 0.9, 0.3]}}]
	var sc := ItemMesh.occupancy(ItemCodec.from_variant(far).item)
	_check(ItemMesh.similarity(sa, sb) > 0.95, "a one-number edit keeps the shape signature (%.3f)" % ItemMesh.similarity(sa, sb))
	_check(ItemMesh.similarity(sa, sc) < 0.5, "a different shape does not match (%.3f)" % ItemMesh.similarity(sa, sc))
	_signatures()
	print("[test] ", "PASS" if _fails == 0 else "FAIL", " x3_codec")
	get_tree().quit(1 if _fails else 0)

func _sim(a: Dictionary, b: Dictionary) -> float:
	return ItemMesh.similarity(ItemMesh.occupancy(ItemCodec.from_variant(a).item), ItemMesh.occupancy(ItemCodec.from_variant(b).item))

## What the shape signature catches and what it does not (see docs/SHARING.md).
func _signatures() -> void:
	var base := hat()
	var moved := hat(); for f in moved.recipe.features: f.p.pos[0] += 0.05
	var bigger := hat()
	for f in bigger.recipe.features:
		f.p.pos = [f.p.pos[0] * 1.1, f.p.pos[1] * 1.1, f.p.pos[2] * 1.1]
		f.p.size = [f.p.size[0] * 1.1, f.p.size[1] * 1.1, f.p.size[2] * 1.1]
	var turned := hat(); for f in turned.recipe.features: f.p.rot = [0, 8, 0]
	var nudged := hat(); nudged.recipe.features[0].p.size = [0.4, 0.21, 0.4]
	var m := ShareLists.MATCH
	_check(_sim(base, moved) >= m, "a copy moved by 5 cm still matches (%.3f)" % _sim(base, moved))
	_check(_sim(base, bigger) >= m, "a copy 10 percent bigger still matches (%.3f)" % _sim(base, bigger))
	_check(_sim(base, turned) >= m, "a copy turned by 8 degrees still matches (%.3f)" % _sim(base, turned))
	_check(_sim(base, nudged) >= m, "a copy with one size changed by a centimetre still matches (%.3f)" % _sim(base, nudged))
	var other := hat(); other.name = "Cone"; other.recipe.features = [{"id": 1, "type": "cone", "p": {"pos": [0, 0, 0], "size": [0.3, 0.5, 0.3], "c": 1}}]
	_check(_sim(base, other) < m, "a different hat does not match (%.3f)" % _sim(base, other))
	var tiny := hat(); tiny.recipe.features = [{"id": 1, "type": "box", "p": {"pos": [0, 0, 0], "size": [0.02, 0.02, 0.02], "c": 1}}]
	var tiny_sig := ItemMesh.occupancy(ItemCodec.from_variant(tiny).item)
	_check(tiny_sig.count(0) < tiny_sig.size(), "an item smaller than one grid cell still has a signature")
	var sheet := hat(); sheet.recipe.features = [{"id": 1, "type": "box", "p": {"pos": [0, 0, 0], "size": [0.5, 0.006, 0.5], "c": 1}}]
	var sheet_sig := ItemMesh.occupancy(ItemCodec.from_variant(sheet).item)
	_check(sheet_sig.count(0) < sheet_sig.size() - 8, "a 6 mm sheet has a signature (%d empty bytes)" % sheet_sig.count(0))
	var worst := hat(); worst.recipe.features = []
	for i in 64: worst.recipe.features.append({"id": i + 1, "type": "box", "p": {"pos": [0, 0, 0], "size": [0.6, 0.5, 0.6], "c": 1 % 60}})
	var wr := ItemCodec.from_variant(worst)
	var t0 := Time.get_ticks_msec()
	ItemMesh.occupancy(wr.item)
	_check(wr.ok and Time.get_ticks_msec() - t0 < 150, "64 overlapping boxes are sampled in %d ms" % (Time.get_ticks_msec() - t0))
	var spread := hat(); spread.recipe.features = []
	for i in 64: spread.recipe.features.append({"id": i + 1, "type": "box", "p": {"pos": [(i % 8) * 0.07 - 0.25, (i / 8) * 0.06 - 0.2, 0], "size": [0.07, 0.06, 0.3], "c": 1 % 60}})
	var sr := ItemCodec.from_variant(spread)
	t0 = Time.get_ticks_msec()
	ItemMesh.occupancy(sr.item)
	_check(sr.ok and Time.get_ticks_msec() - t0 < 100, "64 spread boxes are sampled in %d ms" % (Time.get_ticks_msec() - t0))
	# the sampler can run on a worker thread
	var holder := {}
	var tid := WorkerThreadPool.add_task(func(): holder["sig"] = ItemMesh.occupancy(wr.item))
	WorkerThreadPool.wait_for_task_completion(tid)
	_check(holder.get("sig", PackedByteArray()) == ItemMesh.occupancy(wr.item), "a worker thread gives the same signature")

static func without_keys(item: Dictionary) -> Dictionary:
	var d := item.duplicate(true)
	for k in ItemCodec.MAKER_FIELDS: d.erase(k)
	return d

static func with_crc(body: PackedByteArray) -> PackedByteArray:
	var out := body.duplicate()
	var crc := ItemCodec.crc32(out)
	out.append((crc >> 24) & 255); out.append((crc >> 16) & 255); out.append((crc >> 8) & 255); out.append(crc & 255)
	return out
