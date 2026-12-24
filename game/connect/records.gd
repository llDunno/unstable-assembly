class_name Records
extends RefCounted
## Records and "Tonight". Server: one record per map, mode and category in <data dir>/records.json with the holder's name
## and date; head-to-head wins of this session. Client: personal bests in user://personal_records.json (never the server's records.json, which a listen host keeps in the same folder) and a copy of the server
## records of the current map (for the Tab screen and the board at spawn).
## Messages (all from Services): RECORDS [json bytes], PERF [category, value], TONIGHT [json bytes].
signal changed                              ## client: server records, personal bests or Tonight changed
signal personal_best(cat: String, value: float)
const CATS := {
	"height": {"short": "height", "title": "Stack height", "mode": "skystack", "high": true, "unit": "m", "fmt": "%.1f"},
	"core_time": {"short": "fastest core kill", "title": "Fastest core kill", "mode": "fortwars", "high": false, "unit": "s", "fmt": "%.0f"},
	"hide_time": {"short": "hider survival", "title": "Longest hider survival", "mode": "prophunt", "high": true, "unit": "s", "fmt": "%.0f"},
	"punt": {"short": "punt kill", "title": "Longest punt kill", "mode": "", "high": true, "unit": "m", "fmt": "%.1f"},
	"kill_run": {"short": "kill run", "title": "Best kill run", "mode": "brawl", "high": true, "unit": "kills", "fmt": "%d"},
	"flood_afloat": {"short": "longest afloat", "title": "Longest afloat in a flood", "mode": "flood", "high": true, "unit": "s", "fmt": "%.0f"},
	"race_lap": {"short": "fastest lap", "title": "Fastest lap", "mode": "", "high": false, "unit": "s", "fmt": "%.2f"},
	"race_total": {"short": "fastest race", "title": "Fastest race", "mode": "", "high": false, "unit": "s", "fmt": "%.2f"},
	"race_run": {"short": "fastest downhill run", "title": "Fastest downhill run", "mode": "racedownhill", "high": false, "unit": "s", "fmt": "%.2f"},
	"lighthouse_time": {"short": "fastest Lighthouse", "title": "Fastest Lighthouse", "mode": "millrace", "high": false, "unit": "min", "fmt": "%.0f"},
	"loop_total": {"short": "fewest loops", "title": "Fewest loops for all eight rooms", "mode": "timeloop", "high": false, "unit": "loops", "fmt": "%d"},
	"telephone_keep": {"short": "best-kept message", "title": "Best-kept message", "mode": "telephone", "high": true, "unit": "%", "fmt": "%d"},
	"heist_time": {"short": "fastest break-in", "title": "Fastest break-in", "mode": "heist", "high": false, "unit": "s", "fmt": "%.0f"},
	# contraption awards (modes/mx_awards.gd)
	"award_height": {"short": "tallest structure", "title": "Tallest structure", "mode": "sandbox", "high": true, "unit": "m", "fmt": "%.1f"},
	"award_speed": {"short": "fastest vehicle", "title": "Fastest vehicle with a rider", "mode": "sandbox", "high": true, "unit": "m/s", "fmt": "%.0f"},
	"award_air": {"short": "airtime", "title": "Longest airtime", "mode": "sandbox", "high": true, "unit": "s", "fmt": "%.1f"},
	"award_welds": {"short": "welds in one machine", "title": "Most welds in one machine", "mode": "sandbox", "high": true, "unit": "welds", "fmt": "%d"},
	"award_collapse": {"short": "collapse", "title": "Biggest collapse", "mode": "sandbox", "high": true, "unit": "m", "fmt": "%.1f"},
	"award_votes": {"short": "best build", "title": "Best build vote", "mode": "sandbox", "high": true, "unit": "votes", "fmt": "%d"},
}
const PERSONAL_FILE := "user://personal_records.json"
const OLD_PERSONAL_FILE := "user://records.json"   ## older versions kept personal bests here
var server := {}      ## server: "map|mode|cat" -> {name, value, date}, everything
var view := {}        ## client: the same for the current map only
var personal := {}    ## "map|mode|cat" -> value                  (client)
var tonight := {}     ## client: alias -> [my wins over them, their wins over me]
var _wins := {}       ## server: alias -> {alias: wins}
var personal_path := PERSONAL_FILE
var _path := ""

func _init() -> void: _load_personal()

func _load_personal() -> void:
	if Config.args.has("no-save"): return
	if FileAccess.file_exists(personal_path): _read_personal(personal_path)
	elif personal_path == PERSONAL_FILE and FileAccess.file_exists(OLD_PERSONAL_FILE): _read_personal(OLD_PERSONAL_FILE)

