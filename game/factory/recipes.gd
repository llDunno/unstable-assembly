class_name Recipes
extends RefCounted
## Machines and recipes of the factory (data/recipes.json plus every data/factory/*.json). A machine kind is a gadget kind whose
## runtime is `FMachine`; a recipe belongs to the machine kind that cooks it. See docs in game/docs/DESIGN.md "Factory".
static var machines := {}      ## kind -> definition (the JSON row, plus "kind")
static var recipes := {}       ## id -> {id, machine, in, out, time}
static var by_machine := {}    ## kind -> Array of recipe ids in file order
static var _loaded := false

static func ensure() -> void:
	if _loaded: return
	_loaded = true
	_merge(FactoryItems._read("res://data/recipes.json"))
	var dir := DirAccess.open(FactoryItems.DIR)
	if dir != null:
		var files := Array(dir.get_files())
		files.sort()
		for f: String in files: if f.ends_with(".json"): _merge(FactoryItems._read(FactoryItems.DIR + "/" + f))

static func _merge(d: Dictionary) -> void:
	var m: Dictionary = d.get("machines", {})
	for kind: String in m:
		machines[kind] = (m[kind] as Dictionary).duplicate()
		machines[kind]["kind"] = kind
	for r: Dictionary in d.get("recipes", []):
		var id := str(r.id)
		if not recipes.has(id): by_machine.get_or_add(str(r.machine), []).append(id)
		recipes[id] = r

static func machine(kind: String) -> Dictionary:
	ensure(); return machines.get(kind, {})

static func kind_of_gadget(gadget: String) -> String:
	ensure()
	for k: String in machines: if machines[k].gadget == gadget: return k
	return ""

static func for_machine(kind: String) -> Array:
	ensure(); return by_machine.get(kind, []).map(func(id: String) -> Dictionary: return recipes[id])

static func recipe(id: String) -> Dictionary:
	ensure(); return recipes.get(id, {})

## Items a machine kind takes as ingredients.
static func inputs_of(kind: String) -> Array[String]:
	var out: Array[String] = []
	for r: Dictionary in for_machine(kind): for i: String in r.get("in", {}): if i not in out: out.append(i)
	return out
