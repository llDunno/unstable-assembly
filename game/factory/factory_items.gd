class_name FactoryItems
extends RefCounted
## The items of the factory (data/items.json plus every data/factory/*.json): ids, names, colours, mass, fuel, the block each one is dug
## from. An item has a stable index (its position in `order`, at most 255) that belts and messages use. Other teams add items by
## writing a data/factory/<theirs>.json with an "items" section (and "sources"); never by code, so the server and clients agree.
const DIR := "res://data/factory"
const CRATE_PREFIX := "crate_"
const HEAP_PREFIX := "heap_"

static var defs := {}                  ## id -> {name, color (Color), shape, mat, mass, fuel, idx}
static var order: Array[String] = []   ## idx -> id
static var sources := {}               ## block key -> {item, units}
static var crate_size := 20
static var _loaded := false

static func ensure() -> void:
	if _loaded: return
	_loaded = true
	_merge(_read("res://data/items.json"))
	var dir := DirAccess.open(DIR)
	if dir != null:
		var files := Array(dir.get_files())
		files.sort()
		for f: String in files: if f.ends_with(".json"): _merge(_read(DIR + "/" + f))

static func _read(path: String) -> Dictionary:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if v is Dictionary: return v
	push_error("Could not read " + path)
	return {}

static func _merge(d: Dictionary) -> void:
	crate_size = int(d.get("crate", crate_size))
	var items: Dictionary = d.get("items", {})
	for id: String in items:
		var e: Dictionary = items[id]
		var def := {"name": str(e.get("name", id)), "color": Color(str(e.get("color", "#cccccc"))), "shape": str(e.get("shape", "lump")),
			"mat": str(e.get("mat", "stone")), "mass": float(e.get("mass", 1.0)), "fuel": float(e.get("fuel", 0.0)), "heal": int(e.get("heal", 0))}
		if defs.has(id): def["idx"] = defs[id].idx
		else: def["idx"] = order.size(); order.append(id)
		defs[id] = def
	var src: Dictionary = d.get("sources", {})
	for b: String in src: sources[b] = src[b]

static func has(id: String) -> bool:
	ensure(); return defs.has(id)
static func idx(id: String) -> int:
	ensure(); return int(defs[id].idx) if defs.has(id) else -1
static func id_of(i: int) -> String:
	ensure(); return order[i] if i >= 0 and i < order.size() else ""
static func name_of(id: String) -> String:
	ensure(); return str(defs[id].name) if defs.has(id) else id
static func color_of(id: String) -> Color:
	ensure(); return defs[id].color if defs.has(id) else Color.GRAY
static func mass_of(id: String) -> float:
	ensure(); return float(defs[id].mass) if defs.has(id) else 1.0
static func fuel_of(id: String) -> float:
	ensure(); return float(defs[id].fuel) if defs.has(id) else 0.0
## Health one unit of the item gives when eaten (0 = not food).
static func heal_of(id: String) -> int:
	ensure(); return int(defs[id].heal) if defs.has(id) else 0
static func mat_of(id: String) -> String:
	ensure(); return str(defs[id].mat) if defs.has(id) else "stone"
static func shape_of(id: String) -> String:
	ensure(); return str(defs[id].shape) if defs.has(id) else "lump"
static func ids() -> Array[String]:
	ensure(); return order

## What a drill gets from the block with this key: {item, units} or {}.
static func source_of(block_key: String) -> Dictionary:
	ensure(); return sources.get(block_key, {})

static func crate_def(id: String) -> String: return CRATE_PREFIX + id
static func heap_def(id: String) -> String: return HEAP_PREFIX + id

## For props: the item a crate or heap definition holds, "" for anything else.
static func item_of_def(def_id: String) -> String:
	if def_id.begins_with(CRATE_PREFIX): return def_id.substr(CRATE_PREFIX.length())
	if def_id.begins_with(HEAP_PREFIX): return def_id.substr(HEAP_PREFIX.length())
	return ""

## Registry hook: adds a crate and a heap prop definition per item and a prop per machine (data/recipes.json). `props` is Registry.props.
static func install_props(props: Dictionary) -> void:
	ensure()
	Recipes.ensure()
	for id: String in order:
		var m := mass_of(id) * crate_size
		props[crate_def(id)] = {"name": name_of(id) + " crate", "cat": "Factory", "path": _model("crate_" + id, "crate"), "scale": 1.0,
			"center": [0.0, 0.0, 0.0], "size": [0.56, 0.4, 0.56], "mass": m, "crate": id}
		props[heap_def(id)] = {"name": name_of(id) + " heap", "cat": "Factory heaps", "path": _model("heap_" + id, "heap"), "scale": 1.0,
			"center": [0.0, 0.0, 0.0], "size": [1.1, 0.7, 1.1], "mass": m * 8.0, "heap": id, "hidden": true}
	for kind: String in Recipes.machines:
		var d: Dictionary = Recipes.machines[kind]
		props[str(d.gadget)] = {"name": str(d.get("name", kind)), "cat": "Factory", "path": _model("machine_" + kind, "machine"), "scale": 1.0,
			"center": [0.0, 0.0, 0.0], "size": [0.98, 0.98, 0.98], "mass": 60.0, "gadget": str(d.gadget), "machine": kind, "factory": true, "hidden": bool(d.get("hidden", false))}

static func _model(file: String, fallback: String) -> String:
	var p := "res://assets/factory/models/%s.tscn" % file
	return p if ResourceLoader.exists(p) else "res://assets/factory/models/%s.tscn" % fallback
