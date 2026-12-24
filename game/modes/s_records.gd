class_name SRecords
extends RefCounted
## OWNER S. Server record book of the Slipstream maps: the record run of every map and stage (with the verified input log, so
## clients can replay it as a ghost), each player's best times and a top list. Saved to user://surf_records.json.
const TOP := 10
const PATH := "user://surf_records.json"
var data := {}              ## course name -> {map: rec|null, stages: [rec|null], pb: {uid: {map, stages}}, top: [{uid, name, ticks}]}
var _dirty := false

## rec = {ticks, name, uid, log (PackedByteArray, packed)}
func load_file() -> void:
	if Config.args.has("no-save"): return
	if not FileAccess.file_exists(PATH): return
	var v = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if v is Dictionary: data = v

func save_file() -> void:
	if not _dirty or Config.args.has("no-save"): return
	_dirty = false
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(data))

func _book(course: String, stages: int) -> Dictionary:
	if not data.has(course): data[course] = {"map": null, "stages": [], "pb": {}, "top": []}
	var b: Dictionary = data[course]
	while b.stages.size() < stages: b.stages.append(null)
	return b

func record(course: String, stages: int, kind: int, stage: int) -> Variant:
	var b := _book(course, stages)
	return b.map if kind == 0 else b.stages[stage]

func pb_of(course: String, stages: int, uid: String) -> Dictionary:
	var b := _book(course, stages)
	var p: Dictionary = b.pb.get(uid, {})
	return {"map": int(p.get("map", 0)), "stages": (p.get("stages", []) as Array).duplicate()}

func top(course: String, stages: int) -> Array:
	return _book(course, stages).top

## Stores a verified time. Returns {pb: bool, wr: bool}.
func submit(course: String, stages: int, kind: int, stage: int, uid: String, name: String, ticks: int, packed_log: PackedByteArray) -> Dictionary:
	var b := _book(course, stages)
	var out := {"pb": false, "wr": false}
	var pbs: Dictionary = b.pb.get_or_add(uid, {"map": 0, "stages": []})
	var arr: Array = pbs.stages
	while arr.size() < stages: arr.append(0)
	if kind == 0:
		if pbs.map == 0 or ticks < pbs.map: pbs.map = ticks; out.pb = true
		_update_top(b, uid, name, ticks)
		var cur = b.map
		if cur == null or ticks < int(cur.ticks): b.map = _rec(ticks, name, uid, packed_log); out.wr = true
	else:
		if int(arr[stage]) == 0 or ticks < int(arr[stage]): arr[stage] = ticks; out.pb = true
		var cur2 = b.stages[stage]
		if cur2 == null or ticks < int(cur2.ticks): b.stages[stage] = _rec(ticks, name, uid, packed_log); out.wr = true
	if out.pb or out.wr: _dirty = true
	return out

func _rec(ticks: int, name: String, uid: String, packed_log: PackedByteArray) -> Dictionary:
	return {"ticks": ticks, "name": name, "uid": uid, "log": Marshalls.raw_to_base64(packed_log)}

static func log_of(rec: Variant) -> PackedByteArray:
	return Marshalls.base64_to_raw(rec.log) if rec != null else PackedByteArray()

func _update_top(b: Dictionary, uid: String, name: String, ticks: int) -> void:
	var t: Array = b.top
	for e in t:
		if e.uid == uid:
			if ticks < int(e.ticks): e.ticks = ticks; e.name = name
			t.sort_custom(func(x, y): return x.ticks < y.ticks)
			return
	t.append({"uid": uid, "name": name, "ticks": ticks})
	t.sort_custom(func(x, y): return x.ticks < y.ticks)
	while t.size() > TOP: t.pop_back()
