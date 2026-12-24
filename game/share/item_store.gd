class_name ItemStore
extends Node
## The items this player owns and the items seen on servers. Mine: made, kept or added, saved as .wear files under
## user://wardrobe/items/. Cache: items downloaded from servers, user://cache/items/, trimmed to 256 MB. With --no-save
## everything stays in memory. Hidden items and makers are remembered in hidden.json.
signal item_ready(id: String)     ## an item that was missing is now available
signal changed                     ## mine, hidden or settings changed
const MAX_MINE := 500
const CACHE_LIMIT := 256 * 1024 * 1024
const MAX_CACHED := 400          ## fetched items held in memory; a server that keeps offering new ones cannot grow it further

var mine := {}            ## id -> {item, bytes, tris, signed, source, time}
var cache := {}           ## id -> {item, bytes, tris, signed, time}
var hidden_items := {}    ## id -> true
var hidden_makers := {}   ## maker fingerprint -> true
var _persist := true
var _root := ""
var _cache_dir := "user://cache/items"
var _since_trim := 0

func _ready() -> void:
	_persist = not Config.args.has("no-save")
	var who := str(Config.args.get("identity", "main")).validate_filename()
	_root = "user://wardrobe" + ("" if who == "main" else "_" + who)
	if who != "main": _cache_dir = "user://cache/items_" + who
	if _persist: _load_all()

static func lookup(id: String) -> Dictionary:
	return ShareHub.instance.store.info(id) if ShareHub.instance != null else {}

## {id, item, tris, signed, source, maker_name, tag, tag_color} for any item we have: mine, cache or built-in; empty when unknown.
func info(id: String) -> Dictionary:
	var e: Dictionary = mine.get(id, cache.get(id, {}))
	if e.is_empty():
		var r := BuiltinItems.result(id)
		if r.is_empty(): return {}
		e = {"item": r.item, "tris": r.tris, "signed": false, "source": "builtin"}
	var out: Dictionary = {"id": id, "item": e.item, "tris": e.tris, "signed": e.signed, "source": e.get("source", "server"), "maker_name": "", "tag": "", "tag_color": Color.WHITE}
	if e.signed:
		var t := MakerKey.tag_of(e.item.maker_key)
		out.maker_name = e.item.maker_name; out.tag = t.text; out.tag_color = t.color
	return out

func has_item(id: String) -> bool: return mine.has(id) or cache.has(id) or not BuiltinItems.find(id).is_empty()

func bytes_of(id: String) -> PackedByteArray:
	var e: Dictionary = mine.get(id, cache.get(id, {}))
	if not e.is_empty(): return e.bytes
	var b := BuiltinItems.find(id)
	return ItemCodec.encode(b) if not b.is_empty() else PackedByteArray()

func builtin_ids() -> Array[String]:
	var out: Array[String] = []
	for it in BuiltinItems.all(): out.append(ItemCodec.id_of(it))
	return out

## Mine, newest first.
func mine_ids() -> Array:
	var ids := mine.keys()
	ids.sort_custom(func(a, b): return mine[a].time > mine[b].time)
	return ids

func maker_hidden(item: Dictionary) -> bool:
	return item.has("maker_key") and hidden_makers.has(MakerKey.fingerprint(item.maker_key))

func is_hidden(id: String) -> bool:
	if hidden_items.has(id): return true
	var e: Dictionary = mine.get(id, cache.get(id, {}))
	return not e.is_empty() and maker_hidden(e.item)

## Saves an already decoded item (the result of ItemCodec decode or from_variant) into "mine".
func keep(r: Dictionary, source := "kept") -> Dictionary:
	if not r.ok: return r
	if mine.has(r.id): return {"ok": true, "reason": "", "id": r.id}
	if mine.size() >= MAX_MINE: return {"ok": false, "reason": "you already keep %d items; hide or delete some first" % MAX_MINE}
	var bytes := ItemCodec.encode(r.item)
	if bytes.is_empty(): return {"ok": false, "reason": "the item is too large to save"}
	mine[r.id] = {"item": r.item, "bytes": bytes, "tris": r.tris, "signed": r.signed, "source": source, "time": Time.get_unix_time_from_system()}
	if _persist:
		DirAccess.make_dir_recursive_absolute(_root.path_join("items"))
		var f := FileAccess.open(_root.path_join("items/%s.wear" % r.id), FileAccess.WRITE)
		if f: f.store_buffer(bytes)
	changed.emit()
	return {"ok": true, "reason": "", "id": r.id}

func keep_bytes(bytes: PackedByteArray, source := "added") -> Dictionary:
	var r := ItemCodec.decode(bytes)
	var k := keep(r, source)
	k["result"] = r
	return k

func remove(id: String) -> void:
	if not mine.erase(id): return
	if _persist and FileAccess.file_exists(_root.path_join("items/%s.wear" % id)): DirAccess.remove_absolute(_root.path_join("items/%s.wear" % id))
	changed.emit()

## Items from a server go into the cache (and emit item_ready); they become "mine" only when kept.
func cache_item(r: Dictionary) -> void:
	if not r.ok: return
	var had := has_item(r.id)
	if not cache.has(r.id) and not mine.has(r.id):
		if cache.size() >= MAX_CACHED: _evict_cached()
		var bytes := ItemCodec.encode(r.item)
		cache[r.id] = {"item": r.item, "bytes": bytes, "tris": r.tris, "signed": r.signed, "time": Time.get_unix_time_from_system()}
		if _persist:
			DirAccess.make_dir_recursive_absolute(_cache_dir)
			var f := FileAccess.open(_cache_dir.path_join("%s.wear" % r.id), FileAccess.WRITE)
			if f: f.store_buffer(bytes)
			_since_trim += 1
			if _since_trim >= 50: _since_trim = 0; trim_cache()
	if not had: item_ready.emit(r.id)

