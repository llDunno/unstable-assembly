extends Node
## X3 fuzz test, part 1 (no network): mutated item files, codes and JSON, random values, and hostile messages
## sent to the client handlers as if a malicious server had sent them. Seeded; pass --seed=N to replay a failure.
##   ./gd run -- --no-ui --no-save --test=res://tests/x3_fuzz.gd [--seed=N] [--rounds=N]
const U := preload("res://tests/x3_util.gd")
var _fails := 0
var _rng := RandomNumberGenerator.new()
var _accepted := 0
var _refused := 0

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): print("[test] FAIL timeout"); get_tree().quit(1))
	var seed_value := int(Config.args.get("seed", Time.get_ticks_usec() % 1000000))
	var rounds := int(Config.args.get("rounds", 1500))
	_rng.seed = seed_value
	print("[test] seed ", seed_value, " rounds ", rounds)
	MakerKey.create()
	var seeds: Array[PackedByteArray] = []
	var seed_items: Array[Dictionary] = [U.hat1(), MakerKey.sign_item(U.hat1(), "Fuzz Maker"), U.loud(), U.evil(), U.heavy()]
	for it in BuiltinItems.all(): seed_items.append(it)
	for d in seed_items:
		var r := ItemCodec.from_variant(d)
		seeds.append(ItemCodec.encode(r.item))
	var t0 := Time.get_ticks_msec()
	# 1. mutated files
	for i in rounds:
		var b := _mutate(seeds[_rng.randi() % seeds.size()])
		if _rng.randf() < 0.3: b = _mutate(b)
		_judge(ItemCodec.decode(b), "file")
	# 2. mutated codes
	for i in rounds:
		var code := ItemCodec.to_code(ItemCodec.from_variant(seed_items[_rng.randi() % seed_items.size()]).item)
		_judge(ItemCodec.from_code(_mutate_text(code)), "code")
	# 3. mutated JSON text
	for i in rounds:
		var text := ItemCodec.canonical(seed_items[_rng.randi() % seed_items.size()])
		_judge(ItemCodec.from_json_bytes(_mutate(text.to_utf8_buffer())), "json")
	# 4. structure edits and random values
	for i in rounds:
		var d: Dictionary = seed_items[_rng.randi() % seed_items.size()].duplicate(true)
		for k in _rng.randi_range(1, 3): _edit(d)
		_judge(ItemCodec.from_variant(d), "edit")
		_judge(ItemCodec.from_variant(_rand_value(0)), "value")
	_check(true, "no crash in %d decodes (%d accepted, %d refused) in %d ms" % [rounds * 5, _accepted, _refused, Time.get_ticks_msec() - t0])
	_check(_accepted > 20 and _refused > 1000, "both outcomes were exercised")
	# 5. lists
	var lists := ShareLists.new()
	for i in 300:
		var res := lists.merge_text(_mutate_text(JSON.stringify(_sample_lists())))
		if res.ok: _check_lists(lists)
	_check(lists.pinned.size() <= ShareLists.MAX_PINNED and lists.block_items.size() <= ShareLists.MAX_ITEMS, "list files cannot grow the lists past their caps")
	var own := ShareLists.new()   # the host's own saved file, with the server-only fields
	for i in 300:
		var res := own.merge_text(_mutate_text(JSON.stringify(_sample_lists(true))), true)
		if res.ok: _check_lists(own)
	_check(own.reports.size() <= ShareLists.MAX_REPORTS and own.auto_blocked.size() <= ShareLists.MAX_AUTO and own.hidden.size() <= ShareLists.MAX_ITEMS, "the host's own file cannot grow the server-only lists past their caps")
	for r: Dictionary in own.reports.values(): _check(r.by is Dictionary and r.mask is int and r.wearer is String and r.open is bool, "a loaded report has the right types")
	for u in own.restricted.keys(): _check(own.restricted[u] is int, "a restriction is a time")
	# 6. what a hostile server may send a client
	await _client_handlers()
	print("[test] ", "PASS" if _fails == 0 else "FAIL", " x3_fuzz seed ", seed_value)
	get_tree().quit(1 if _fails else 0)

