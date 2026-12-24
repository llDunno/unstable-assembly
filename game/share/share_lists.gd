class_name ShareLists
extends RefCounted
## A server's shelf, allow list and block list. Pinned items form the shelf; trusted maker keys are the allow list;
## blocked items, maker keys and shapes are the block list. Everything is saved next to the world saves and can be
## exported to, and merged from, a plain JSON file, so hosts can share lists with each other without any central service.
const MAX_PINNED := 200
const MAX_ITEMS := 2000
const MAX_MAKERS := 500
const MAX_SHAPES := 200
const MAX_AUTO := 2000
const MAX_REPORTS := 200
const MATCH := 0.85                 ## shape similarity (0 to 1) from which a new item counts as a copy of a blocked one
const RESTRICT_SECONDS := 86400     ## a player put on built-in looks gets them back after this long
const MAX_FILE := 1048576
const FORMAT := "blockyard-looks-lists"

var pinned: Array[String] = []
var block_items := {}      ## id -> {name, at}
var block_makers := {}     ## fingerprint -> {tag, name}
var trusted_makers := {}   ## fingerprint -> {tag, name}
var block_shapes: Array[Dictionary] = []   ## {sig: base64 of 512 bytes, name, id: the blocked item it came from (empty for imported ones)}
var restricted := {}       ## uid -> unix time when the restriction ends (server-only, never exported)
var strikes := {}          ## uid -> number of blocked items offered
var auto_blocked := {}     ## id -> true: items hidden because their shape matched a blocked one; oldest forgotten first, never exported
var auto_via := {}         ## id -> id of the blocked item whose shape caught it, so unblocking that item frees these too
var hidden := {}           ## id -> true: hidden by reports until a host has looked (server-only)
var reports := {}          ## id -> {by: {alias: reason}, mask, wearer, open} (server-only)
var maker_blocks := {}     ## maker fingerprint -> {id: true}: blocked items per maker (server-only)
var path := ""

func is_pinned(id: String) -> bool: return id in pinned

func pin(id: String, on: bool) -> bool:
	if on:
		if id in pinned: return true
		if pinned.size() >= MAX_PINNED: return false
		pinned.append(id)
	else: pinned.erase(id)
	return true

## False when the list is full (the item is then not on it).
func block_item(id: String, item_name: String) -> bool:
	pinned.erase(id)
	if not block_items.has(id) and block_items.size() >= MAX_ITEMS: return false
	block_items[id] = {"name": ItemCheck.safe_text(item_name, 24), "at": int(Time.get_unix_time_from_system())}
	return true

func auto_block(id: String, via := "") -> void:
	auto_blocked.erase(id)
	auto_blocked[id] = true
	if via != "": auto_via[id] = via
	while auto_blocked.size() > MAX_AUTO:
		auto_via.erase(auto_blocked.keys()[0])
		auto_blocked.erase(auto_blocked.keys()[0])
	pinned.erase(id)

func is_restricted(uid: String) -> bool:
	var until := int(restricted.get(uid, 0))
	if until == 0: return false
	if until <= int(Time.get_unix_time_from_system()):
		restricted.erase(uid); strikes.erase(uid)
		return false
	return true

func restrict(uid: String) -> void: restricted[uid] = int(Time.get_unix_time_from_system()) + RESTRICT_SECONDS

func block_maker(fp: String, tag: String, maker_name: String) -> void:
	if block_makers.size() < MAX_MAKERS: block_makers[fp] = {"tag": tag, "name": ItemCheck.safe_text(maker_name, 24)}
	trusted_makers.erase(fp)

func trust_maker(fp: String, tag: String, maker_name: String) -> void:
	if trusted_makers.size() < MAX_MAKERS: trusted_makers[fp] = {"tag": tag, "name": ItemCheck.safe_text(maker_name, 24)}
	block_makers.erase(fp)

## Adds a shape a host blocked. Shapes are never pushed out by newer ones: false when the list is full (or the shape is empty).
func add_shape(sig: PackedByteArray, item_name: String, id := "") -> bool:
	if sig.count(0) == sig.size(): return false
	var b64 := Marshalls.raw_to_base64(sig)
	for s in block_shapes: if s.sig == b64: return true
	if block_shapes.size() >= MAX_SHAPES: return false
	block_shapes.append({"sig": b64, "name": ItemCheck.safe_text(item_name, 24), "id": id})
	return true

## Does the shape resemble a blocked one (similarity of the normalised 16x16x16 occupancy of at least MATCH)? Returns the blocked item's name or "".
func shape_match(sig: PackedByteArray) -> String: return str(shape_hit(sig).get("name", ""))

## The blocked shape this one resembles: {name, id} or an empty dictionary.
func shape_hit(sig: PackedByteArray) -> Dictionary:
	for s in block_shapes:
		if ItemMesh.similarity(sig, Marshalls.base64_to_raw(s.sig)) >= MATCH: return {"name": s.name, "id": str(s.get("id", ""))}
	return {}

## The host unblocks item `id`: its shape stops catching copies and the copies it already caught are free again. Returns their ids.
func forget_shapes_of(id: String) -> Array[String]:
	var freed: Array[String] = []
	block_shapes.assign(block_shapes.filter(func(s: Dictionary) -> bool: return str(s.get("id", "")) != id))
	for k: String in auto_via.keys():
		if auto_via[k] == id:
			auto_via.erase(k)
			if auto_blocked.erase(k): freed.append(k)
	return freed

