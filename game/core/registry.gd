extends Node
## Autoload "Registry": static content. Items are strings "kind:id": block:grass, prop:proto_box_a,
## tool:physgun, weapon:blaster, vehicle:truck_red (vehicles are props whose data has vehicle = true;
## logic gadgets are props whose data has gadget = "<kind>", from data/gadgets.json).
const MAPS := {
	"meadow": "res://maps/meadow.gd",
	"flatgrass": "res://maps/flatgrass.gd",
	"town": "res://maps/town.gd",
	"arena": "res://maps/arena.gd",
	"stackpads": "res://maps/stackpads.gd",
	"frontier": "res://maps/frontier.gd",
	"harbour": "res://maps/harbour.gd",
	"topout": "res://maps/topout.gd",
	"neonrow": "res://maps/neonrow.gd",
	"frostline": "res://maps/frostline.gd",
	"switchyard": "res://maps/switchyard.gd",
	"yard": "res://maps/yard.gd",
	"millrace": "res://maps/millrace.gd",
	"wasteland": "res://maps/wasteland.gd",
	"bunker": "res://maps/bunker.gd",
	"farmstead": "res://maps/farmstead.gd",
	"surf_light": "res://maps/surf_light.gd",
	"surf_spiral": "res://maps/surf_spiral.gd",
	"surf_over": "res://maps/surf_over.gd",
	"surf_clockwork": "res://maps/surf_clockwork.gd",
	"surf_metronome": "res://maps/surf_metronome.gd",
	"surf_custom": "res://maps/surf_custom.gd",
	"tidewater": "res://maps/tidewater.gd",
	"race_ring": "res://maps/race_ring.gd",
	"race_switchback": "res://maps/race_switchback.gd",
	"lesson_physics": "res://lessons/lesson_physics.gd",
	"lesson_wiring": "res://lessons/lesson_wiring.gd",
	"lesson_chip": "res://lessons/lesson_chip.gd",
	"arcade_hall": "res://maps/arcade_hall.gd",
	"robot_arena": "res://maps/robot_arena.gd",
	"machine_zoo": "res://maps/machine_zoo.gd",
	"echo_works": "res://maps/echo_works.gd",
	"whisper_hall": "res://maps/whisper_hall.gd",
	"vault_row": "res://maps/vault_row.gd",
	"vault_row_day": "res://maps/vault_row.gd",
}
const MODES := {
	"sandbox": "res://modes/sandbox.gd",
	"fortwars": "res://modes/fort_wars.gd",
	"skystack": "res://modes/sky_stack.gd",
	"prophunt": "res://modes/prop_hunt.gd",
	"brawl": "res://modes/brawl.gd",
	"traitor": "res://modes/traitor.gd",
	"hideseek": "res://modes/hide_seek.gd",
	"gungame": "res://modes/gun_game.gd",
	"koth": "res://modes/king_hill.gd",
	"deadlands": "res://modes/deadlands.gd",
	"lastzone": "res://modes/last_zone.gd",
	"barricade": "res://modes/barricade.gd",
	"laststand": "res://modes/last_stand.gd",
	"slipstream": "res://modes/slipstream.gd",
	"flood": "res://flood/flood_mode.gd",
	"racecircuit": "res://race/race_circuit.gd",
	"racedownhill": "res://race/race_downhill.gd",
	"racerelay": "res://race/race_relay.gd",
	"robots": "res://modes/robot_league.gd",
	"millrace": "res://modes/millrace.gd",
	"timeloop": "res://party/time_loop_mode.gd",
	"telephone": "res://party/telephone_mode.gd",
	"heist": "res://party/heist_mode.gd",
}
## Not offered in menus or votes until finished: move an entry into MODES / MAPS when it is.
const WIP_MODES := {
}
const WIP_MAPS := {
}
## Maps that suit a mode, on top of each MapDef.modes().
const MODE_MAPS := {"koth": ["arena", "meadow", "town"], "gungame": ["arena", "town"], "hideseek": ["town", "meadow"],
	"traitor": ["town", "bunker"], "laststand": ["bunker", "farmstead"], "barricade": ["town", "meadow", "flatgrass"], "deadlands": ["wasteland"], "lastzone": ["wasteland"]}
