class_name V4Variants
extends RefCounted
## Named variants of four modes. A variant changes the rules of its mode, so it never replaces the normal game: the host chooses it
## (host dialog, pause menu, server.cfg key), and the end-of-round vote may offer it next to the normal rules.
## Every variant is one host option (modes/mode_options.gd draws the control from `options_for`) and every variant has the map it needs.
const TABLE := {
	"traitor": {"key": "turncoat_variant", "label": "Variant", "name": "The Base Turns On You", "maps": ["bunker"],
		"help": "Saboteurs can reach a hidden console that locks doors, kills lights and arms turrets. The crew cuts its cable. Needs the Bunker."},
	"laststand": {"key": "laststand_variant", "label": "Variant", "name": "Keep The Lights On", "maps": ["bunker"],
		"help": "The Bunker runs on a real circuit: generator, cables, lamps. Cable chewers go for the wires, the horde hides in the dark, you re-wire under fire. Needs the Bunker."},
	"barricade": {"key": "barricade_variant", "label": "Variant", "name": "Rolling Fortress", "maps": ["flatgrass", "town"],
		"help": "The Beacon rides on a flatbed truck that crosses the map in the waves. Build on the bed and defend it while it moves. Needs Flatgrass or Town."},
	"lastzone": {"key": "lastzone_variant", "label": "Variant", "name": "The Ground Leaves", "maps": [],
		"help": "No gas. The ground outside the zone falls away ring by ring until the last squad fights on a crumbling island."}}

static func has(mode_id: String) -> bool: return TABLE.has(mode_id)

## The host option row for the mode, as a list of 0 or 1 entries (see ModeOptions).
static func options_for(mode_id: String) -> Array:
	if not TABLE.has(mode_id): return []
	var t: Dictionary = TABLE[mode_id]
	var names: Array = ["Normal rules", t.name]
	return [{"key": t.key, "label": t.label, "kind": "choice", "default": 0, "values": [0, 1], "names": names, "help": t.help}]

## True when the host chose the variant of `mode_id` and the map `map_id` can run it.
static func active(mode_id: String, map_id := "") -> bool:
	if not TABLE.has(mode_id): return false
	var t: Dictionary = TABLE[mode_id]
	if int(Config.sv(t.key, 0)) != 1: return false
	var m: String = map_id if map_id != "" else Game.map_id
	return (t.maps as Array).is_empty() or m in t.maps

static func title_of(mode_id: String) -> String: return str(TABLE[mode_id].name) if TABLE.has(mode_id) else ""

## Vote: every option of a mode that has a variant carries the choice (a fourth element {key: value}), and in half of the votes one option beyond the
## rematch shows the other way of playing that mode instead of its plain entry, so the number of options stays what it was. `playable` is a
## Callable(mode_id) -> bool.
static func augment(options: Array, _current: String, playable: Callable) -> Array:
	var out: Array = []
	for o: Array in options:
		var t: Dictionary = TABLE.get(o[1], {})
		if t.is_empty(): out.append(o); continue
		out.append([o[0], o[1], o[2], {t.key: int(Config.sv(t.key, 0))}])
	if randf() >= 0.5: return out
	var cands: Array[int] = []
	for i in range(1, out.size()): if TABLE.has(out[i][1]) and playable.call(out[i][1]): cands.append(i)
	if cands.is_empty(): return out
	var i: int = cands.pick_random()
	var mode_id: String = out[i][1]
	var t: Dictionary = TABLE[mode_id]
	var flip := 1 - int(Config.sv(t.key, 0))
	var maps: Array = (t.maps as Array).filter(func(x: String) -> bool: return Registry.MAPS.has(x)) if flip == 1 and not (t.maps as Array).is_empty() else Registry.maps_for(mode_id)
	if maps.is_empty(): return out
	var map_id: String = out[i][0] if out[i][0] in maps else maps[0]
	out[i] = [map_id, mode_id, "%s on %s" % [t.name if flip == 1 else _mode_title(mode_id) + ", normal rules", Registry.new_map(map_id).title()], {t.key: flip}]
	return out

static func _mode_title(mode_id: String) -> String:
	var m := Registry.new_mode(mode_id)
	var t := m.title(); m.free()
	return t

## The vote picked option `o`: write its choice where the config reads it.
static func apply_vote(o: Array) -> void:
	if o.size() < 4 or not (o[3] is Dictionary) or (o[3].has("key") and o[3].has("value")): return   # V3 options carry {key, value} instead
	for k: String in o[3]: Config.args[k] = str(int(o[3][k]))
