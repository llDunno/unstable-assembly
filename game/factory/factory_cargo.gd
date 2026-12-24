class_name FactoryCargo
extends RefCounted
## Bulk cargo of vehicles (docs/FACTORY.md section 5): a vehicle prop holds up to `cap_of` items, loaders put belts' items in and unloaders take
## them out. Server only. Saved with the vehicle's prop entry; a vehicle that is removed spills its cargo.
const REACH := 1.9          ## metres from the edge of a vehicle at which a loader reaches it
static var caps := {}
static var _loaded := false

var fm: FactoryManager
var cargo := {}             ## vehicle pid -> {item -> count}

static func _ensure() -> void:
	if _loaded: return
	_loaded = true
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/factory/cargo.json"))
	if v is Dictionary: caps = (v as Dictionary).get("cargo", {})

## Items a vehicle prop id can carry (0 = nothing).
static func cap_of(def_id: String) -> int:
	_ensure()
	return int(caps.get(def_id, caps.get("default", 40)))

func _init(m: FactoryManager) -> void: fm = m

func cap(pid: int) -> int:
	var p := fm.world.props.get_prop(pid)
	return cap_of(p.def_id) if p != null and p.def.get("vehicle", false) else 0

func total(pid: int) -> int:
	var n := 0
	var c: Dictionary = cargo.get(pid, {})
	for k: String in c: n += int(c[k])
	return n

func count(pid: int, item := "") -> int:
	if item == "": return total(pid)
	return int((cargo.get(pid, {}) as Dictionary).get(item, 0))

func room(pid: int, _item: String) -> int: return maxi(0, cap(pid) - total(pid))

func add(pid: int, item: String, n: int) -> int:
	var put := mini(n, room(pid, item))
	if put <= 0: return 0
	var c: Dictionary = cargo.get_or_add(pid, {})
	c[item] = int(c.get(item, 0)) + put
	return put

func take(pid: int, item: String, n: int) -> int:
	var c: Dictionary = cargo.get(pid, {})
	var got := mini(n, int(c.get(item, 0)))
	if got <= 0: return 0
	if got >= int(c[item]): c.erase(item)
	else: c[item] = int(c[item]) - got
	if c.is_empty(): cargo.erase(pid)
	return got

func first_item(pid: int) -> String:
	var c: Dictionary = cargo.get(pid, {})
	for k: String in c: return k
	return ""

## The vehicle prop nearest to a point that is within reach of its body (0 = none).
func vehicle_near(pos: Vector3) -> int:
	var best := 0
	var bd := 1e9
	for p: Prop in fm.world.props.props.values():
		if not p.def.get("vehicle", false) or cap_of(p.def_id) <= 0: continue   # a motorcycle carries nothing: it never captures a loader
		var d := reach_dist(p, pos)
		if d >= 0.0 and d < bd: bd = d; best = p.pid
	return best

## Flat distance from `pos` to a vehicle when it is within a loader's reach, else -1.
func reach_dist(p: Prop, pos: Vector3) -> float:
	var half: Array = p.def.get("size", [2.0, 2.0, 4.0])
	var r := maxf(float(half[0]), float(half[2])) * 0.5 + REACH
	var d := Vector2(p.global_position.x - pos.x, p.global_position.z - pos.z).length()
	return d if d <= r and absf(p.global_position.y - pos.y) < 3.0 else -1.0

## Is the vehicle still beside `pos` (a loader keeps its link for a second after the vehicle drove off)?
func still_near(pid: int, pos: Vector3) -> bool:
	var p := fm.world.props.get_prop(pid)
	return p != null and reach_dist(p, pos) >= 0.0

## A vehicle prop went away: its cargo spills.
func on_removed(p: Prop) -> void:
	var c: Dictionary = cargo.get(p.pid, {})
	if c.is_empty(): return
	cargo.erase(p.pid)
	fm.spill(c, p.global_position + Vector3(0, 0.8, 0), p.owner_peer)

func prop_save(pid: int) -> Dictionary:
	var c: Dictionary = cargo.get(pid, {})
	return {"cargo": c.duplicate()} if not c.is_empty() else {}

func prop_load(pid: int, d: Dictionary) -> void:
	var src: Variant = d.get("cargo", {})
	if not (src is Dictionary): return
	for k: String in src:
		if FactoryItems.has(k) and int(src[k]) > 0: add(pid, k, int(src[k]))