const TOOLS := {
	"physgun": "Physgun", "gravgun": "Gravity Gun", "weld": "Weld", "rope": "Rope", "axis": "Axis",
	"thruster": "Thruster", "remover": "Remover", "paint": "Paint", "wire": "Wire", "ramp": "Ramp Editor", "blueprint": "Blueprint",
	"bucket": "Water Bucket", "flint": "Fire Starter", "belt": "Conveyor Belt", "seeds": "Seed Bag"}

var blocks: Array[Dictionary] = []   ## index = block id; 0 is air. Keys: key, name, color, hardness, alpha, light, hidden
var block_ids := {}                  ## key -> id
var weapons := {}                    ## id -> weapon data from data/weapons.json (see docs/DESIGN.md)
var WEAPONS := {}                    ## id -> display name
var props := {}                      ## id -> {id, name, cat, path, scale, center, size, mass, hulls, [vehicle], [explosive]}
var prop_ids: Array = []             ## sorted, usable as compact network indices
var _icons := {}
var _shapes := {}
var _hash := 0

func _ready() -> void:
	for b in _json("res://data/blocks.json"):
		block_ids[b.key] = blocks.size(); blocks.append(b)
	for b in _json("res://data/v4_blocks.json"):   # the dead twins of the lamp and neon blocks (V4Grid darkens the Bunker with them)
		block_ids[b.key] = blocks.size(); blocks.append(b)
	weapons = _json("res://data/weapons.json")
	for w in weapons: WEAPONS[w] = weapons[w].name
	props = _json("res://data/props.json")
	for extra in ["res://data/vehicles.json", "res://data/gadgets.json", "res://data/gadgets_p3.json", "res://data/gadgets_v6.json", "res://data/electric.json", "res://data/gadgets_v1.json", "res://data/gadgets_v2.json", "res://data/v4_props.json", "res://forge/forge_props.json"]:
		if FileAccess.file_exists(extra): props.merge(_json(extra))
	FactoryItems.install_props(props)
	for id in props: props[id]["id"] = id
	prop_ids = props.keys(); prop_ids.sort()
	_hash = compute_hash(weapons)

func _json(path: String) -> Variant:
	var v = JSON.parse_string(FileAccess.get_file_as_string(path))
	if v == null: push_error("Could not read " + path); return {}
	return v

## What two builds must share to join each other: prop and block names, every number in data/weapons.json (damage, ammo, reload
## ... so two builds with other weapon numbers cannot play together) and the network version. `w` is a parameter so a test can
## change one number and see the hash move.
func compute_hash(w: Dictionary) -> int:
	return hash([prop_ids, block_ids.keys(), JSON.stringify(w, "", true).hash(), Proto.VERSION])

func catalog_hash() -> int: return _hash
func has_prop(id: String) -> bool: return props.has(id)

# --- custom props (the Forge): definitions that live in the world, not in the catalogue. They are added to `props` but never to
# `prop_ids`, so the catalogue hash and the spawn menu are unaffected. Network index = prop_ids.size() + slot (slot chosen by the server).
var _custom_slots := {}   ## slot -> id
func register_custom(def: Dictionary, slot: int) -> void:
	if props.has(def.id) and not props[def.id].has("forge"): return
	ForgeParts.clean(def)   # a wheel or lever comes only from tagged faces
	props[def.id] = def; _custom_slots[slot] = def.id; def["slot"] = slot; _shapes.erase(def.id)
func remove_custom(id: String) -> void:
	if not props.has(id) or not props[id].has("forge"): return
	_custom_slots.erase(props[id].get("slot", -1)); props.erase(id); _shapes.erase(id)
func clear_custom() -> void:
	for id in props.keys(): if props[id].get("forge", "") != "" and props[id].get("cat", "") == "Forge" and props[id].get("slot", -1) >= 0: remove_custom(id)
	_custom_slots.clear()
func net_index(id: String) -> int:
	var i := prop_ids.find(id)
	if i >= 0 or not props.has(id): return i
	return prop_ids.size() + int(props[id].get("slot", 0))
