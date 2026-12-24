class_name FactoryKinds
extends RefCounted
## Gadget kinds of the factory machines, made from the machine rows of data/recipes.json: the wire ports a chip or a wire can use.
## Every machine has Enable; recipe machines Recipe; sorters and stores Filter. Outputs are replicated to clients for the machine lights, in
## this order: Count (items waiting in the output; a store counts its Filter item), Rate (items per minute, 60 s average), Full, Starved
## (1 = waiting for fuel, ingredients, room or ground), Power (kW being drawn while it works, 0 when idle), then Depth (drills), Problem (0 = fine,
## 1 no power, 2 output full, 3 missing input (plus 16 x (item index + 1) for the item), 4 no fuel, 5 no vehicle, 6 no exit, 7 no ore below) and the
## machine row's own `outs`.
const DESCS := {
	"drill": "Digs the cell below it every 4 s and shaft by shaft downwards. Burns coal or runs on power. Pushes ore into any belt or machine next to it.",
	"recipe": "Cooks recipes from what it is given. Burns coal or charcoal or runs on power. Recipe names one (empty = whatever the ingredients allow).",
	"hopper": "Swallows crates and heaps dropped into its mouth and loose blocks falling into it, and pushes the items onto belts and into machines.",
	"sorter": "Moves one item a second from where it is fed to the cell in front. With a Filter, other items turn to its sides.",
	"store": "Stores items. Count is the stock of the Filter item (everything while it is empty). Enable 0 stops it giving items away.",
}
static var _cache := {}

## The GadgetDefs entry of a gadget kind that belongs to a factory machine, {} for any other kind.
## Where the Anchor's State port sits in the replicated outputs (Count, Rate, Full, Starved, Power, Problem, State, Hours): the generic Problem port comes first.
const ANCHOR_STATE := 6

static func kind_def(gadget: String) -> Dictionary:
	if _cache.has(gadget): return _cache[gadget]
	var d := {}
	var kind := Recipes.kind_of_gadget(gadget)
	if kind != "":
		var row := Recipes.machine(kind)
		var logic := str(row.get("logic", kind))
		var ins: Array = [["Enable", "number"]]
		if logic == "recipe": ins.append(["Recipe", "string"])
		if logic == "sorter" or logic == "store": ins.append(["Filter", "string"])
		ins.append_array(row.get("ins", []))
		var outs: Array = [["Count", "number"], ["Rate", "number"], ["Full", "number"], ["Starved", "number"], ["Power", "number"]]
		if logic == "drill": outs.append(["Depth", "number"])
		outs.append(["Problem", "number"])
		outs.append_array(row.get("outs", []))
		outs.append(["Working", "number"])   # last, so no port before it moves: 1 while the machine works (what its picture shows; Power is 0 for a burner, a generator or a sorter)
		d = {"name": str(row.get("name", kind)), "ins": ins, "outs": outs, "vis": "out", "cfg": [], "desc": str(row.get("desc", DESCS.get(logic, "")))}
	_cache[gadget] = d
	return d
