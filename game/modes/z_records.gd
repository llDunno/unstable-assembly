class_name ZRecords
extends RefCounted
## OWNER Z. The server's records board for the survival modes, kept in records_<mode>.json next to the saves.
## Records are per map and player bucket (1, 2-4, 5-8, 9+): highest wave, fastest win, most Beacon HP left (Barricade) or
## highest round (Last Stand). A match where a script changed the tuning is "modified" and never sets a record.
static func bucket(players: int) -> String:
	if players <= 1: return "1"
	if players <= 4: return "2-4"
	if players <= 8: return "5-8"
	return "9+"

static func _path(mode: String) -> String:
	var dir := Game.services.data_dir() if Game.services != null else OS.get_user_data_dir()
	return dir.path_join("records_%s.json" % mode)

static func load_all(mode: String) -> Dictionary:
	var p := _path(mode)
	if not FileAccess.file_exists(p): return {}
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	return v if v is Dictionary else {}

## Offer a result. `fields` maps a record name to [value, higher_is_better]. Returns the lines to show for new records.
static func offer(mode: String, map_id: String, players: int, length: int, fields: Dictionary, modified: bool, save := true) -> Array[String]:
	var lines: Array[String] = []
	if modified: return lines
	var all := load_all(mode)
	var key := "%s/%s/%d" % [map_id, bucket(players), length]
	var cur: Dictionary = all.get(key, {})
	for name: String in fields:
		var val: float = fields[name][0]
		var higher: bool = fields[name][1]
		if higher and val <= 0.0: continue   # nothing was achieved (a Barricade lost on wave 0): that is no record
		if not cur.has(name) or (val > float(cur[name]) if higher else val < float(cur[name])):
			cur[name] = val
			lines.append("New record, %s: %s" % [name, _fmt(name, val)])
	if not lines.is_empty() and save:
		all[key] = cur
		var f := FileAccess.open(_path(mode), FileAccess.WRITE)
		if f != null: f.store_string(JSON.stringify(all, " "))
	return lines

static func _fmt(name: String, v: float) -> String:
	if name.contains("time"): return "%d:%02d" % [int(v) / 60, int(v) % 60]
	return str(int(v))
