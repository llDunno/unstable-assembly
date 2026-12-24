class_name WorldKeep
extends RefCounted
## Quick worlds: what Play and the first launch start is kept like a saved world, so a build is never lost
## (docs/POLISH_PLAN.md 5.2). Services saves it with the same autosave as "Keep my world" (every two minutes, when the
## player leaves the world, when the game closes), but only once the player changed something, so an untouched world
## leaves nothing behind, and always under a name of its own, so nothing that exists is overwritten.
## The limit: the KEEP newest worlds that were only tried are kept; making room for a new one removes the oldest of those, and
## says which. A world with real building in it (BIG_EDITS changes) or one the player pressed "Keep this world" on is never
## removed (only the hard cap MAX_ALL removes the oldest unpinned world). A world saved with /save <name> or "Keep my world"
## is not a quick world and is never removed.
## Files in the saves folder: <slug>.blocks .props .sig (written by Services.save_world; .bak is the save before, .tmp exists only
## while a save is running) and <slug>.quick (this file's JSON).
const KEEP := 10
const BIG_EDITS := 30
const MAX_ALL := 40
const EXTS := [".blocks", ".props", ".sig", ".quick", ".blocks.bak", ".props.bak", ".sig.bak", ".blocks.tmp", ".props.tmp", ".sig.tmp"]
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const LAST_KEY := "last_world"   ## setting: {slug, name, map, mode} of the world Continue opens

static func _dir() -> String: return Game.services.save_dir()

## "Yard, 22 Dec 14:05"
static func title_for(map: String, t: Dictionary) -> String:
	return "%s, %d %s %02d:%02d" % [UIKit.map_title(map), int(t.day), MONTHS[clampi(int(t.month) - 1, 0, 11)], int(t.hour), int(t.minute)]

## A world that does not exist yet: a slug nothing uses, and its name.
static func fresh(map: String, mode: String) -> Dictionary:
	var t := Time.get_datetime_dict_from_system()
	var base := "q%04d%02d%02d_%02d%02d%02d" % [t.year, t.month, t.day, t.hour, t.minute, t.second]
	var slug := base
	var n := 2
	while FileAccess.file_exists(_dir().path_join(slug + ".quick")) or FileAccess.file_exists(_dir().path_join(slug + ".props")):
		slug = "%s_%d" % [base, n]; n += 1
	return {"slug": slug, "name": title_for(map, t), "map": map, "mode": mode, "time": int(Time.get_unix_time_from_system())}

## [{slug, name, map, mode, time}] newest first, from the .quick files.
static func list() -> Array:
	var out := []
	if Game.services == null: return out
	for f in DirAccess.get_files_at(_dir()):
		if not f.ends_with(".quick"): continue
		var slug := f.get_basename()
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(_dir().path_join(f)))
		if not (v is Dictionary): continue
		out.append({"slug": slug, "name": str(v.get("name", slug)), "map": str(v.get("map", "meadow")), "mode": str(v.get("mode", "sandbox")),
			"time": int(v.get("time", 0)), "edits": int(v.get("edits", 0)), "kept": bool(v.get("kept", false)), "saved": FileAccess.file_exists(_dir().path_join(slug + ".props"))})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.time) > int(b.time))
	return out

## What Continue opens, or {} when there is nothing: the world last played (also after a crash, since it is noted when it is first
## saved); when that note is gone, the newest quick world on disk; `fresh` is true when the files of the noted world are gone, then
## Continue starts a new world on the same map under the same name.
static func last() -> Dictionary:
	var v: Variant = Config.setting(LAST_KEY, {})
	if v is Dictionary and not (v as Dictionary).is_empty() and Registry.MAPS.has(str(v.get("map", ""))):
		var d: Dictionary = (v as Dictionary).duplicate()
		d["fresh"] = Game.services != null and not FileAccess.file_exists(_dir().path_join(str(d.get("slug", "")) + ".props"))
		return d
	for w: Dictionary in list():
		if w.saved and Registry.MAPS.has(w.map):
			w["fresh"] = false
			return w
	return {}

## What a quick world has written about itself so far ({} when there is no note): edits, kept.
static func meta(slug: String) -> Dictionary:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(_dir().path_join(slug + ".quick")))
	return v if v is Dictionary else {}

## Writes the note that Continue reads and trims the older quick worlds. Called after a successful save. Returns the names of
## the worlds that were removed to make room.
static func note(w: Dictionary) -> Array:
	var meta := {"name": w.name, "map": w.map, "mode": w.mode, "time": int(Time.get_unix_time_from_system()), "edits": int(w.get("edits", 0)), "kept": bool(w.get("kept", false))}
	var f := FileAccess.open(_dir().path_join(str(w.slug) + ".quick"), FileAccess.WRITE)
	if f != null: f.store_string(JSON.stringify(meta)); f.close()   # closed before trim() reads the folder back
	Config.set_setting(LAST_KEY, {"slug": w.slug, "name": w.name, "map": w.map, "mode": w.mode})
	return trim(str(w.slug))

static func pinned(w: Dictionary) -> bool: return bool(w.get("kept", false)) or int(w.get("edits", 0)) >= BIG_EDITS

## Removes the oldest worlds beyond the limit (see the header). `keep_slug` (the world being saved) is never removed.
## Returns the names of what was removed, oldest first.
static func trim(keep_slug: String) -> Array:
	var all := list()
	var gone: Array = []
	var casual := all.filter(func(w: Dictionary) -> bool: return not pinned(w))
	for i in range(casual.size() - 1, KEEP - 1, -1):   # the list is newest first: the oldest are at the end
		if casual[i].slug != keep_slug: gone.append(casual[i])
	var left := all.size() - gone.size()
	for i in range(all.size() - 1, -1, -1):
		if left <= MAX_ALL: break
		var w: Dictionary = all[i]
		if w.slug == keep_slug or bool(w.get("kept", false)) or gone.has(w): continue
		gone.append(w); left -= 1
	var names: Array = []
	for w: Dictionary in gone:
		for ext in EXTS:
			var p: String = _dir().path_join(str(w.slug) + ext)
			if FileAccess.file_exists(p): DirAccess.remove_absolute(p)
		names.append(str(w.name))
	return names

static func limit_text() -> String:
	return "Quick worlds: the %d newest are kept (a new one removes the oldest that was only tried). Worlds with a lot of building, and worlds you press Keep this world on in the pause menu, are never removed. /save <name> makes a copy of its own." % KEEP
