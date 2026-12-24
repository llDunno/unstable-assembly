class_name SoundTable
extends RefCounted
## One number per sound (docs/DEPTH.md item 255): data/sound_table.json says how far every sound carries (`loud`, metres) and
## what its caption reads. Creatures notice a sound inside that radius (SoundEvents, server), captions show it (Captions,
## client) and clip detection adds it up. A sound that is played calls `SoundTable.heard(name, pos)` (Sfx, MatSound, NSfx,
## Voices and the horn do): the client views listen to `bus.heard`. Names follow the files: `wood_hit_2` is "hit" (and
## "break_glass" is looked up before "break" for the glass family).
const PATH := "res://data/sound_table.json"
const FAMILIES := ["wood", "soft", "metal", "glass", "stone", "dirt", "plastic", "liquid"]

class Bus extends RefCounted:
	signal heard(name: String, pos: Variant, scale: float)   ## a sound was played near this client: pos is a Vector3 or null (flat)

static var bus := Bus.new()
static var _rows := {}

static func rows() -> Dictionary:
	if _rows.is_empty():
		var f := FileAccess.open(PATH, FileAccess.READ)
		var parsed: Variant = JSON.parse_string(f.get_as_text()) if f != null else null
		if parsed is Dictionary:
			for k: String in parsed:
				if not k.begins_with("_"): _rows[k] = parsed[k]
	return _rows

## The row of a sound or a file name ("wood_hit_2" -> hit, "splash_3" -> splash, "break" of the glass family -> break_glass), {} when unknown.
static func row(name: String) -> Dictionary:
	var r := rows()
	if r.has(name): return r[name]
	var parts := name.split("_")
	if parts.size() >= 2 and FAMILIES.has(parts[0]):
		var fam_key := "%s_%s" % [parts[1], parts[0]]
		if r.has(fam_key): return r[fam_key]
		if r.has(parts[1]): return r[parts[1]]
	var base := name.rstrip("0123456789").rstrip("_")
	if base != name and r.has(base): return r[base]
	return {}

## How far the sound carries in metres, 0 for a sound that is unknown or has no reach.
static func loudness(name: String) -> float:
	return float(row(name).get("loud", 0.0))

static func caption(name: String) -> String:
	return str(row(name).get("text", ""))

static func is_flat(name: String) -> bool:
	return bool(row(name).get("flat", false))

## A client played `name` (at `pos`, or flat when null). `scale` multiplies the reach (a loud step, a big impact).
static func heard(name: String, pos: Variant = null, scale := 1.0) -> void:
	if Net.is_dedicated() or not rows().has(name) and row(name).is_empty(): return
	bus.heard.emit(name, pos, scale)
