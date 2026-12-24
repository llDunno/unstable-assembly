class_name MlData
extends RefCounted
## The numbers of Millrace (data/millrace.json) and the rules every peer can compute alike: which tier a prop needs and what it costs in depot items.
## The server charges (Millrace), the spawn menu shows the same prices (ui/spawn_menu.gd asks `price_line`).
static var d := {}

static func data() -> Dictionary:
	if d.is_empty():
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/millrace.json"))
		d = v if v is Dictionary else {"phases": []}
	return d

static func phases() -> Array: return data().get("phases", [])
static func first_goods() -> Dictionary: return data().get("first", {}).get("goods", {})

## Tier a prop needs: machines carry their own, logic parts and vehicles have fixed ones, everything else is tier 1.
static func tier_of_def(def_id: String) -> int:
	var def := Registry.prop(def_id)
	if def.get("factory", false): return int(Recipes.machine(str(def.get("machine", ""))).get("tier", 1))
	if def.has("gadget"): return int(data().get("gadget_tier", 2))
	if def.get("vehicle", false): return int(data().get("vehicle_tier", 3))
	return 1

static func tier_of_tool(tool: String) -> int: return int(data().get("tools", {}).get(tool, 1))

## Depot items a prop costs: the explicit price of a machine, otherwise its mass divided by what one item of its material weighs.
static func cost_of_def(def_id: String) -> Dictionary:
	var prices: Dictionary = data().get("prices", {})
	if prices.has(def_id): return (prices[def_id] as Dictionary).duplicate()
	var def := Registry.prop(def_id)
	if def.is_empty() or def.get("factory", false) or def.has("crate") or def.has("heap"): return {}
	var mat := Materials.name_of(Materials.of_prop(def_id))
	var kg := float(data().get("kg_per_item", {}).get(mat, 5.0))
	var item := str(data().get("pay_item", {}).get(mat, "iron_plate"))
	var n := clampi(ceili(float(def.get("mass", 1.0)) / kg), 1, int(data().get("max_price", 200)))
	return {item: n}

static func cost_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for i: String in cost: parts.append("%d %s" % [int(cost[i]), FactoryItems.name_of(i).to_lower()])
	return ", ".join(parts) if not parts.is_empty() else "free"

## The line of the spawn menu tooltip for an item string ("prop:f_drill", "tool:seeds"), "" when Millrace asks nothing.
static func price_line(item: String, tier: int, stock: Dictionary) -> String:
	if item.begins_with("tool:"):
		var t := tier_of_tool(item.get_slice(":", 1))
		return "Needs tier %d" % t if t > tier else ""
	if not (item.begins_with("prop:") or item.begins_with("vehicle:")): return ""
	var id := item.get_slice(":", 1)
	var need := tier_of_def(id)
	if need > tier: return "Locked: needs tier %d" % need
	var c := cost_of_def(id)
	if c.is_empty(): return ""
	var short := false
	for i: String in c: if int(stock.get(i, 0)) < int(c[i]): short = true
	return "Costs %s%s" % [cost_text(c), "   (not enough in the depot)" if short else ""]