## Keeps only "map|mode|category" -> number entries, so a file in some other format (a server's records) adds nothing.
func _read_personal(path: String) -> void:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not v is Dictionary: return
	for k: String in v:
		if (v[k] is float or v[k] is int) and k.count("|") == 2 and CATS.has(k.get_slice("|", 2)): personal[k] = float(v[k])

static func key(map: String, mode: String, cat: String) -> String: return "%s|%s|%s" % [map, mode, cat]

static func is_better(cat: String, value: float, than: float) -> bool:
	return value > than if CATS[cat].high else value < than

static func format(cat: String, value: float) -> String:
	var c: Dictionary = CATS[cat]
	return ("%s %s" % [c.fmt % value, c.unit])

# --- server ----------------------------------------------------------------------------------------
func load_server(dir: String) -> void:
	_path = dir.path_join("records.json")
	server = {}
	if FileAccess.file_exists(_path):
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
		if v is Dictionary: server = v

func _save_server() -> void:
	if Config.args.has("no-save") or _path == "": return
	var f := FileAccess.open(_path, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(server, "\t"))

## Offers a result. Returns {} when it is not a server record, else {map, mode, cat, name, value, previous}.
func submit(cat: String, names: String, value: float, map: String, mode: String) -> Dictionary:
	if not CATS.has(cat) or not is_finite(value): return {}
	var k := key(map, mode, cat)
	var old: Dictionary = server.get(k, {})
	if not old.is_empty() and not is_better(cat, value, float(old.value)): return {}
	server[k] = {"name": names, "value": value, "date": Time.get_date_string_from_system()}
	_save_server()
	return {"map": map, "mode": mode, "cat": cat, "name": names, "value": value, "previous": old}

## "Ana took the Stackpads height record from Ben (14.2 m)"
static func announcement(r: Dictionary) -> String:
	var map_title: String = Registry.new_map(r.map).title()
	var what: String = "%s %s" % [map_title, CATS[r.cat].short]
	var prev: Dictionary = r.previous
	if prev.is_empty(): return "%s set the first %s record (%s)" % [r.name, what, format(r.cat, r.value)]
	if prev.name == r.name: return "%s improved their own %s record (%s)" % [r.name, what, format(r.cat, r.value)]
	return "%s took the %s record from %s (%s)" % [r.name, what, prev.name, format(r.cat, r.value)]

## Records of one map, as the compact payload clients keep.
func payload_for(map: String) -> PackedByteArray:
	var out := {}
	for k: String in server: if k.begins_with(map + "|"): out[k] = server[k]
	return JSON.stringify(out).to_utf8_buffer()

## Server: one finished round. `ranked` is [[alias, score, won]] for everybody who played.
func add_round(ranked: Array) -> void:
	for a in ranked:
		for b in ranked:
			if a[0] == b[0]: continue
			var a_ahead: bool = (a[2] and not b[2]) or (a[2] == b[2] and a[1] > b[1])
			if a_ahead: (_wins.get_or_add(a[0], {}) as Dictionary)[b[0]] = int((_wins[a[0]] as Dictionary).get(b[0], 0)) + 1

func tonight_for(alias: String, others: Array) -> PackedByteArray:
	var out := {}
	for o in others:
		if o == alias: continue
		out[o] = [int(_wins.get(alias, {}).get(o, 0)), int(_wins.get(o, {}).get(alias, 0))]
	return JSON.stringify(out).to_utf8_buffer()

func reset_tonight() -> void: _wins.clear()

# --- client ----------------------------------------------------------------------------------------
func set_server_view(bytes: PackedByteArray) -> void:
	var v: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	view = v if v is Dictionary else {}
	changed.emit()

func set_tonight(bytes: PackedByteArray) -> void:
	var v: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	tonight = v if v is Dictionary else {}
	changed.emit()

## Client: the server told us what we did this round. True when it is a new personal best.
func note_performance(map: String, mode: String, cat: String, value: float) -> bool:
	if not CATS.has(cat): return false
	var k := key(map, mode, cat)
	if personal.has(k) and not is_better(cat, value, float(personal[k])): return false
	var had := personal.has(k)
	personal[k] = value
	if not Config.args.has("no-save"):
		var f := FileAccess.open(personal_path, FileAccess.WRITE)
		if f: f.store_string(JSON.stringify(personal))
	changed.emit()
	if had: personal_best.emit(cat, value)
	return had

## Client: record lines of the current map as [[title, holder, value text, mine?]], one per entry.
func lines_for(map: String, my_name: String) -> Array:
	var out := []
	for k: String in view:
		var p := k.split("|")
		if p.size() != 3 or p[0] != map or not CATS.has(p[2]): continue
		var e: Dictionary = view[k]
		out.append(["%s (%s)" % [CATS[p[2]].title, UIKit.mode_title(p[1])], str(e.name), format(p[2], float(e.value)), str(e.name) == my_name])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out
