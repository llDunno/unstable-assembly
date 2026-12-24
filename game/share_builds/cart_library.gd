class_name CartLibrary
extends RefCounted
## Where cartridges live: the built-in ones (res://data/cartridges, always approved) and the folder "cartridges" in the
## game's data folder (made here, received from a player, or copied in by hand). A cartridge from a file runs only
## after its host approved exactly that file (its sha256 is kept in cartridge_trust.json). Made here = approved.
const BUILTIN := "res://data/cartridges"
const PREFIX := "cart:"
static var _cache: Array[Cartridge] = []
static var _cache_at := -100000
static var _trust := {}
static var _trust_loaded := false

static func user_dir() -> String:
	var d: String = Game.services.data_dir().path_join("cartridges") if Game.services != null else OS.get_user_data_dir().path_join("cartridges")
	DirAccess.make_dir_recursive_absolute(d)
	return d

static func slugify(s: String) -> String:
	var out := ""
	for c in s.to_lower():
		if c in "abcdefghijklmnopqrstuvwxyz0123456789_-": out += c
		elif c == " ": out += "_"
	return out.substr(0, 24)

static func mode_id(slug: String) -> String: return PREFIX + slug
static func is_cart_mode(id: String) -> bool: return id.begins_with(PREFIX)
static func slug_of(id: String) -> String: return id.substr(PREFIX.length())

## Every cartridge on this computer. Cached for a second: menus ask often.
static func all(force := false) -> Array[Cartridge]:
	var now := Time.get_ticks_msec()
	if not force and now - _cache_at < 1000 and not _cache.is_empty(): return _cache
	_cache_at = now
	var out: Array[Cartridge] = []
	var seen := {}
	for dir: String in [BUILTIN, user_dir()]:
		var files := DirAccess.get_files_at(dir)
		files.sort()
		for f in files:
			if not (f.ends_with(".byc") or f.ends_with(".json")): continue
			var slug := slugify(f.get_basename())
			if slug == "" or seen.has(slug): continue
			var r := Cartridge.parse(FileAccess.get_file_as_bytes(dir.path_join(f)), slug)
			if not r.ok: continue
			var c: Cartridge = r.cart
			c.builtin = dir == BUILTIN; c.path = dir.path_join(f)
			seen[slug] = true; out.append(c)
	_cache = out
	return out

static func find(slug: String) -> Cartridge:
	for c in all(): if c.slug == slug: return c
	return null

static func of_mode(id: String) -> Cartridge: return find(slug_of(id)) if is_cart_mode(id) else null

static func pretty(id: String) -> String: return slug_of(id).replace("_", " ").capitalize()

static func map_of(id: String) -> String:
	var c := of_mode(id)
	return c.map if c != null else "flatgrass"

## Cartridges for the host dialog: every one on this computer that plays on `map`.
static func modes_on(map: String) -> Array:
	return all().filter(func(c: Cartridge): return c.map == map).map(func(c: Cartridge): return mode_id(c.slug))

## Cartridges that may appear in the end-of-round vote: approved ones only.
static func vote_modes(except_id := "") -> Array:
	return all().filter(func(c: Cartridge): return approved(c) and mode_id(c.slug) != except_id).map(func(c: Cartridge): return mode_id(c.slug))

# --- approval ----------------------------------------------------------------------------------------------------
static func _trust_path() -> String:
	return (Game.services.data_dir() if Game.services != null else OS.get_user_data_dir()).path_join("cartridge_trust.json")

static func _load_trust() -> void:
	if _trust_loaded: return
	_trust_loaded = true
	var p := _trust_path()
	if FileAccess.file_exists(p):
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
		if v is Dictionary: _trust = v

static func approved(c: Cartridge) -> bool:
	if c == null: return false
	if c.builtin: return true
	_load_trust()
	return _trust.has(c.hash)

static func approve(c: Cartridge) -> void:
	if c == null or c.builtin: return
	_load_trust()
	_trust[c.hash] = c.title
	_save_trust()

static func revoke(c: Cartridge) -> void:
	_load_trust()
	if c != null and _trust.erase(c.hash): _save_trust()

static func _save_trust() -> void:
	if Config.args.has("no-save"): return
	var f := FileAccess.open(_trust_path(), FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(_trust))

## Writes a new cartridge made on this computer and approves it (the host made it, so the host trusts it).
static func save_own(doc: Dictionary, title: String) -> Dictionary:
	var bytes := Cartridge.encode(doc)
	var slug := slugify(title)
	if slug == "": return {"ok": false, "error": "Give it a name first."}
	var base := slug
	var n := 2
	while FileAccess.file_exists(user_dir().path_join(slug + ".byc")) or (find(slug) != null and find(slug).builtin):
		slug = "%s_%d" % [base, n]; n += 1
	var path := user_dir().path_join(slug + ".byc")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null: return {"ok": false, "error": "Could not write the file (%s)." % error_string(FileAccess.get_open_error())}
	f.store_buffer(bytes); f.close()
	var r := Cartridge.parse(bytes, slug)
	if not r.ok: return r
	var c: Cartridge = r.cart
	c.path = path
	approve(c)
	all(true)
	return {"ok": true, "cart": c, "path": path}

## Stores a cartridge that came from another player: kept, but not approved.
static func save_received(bytes: PackedByteArray, name: String) -> Dictionary:
	var r := Cartridge.parse(bytes, "")
	if not r.ok: return r
	var base := slugify(name if name != "" else (r.cart as Cartridge).title)
	if base == "": base = "cartridge"
	var slug := base
	var n := 2
	while FileAccess.file_exists(user_dir().path_join(slug + ".byc")) or (find(slug) != null and find(slug).builtin):
		slug = "%s_%d" % [base, n]; n += 1
	var f := FileAccess.open(user_dir().path_join(slug + ".byc"), FileAccess.WRITE)
	if f == null: return {"ok": false, "error": "Could not write the file."}
	f.store_buffer(bytes); f.close()
	all(true)
	return {"ok": true, "cart": find(slug)}