func hide_item(id: String, on := true) -> void:
	if on: hidden_items[id] = true
	else: hidden_items.erase(id)
	_save_hidden(); changed.emit()

func hide_maker(item: Dictionary, on := true) -> void:
	if not item.has("maker_key"): return
	var fp := MakerKey.fingerprint(item.maker_key)
	if on: hidden_makers[fp] = true
	else: hidden_makers.erase(fp)
	_save_hidden(); changed.emit()

## "everyone" or "nobody": whose custom looks are drawn.
static func show_custom() -> String: return str(Config.setting("looks_show", "everyone"))
## "everyone" or "nobody": who may offer you items.
static func accept_offers() -> String: return str(Config.setting("looks_offers", "everyone"))

func _save_hidden() -> void:
	if not _persist: return
	DirAccess.make_dir_recursive_absolute(_root)
	var f := FileAccess.open(_root.path_join("hidden.json"), FileAccess.WRITE)
	if f: f.store_string(JSON.stringify({"items": hidden_items.keys(), "makers": hidden_makers.keys()}))

func _load_all() -> void:
	var dir := DirAccess.open(_root.path_join("items"))
	if dir != null:
		for fn in dir.get_files():
			if not fn.ends_with(".wear"): continue
			var bytes := FileAccess.get_file_as_bytes(_root.path_join("items/" + fn))
			var r := ItemCodec.decode(bytes, false)   # a Forge shape is built in the background below, not while the game starts
			if r.ok and r.id + ".wear" == fn:
				mine[r.id] = {"item": r.item, "bytes": bytes, "tris": r.tris, "signed": r.signed, "source": "kept", "time": FileAccess.get_modified_time(_root.path_join("items/" + fn))}
				if r.tris == 0: _count_later(r.id)
	var hp := _root.path_join("hidden.json")
	if FileAccess.file_exists(hp):
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(hp))
		if v is Dictionary:
			for k in v.get("items", []): if k is String and ItemCheck.is_hex_id(k): hidden_items[k] = true
			for k in v.get("makers", []): if k is String and ItemCheck.is_hex_id(k): hidden_makers[k] = true
	trim_cache()

## A kept Forge item whose triangles are not counted yet: built on a worker thread, then the count is filled in.
func _count_later(id: String) -> void:
	ItemBaker.request(mine[id].item.recipe, {"max_tris": Wardrobe.ITEM_TRIS}, func(r: Dictionary):
		if r.get("ok", false) and mine.has(id):
			mine[id]["tris"] = int(r.tris); changed.emit())   # one that does not build on this machine stays listed, with an unknown count

## Deletes the oldest cached items until the cache is under its limit.
func trim_cache(limit := CACHE_LIMIT) -> void:
	if not _persist: return
	var dir := DirAccess.open(_cache_dir)
	if dir == null: return
	var files: Array = []
	var total := 0
	for fn in dir.get_files():
		var p := _cache_dir.path_join(fn)
		var sz := FileAccess.open(p, FileAccess.READ).get_length() if FileAccess.file_exists(p) else 0
		files.append([FileAccess.get_modified_time(p), p, sz]); total += sz
	files.sort_custom(func(a, b): return a[0] < b[0])
	for f in files:
		if total <= limit: break
		DirAccess.remove_absolute(f[1]); total -= f[2]

## Forgets the oldest fetched item that nobody in the game wears right now.
func _evict_cached() -> void:
	var used := {}
	for peer: int in WardrobeHub.looks.keys():
		for k: String in (WardrobeHub.looks[peer].outfit as Outfit).custom_keys(): used[k] = true
	var oldest := ""
	var t := 1.0e18
	for id: String in cache.keys():
		if not used.has(id) and float(cache[id].time) < t: t = float(cache[id].time); oldest = id
	if oldest != "":
		cache.erase(oldest)
		WardrobeStore.uncache(oldest)

## Replaces a kept item with another copy of the same item (for example the same item after signing).
func replace(r: Dictionary) -> void:
	if not r.ok or not mine.has(r.id): return
	var src: String = mine[r.id].source
	mine.erase(r.id)
	keep(r, src)

func unhide_all() -> void:
	hidden_items.clear(); hidden_makers.clear()
	_save_hidden(); changed.emit()

## Writes the item as a .wear file into the export folder. Returns the path, or "" when it could not be written.
func export_file(item: Dictionary) -> String:
	var dir := root().path_join("export")
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join("%s.wear" % str(item.name).replace(" ", "_"))
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null: return ""
	f.store_buffer(ItemCodec.encode(item))
	return path

## Folder where this store keeps saved items, exports and imports.
func root() -> String: return _root

## Saves into these folders from now on, even when the game runs with --no-save (tests use this), and loads what is there.
func use_folders(root_dir: String, cache_dir: String) -> void:
	_persist = true; _root = root_dir; _cache_dir = cache_dir
	mine.clear(); hidden_items.clear(); hidden_makers.clear()
	_load_all()
