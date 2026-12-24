class_name FMachine
extends RefCounted
## Server state and tick of one factory machine (a gadget prop of kind f_*). Buffers hold items by id; the manager moves items between
## belts, machines and crates. Burners hold heat seconds from fuel items; when a power grid assigns `power` (0..1) the machine runs on
## that instead and burns nothing. Measured rates (items per minute over the last 60 loaded seconds) feed the flow graph.
const WINDOW := 60

var pid := 0
var kind := ""
var logic := ""               ## how it behaves: drill, recipe, hopper, sorter, store
var def := {}
var cell := Vector3i.ZERO
var facing := 0               ## 0..3, the way the prop faces (sorter front)
var inbuf := {}               ## item -> count, ingredients
var outbuf := {}              ## item -> count, products (bin: the stock)
var fuel := {}                ## item -> count
var heat := 0.0               ## seconds of heat left in the flame
var progress := 0.0
var cur := {}                 ## recipe being cooked
var enabled := true
var recipe_id := ""           ## "" = any recipe whose ingredients are there
var filter := ""
var power := -1.0             ## -1 = no grid (burns fuel); 0..1 = share of the power it gets (the logistics layer sets it)
var working := false
var starved := false
var depth := 1                ## drill: how far below the machine the head is
var hold := ""                ## sorter: the item it carries
var cool := 0.0
var lit_until := 0.0          ## burners stay lit a moment after their last work
var rr := 0
var rate_in := {}             ## item -> items per minute, measured
var rate_out := {}
var loaded_s := 0              ## seconds the measurement covers (at most WINDOW)
var _bins_in := {}             ## item -> PackedInt32Array(WINDOW)
var _bins_out := {}
var _cnt_in := {}
var _cnt_out := {}
var _bin_i := 0
var _last_vein := Vector3i(-99999, 0, 0)
# wave 2 (logistics, power, problems)
var home: FactoryManager       ## set by the manager (server)
var now := 0.0                 ## factory clock of the last tick
var problem := 0               ## P_*: why the machine is not working (0 = nothing wrong)
var need := ""                 ## the missing ingredient behind P_INPUT
var on_grid := false           ## its power share comes from FactoryPower
var want := false              ## asks the grid for power although it is not working yet
var ratio := 0.5               ## splitter: share for the first exit
var credit := 0.0
var supply_kw := 0.0           ## generator: what it offers its net right now (0 = no fuel or switched off)
var load := 0.0                ## generator: share of its supply the net asks for (set by FactoryPower)
var link_pid := 0              ## tunnel in: its exit; loader, unloader: the vehicle beside it
var link_dist := 0.0
var queue: Array = []          ## tunnel in: [[item, due]] on their way
var last_src := -1             ## merger: who was served last
var pending_src := -1
var seen := {}                 ## merger: source cell key -> clock of its last attempt
var served := {}               ## merger: source cell key -> serial number of the last item taken from it
var serial := 0
var scan_at := -99.0
const P_NONE := 0
const P_POWER := 1
const P_FULL := 2
const P_INPUT := 3
const P_FUEL := 4
const P_VEHICLE := 5
const P_LINK := 6
const P_GROUND := 7
const P_WATER := 8
const PROBLEMS := ["", "No power", "Output full", "Missing input", "No fuel", "No vehicle", "No exit", "No ore below", "No running water"]

func setup(p_pid: int, p_kind: String, p_cell: Vector3i, p_facing: int) -> void:
	pid = p_pid; kind = p_kind; cell = p_cell; facing = p_facing
	def = Recipes.machine(kind)
	logic = str(def.get("logic", kind))

func total(buf: Dictionary) -> int:
	var n := 0
	for k: String in buf: n += buf[k]
	return n

func out_cap() -> int: return int(def.get("out_cap", def.get("cap", 20)))
func is_burner() -> bool: return bool(def.get("burner", false))
func lit(now: float) -> bool: return now < lit_until

## Power the machine asks the grid for right now, in kW (0 when idle or switched off).
func demand_kw() -> float:
	if is_burner() and power < 0.0: return 0.0            # burning fuel, not on the grid
	return float(def.get("power_kw", 0.0)) if (working or problem == P_POWER or want) else 0.0