func _judge(r: Dictionary, what: String) -> void:
	if not (r.has("ok") and r.has("reason") and r.has("item") and r.has("id")):
		_check(false, "%s: malformed result %s" % [what, str(r)]); return
	if not r.ok:
		_refused += 1
		if r.reason == "" or r.item.size() != 0: _check(false, "%s: refusal without reason or with an item" % what)
		return
	_accepted += 1
	var chk := ItemCheck.check(r.item)
	var again := ItemCodec.decode(ItemCodec.encode(r.item))
	var good: bool = chk.ok and r.id == ItemCodec.id_of(r.item) and again.ok and again.id == r.id and r.tris <= ItemCheck.MAX_TRIS and r.tris == chk.tris
	if not good: _check(false, "%s: an accepted item broke an invariant (%s)" % [what, str(r.item).substr(0, 200)])

func _mutate(src: PackedByteArray) -> PackedByteArray:
	var b := src.duplicate()
	if b.is_empty(): return b
	match _rng.randi() % 9:
		0: for k in _rng.randi_range(1, 4): b[_rng.randi() % b.size()] = _rng.randi() & 255
		1: b = b.slice(0, _rng.randi() % b.size())
		2:
			var at := _rng.randi() % b.size()
			var junk := PackedByteArray(); junk.resize(_rng.randi_range(1, 40))
			for j in junk.size(): junk[j] = _rng.randi() & 255
			b = b.slice(0, at) + junk + b.slice(at)
		3:
			var at2 := _rng.randi() % b.size()
			b = b.slice(0, at2) + b.slice(at2, mini(b.size(), at2 + _rng.randi_range(1, 60))) + b.slice(at2)
		4:
			var at3 := _rng.randi() % b.size()
			for k in mini(b.size() - at3, _rng.randi_range(1, 30)): b[at3 + k] = 0
		5: if b.size() >= 9: b.encode_u32(5, _rng.randi())
		6: if b.size() > 8: b[_rng.randi() % 5] = _rng.randi() & 255
		7:
			if b.size() > 4:
				b = b.slice(0, b.size() - 4)
				var crc := ItemCodec.crc32(b)
				b.append((crc >> 24) & 255); b.append((crc >> 16) & 255); b.append((crc >> 8) & 255); b.append(crc & 255)
		_: b = b.slice(_rng.randi() % b.size())
	return b

func _mutate_text(s: String) -> String:
	var chars := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_+/= :\n{}[]\"\\"
	var t := s
	for k in _rng.randi_range(1, 4):
		if t.is_empty(): break
		var at := _rng.randi() % t.length()
		match _rng.randi() % 4:
			0: t = t.substr(0, at) + chars[_rng.randi() % chars.length()] + t.substr(at + 1)
			1: t = t.substr(0, at)
			2: t = t.substr(0, at) + chars[_rng.randi() % chars.length()] + t.substr(at)
			_: t = t.substr(0, at) + t.substr(mini(t.length(), at + _rng.randi_range(1, 8)))
	return t

func _rand_scalar() -> Variant:
	match _rng.randi() % 14:
		0: return null
		1: return _rng.randi() % 2 == 0
		2: return _rng.randi_range(-100, 100)
		3: return 1 << _rng.randi_range(20, 62)
		4: return _rng.randf_range(-3.0, 3.0)
		5: return [NAN, INF, -INF, 1.0e30, -1.0e30, 1.0e-30][_rng.randi() % 6]
		6: return ["", "box", "head_top", "mesh_import", "main", "x".repeat(500), "[b]hi[/b]", "é€😀", "a b", "  ", "0000000000000000000000000000000000000000000000000000000000000000"][_rng.randi() % 11]
		7: return StringName("pos")
		8: return PackedByteArray([1, 2, 3])
		9: return Vector3(1, 2, 3)
		10: return Color.RED
		11: return [0.0, 0.5, 1.0, 63.0, 64.0, -1.0][_rng.randi() % 6]
		12: return Vector2i(1, 2)
		_: return _rng.randi()

func _rand_value(depth: int) -> Variant:
	if depth > 4 or _rng.randf() < 0.45: return _rand_scalar()
	if _rng.randf() < 0.5:
		var a: Array = []
		for i in _rng.randi_range(0, 5): a.append(_rand_value(depth + 1))
		return a
	var d := {}
	var keys := ItemCheck.TOP_KEYS + WardrobeItem.FEATURE_KEYS + ["pos", "size", "rot", "c", "main", "features"]
	for i in _rng.randi_range(0, 6): d[keys[_rng.randi() % keys.size()] if _rng.randf() < 0.8 else _rand_scalar()] = _rand_value(depth + 1)
	return d

