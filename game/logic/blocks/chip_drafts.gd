class_name ChipDrafts
extends RefCounted
## Drafts of chip programs that were not uploaded (docs/plans/BLOCK_CODING.md 4.4): plain .lua text files in user://chip_drafts,
## the last 10, each at most 262,144 characters, only for chips this player may edit. A draft is only ever read back as text.
const MAX_FILES := 10
const MAX_CHARS := 262144
static var dir := "user://chip_drafts"
static var _run := ""

## One id per run of the game. A draft made in this run, in this session of the game, belongs to the world that is open now.
static func run_id() -> String:
	if _run == "": _run = "%d_%d" % [int(Time.get_unix_time_from_system()), randi() % 1000000]
	return _run

static func _meta_path(key: String) -> String:
	return dir + "/" + key.validate_filename().replace(" ", "_") + ".json"

static func _path(key: String) -> String:
	return dir + "/" + key.validate_filename().replace(" ", "_") + ".lua"

## `meta`: what the draft belongs to (map, mode, session, the server text it was made from). Kept beside it as a small .json file.
static func save(key: String, text: String, meta := {}) -> bool:
	if key == "" or text.length() > MAX_CHARS: return false
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(_path(key), FileAccess.WRITE)
	if f == null: return false
	f.store_string(text)
	f.close()
	if meta.is_empty():
		if FileAccess.file_exists(_meta_path(key)): DirAccess.remove_absolute(_meta_path(key))
	else:
		var m := FileAccess.open(_meta_path(key), FileAccess.WRITE)
		if m != null:
			m.store_string(JSON.stringify(meta))
			m.close()
	_prune()
	return true

## What the draft belongs to, or {} for a draft without it (one from an earlier version, or a damaged file).
static func load_meta(key: String) -> Dictionary:
	if key == "" or not FileAccess.file_exists(_meta_path(key)): return {}
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(_meta_path(key)))
	if not (v is Dictionary): return {}
	var out := {}
	for k in ["map", "mode", "sess", "base"]: out[k] = str(v.get(k, ""))
	return out

static func load_text(key: String) -> Variant:
	if key == "" or not FileAccess.file_exists(_path(key)): return null
	var f := FileAccess.open(_path(key), FileAccess.READ)
	if f == null: return null
	var t := f.get_as_text()
	f.close()
	if t.length() > MAX_CHARS: return null
	return t

static func has(key: String) -> bool:
	return key != "" and FileAccess.file_exists(_path(key))

static func drop(key: String) -> void:
	if has(key): DirAccess.remove_absolute(_path(key))
	if key != "" and FileAccess.file_exists(_meta_path(key)): DirAccess.remove_absolute(_meta_path(key))

static func _prune() -> void:
	var files: Array = []
	for fn in DirAccess.get_files_at(dir):
		if fn.ends_with(".lua"): files.append([FileAccess.get_modified_time(dir + "/" + fn), fn])
	if files.size() <= MAX_FILES: return
	files.sort_custom(func(a, b): return a[0] > b[0])
	for i in range(MAX_FILES, files.size()):
		DirAccess.remove_absolute(dir + "/" + files[i][1])
		var mp := dir + "/" + String(files[i][1]).trim_suffix(".lua") + ".json"
		if FileAccess.file_exists(mp): DirAccess.remove_absolute(mp)

## When the draft was last written (0 when there is none).
static func modified(key: String) -> int:
	return int(FileAccess.get_modified_time(_path(key))) if has(key) else 0

## The newest draft whose key starts with `prefix` (one server) and is not one of `skip`: its key, or "".
static func newest_with_prefix(prefix: String, skip: Array) -> String:
	var best := ""
	var best_t := -1
	if prefix == "": return ""
	for fn in DirAccess.get_files_at(dir):
		if not fn.ends_with(".lua") or not fn.begins_with(prefix): continue
		var k := fn.trim_suffix(".lua")
		if k in skip: continue
		var t := int(FileAccess.get_modified_time(dir + "/" + fn))
		if t > best_t: best = k; best_t = t
	return best

static func count() -> int:
	var n := 0
	for fn in DirAccess.get_files_at(dir): if fn.ends_with(".lua"): n += 1
	return n