## True for machines that cannot work without a power net (unless the host rule factory_power is off).
func needs_power() -> bool: return bool(def.get("needs_power", false)) and FFlow.power_on()

## The number a chip reads on the Problem port: the reason, plus 16 x (item index + 1) when an ingredient is missing.
func problem_code() -> int:
	return problem + (16 * (FactoryItems.idx(need) + 1) if need != "" and problem == P_INPUT else 0)

func problem_text() -> String:
	if problem == P_NONE: return ""
	if problem == P_INPUT and need != "": return "Missing %s" % FactoryItems.name_of(need)
	return str(PROBLEMS[problem])

func _stall(code: int, item := "") -> void:
	problem = code; need = item
	starved = code in [P_INPUT, P_FUEL, P_POWER, P_GROUND, P_VEHICLE, P_LINK, P_WATER]

## Why a machine that cannot burn or draw power is stopped.
func _no_energy() -> int:
	return P_POWER if (power >= 0.0 or needs_power()) else P_FUEL

# --- buffers -------------------------------------------------------------------------------------------------------

func _add(buf: Dictionary, item: String, n: int) -> void: buf[item] = buf.get(item, 0) + n

func _take(buf: Dictionary, item: String, n: int) -> void:
	var left: int = buf.get(item, 0) - n
	if left <= 0: buf.erase(item)
	else: buf[item] = left

func can_accept(item: String) -> bool:
	if FFlow.OWN.has(logic): return FFlow.can_accept(self, item)
	match logic:
		"hopper": return total(outbuf) < out_cap()
		"store": return total(outbuf) < int(def.cap)
		"sorter": return hold == ""
		"drill", "anchor": return is_burner() and _is_fuel(item) and total(fuel) < int(def.fuel_cap)
		"recipe":
			if _is_input(item): return int(inbuf.get(item, 0)) < int(def.in_cap)
			return _is_fuel(item) and total(fuel) < int(def.fuel_cap)
	return false

func _is_input(item: String) -> bool:
	if recipe_id != "":
		var r := Recipes.recipe(recipe_id)
		return not r.is_empty() and r.machine == kind and r["in"].has(item)
	return item in Recipes.inputs_of(kind)

func _is_fuel(item: String) -> bool:
	return is_burner() and FactoryItems.fuel_of(item) > 0.0 and not (logic != "drill" and item in Recipes.inputs_of(kind))

## A sorter takes nothing from the cells it delivers to (its front, and its sides while a filter is set).
func takes_from(from: Vector3i) -> bool:
	if FFlow.OWN.has(logic): return FFlow.takes_from(self, from)
	if logic != "sorter": return true
	var d := from - cell
	if d == BeltSim.DIRS[facing]: return false
	return filter == "" or not (d == BeltSim.DIRS[(facing + 1) % 4] or d == BeltSim.DIRS[(facing + 3) % 4])

## Takes one item in. The caller checked can_accept.
func accept(item: String) -> void:
	if FFlow.OWN.has(logic): FFlow.accept(self, item); _count(_cnt_in, item, 1); return
	match logic:
		"hopper", "store": _add(outbuf, item, 1)
		"sorter": hold = item; cool = maxf(cool, 0.0)
		"drill", "anchor": _add(fuel, item, 1)
		"recipe":
			if _is_input(item): _add(inbuf, item, 1)
			else: _add(fuel, item, 1)
	_count(_cnt_in, item, 1)

func _count(d: Dictionary, item: String, n: int) -> void: d[item] = d.get(item, 0) + n

## The flow layer (Anchor areas, offline time) moves whole batches: takes up to `n` ingredients out of the input and puts up to `n` products
## into the output, within the machine's room. Returns how many moved.
func flow_take(item: String, n: int) -> int:
	var got := mini(n, int(inbuf.get(item, 0)))
	if got > 0: _take(inbuf, item, got); _count(_cnt_in, item, got)
	return got

func flow_put(item: String, n: int) -> int:
	var put := clampi(n, 0, room_for_output())
	if put > 0: _add(outbuf, item, put); _count(_cnt_out, item, put)
	return put

