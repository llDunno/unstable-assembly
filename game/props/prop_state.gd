class_name PropState
extends RefCounted
## State siblings (docs/DEPTH.md section 1): data/states.json rows {from, on, to, after} make props react with no code
## per prop. `from` and `to` are catalogue prop ids, `on` is one of EVENTS, `after` the seconds the condition has to
## hold (0 = at once). PropMatter applies a row with PropManager.swap. Pure data, safe on a dedicated server.

const PATH := "res://data/states.json"
const EVENTS := ["use", "heat", "hit", "cut", "wash", "break"]
const KINDS := ["flame", "lamp", "burner", "tap"]

static var _rows: Array[Dictionary] = []
static var _index := {}   ## "from|on" -> row
static var _fixtures := {}  ## prop id -> parsed fixture
static var _heat := {}  ## prop id -> true when it has a heat row
static var _loaded := false

## Every row, in file order.
static func rows() -> Array[Dictionary]:
	_load()
	return _rows

## The row for a prop definition and event, or {} when it does not react to it.
static func next(from_def: String, on: String) -> Dictionary:
	_load()
	return _index.get(from_def + "|" + on, {})

## True when heat does something to the prop: it burns (flammable material) or a `heat` row cooks or lights it.
static func reactive(def_id: String, mat: int) -> bool:
	_load()
	return Materials.flam[mat] > 0 or _heat.has(def_id)

## Events the definition reacts to.
static func events_of(from_def: String) -> Array[String]:
	_load()
	var out: Array[String] = []
	for e in EVENTS: if _index.has(from_def + "|" + e): out.append(e)
	return out

## What a prop is as a light or heat source, or {} when it is neither. Fixtures are the "fixtures" table of states.json:
##   kind    flame (candle, torch), lamp (lantern, standing lamp, street light) or burner (stove, oven: heat, no light)
##   toggle  true: E switches it (a flag on the prop); false: the definition itself is the lit sibling and always burns
##   at      Array[Vector3] flame or light points, as fractions of the prop's size from its centre (0, 0.5, 0 = top middle)
##   size    flame height in metres (0 = no flame), color/energy/range the light, halo the glow sprite size
##   heat    radius in metres in which it cooks and warms (0 = none); ignite: sets flammable neighbours alight
##   tap     (kind tap: a sink, a hydrant) `at[0]` is the nozzle, `dir` the way the water goes in the prop's own axes, `reach` metres,
##           `lift` the upward pull of the stream on props as a share of gravity at the nozzle, `burst` a hit opens it, `secs` it
##           shuts itself off after that long (0 = it runs until switched off); see props/matter_taps.gd
static func fixture(def_id: String) -> Dictionary:
	_load()
	return _fixtures.get(def_id, {})

## Every prop id that has a fixture.
static func fixture_ids() -> Array:
	_load()
	return _fixtures.keys()

## True when E switches the prop on and off by a flag, not by swapping to a sibling.
static func toggles(def_id: String) -> bool:
	return fixture(def_id).get("toggle", false)

## Problems found in the table: unknown prop ids, unknown events, negative delays, two rows for one from and event.
## Empty when the table is sound (the foundation test requires that).
static func problems() -> Array[String]:
	_load()
	var out: Array[String] = []
	var seen := {}
	for r in _rows:
		var key := "%s|%s" % [r.from, r.on]
		if not Registry.has_prop(r.from): out.append("unknown from: " + r.from)
		if not Registry.has_prop(r.to): out.append("unknown to: " + r.to)
		if r.on not in EVENTS: out.append("unknown event %s on %s" % [r.on, r.from])
		if r.after < 0.0: out.append("negative delay on " + key)
		if r.from == r.to: out.append("row changes nothing: " + key)
		if seen.has(key): out.append("duplicate row: " + key)
		seen[key] = true
	for id: String in _fixtures:
		var f: Dictionary = _fixtures[id]
		if not Registry.has_prop(id): out.append("unknown fixture: " + id)
		if f.kind not in KINDS: out.append("unknown fixture kind %s on %s" % [f.kind, id])
		if f.at.is_empty() and f.kind != "burner": out.append("fixture without points: " + id)
		if f.toggle and _index.has(id + "|use"): out.append("toggle fixture that also has a use row: " + id)
	return out

static func _load() -> void:
	if _loaded: return
	_loaded = true
	var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not (d is Dictionary):
		push_error("Could not read " + PATH); return
	for r: Dictionary in d.rows:
		var row := {"from": str(r.from), "on": str(r.on), "to": str(r.to), "after": float(r.after)}
		_rows.append(row)
		_index["%s|%s" % [row.from, row.on]] = row
		if row.on == "heat": _heat[row.from] = true
	for id: String in d.get("fixtures", {}):
		_fixtures[id] = _parse_fixture(d.fixtures[id])

static func _parse_fixture(r: Dictionary) -> Dictionary:
	var at: Array[Vector3] = []
	var pts: Array = r.get("at", [])
	if not pts.is_empty():
		if pts[0] is Array:
			for q: Array in pts: at.append(Vector3(q[0], q[1], q[2]))
		else: at.append(Vector3(pts[0], pts[1], pts[2]))
	var c: Array = r.get("color", [1.0, 0.75, 0.4])
	return {"kind": str(r.kind), "toggle": r.get("toggle", true), "at": at, "size": float(r.get("size", 0.0)),
		"color": Color(c[0], c[1], c[2]), "energy": float(r.get("energy", 0.0)), "range": float(r.get("range", 0.0)),
		"halo": float(r.get("halo", 0.0)), "heat": float(r.get("heat", 0.0)), "ignite": r.get("ignite", false),
		"dir": Vector3(float(r.get("dir", [0, -1, 0])[0]), float(r.get("dir", [0, -1, 0])[1]), float(r.get("dir", [0, -1, 0])[2])),
		"reach": float(r.get("reach", 0.0)), "lift": float(r.get("lift", 0.0)), "burst": r.get("burst", false), "secs": float(r.get("secs", 0.0))}