func _edit(root: Variant) -> void:
	var node: Variant = root
	for step in _rng.randi_range(0, 4):
		var kids: Array = node.keys() if node is Dictionary else (range(node.size()) if node is Array else [])
		if kids.is_empty(): break
		var k: Variant = kids[_rng.randi() % kids.size()]
		var child: Variant = node[k]
		if (child is Dictionary or child is Array) and _rng.randf() < 0.6: node = child; continue
		match _rng.randi() % 3:
			0: node[k] = _rand_value(2)
			1: if node is Dictionary: node.erase(k)
			_: if node is Array and node.size() > 0: node.append(node[k])
		return

func _sample_lists(own := false) -> Dictionary:
	var id := "ab".repeat(32)
	if own:
		return {"format": ShareLists.FORMAT, "v": 1, "hidden": [id], "auto_blocked": [id], "maker_blocks": {id: [id]}, "restricted": {"c".repeat(32): 4102444800, "d".repeat(32): true},
			"strikes": {"c".repeat(32): 2}, "reports": {id: {"by": {"Ada": 2}, "mask": 4, "wearer": "Ben", "open": true}}}
	return {"format": ShareLists.FORMAT, "v": 1, "pinned": [id], "block_items": {id: {"name": "X", "at": 5}}, "block_makers": {id: {"tag": "ABCD", "name": "Y"}},
		"trusted_makers": {id: {"tag": "ABCD", "name": "Y"}}, "block_shapes": [{"sig": Marshalls.raw_to_base64(PackedByteArray([0]).duplicate()), "name": "S"}]}

func _check_lists(l: ShareLists) -> void:
	for id in l.pinned: if not ItemCheck.is_hex_id(id): _check(false, "a bad id reached the shelf")
	for id in l.block_items.keys(): if not ItemCheck.is_hex_id(id): _check(false, "a bad id reached the block list")
	for id in l.hidden.keys(): if not ItemCheck.is_hex_id(id): _check(false, "a bad id reached the hidden list")
	for id in l.reports.keys(): if not ItemCheck.is_hex_id(id): _check(false, "a bad id reached the reports")

## Random arrays into every client handler, as a malicious server could send them.
func _client_handlers() -> void:
	var cl := Game.share.client
	var n := 0
	for i in 4000:
		var d: Array = []
		for k in _rng.randi_range(0, 9): d.append(_rand_value(2) if _rng.randf() < 0.5 else _plausible(k))
		match i % 8:
			0: cl._cl_data(d)
			1: cl._cl_shelf(d)
			2: cl._cl_queue(d)
			3: cl._cl_offer(d)
			4: cl._cl_hidden(d)
			5: cl._cl_policy(d)
			6: cl._cl_need(d)
			_: cl._cl_shelf([_rng.randi_range(0, 99), 0, _rng.randi_range(0, 1), [d]])
		n += 1
	_check(true, "%d hostile messages reached the client handlers without a crash" % n)
	_check(Looks.policy().level in Looks.LEVELS, "the policy stays valid (%s)" % Looks.policy().level)
	for h in cl.shelf[0].heads: if not ItemCheck.is_hex_id(h.id) or h.point not in ItemCheck.POINTS or "[" in h.name: _check(false, "a malformed shelf head got through")
	for o in cl.offers: if "[" in o.name or o.from.length() > 16: _check(false, "an offer kept markup")
	_check(cl.offers.size() <= ShareClient.MAX_OFFERS, "the offer inbox is capped")
	await get_tree().process_frame

func _plausible(k: int) -> Variant:
	match k:
		0: return PackedByteArray(range(32)) if _rng.randf() < 0.7 else PackedByteArray(range(_rng.randi_range(0, 40)))
		1: return _rng.randi_range(-2, 9)
		2: return _rng.randi_range(-2, 9)
		3: return PackedByteArray([1, 2, 3, 4])
		_: return "head_top" if _rng.randf() < 0.5 else _rand_scalar()