## Room for `n` of an item in the output (used by the hopper that swallows a crate).
func room_for_output() -> int:
	return maxi(0, (int(def.cap) if logic == "store" else out_cap()) - total(outbuf))

func stock(item := "") -> int:
	return total(outbuf) if item == "" else int(outbuf.get(item, 0))

## Flow layer (AnchorFlow): a whole batch arrives from a neighbour or a belt. Takes what fits, counts nothing in the measured rates (those only
## describe loaded time). Returns how many were taken.
func flow_give(item: String, n: int) -> int:
	var room := 0
	var into := outbuf
	match logic:
		"hopper", "store": room = room_for_output()
		"drill", "anchor":
			if not _is_fuel(item): return 0
			room = int(def.fuel_cap) - total(fuel); into = fuel
		"recipe":
			if _is_input(item): room = int(def.in_cap) - int(inbuf.get(item, 0)); into = inbuf
			elif _is_fuel(item): room = int(def.fuel_cap) - total(fuel); into = fuel
	var put := clampi(n, 0, maxi(0, room))
	if put > 0: _add(into, item, put)
	return put

## Seconds of heat the machine could still make from its flame and fuel.
func heat_left() -> float:
	var h := heat
	for item: String in fuel: h += FactoryItems.fuel_of(item) * float(fuel[item])
	return h

## Burns `seconds` of work worth of heat (flame first, then fuel items). Returns what was burned: {"seconds": s, "items": {item: n}}.
func flow_burn(seconds: float) -> Dictionary:
	var need := seconds * float(def.get("heat_rate", 1.0))
	var used := {}
	var burned := 0.0
	while need > 0.0001:
		if heat <= 0.0:
			var got := ""
			for item: String in fuel:
				if fuel[item] > 0: got = item; break
			if got == "": break
			_take(fuel, got, 1); heat += FactoryItems.fuel_of(got); used[got] = int(used.get(got, 0)) + 1
		var d := minf(heat, need)
		heat -= d; need -= d; burned += d
	lit_until = 0.0
	return {"seconds": burned / maxf(0.0001, float(def.get("heat_rate", 1.0))), "items": used}

# --- heat ----------------------------------------------------------------------------------------------------------

## True when the machine can work for `dt` seconds; burns fuel or follows the grid.
func _burn(dt: float, now: float) -> bool:
	if power >= 0.0:
		if power <= 0.0: return false
		lit_until = now + 1.5
		return true
	if not is_burner(): return not needs_power()
	if heat <= 0.0:
		for item: String in fuel.keys():
			if fuel[item] > 0:
				_take(fuel, item, 1); heat += FactoryItems.fuel_of(item); break
		if heat <= 0.0: return false
	heat -= dt * float(def.get("heat_rate", 1.0))
	lit_until = now + 1.5
	return true

func speed() -> float: return power if power >= 0.0 else 1.0

# --- tick ----------------------------------------------------------------------------------------------------------

func tick(dt: float, mgr: FactoryManager) -> void:
	working = false; problem = P_NONE; need = ""; want = false; now = mgr.clock
	if not enabled:
		starved = false
		if logic == "generator": supply_kw = 0.0
	else:
		match logic:
			"drill": _tick_drill(dt, mgr)
			"recipe": _tick_recipe(dt, mgr)
			"sorter": _tick_sorter(dt, mgr)
			"anchor": _tick_anchor(dt, mgr)
			"hopper", "store":
				starved = false
				if room_for_output() <= 0: problem = P_FULL
			_:
				starved = false
				if FFlow.OWN.has(logic): FFlow.tick(self, dt, mgr)
	cool -= dt
	if logic != "sorter" and not FFlow.NO_EJECT.has(logic): _eject(mgr, dt)

## An Anchor only keeps its area awake while it burns fuel or has power; AnchorManager reads `working`.
func _tick_anchor(dt: float, fm: FactoryManager) -> void:
	starved = not _burn(dt, fm.clock)
	working = not starved

