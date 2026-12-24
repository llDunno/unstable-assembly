class_name WardrobeStore
extends RefCounted
## Local files of the wardrobe under user://wardrobe: the look in use, saved outfits (50) and the hide lists. Items are kept by
## the sharing code (ItemStore: kept as .wear files, fetched ones in its cache, the server's in ShareServer); item_of() finds
## one wherever it is. `bank` holds the items the wardrobe screens are working with right now (previews, items being made).
static var bank := {}          ## hex id -> clean item dictionary
static var _baked := {}        ## hex id -> catalogue form with mesh
static var _hidden := {"items": [], "players": []}
static var _loaded := false
static var rev := 0            ## grows whenever the hide lists change, so drawn looks refresh

static func _writable() -> bool: return not Config.args.has("no-save") or Config.args.has("wardrobe-dir")

static func _write(path: String, text: String) -> bool:
	if not _writable(): return false
	Wardrobe.ensure_dirs()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null: return false
	f.store_string(text)
	return true

static func _read(path: String) -> String:
	if not FileAccess.file_exists(path): return ""
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_as_text() if f else ""

## Loads kept items and the hide lists once per run (never on a dedicated server: it has no player files).
static func load_all() -> void:
	if _loaded: return
	_loaded = true
	if Config.is_dedicated(): return
	var h: Variant = WardrobeItem.parse(_read(Wardrobe.root() + "/hidden.json"))
	if h is Dictionary:
		for k in ["items", "players"]:
			if h.get(k) is Array:
				_hidden[k] = (h[k] as Array).filter(func(x): return x is String).slice(0, 500)

## Forgets everything loaded (tests).
static func reset() -> void:
	bank = {}; _baked = {}; _hidden = {"items": [], "players": []}; _loaded = false

# --- the look in use ----------------------------------------------------------------------------------------------
static func current() -> Outfit:
	load_all()
	var o := Outfit.from_text(str(Config.setting("outfit", "")))
	if o == null:
		var sk := int(Config.setting("skin", -1))      # nobody has picked a classic character yet: the default player is the man
		o = Outfit.default_for(HumanChar.FIRST if sk < 0 else sk)
	return o

static func save_current(o: Outfit) -> void:
	Config.set_setting("outfit", o.to_text())
	if o.body < Wardrobe.CLASSIC: Config.set_setting("skin", o.body)

# --- saved outfits ---------------------------------------------------------------------------------------------------
static func _slug(name: String) -> String:
	var s := WardrobeItem.clean_name(name).to_lower().replace(" ", "_")
	return s if s != "" else "outfit"

static func outfit_names() -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(Wardrobe.root() + "/outfits")
	if dir == null: return out
	var files := Array(dir.get_files()).filter(func(f: String): return f.ends_with(".json"))
	files.sort()
	for fn: String in files:
		var d: Variant = WardrobeItem.parse(_read(Wardrobe.root() + "/outfits/" + fn))
		if d is Dictionary and d.get("name") is String: out.append(d.name)
	return out

static func load_outfit(name: String) -> Outfit:
	var d: Variant = WardrobeItem.parse(_read("%s/outfits/%s.json" % [Wardrobe.root(), _slug(name)]))
	if not d is Dictionary or not d.get("data") is String: return null
	return Outfit.from_text(d.data)

## Saves `o` under `name`. Returns "" on success or the reason. Custom items are kept alongside so nothing is lost.
static func save_outfit(name: String, o: Outfit) -> String:
	var clean := WardrobeItem.clean_name(name)
	if clean == "": return "Give the outfit a name"
	if outfit_names().size() >= Wardrobe.MAX_OUTFITS and clean not in outfit_names(): return "You can keep %d outfits" % Wardrobe.MAX_OUTFITS
	for k in o.custom_keys():
		var it := item_of(k)
		if not it.is_empty(): keep_item(it)
	var ok := _write("%s/outfits/%s.json" % [Wardrobe.root(), _slug(clean)], JSON.stringify({"name": clean, "data": o.to_text()}))
	return "" if ok else "Could not write the file"

static func delete_outfit(name: String) -> void:
	var p := "%s/outfits/%s.json" % [Wardrobe.root(), _slug(name)]
	if FileAccess.file_exists(p) and _writable(): DirAccess.remove_absolute(p)