func id_at(index: int) -> String:
	if index >= 0 and index < prop_ids.size(): return prop_ids[index]
	return _custom_slots.get(index - prop_ids.size(), "")
func prop(id: String) -> Dictionary: return props.get(id, {})
func block(id: int) -> Dictionary: return blocks[id] if id >= 0 and id < blocks.size() else blocks[0]
func block_id(key: String) -> int: return block_ids.get(key, 0)

## "void" is an empty map for tests; it is not listed in MAPS, so menus and votes never offer it.
func new_map(id: String) -> MapDef:
	if id == "void":
		var v := MapDef.new(); v.id = id; return v
	var m: MapDef = load(MAPS.get(id, MAPS.flatgrass)).new(); m.id = id; return m

func new_mode(id: String) -> GameMode:
	if CartLibrary.is_cart_mode(id):
		var c := CartMode.new(); c.id = id; return c
	var m: GameMode = load(MODES.get(id, MODES.sandbox)).new(); m.id = id; return m

func maps_for(mode: String) -> Array:
	if CartLibrary.is_cart_mode(mode): return [CartLibrary.map_of(mode)]
	return MAPS.keys().filter(func(m): return m in MODE_MAPS.get(mode, []) or mode in new_map(m).modes())

func modes_for(map: String) -> Array:
	var own := new_map(map).modes()
	return MODES.keys().filter(func(m): return m in own or map in MODE_MAPS.get(m, [])) + CartLibrary.modes_on(map)

func prop_center(id: String) -> Vector3:
	var c = prop(id).center; return Vector3(c[0], c[1], c[2])

func prop_size(id: String) -> Vector3:
	var c = prop(id).size; return Vector3(c[0], c[1], c[2])

## Visual-only model for a prop, placed so that the node origin is the centre of the prop's bounds.
func prop_visual(id: String) -> Node3D:
	var d := prop(id)
	var holder := Node3D.new()
	if d.is_empty(): return holder
	if d.has("forge"): return ForgeVisual.build_for(id, d)
	var ps = load(d.path)
	if ps is PackedScene:
		var n: Node3D = ps.instantiate()
		n.scale = Vector3.ONE * float(d.scale)
		n.position = -prop_center(id)
		holder.add_child(n)
	return holder

## Shared convex shapes, relative to the centre. Uses no meshes, so it works on a dedicated server.
func prop_shapes(id: String) -> Array:
	if _shapes.has(id): return _shapes[id]
	var out := []
	for h in prop(id).get("hulls", []):
		var pts := PackedVector3Array()
		for i in range(0, h.size(), 3): pts.append(Vector3(h[i], h[i + 1], h[i + 2]))
		var s := ConvexPolygonShape3D.new(); s.points = pts; out.append(s)
	if out.is_empty():
		var b := BoxShape3D.new(); b.size = prop_size(id).max(Vector3.ONE * 0.06); out.append(b)
	_shapes[id] = out
	return out

func item_name(item: String) -> String:
	var k := item.get_slice(":", 0); var id := item.get_slice(":", 1)
	match k:
		"block": return blocks[block_ids[id]].name if block_ids.has(id) else id
		"prop", "vehicle": return prop(id).get("name", id)
		"tool": return TOOLS.get(id, id)
		"weapon": return WEAPONS.get(id, id)
		"heal", "armor", "food", "drink", "mat", "key", "ammo": return ItemDefs.display_name(item)
	return ""

func item_icon(item: String) -> Texture2D:
	if _icons.has(item): return _icons[item]
	var k := item.get_slice(":", 0); var id := item.get_slice(":", 1)
	var p := ""
	match k:
		"block": p = "res://assets/blocks/icons/%s.png" % id
		"prop", "vehicle": p = "res://data/thumbs/%s.webp" % id
		"tool", "weapon": p = "res://assets/icons/%s_%s.png" % [k, id]
		"heal", "armor", "food", "drink", "mat", "key", "ammo": return ItemDefs.icon(item)
	var t: Texture2D = load(p) if p != "" and ResourceLoader.exists(p) else null
	_icons[item] = t
	return t