func _tick_drill(dt: float, fm: FactoryManager) -> void:
	if total(outbuf) >= out_cap(): starved = false; problem = P_FULL; return
	var v := _dig_cell(fm)
	if v.is_empty(): _stall(P_GROUND); return
	if not _burn(dt, fm.clock): _stall(_no_energy()); return
	starved = false; working = true
	var t := float(def.time) * (2.0 if v.get("deep", false) else 1.0)
	progress += dt * speed()
	if progress >= t:
		progress -= t
		var item := fm.vein_take(cell + Vector3i(0, -depth, 0), 1)
		if item != "":
			_add(outbuf, item, 1); _count(_cnt_out, item, 1)

## The cell the head works on: moves the head down through air, "" when nothing can be dug (bedrock, the end of the shaft, an unloaded column).
func _dig_cell(fm: FactoryManager) -> Dictionary:
	var maxd := int(def.depth)
	while depth <= maxd:
		var c := cell + Vector3i(0, -depth, 0)
		if not fm.world.voxels.is_loaded(c): return {}
		var id := fm.world.voxels.get_block(c)
		if id == 0 or BlockTable.fluid[id] == 1: depth += 1; continue
		return fm.vein_at(c)
	return {}

func _tick_recipe(dt: float, fm: FactoryManager) -> void:
	if cur.is_empty():
		cur = _pick_recipe(fm)
		if cur.is_empty(): _stall(P_INPUT, _missing()); return
		for i: String in cur["in"]: _take(inbuf, i, int(cur["in"][i]))
		progress = 0.0
	var room := true
	for o: String in cur["out"]: if int(outbuf.get(o, 0)) + int(cur["out"][o]) > out_cap(): room = false
	if not room: starved = false; problem = P_FULL; return
	if not _burn(dt, fm.clock): _stall(_no_energy()); return
	starved = false; working = true
	progress += dt * speed()
	if progress >= float(cur.time):
		for o: String in cur["out"]:
			_add(outbuf, o, int(cur["out"][o])); _count(_cnt_out, o, int(cur["out"][o]))
		cur = {}; progress = 0.0

## The first ingredient that is missing for the recipe the machine is closest to (the chosen one, else the one with fewest ingredients lacking).
func _missing() -> String:
	var best := ""
	var best_n := 99
	for r: Dictionary in Recipes.for_machine(kind):
		if recipe_id != "" and r.id != recipe_id: continue
		var lack := ""
		var n := 0
		for i: String in r["in"]:
			if int(inbuf.get(i, 0)) < int(r["in"][i]):
				n += 1
				if lack == "": lack = i
		if n > 0 and n < best_n: best = lack; best_n = n
	return best

func _pick_recipe(fm: FactoryManager = null) -> Dictionary:
	for r: Dictionary in Recipes.for_machine(kind):
		if recipe_id != "" and r.id != recipe_id: continue
		if fm != null and fm.recipe_gate.is_valid() and not fm.recipe_gate.call(r): continue
		var ok := true
		for i: String in r["in"]: if int(inbuf.get(i, 0)) < int(r["in"][i]): ok = false
		if ok: return r
	return {}

func _tick_sorter(dt: float, fm: FactoryManager) -> void:
	starved = hold == ""
	if hold == "" or cool > 0.0: return
	var dirs: Array[int] = [facing]
	if filter != "" and hold != filter: dirs = [(facing + 3) % 4, (facing + 1) % 4]
	for d in dirs:
		var target := cell + BeltSim.DIRS[d]
		if fm.deliver(target, hold, cell):
			_count(_cnt_out, hold, 1)
			hold = ""; cool = 1.0 / float(def.rate); working = true
			return

