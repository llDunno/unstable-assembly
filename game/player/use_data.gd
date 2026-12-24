class_name UseData
extends RefCounted
## The data behind the E verbs (data/use.json): doors, containers, food, toggles and numbers. Seats are in Seats.
## Pure data, safe on a dedicated server (reads no meshes or textures).
const PATH := "res://data/use.json"
static var _d := {}
static var _cont := {}   ## prop id -> container label ("" = not a container)
static var _food := {}   ## prop id -> heal amount (INT_MIN = not food)

static func data() -> Dictionary:
	if _d.is_empty():
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if v is Dictionary: _d = v
		else: push_error("Could not read " + PATH)
	return _d

static func num(key: String, fallback: float) -> float:
	return float(data().get(key, fallback))

static func reach() -> float: return num("reach", 4.0)

static func carry(key: String) -> float:
	var c: Dictionary = data().get("carry", {})
	return float(c.get(key, 0.0))

# --- doors ---------------------------------------------------------------------------------------

## {hinge: Vector3 (prop space), max: degrees, speed: degrees per second} for a door prop, {} for anything else.
static func door(id: String) -> Dictionary:
	var rows: Dictionary = data().get("doors", {})
	if not rows.has(id): return {}
	var row: Dictionary = rows[id]
	var hinge := Vector3.ZERO
	if row.has("hinge"):
		var h: Array = row.hinge
		hinge = Vector3(h[0], h[1], h[2])
	else:
		var c := Registry.prop_center(id)
		hinge = Vector3(-c.x, 0.0, -c.z)   # the model origin sits on the hinge edge
	return {"hinge": hinge, "max": float(row.get("max", num("door_max", 95.0) - 5.0)), "speed": float(row.get("speed", num("door_speed", 150.0)))}

static func is_door(id: String) -> bool:
	return (data().get("doors", {}) as Dictionary).has(id)

# --- containers ----------------------------------------------------------------------------------

## "Chest", "Fridge", ... for props that open a grid, "" for anything else.
static func container(id: String) -> String:
	if _cont.has(id): return _cont[id]
	var label := ""
	var c: Dictionary = data().get("containers", {})
	var d := Registry.prop(id)
	if not d.is_empty() and not d.get("vehicle", false) and d.get("gadget", "") == "" and id not in Prop.EXPLOSIVE:
		if (c.get("ids", {}) as Dictionary).has(id): label = c.ids[id]
		else:
			var toks := id.split("_")
			var skip := false
			for s: String in c.get("skip", []): if s in toks: skip = true
			if not skip:
				for t in toks:
					if (c.words as Dictionary).has(t): label = c.words[t]; break
	_cont[id] = label
	return label

static func cont_num(key: String) -> float:
	return float((data().get("containers", {}) as Dictionary).get(key, 0.0))

## Space a stored prop takes: its box volume times the fill factor (props do not fill their box).
static func volume(id: String) -> float:
	var s := Registry.prop_size(id)
	return s.x * s.y * s.z * cont_num("fill")

## Volume a container may hold.
static func capacity(id: String) -> float:
	var s := Registry.prop_size(id)
	return s.x * s.y * s.z * cont_num("volume")

## True when the definition may be stored in a container.
static func storable(id: String) -> bool:
	var d := Registry.prop(id)
	return not d.is_empty() and not d.get("vehicle", false) and d.get("gadget", "") == "" and container(id) == "" and id not in Prop.EXPLOSIVE

# --- food ----------------------------------------------------------------------------------------

const NOT_FOOD := -2147483648

## Health an edible prop gives (negative for burnt food), NOT_FOOD for everything else.
static func food(id: String) -> int:
	if _food.has(id): return _food[id]
	var item := FactoryItems.item_of_def(id)
	if item != "" and id.begins_with(FactoryItems.CRATE_PREFIX) and FactoryItems.heal_of(item) > 0:   # a crate of bread: E eats one
		_food[id] = FactoryItems.heal_of(item); return _food[id]
	var f: Dictionary = data().get("food", {})
	var heal := NOT_FOOD
	var edible: bool = id in f.get("ids", [])
	for pre: String in f.get("prefix", []): if id.begins_with(pre): edible = true
	if edible:
		heal = int(f.heal)
		if id.ends_with("_trash"): heal = int(f.trash)
		elif "_cooked" in id and "_uncooked" not in id: heal = int(f.cooked)
		elif id in f.get("meals", []): heal = int(f.meal)
	_food[id] = heal
	return heal

# --- toggles -------------------------------------------------------------------------------------

## Prompt word of a state row `use` on a definition: "Open"/"Close" for windows and grates, "Light"/"Put out" for flames,
## "Use" for the rest. Rows that change nothing visible get "Use".
static func toggle_label(from_id: String, to_id: String) -> String:
	var t: Dictionary = data().get("toggles", {})
	var toks := from_id.split("_")
	for w: String in t.get("open", []):
		if w in toks:
			return "Close" if "open" in toks else "Open"
	for w: String in t.get("light", []):
		if w in toks: return "Put out" if "lit" in toks else "Light"
	if "lit" in to_id.split("_") and "lit" not in toks: return "Light"
	return "Use"
