class_name Cartridge
extends RefCounted
## A cartridge is a game mode in a file: a map, rules, and an absolute blueprint (blocks, props, wires and chips that
## are placed when the round starts). Its chips run with the game API, so a cartridge from outside needs the host's
## approval first (CartLibrary). Files are gzip JSON (.byc) or plain JSON (the built-in ones in data/cartridges).
const FORMAT := 1
var slug := ""
var title := ""
var desc := ""
var author := ""
var map := "flatgrass"
var min_players := 1
var max_players := 16
var teams := false
var seconds := 300.0
var respawn := 3.0
var loadout: Array = []
var build := false       ## players may place and break blocks
var spawn_props := false ## players may spawn props
var pvp := true
var bp: Dictionary = {}
var hash := ""           ## sha256 of the file: approval belongs to exactly these bytes
var builtin := false
var path := ""

## The document for a file. meta: title, desc, author, map, min, max, teams, seconds, respawn, loadout, build, props, pvp.
static func document(meta: Dictionary, bp_: Dictionary) -> Dictionary:
	var d := {"v": FORMAT, "kind": "cartridge", "bp": bp_}
	for k in ["title", "desc", "author", "map", "min", "max", "teams", "seconds", "respawn", "loadout", "build", "props", "pvp"]:
		if meta.has(k): d[k] = meta[k]
	return d

static func encode(doc: Dictionary) -> PackedByteArray: return Blueprint.pack(JSON.stringify(doc).to_utf8_buffer())

static func hash_of(bytes: PackedByteArray) -> String:
	var h := HashingContext.new(); h.start(HashingContext.HASH_SHA256); h.update(bytes)
	return h.finish().hex_encode()

## {ok, cart} or {ok: false, error}. Every field is clamped; the blueprint goes through Blueprint.normalize.
static func parse(bytes: PackedByteArray, file_slug := "") -> Dictionary:
	var j: Variant = Blueprint.unpack(bytes)
	if j == null or str(j.get("kind", "")) != "cartridge" or int(j.get("v", 0)) != FORMAT: return {"ok": false, "error": "This is not a cartridge file."}
	var src: Dictionary = j
	if not (src.get("bp") is Dictionary): return {"ok": false, "error": "The cartridge has no contents."}
	var bpr := Blueprint.normalize(src.bp)
	if not bpr.ok: return bpr
	var c := Cartridge.new()
	c.slug = file_slug
	c.title = str(src.get("title", "Cartridge")).strip_edges().substr(0, 32)
	if c.title == "": c.title = "Cartridge"
	c.desc = str(src.get("desc", "")).substr(0, 240)
	c.author = str(src.get("author", "")).substr(0, 24)
	c.map = str(src.get("map", "flatgrass"))
	if not Registry.MAPS.has(c.map): c.map = "flatgrass"
	c.min_players = int(Blueprint._f(src.get("min", 1), 1, 16, 1))
	c.max_players = maxi(c.min_players, int(Blueprint._f(src.get("max", 16), 1, 16, 16)))
	c.teams = bool(src.get("teams", false))
	c.seconds = Blueprint._f(src.get("seconds", 300), 30, 3600, 300)
	c.respawn = Blueprint._f(src.get("respawn", 3), -1, 30, 3)   ## negative: stay out until the round ends
	c.build = bool(src.get("build", false)); c.spawn_props = bool(src.get("props", false)); c.pvp = bool(src.get("pvp", true))
	var lo: Variant = src.get("loadout", [])
	if lo is Array:
		for it in lo:
			if typeof(it) == TYPE_STRING and valid_item(it) and c.loadout.size() < 9: c.loadout.append(it)
	c.bp = bpr.bp
	c.bp["abs"] = true
	c.bp["name"] = c.title
	c.hash = hash_of(bytes)
	return {"ok": true, "cart": c}

static func valid_item(it: String) -> bool:
	var k := it.get_slice(":", 0); var id := it.get_slice(":", 1)
	match k:
		"block": return Registry.block_ids.has(id)
		"tool": return Registry.TOOLS.has(id)
		"weapon": return Registry.weapons.has(id)
		"prop": return Registry.has_prop(id)
	return false

## One line for the approval prompt.
func summary() -> String: return Blueprint.summary(bp)

## What an approving host should know: how many chips run with game powers and how long they are.
func chip_report() -> String:
	var chips := Blueprint.chip_lines(bp)
	if chips.is_empty(): return "It has no chips: it only places blocks and props."
	var lines := 0
	for c: Dictionary in chips: lines += int(c.lines)
	return "It runs %d chip(s), %d lines of script in all, WITH the game API: they can move, hurt and kill players, change blocks, scores and the rules." % [chips.size(), lines]