## Pushes products into the neighbours: belts that do not lead back here, and machines that take them.
func _eject(fm: FactoryManager, dt: float) -> void:
	if outbuf.is_empty(): return
	if logic == "store" and not enabled: return
	var budget := 2
	if logic == "store": budget = maxi(1, roundi(float(def.rate) * dt))
	var items: Array = outbuf.keys()
	for item: String in items:
		if filter != "" and logic == "store" and item != filter: continue
		while budget > 0 and int(outbuf.get(item, 0)) > 0:
			var sent := false
			for k in 6:
				var d := (rr + k) % 6
				var n := cell + (BeltSim.DIRS[d] if d < 4 else Vector3i(0, 1 if d == 4 else -1, 0))
				if fm.deliver(n, item, cell):
					_take(outbuf, item, 1)
					if logic == "hopper" or logic == "store": _count(_cnt_out, item, 1)   # the others count what they make
					rr = (d + 1) % 6; sent = true; break
			if not sent: break
			budget -= 1
		if budget <= 0: break

# --- measured rates ------------------------------------------------------------------------------------------------

## Once per second of loaded time.
func roll() -> void:
	_bin_i = (_bin_i + 1) % WINDOW
	for pair: Array in [[_cnt_in, _bins_in, rate_in], [_cnt_out, _bins_out, rate_out]]:
		var cnt: Dictionary = pair[0]; var bins: Dictionary = pair[1]; var rate: Dictionary = pair[2]
		for item: String in cnt:
			if not bins.has(item):
				var fresh := PackedInt32Array()
				fresh.resize(WINDOW)
				bins[item] = fresh
		for item: String in bins:
			var b: PackedInt32Array = bins[item]
			b[_bin_i] = int(cnt.get(item, 0))
			bins[item] = b
			var sum := 0
			for v in b: sum += v
			rate[item] = float(sum) * 60.0 / float(mini(loaded_s + 1, WINDOW))
		cnt.clear()
	loaded_s = mini(loaded_s + 1, WINDOW)

func rate_out_total() -> float:
	var r := 0.0
	for v: float in rate_out.values(): r += v
	return r

## What the flow graph needs: per item, items per minute in and out, measured over `seconds` loaded seconds.
func measured() -> Dictionary:
	return {"in": rate_in.duplicate(), "out": rate_out.duplicate(), "seconds": loaded_s}

# --- saving --------------------------------------------------------------------------------------------------------

func save() -> Dictionary:
	return {"in": inbuf.duplicate(), "out": outbuf.duplicate(), "fuel": fuel.duplicate(), "heat": heat, "progress": progress,
		"cur": str(cur.get("id", "")), "depth": depth, "hold": hold, "recipe": recipe_id, "filter": filter,
		"ri": rate_in.duplicate(), "ro": rate_out.duplicate(), "ls": loaded_s,
		"q": queue.map(func(e: Array) -> Array: return [e[0], snappedf(maxf(0.0, float(e[1]) - _clock()), 0.01)])}

func _clock() -> float: return home.clock if home != null else now

func load_state(d: Dictionary) -> void:
	for pair: Array in [["in", inbuf], ["out", outbuf], ["fuel", fuel]]:
		var src: Variant = d.get(pair[0], {})
		if src is Dictionary: for k: String in src: if FactoryItems.has(k): (pair[1] as Dictionary)[k] = maxi(0, int(src[k]))
	heat = maxf(0.0, float(d.get("heat", 0.0))); progress = maxf(0.0, float(d.get("progress", 0.0)))
	cur = Recipes.recipe(str(d.get("cur", ""))) if str(d.get("cur", "")) != "" else {}
	depth = clampi(int(d.get("depth", 1)), 1, int(def.get("depth", 16)) + 1)
	hold = str(d.get("hold", "")) if FactoryItems.has(str(d.get("hold", ""))) else ""
	recipe_id = str(d.get("recipe", "")); filter = str(d.get("filter", ""))
	for pair: Array in [["ri", rate_in], ["ro", rate_out]]:   # the measured rates: an Anchor area needs them after a restart
		var src2: Variant = d.get(pair[0], {})
		if src2 is Dictionary: for k: String in src2: if FactoryItems.has(k): (pair[1] as Dictionary)[k] = maxf(0.0, float(src2[k]))
	loaded_s = clampi(int(d.get("ls", 0)), 0, WINDOW)
	queue = []
	for e: Variant in d.get("q", []):
		if e is Array and (e as Array).size() >= 2 and FactoryItems.has(str(e[0])): queue.append([str(e[0]), _clock() + float(e[1])])
