class_name ClipStore
extends RefCounted
## OWNER H. Clip files in user://clips: <id>.byr (replay data), <id>.json (edit decisions and notes), and the rendered
## video next to them. Everything stays on this computer.
const DIR := "user://clips"
static var _taken := {}   ## ids handed out this session (the worker thread has not written them yet)

static func dir() -> String:
	DirAccess.make_dir_recursive_absolute(DIR)
	return DIR

static func path(id: String, ext: String) -> String: return dir().path_join("%s.%s" % [id, ext])

static func new_id(map: String) -> String:
	var t := Time.get_datetime_dict_from_system()
	var id := "%04d-%02d-%02d_%02d-%02d-%02d_%s" % [t.year, t.month, t.day, t.hour, t.minute, t.second, map]
	var n := 2
	var base := id
	while FileAccess.file_exists(path(id, "byr")) or _taken.has(id):   # two saves in one second must not merge
		id = "%s-%d" % [base, n]; n += 1
	_taken[id] = true
	return id

## Writes the replay (blocking; the hub calls it from a worker thread). Returns the id or "".
static func save_replay(d: ReplayData, id := "") -> String:
	if id == "": id = new_id(str(d.meta.get("map", "map")))
	if d.save(path(id, "byr")) != OK: return ""
	var info := {"id": id, "map": d.meta.get("map", ""), "mode": d.meta.get("mode", ""), "created": d.meta.get("created", 0),
		"seconds": snappedf(float(d.meta.get("t_out", 0.0)) - float(d.meta.get("t_in", 0.0)), 0.1), "output": ""}
	var f := FileAccess.open(path(id, "json"), FileAccess.WRITE)
	if f == null: return ""
	f.store_string(JSON.stringify({"info": info, "spec": {}}))
	f.close()
	return id

static func load_replay(id: String) -> ReplayData: return ReplayData.load_file(path(id, "byr"))

static func _read(id: String) -> Dictionary:
	var f := FileAccess.open(path(id, "json"), FileAccess.READ)
	if f == null: return {}
	var v: Variant = JSON.parse_string(f.get_as_text())
	return v if v is Dictionary else {}

static func info(id: String) -> Dictionary: return _read(id).get("info", {"id": id})
static func spec(id: String) -> Dictionary: return _read(id).get("spec", {})

static func save_meta(id: String, info_: Dictionary, spec_: Dictionary) -> void:
	var f := FileAccess.open(path(id, "json"), FileAccess.WRITE)
	if f == null: return
	f.store_string(JSON.stringify({"info": info_, "spec": spec_}))
	f.close()

static func set_output(id: String, file: String) -> void:
	var i := info(id); i["output"] = file
	save_meta(id, i, spec(id))

## Newest first: [{id, map, mode, created, seconds, output}].
static func list() -> Array:
	var out := []
	var d := DirAccess.open(dir())
	if d == null: return out
	for f in d.get_files():
		if f.ends_with(".byr"):
			var id := f.get_basename()
			var i := info(id)
			i["id"] = id
			i["bytes"] = _size(path(id, "byr"))
			out.append(i)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) > str(b.id))
	return out

static func _size(p: String) -> int:
	var f := FileAccess.open(p, FileAccess.READ)
	return f.get_length() if f != null else 0

static func delete(id: String) -> void:
	var d := DirAccess.open(dir())
	if d == null: return
	for f in d.get_files():
		if f.begins_with(id + ".") or f.begins_with(id + "_"): d.remove(f)
	_taken.erase(id)

## Removes what a render leaves next to the clip (job, status, log and a partial video); `base` is the render's file stem.
static func clean_render_files(base: String, keep_video := "") -> void:
	var d := DirAccess.open(dir())
	if d == null: return
	for f in d.get_files():
		if not f.begins_with(base + "."): continue
		var ext := f.get_extension()
		if ext in ["job", "status", "log"] or (ext == "avi" and f != keep_video.get_file()): d.remove(f)