# --- items -----------------------------------------------------------------------------------------------------------
## The item with this id (hex) from wherever it is known: the bank, the kept and cached items, or what this server holds.
static func item_of(hex: String) -> Dictionary:
	if bank.has(hex): return bank[hex]
	var sh := ShareHub.instance
	if sh == null: return {}
	var e := sh.store.info(hex)
	if not e.is_empty(): return e.item
	if sh.server != null and sh.server.items.has(hex): return sh.server.items[hex].item
	return {}

## Keeps an item for good (a .wear file in the player's folder). Returns its id (empty when it is not a valid item).
static func keep_item(item: Dictionary, source := "made") -> PackedByteArray:
	var clean := WardrobeItem.sanitize_keeping_maker(item)
	if clean.is_empty() or ShareHub.instance == null: return PackedByteArray()
	var r := ItemCodec.from_variant(clean)
	if not r.ok: return PackedByteArray()
	var k := ShareHub.instance.store.keep(r, source)
	if not k.ok: return PackedByteArray()
	bank[r.id] = r.item
	return (r.id as String).hex_decode()

## Drops a fetched or temporary item from memory only; a kept copy stays.
static func uncache(hex: String) -> void:
	bank.erase(hex); _baked.erase(hex)

static func is_kept_on_disk(hex: String) -> bool: return ShareHub.instance != null and ShareHub.instance.store.mine.has(hex)

static func forget_item(hex: String) -> void:
	bank.erase(hex); _baked.erase(hex)
	if ShareHub.instance != null: ShareHub.instance.store.remove(hex)

static func kept_ids() -> Array[String]:
	var out: Array[String] = []
	if ShareHub.instance == null: return out
	for id: String in ShareHub.instance.store.mine_ids(): out.append(id)
	return out

## Forgets what was baked for one item only (its mesh was replaced by the server's).
static func drop_baked(hex: String) -> void: _baked.erase(hex)

## Forgets what was baked for an item (it changed or was hidden).
static func rebake() -> void: _baked.clear()

## Catalogue form of a made item: {id, name, slot, point, mesh, tris, aabb, regions, roles, wobble}. Empty when unknown or it does not bake.
static func baked(hex: String) -> Dictionary:
	if _baked.has(hex): return _baked[hex]
	var item := item_of(hex)
	if item.is_empty(): return {}
	var lim := {"max_tris": Wardrobe.ITEM_TRIS, "roles": item.roles}
	if ForgeWear.is_forge(item.recipe) and not Net.is_server() and not ItemBaker.has(item.recipe, lim):
		ItemBaker.request(item.recipe, lim, func(_r: Dictionary): WardrobeHub.refresh_looks())   # drawn once it has been built, off the main thread
		return {}
	var r := Wardrobe.bake(item.recipe, lim)
	if not r.get("ok", false): return {}
	var regions: Array = []
	var roles: Array = []
	for i in int(r.regions):
		regions.append("Part %d" % (i + 1))
		roles.append(item.roles[mini(i, item.roles.size() - 1)])
	var it := {"id": hex, "name": item.name, "slot": "acc", "point": item.point, "mesh": r.mesh, "tris": r.tris, "aabb": r.aabb,
		"regions": regions, "roles": roles, "wobble": item.wobble, "based_on": item.based_on, "maker_name": str(item.get("maker_name", ""))}
	_baked[hex] = it
	return it

# --- hiding ---------------------------------------------------------------------------------------------------------
static func is_item_hidden(hex: String) -> bool:
	load_all()
	if ShareHub.instance != null and (ShareHub.instance.store.is_hidden(hex) or (ShareHub.instance.client != null and ShareHub.instance.client.server_hidden.has(hex))): return true
	return hex in _hidden["items"]
static func is_player_hidden(alias: String) -> bool: load_all(); return alias != "" and alias in _hidden["players"]

static func set_item_hidden(hex: String, on: bool) -> void: _set_hidden("items", hex, on)
static func set_player_hidden(alias: String, on: bool) -> void: _set_hidden("players", alias, on)

static func _set_hidden(kind: String, key: String, on: bool) -> void:
	load_all()
	var a: Array = _hidden[kind]
	if on and key not in a: a.append(key)
	elif not on: a.erase(key)
	_write(Wardrobe.root() + "/hidden.json", JSON.stringify(_hidden))
	rev += 1


static func hidden_count() -> int:
	load_all()
	return (_hidden["items"] as Array).size() + (_hidden["players"] as Array).size()

static func clear_hidden() -> void:
	_hidden = {"items": [], "players": []}
	_write(Wardrobe.root() + "/hidden.json", JSON.stringify(_hidden))
	rev += 1
