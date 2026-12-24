class_name Materials
extends RefCounted
## Material table (data/materials.json, docs/DEPTH.md section 1) with flat per-material arrays for fast lookups.
## A material is an index into `names`; read a number with e.g. `Materials.friction[mat]`. Blocks carry their material
## in BlockTable.mat (from "mat" in blocks.json); props get one from name rules and id overrides (`of_prop`), vehicles
## and gadgets have their own, players and npcs are flesh. Pure data, no scene access: safe on any thread and on a
## dedicated server. Everything is immutable after `ensure()`.

const PATH := "res://data/materials.json"
const LOOSE_NONE := 0
const LOOSE_FALLS := 1       ## sand, gravel, snow, charcoal: falls when unsupported
const LOOSE_FLOWS := 2       ## water
const FUSE := -1.0           ## `fuel` of explosive materials: burns as a fuse, then blasts
const NA := -1.0             ## `hard` of materials without hardness (flesh, water)
const IMPACT_DV := 9.0       ## speed lost in one step that breaks an ordinary prop (the old Prop.IMPACT_DV)

static var names: Array[String] = []         ## mat id -> name
static var index := {}                       ## name -> mat id
static var density := PackedFloat32Array()   ## kg/m3
static var hard := PackedFloat32Array()      ## 0-20, NA when not applicable
static var flam := PackedByteArray()         ## 0 never, 1 chars, 2 burns, 3 flashes
static var fuel := PackedFloat32Array()      ## seconds of burning, FUSE for explosives
static var conducts := PackedByteArray()     ## 1 carries current
static var brittle := PackedByteArray()      ## 0-3, divides break thresholds
static var absorbs := PackedByteArray()      ## 1 soaks up water
static var friction := PackedFloat32Array()  ## surface friction, 0 when not applicable
static var bounce := PackedFloat32Array()
static var loose := PackedByteArray()        ## LOOSE_*
static var melts := PackedInt32Array()       ## mat id the material turns into when heated, -1 none
static var sound: Array[String] = []              ## mat id -> sound family
static var wood := 0
static var metal := 0
static var flesh := 0
static var water := 0
static var _rules: Array = []                ## [[mat id, {token: true}]] in priority order
static var _ids := {}                        ## prop id -> mat id (explicit overrides)
static var _cats := {}                       ## prop category -> mat id
static var _vehicle := 0
static var _gadget := 0
static var _fallback := 0
static var _prop_cache := {}
static var _built := false

## Loads the table once. Called by BlockTable.build() and by every lookup that needs it.
static func ensure() -> void:
	if _built: return
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var rows: Dictionary = d.materials
	for key: String in rows: index[key] = names.size(); names.append(key)
	var n := names.size()
	density.resize(n); hard.resize(n); flam.resize(n); fuel.resize(n); conducts.resize(n); brittle.resize(n)
	absorbs.resize(n); friction.resize(n); bounce.resize(n); loose.resize(n); melts.resize(n); sound.resize(n)
	for i in n:
		var r: Dictionary = rows[names[i]]
		density[i] = float(r.density)
		hard[i] = NA if r.hard == null else float(r.hard)
		flam[i] = int(r.flam)
		fuel[i] = FUSE if str(r.fuel) == "fuse" else float(r.fuel)
		conducts[i] = int(r.conducts)
		brittle[i] = int(r.brittle)
		absorbs[i] = 0 if r.absorbs == null else int(r.absorbs)
		friction[i] = 0.0 if r.friction == null else float(r.friction)
		bounce[i] = 0.0 if r.bounce == null else float(r.bounce)
		loose[i] = LOOSE_FLOWS if str(r.loose) == "flows" else int(r.loose)
		sound[i] = str(r.sound)
	for i in n:
		var m: String = rows[names[i]].melts
		melts[i] = index.get(m, -1)
	wood = index.wood; metal = index.metal; flesh = index.flesh; water = index.water
	_vehicle = index[d.vehicle]; _gadget = index[d.gadget]; _fallback = index[d.fallback]
	for c: String in d.categories: _cats[c] = index[d.categories[c]]
	for r: Dictionary in d.rules:
		var toks := {}
		for t: String in r.tokens: toks[t] = true
		_rules.append([index[r.mat], toks])
	for id: String in d.ids: _ids[id] = index[d.ids[id]]
	_built = true

## Material id by name, -1 when unknown.
static func id_of(mat_name: String) -> int:
	ensure()
	return index.get(mat_name, -1)

static func name_of(mat: int) -> String:
	ensure()
	return names[mat] if mat >= 0 and mat < names.size() else ""

## Material of a block id (0 = air has the fallback material and is never asked about).
static func of_block(block_id: int) -> int:
	BlockTable.build()
	return BlockTable.mat[block_id] if block_id >= 0 and block_id < BlockTable.count else 0

## Material of a prop, vehicle or gadget definition id: explicit id override, then the first name rule that has one of
## the id's words (split at "_"), then vehicle, gadget, the category default and finally the fallback.
static func of_prop(def_id: String) -> int:
	ensure()
	var hit = _prop_cache.get(def_id)
	if hit != null: return hit
	var m := _resolve_prop(def_id)
	_prop_cache[def_id] = m
	return m

static func _resolve_prop(def_id: String) -> int:
	if _ids.has(def_id): return _ids[def_id]
	var d: Dictionary = Registry.prop(def_id)
	var held: String = str(d.get("crate", d.get("heap", "")))
	if held != "": return id_of(FactoryItems.mat_of(held))   # a crate is made of what it holds
	if d.get("vehicle", false): return _vehicle
	if d.get("gadget", "") != "": return _gadget
	var words := def_id.split("_")
	for r: Array in _rules:
		for w in words:
			if r[1].has(w): return r[0]
	return _cats.get(d.get("cat", ""), _fallback)

static func of_vehicle() -> int:
	ensure()
	return _vehicle

## Players and npcs.
static func of_player() -> int:
	ensure()
	return flesh

## How hard a block resists, in the units of the table: its own `hardness` in blocks.json (obsidian 20).
static func block_hardness(block_id: int) -> float:
	return float(Registry.block(block_id).hardness)

## Speed lost in one physics step above which a prop of this brittleness breaks: 9 m/s up to brittleness 1 (stone only
## chips), 6.5 for 2, 4 for 3.
static func break_dv(brittleness: int) -> float:
	return lerpf(IMPACT_DV, 4.0, _fragility(brittleness))

## Multiplier of a prop's hit points: 1 up to brittleness 1, 0.6 for 2, 0.2 for 3.
static func hp_scale(brittleness: int) -> float:
	return lerpf(1.0, 0.2, _fragility(brittleness))

static func _fragility(brittleness: int) -> float:
	return clampf(float(brittleness - 1) * 0.5, 0.0, 1.0)

## Walking traction on a surface of this material, 1 = full: friction 0.7 and above is 1, ice (0.1) is 0.14.
static func grip(mat: int) -> float:
	ensure()
	return clampf(friction[mat] / 0.7, 0.1, 1.0)

## True when a catalogue prop floats: mass over half its bounding box volume is under water's density.
static func floats(def_id: String) -> bool:
	ensure()
	var d: Dictionary = Registry.prop(def_id)
	if d.is_empty(): return false
	var s: Vector3 = Registry.prop_size(def_id)
	var vol := maxf(s.x * s.y * s.z, 0.001)
	return float(d.get("mass", 10.0)) / (vol * 0.5) < density[water]