func to_dict(with_players := false) -> Dictionary:
	var d := {"format": FORMAT, "v": 1, "pinned": pinned, "block_items": block_items, "block_makers": block_makers,
		"trusted_makers": trusted_makers, "block_shapes": block_shapes}
	if with_players:
		d["restricted"] = restricted; d["strikes"] = strikes; d["auto_blocked"] = auto_blocked.keys(); d["auto_via"] = auto_via; d["hidden"] = hidden.keys()
		d["reports"] = reports; d["maker_blocks"] = {}
		for fp: String in maker_blocks.keys(): d["maker_blocks"][fp] = (maker_blocks[fp] as Dictionary).keys()
	return d

func save() -> void:
	if path == "": return
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(to_dict(true), "\t"))

func load_file() -> void:
	if path == "" or not FileAccess.file_exists(path): return
	merge_text(FileAccess.get_file_as_string(path), true)

## Exports for another host: no player ids.
func export_text() -> String: return JSON.stringify(to_dict(false), "\t")

## Merges a list file into this one. Strict: unknown shapes of data are skipped and counted. Returns {ok, reason, added}.
func merge_text(text: String, trusted_source := false) -> Dictionary:
	if text.length() > MAX_FILE: return {"ok": false, "reason": "list file is larger than 1 MB", "added": 0}
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary: return {"ok": false, "reason": "not a list file", "added": 0}
	var d: Dictionary = json.data
	if d.get("format", "") != FORMAT or int(d.get("v", 0)) != 1: return {"ok": false, "reason": "not a list file of this game", "added": 0}
	var added := 0
	if d.get("pinned") is Array:
		for id in d.pinned:
			if id is String and ItemCheck.is_hex_id(id) and id not in pinned and pin(id, true): added += 1
	for pair in [["block_items", block_items, MAX_ITEMS], ["block_makers", block_makers, MAX_MAKERS], ["trusted_makers", trusted_makers, MAX_MAKERS]]:
		var src: Variant = d.get(pair[0])
		if not src is Dictionary: continue
		for k in src.keys():
			if not k is String or not ItemCheck.is_hex_id(k) or not src[k] is Dictionary or pair[1].has(k) or pair[1].size() >= pair[2]: continue
			var e: Dictionary = src[k]
			var clean := {}
			if pair[0] == "block_items":
				clean = {"name": ItemCheck.safe_text(str(e.get("name", "")), 24), "at": clampi(int(e.get("at", 0)), 0, 4102444800)}
			else:
				clean = {"tag": ItemCheck.safe_text(str(e.get("tag", "")), 4), "name": ItemCheck.safe_text(str(e.get("name", "")), 24)}
			(pair[1] as Dictionary)[k] = clean; added += 1
	if d.get("block_shapes") is Array:
		for s in d.block_shapes:
			if s is Dictionary and s.get("sig") is String and s.sig.length() == 684 and block_shapes.size() < MAX_SHAPES:
				var raw := Marshalls.base64_to_raw(s.sig)
				if raw.size() == 512:
					var from: String = str(s.get("id", "")) if trusted_source else ""
					add_shape(raw, str(s.get("name", "")), from if ItemCheck.is_hex_id(from) else ""); added += 1
	if trusted_source:
		var now := int(Time.get_unix_time_from_system())
		if d.get("restricted") is Dictionary:
			for k in d.restricted.keys():
				if k is String and k.length() == 32:
					var until := now + RESTRICT_SECONDS if d.restricted[k] is bool else clampi(int(d.restricted[k]), 0, now + RESTRICT_SECONDS)
					if until > now: restricted[k] = until
		if d.get("strikes") is Dictionary: for k in d.strikes.keys(): if k is String and k.length() == 32: strikes[k] = clampi(int(d.strikes[k]), 0, 99)
		if d.get("auto_blocked") is Array: for k in (d.auto_blocked as Array).slice(0, MAX_AUTO): if k is String and ItemCheck.is_hex_id(k): auto_blocked[k] = true
		if d.get("auto_via") is Dictionary: for k in (d.auto_via as Dictionary).keys(): if k is String and ItemCheck.is_hex_id(k) and auto_blocked.has(k) and d.auto_via[k] is String and ItemCheck.is_hex_id(d.auto_via[k]): auto_via[k] = d.auto_via[k]
		if d.get("hidden") is Array: for k in (d.hidden as Array).slice(0, MAX_ITEMS): if k is String and ItemCheck.is_hex_id(k): hidden[k] = true
		if d.get("maker_blocks") is Dictionary:
			for fp in d.maker_blocks.keys():
				if fp is String and ItemCheck.is_hex_id(fp) and d.maker_blocks[fp] is Array and maker_blocks.size() < MAX_MAKERS:
					var set := {}
					for k in (d.maker_blocks[fp] as Array).slice(0, 16): if k is String and ItemCheck.is_hex_id(k): set[k] = true
					maker_blocks[fp] = set
		if d.get("reports") is Dictionary:
			for k in d.reports.keys():
				var r: Variant = d.reports[k]
				if not k is String or not ItemCheck.is_hex_id(k) or not r is Dictionary or not r.get("by") is Dictionary or reports.size() >= MAX_REPORTS: continue
				var by := {}
				for alias in (r.by as Dictionary).keys(): if alias is String and (r.by[alias] is float or r.by[alias] is int): by[ItemCheck.safe_text(str(alias), 16)] = clampi(int(r.by[alias]), 1, 6)
				reports[k] = {"by": by, "mask": clampi(int(r.get("mask", 0)), 0, 255), "wearer": ItemCheck.safe_text(str(r.get("wearer", "")), 16), "open": bool(r.get("open", true))}
	return {"ok": true, "reason": "", "added": added}
