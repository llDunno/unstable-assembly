class_name FactoryManager
extends Node
## OWNER FA (factory core, docs/FACTORY.md). `world.factory`: belts as segments (BeltSim), machines (FMachine, gadget props of kind f_*),
## crates and heaps (props that hold items), veins, the receivers between all of them. Server: simulates and sends events to the players
## near a belt; client: simulates the same belt rule and corrects itself from the server's states. Messages 460-469 (FMsg).
## The interface other layers use is documented in game/docs/DESIGN.md, section "Factory".

signal machine_added(m: FMachine)
signal machine_removed(pid: int)
signal belt_changed(cell: Vector3i)
## A streamed column came or went (key = z * nx + x). Machines and belts in an unloaded column stand still; `keep_active` can keep a cell alive.
signal region_event(key: int, loaded: bool)

const MACHINE_STEP := 0.2
const SCAN_STEP := 0.25
const NEAR := 72.0              ## players this close to a segment get its events and corrections
const CORRECT_EVERY := 5        ## seconds between two corrections of the same segment
const FIRE_CHECK := 4.0

var world: World
var sim := BeltSim.new()
var machines := {}              ## pid -> FMachine
var machine_at := {}            ## cell key -> FMachine
var crates := {}                ## pid -> [item id, count], crates and heaps
var heaps := {}                 ## pid -> true for the crates that are heaps
var heap_touch := {}            ## heap pid -> clock of the last time something was added
var belt_owner := {}            ## cell key -> peer who placed it
var veins := {}                 ## cell key -> units left of a part-dug cell
var drops := {}                 ## end cell key -> {"t": time of the first item, item id -> count}: items on their way out of a belt end
var limbo: Array = []           ## [[item, count, pos, owner]] spills that found no room yet
var clock := 0.0
var view: FactoryClient         ## clients (and a listen host)
var bodies: BeltBodies          ## belt collision, everywhere
## Other layers: Callable(cell: Vector3i) -> Dictionary {item, units, deep} or {}. Asked before the block table; deep veins never run out.
var vein_sources: Array[Callable] = []
## Callable(cell: Vector3i) -> bool: true keeps machines and belts at that cell running although its column is not loaded (the Anchor).
var keep_active: Array[Callable] = []
## Callable(pid: int) -> float: power share 0..1 of a machine (the power layer); unset = burners burn fuel.
var power_provider := Callable()
var stats := {"crates_made": 0, "spilled_items": 0, "dropped_items": 0}
var anchors: AnchorManager      ## chunk loader blocks and the flow graph of unwatched areas (factory/anchors.gd)
var farm: FarmManager           ## crops (factory/farm.gd)
var recipe_gate := Callable()   ## Callable(recipe: Dictionary) -> bool; a mode (Millrace tiers) may lock recipes
var parts := {}                 ## name -> object with save_part() -> Dictionary and load_part(d): extra world data (anchors, farm, modes)
var throttle := 1.0             ## the tick watchdog runs the factory every 1/throttle step (items wait, nothing is lost)
var paused := false             ## the watchdog holds the factory
var cost_us := 0                ## microseconds the factory used since the watchdog last looked
var _thr := 0.0
var pause_unwatched := true     ## cells that no player is near stand still, except inside an Anchor area (server.cfg factory_pause_unwatched)
var watch_radius := 112.0       ## metres (square) around a player that count as watched (server.cfg factory_watch_radius)
var power: FactoryPower         ## server: electricity (the world's electric nets when they exist, else an own grid)
var cargo: FactoryCargo         ## server: bulk cargo of vehicles
var orders: FactoryOrders       ## server: order board, contracts, marks
var ledger: FactoryLedger       ## server: production statistics
var _sv := false
var _acc := 0.0
var _macc := 0.0
var _sacc := 0.0
var _sec := 0.0
var _tick := 0
var _count_for_new := 0
var _placing := false
var _fire_t := 0.0
var _buckets := {}
var _max_belts := 16000
var _eyes: Array[Vector3] = []
var _eyes_t := 99.0
var _forced := false
var zone_px := 64              ## client: the Anchor area size of the server (sent with the crops), for the outline
var _pending_parts := {}
var _blasts: Array = []        ## deferred explosions [pos, radius, damage, by]
var _blast_t := 0.0

func setup(w: World) -> void:
	world = w
	_sv = Net.is_server()
	FactoryItems.ensure(); Recipes.ensure()
	Net.on_server(FMsg.BELT_SET, _sv_belt_set, [Proto.V3I, Proto.I, Proto.I], 30.0)
	Net.on_server(FMsg.BELT_DEL, _sv_belt_del, [Proto.V3I], 30.0)
	Net.on_server(FMsg.PLACE, _sv_place, [Proto.S, Proto.V3I, Proto.I], 8.0)
	Net.on_server(FMsg.PANEL_ACT, _sv_panel_act, [Proto.I, Proto.S, Proto.S], 12.0)
	Net.on_client(FMsg.BELTS, _cl_belts)
	Net.on_client(FMsg.BELT_DELTA, _cl_delta)
	Net.on_client(FMsg.EVENTS, _cl_events)
	Net.on_client(FMsg.STATE, _cl_state)
	Net.on_client(FMsg.PANEL, _cl_panel)
	Net.on_client(FMsg.CRATE, _cl_crate)
	_max_belts = int(Config.sv("factory_max_belts", 16000))
	pause_unwatched = bool(Config.sv("factory_pause_unwatched", true))
	watch_radius = float(Config.sv("factory_watch_radius", 112.0))
	anchors = AnchorManager.new(); anchors.setup(self)
	farm = FarmManager.new(); farm.name = "Farm"; add_child(farm); farm.setup(self)
	register_part("anchors", anchors)
	register_part("farm", farm)
	bodies = BeltBodies.new(); bodies.name = "Bodies"; add_child(bodies)
	belt_changed.connect(func(c: Vector3i) -> void: bodies.sync_cell(sim, c))
	if _sv:
		cargo = FactoryCargo.new(self); orders = FactoryOrders.new(self); ledger = FactoryLedger.new(self)
		power = FactoryPower.new(self)
		sim.record = true
		sim.receiver = _receive
		sim.active_fn = is_active
		w.props.prop_added.connect(_on_prop_added)
		w.props.prop_removed.connect(_on_prop_removed)
		w.voxels.block_changed.connect(_on_block)
		w.voxels.region_loading.connect(func(key: int, _d: Dictionary) -> void: region_event.emit(key, true))
		w.voxels.region_unloading.connect(func(key: int, _d: Dictionary) -> void: region_event.emit(key, false))
		for p: Prop in w.props.props.values(): _on_prop_added(p)
	if Net.is_client():
		view = FactoryClient.new(); view.name = "View"; add_child(view); view.setup(self)

# --- contract for other layers -----------------------------------------------------------------------------------------------

## True when the cell is loaded or something (an Anchor) keeps it alive.
func is_active(cell: Vector3i) -> bool:
	if world.voxels.is_loaded(cell) and (_forced or not pause_unwatched or watched(cell)): return true
	for k: Callable in keep_active: if k.is_valid() and k.call(cell): return true
	return false

## True when a player is within `watch_radius` (square) of the cell. Nobody near = the cell is unwatched: its machines and belts stand still,
## unless an Anchor covers it (then AnchorFlow runs them as a rate calculation).
func watched(cell: Vector3i) -> bool:
	for e: Vector3 in _eyes: if absf(e.x - float(cell.x)) < watch_radius and absf(e.z - float(cell.z)) < watch_radius: return true
	return false

## True where the world's own rules (fire) run: near a player, or everywhere while pause_unwatched is off. An Anchor does not change this.
func runs_here(cell: Vector3i) -> bool:
	if _forced or not pause_unwatched or watched(cell): return true
	return anchors.night_slot(cell)   # Overnight Machines: only when the host allowed it, the server is empty, an Anchor covers the cell, and then one frame in a few

## The same for a point in the world (a prop, a walker, an explosion).
func runs_at(pos: Vector3) -> bool:
	if _forced or not pause_unwatched: return true
	return runs_here(Vector3i(pos.floor()))

## An explosion that was asked for where nothing runs waits here and goes off when the place runs again (a chain of TNT in an empty valley does not blow up unseen).
func defer_blast(pos: Vector3, radius: float, dmg: float, by: int) -> void:
	if _blasts.size() < 64: _blasts.append([pos, radius, dmg, by])

func _release_blasts() -> void:
	var list := _blasts
	_blasts = []
	for b: Array in list:
		if runs_at(b[0]): world.combat.explode(b[0], b[1], b[2], b[3])
		else: _blasts.append(b)

func _refresh_eyes() -> void:
	_eyes.clear()
	for p: PlayerInfo in Game.players.values():
		if p.ready: _eyes.append(p.position)

## Extra world data: an object with save_part() and load_part(d), saved as one entry of the world file.
func register_part(part_name: String, obj: Object) -> void:
	parts[part_name] = obj
	if _pending_parts.has(part_name):
		obj.call("load_part", _pending_parts[part_name]); _pending_parts.erase(part_name)

func machine_of_pid(pid: int) -> FMachine: return machines.get(pid)
func machine_in(cell: Vector3i) -> FMachine: return machine_at.get(BeltSim.key_of(cell))

## Power layer: the share (0..1) of power the machine gets, -1 returns it to burning fuel.
func set_power(pid: int, share: float) -> void:
	var m: FMachine = machines.get(pid)
	if m != null: m.power = share if share < 0.0 else clampf(share, 0.0, 1.0)

## kW the machine asks the grid for right now.
func power_demand(pid: int) -> float:
	var m: FMachine = machines.get(pid)
	return m.demand_kw() if m != null else 0.0

## What the vein layer knows about a cell: {item, units, total, deep} or {}.
func vein_at(cell: Vector3i) -> Dictionary:
	for src: Callable in vein_sources:
		if src.is_valid():
			var r: Variant = src.call(cell)
			if r is Dictionary and not (r as Dictionary).is_empty(): return r
	var id := world.voxels.get_block(cell)
	if id == 0 or BlockTable.protected_[id] == 1: return {}
	var s := FactoryItems.source_of(str(Registry.blocks[id].key))
	if s.is_empty(): return {}
	var k := BeltSim.key_of(cell)
	return {"item": str(s.item), "units": int(veins.get(k, int(s.units))), "total": int(s.units), "deep": false}

## Takes `n` units out of a vein cell, removes the block when the cell is spent. Returns the item id or "".
func vein_take(cell: Vector3i, n: int) -> String:
	var v := vein_at(cell)
	if v.is_empty(): return ""
	if v.get("deep", false): return str(v.item)
	var k := BeltSim.key_of(cell)
	var left: int = int(v.units) - n
	if left <= 0:
		veins.erase(k)
		world.voxels.set_block(cell, 0, 0)
	else: veins[k] = left
	return str(v.item)

## Measured flow of every loaded machine for the flow graph: [{pid, kind, cell, in, out, seconds}].
func flow_snapshot() -> Array:
	var out: Array = []
	for m: FMachine in machines.values():
		var d := m.measured()
		d["pid"] = m.pid; d["kind"] = m.kind; d["cell"] = m.cell
		out.append(d)
	return out

## Where a belt leads: follows belts from `cell` to the first machine or open end. {pid, cell} of the machine, pid 0 for an open end.
func trace_from(cell: Vector3i) -> Dictionary:
	var sg := sim.seg_at(cell)
	var guard := 0
	while sg != null and guard < 4096:
		guard += 1
		var nxt := sim.seg_of.get(sg.out_key) as BeltSim.Seg
		if nxt == null: break
		if nxt == sg: return {"pid": 0, "cell": BeltSim.cell_of(sg.out_key)}
		sg = nxt
	if sg == null: return {}
	var m: FMachine = machine_at.get(sg.out_key)
	return {"pid": m.pid if m != null else 0, "cell": BeltSim.cell_of(sg.out_key)}

# --- delivery between things ----------------------------------------------------------------------------------------------

## Hands one item to whatever is in `cell`: a belt that does not lead back to `from`, or a machine that takes it.
func has_receiver(cell: Vector3i, from: Vector3i) -> bool:
	var k := BeltSim.key_of(cell)
	var m: FMachine = machine_at.get(k)
	if m != null: return not (m.logic in ["pylon", "monitor", "tunnel_out", "unloader"]) and not (m.logic == "hopper" and machine_at.has(BeltSim.key_of(from)))
	return sim.belts.has(k) and sim.outs.get(k) != BeltSim.key_of(from)

func deliver(cell: Vector3i, item: String, from: Vector3i) -> bool:
	var k := BeltSim.key_of(cell)
	var m: FMachine = machine_at.get(k)
	if m != null:
		if m.logic == "hopper" and machine_at.has(BeltSim.key_of(from)): return false   # a hopper is a way in, machines do not push into it
		if m.can_accept(item) and m.takes_from(from) and not (m.logic == "sorter" and not m.enabled):
			m.accept(item); return true
		return false
	if sim.belts.has(k):
		if sim.outs.get(k) == BeltSim.key_of(from): return false
		return sim.insert(cell, FactoryItems.idx(item), 0.5)
	return false

## BeltSim receiver: a belt end that leads into a machine or into open air.
func _receive(sg: BeltSim.Seg, item_idx: int) -> bool:
	var item := FactoryItems.id_of(item_idx)
	var cell := BeltSim.cell_of(sg.out_key)
	var m: FMachine = machine_at.get(sg.out_key)
	if m != null:
		if m.can_accept(item) and m.takes_from(BeltSim.cell_of(sg.cells[sg.cells.size() - 1])): m.accept(item); return true
		return false
	if world.voxels.is_solid(cell) or not world.voxels.is_loaded(cell): return false
	var owner: int = belt_owner.get(sg.cells[sg.cells.size() - 1], 0)
	var pend: Dictionary = drops.get(sg.out_key, {})
	if pend.is_empty() and not _crate_room(owner): return false
	if not drops.has(sg.out_key): drops[sg.out_key] = {"t": clock}
	drops[sg.out_key]["t"] = clock
	drops[sg.out_key][item] = int(drops[sg.out_key].get(item, 0)) + 1
	stats.dropped_items += 1
	return true

# --- crates, heaps, spills ------------------------------------------------------------------------------------------------

## Loose crates in the world (heaps do not count).
func loose_crates() -> int: return crates.size() - heaps.size()

func loose_of(owner: int) -> int:
	var n := 0
	for pid: int in crates:
		if heaps.has(pid): continue
		var p := world.props.get_prop(pid)
		if p != null and p.owner_peer == owner: n += 1
	return n

func _crate_room(owner: int) -> bool:
	if loose_crates() >= int(Config.sv("factory_crates_max", 96)): return false
	return owner == 0 or loose_of(owner) < int(Config.sv("factory_crates_player", 12))

## Puts `n` items of `item` in a new crate at `pos`. Null when there is no prop room.
func make_crate(item: String, n: int, pos: Vector3, owner := 0) -> Prop:
	_count_for_new = clampi(n, 1, FactoryItems.crate_size)
	var p := world.props.spawn(FactoryItems.crate_def(item), Transform3D(Basis(Vector3.UP, randf() * TAU), pos), owner, false)
	_count_for_new = 0
	if p != null: stats.crates_made += 1
	return p

## Spills items (item id -> count) at a place: crates up to the loose limits of `owner`, the rest into heaps. Nothing is ever lost:
## what finds no prop room waits in `limbo` and is retried. Returns {crates, heaps, items}.
func spill(items: Dictionary, pos: Vector3, owner := 0) -> Dictionary:
	var made := {"crates": 0, "heaps": 0, "items": 0}
	var i := 0
	for item: String in items:
		var left: int = items[item]
		made.items += left
		left = _top_up(item, left, pos, owner)
		while left > 0 and _crate_room(owner):
			var n := mini(left, FactoryItems.crate_size)
			var ang := float(i) * 2.4
			var p := make_crate(item, n, pos + Vector3(cos(ang) * 0.35 * (1 + i % 3), 0.15 + 0.02 * i, sin(ang) * 0.35 * (1 + i % 3)), owner)
			if p == null: break
			left -= n; made.crates += 1; i += 1
		if left > 0:
			if _add_heap(item, left, pos): made.heaps += 1
			else: limbo.append([item, left, pos, owner])
	stats.spilled_items += made.items
	return made

## Fills part-empty loose crates of the same item close by before new ones are made. Returns what is left.
func _top_up(item: String, n: int, pos: Vector3, owner: int) -> int:
	for pid: int in crates:
		if n <= 0: break
		if heaps.has(pid) or crates[pid][0] != item or int(crates[pid][1]) >= FactoryItems.crate_size: continue
		var p := world.props.get_prop(pid)
		if p == null or p.held_by != 0 or p.owner_peer != owner or p.global_position.distance_to(pos) > 1.3: continue
		var add := mini(n, FactoryItems.crate_size - int(crates[pid][1]))
		_set_crate(pid, int(crates[pid][1]) + add); n -= add
	return n

func _add_heap(item: String, n: int, pos: Vector3) -> bool:
	for pid: int in crates:
		var p := world.props.get_prop(pid)
		if p == null or not heaps.has(pid) or crates[pid][0] != item: continue
		var d := p.global_position.distance_to(pos)
		# one breaking event makes one heap: a heap that grew a moment ago takes what falls within 12 m
		if d < 3.0 or (d < 12.0 and clock - float(heap_touch.get(pid, -99.0)) < 3.0):
			heap_touch[pid] = clock
			_set_crate(pid, int(crates[pid][1]) + n); return true
	_count_for_new = n
	var h := world.props.spawn(FactoryItems.heap_def(item), Transform3D(Basis(Vector3.UP, randf() * TAU), pos + Vector3(0, 0.1, 0)), 0, true)
	_count_for_new = 0
	if h != null: heap_touch[h.pid] = clock
	return h != null

func crate_of(pid: int) -> Array: return crates.get(pid, [])

func _set_crate(pid: int, n: int) -> void:
	var c: Array = crates.get(pid, [])
	if c.is_empty(): return
	c[1] = n
	var p := world.props.get_prop(pid)
	if p != null and not heaps.has(pid): p.mass = maxf(0.2, FactoryItems.mass_of(c[0]) * n)
	Net.broadcast(FMsg.CRATE, [world.session, pid, FactoryItems.idx(c[0]), n])

## Takes up to `n` items out of a crate or heap (removes it when empty). Returns how many came out.
func take_from_crate(pid: int, n: int) -> int:
	var c: Array = crates.get(pid, [])
	if c.is_empty(): return 0
	var got := mini(n, int(c[1]))
	if got >= int(c[1]):
		world.props.remove(pid)
	else: _set_crate(pid, int(c[1]) - got)
	return got

func _flush_drops() -> void:
	for k: int in drops.keys():
		var d: Dictionary = drops[k]
		var cell := BeltSim.cell_of(k)
		var owner: int = 0
		for item: String in d.keys():
			if item == "t": continue
			var n: int = d[item]
			if n >= FactoryItems.crate_size or clock - float(d.t) > 1.5:
				var take := mini(n, FactoryItems.crate_size)
				if not _crate_room(owner) and n < FactoryItems.crate_size: continue
				var p := make_crate(item, take, Vector3(cell) + Vector3(0.5 + randf_range(-0.2, 0.2), 0.45, 0.5 + randf_range(-0.2, 0.2)), owner)
				if p == null: continue
				p.linear_velocity = Vector3(BeltSim.DIRS[_end_dir(k)]) * 1.2 + Vector3(0, 0.6, 0)
				if n - take <= 0: d.erase(item)
				else: d[item] = n - take
		if d.size() <= 1: drops.erase(k)

## The direction of the belt that ends at an open cell (crates leave the end the way the belt went).
func _end_dir(out_key: int) -> int:
	var c := BeltSim.cell_of(out_key)
	for d in 4:
		for s in range(-1, 2):
			var f := BeltSim.key_of(c - BeltSim.DIRS[d] - Vector3i(0, s, 0))
			if sim.belts.get(f, -1) == BeltSim.code_of(d, s): return d
	return 0

func _retry_limbo() -> void:
	if limbo.is_empty(): return
	var list := limbo
	limbo = []
	for e: Array in list: spill({e[0]: e[1]}, e[2], e[3])

# --- props come and go ----------------------------------------------------------------------------------------------------

func _on_prop_added(p: Prop) -> void:
	var item := str(p.def.get("crate", p.def.get("heap", "")))
	if item != "":
		var n := _count_for_new if _count_for_new > 0 else FactoryItems.crate_size
		crates[p.pid] = [item, n]
		if p.def.has("heap"): heaps[p.pid] = true
		else: p.mass = maxf(0.2, FactoryItems.mass_of(item) * n)
		Net.broadcast(FMsg.CRATE, [world.session, p.pid, FactoryItems.idx(item), n])
		return
	if not p.def.get("factory", false): return
	var kind := str(p.def.machine)
	var cell := Vector3i((p.global_position).floor())
	var fwd := -p.global_transform.basis.z
	var facing := 0
	var best := -2.0
	for d in 4:
		var dot := Vector3(BeltSim.DIRS[d]).dot(fwd)
		if dot > best: best = dot; facing = d
	if not _placing and not _aligned(p):
		_snap_later.call_deferred(p.pid)
		return
	var m := FMachine.new()
	m.setup(p.pid, kind, cell, facing)
	m.home = self
	machines[p.pid] = m
	machine_at[BeltSim.key_of(cell)] = m
	var g: Gadget = world.logic.gadgets.get(p.pid)
	if g != null:
		g.ins["Enable"] = 1.0
		if m.logic == "splitter": g.ins["Ratio"] = 0.5
	machine_added.emit(m)
	anchors.on_machine(m, p)

func _aligned(p: Prop) -> bool:
	var c := p.global_position
	var dx := absf(c.x - floorf(c.x) - 0.5); var dy := absf(c.y - floorf(c.y) - 0.5); var dz := absf(c.z - floorf(c.z) - 0.5)
	var f := -p.global_transform.basis.z
	return dx < 0.06 and dy < 0.06 and dz < 0.06 and absf(f.y) < 0.05 and (absf(f.x) < 0.05 or absf(f.z) < 0.05)

## A machine spawned without the factory's own placement (the generic prop request): put it on the grid by spawning it again.
func _snap_later(pid: int) -> void:
	var p := world.props.get_prop(pid)
	if p == null: return
	var def_id := p.def_id
	var owner := p.owner_peer
	var c := Vector3i(p.global_position.floor())
	var fwd := -p.global_transform.basis.z
	var yaw := atan2(-fwd.x, -fwd.z)
	yaw = roundf(yaw / (PI * 0.5)) * PI * 0.5
	world.props.remove(pid)
	_place(def_id, c, yaw, owner)

func _on_prop_removed(p: Prop) -> void:
	if crates.has(p.pid):
		crates.erase(p.pid); heaps.erase(p.pid); heap_touch.erase(p.pid)
		return
	if cargo != null: cargo.on_removed(p)
	var m: FMachine = machines.get(p.pid)
	if m == null: return
	machines.erase(p.pid)
	anchors.on_removed(p.pid)
	var k := BeltSim.key_of(m.cell)
	if machine_at.get(k) == m: machine_at.erase(k)
	var items := {}
	for buf: Dictionary in [m.inbuf, m.outbuf, m.fuel]:
		for i: String in buf: items[i] = int(items.get(i, 0)) + int(buf[i])
	if m.hold != "": items[m.hold] = int(items.get(m.hold, 0)) + 1
	for e: Array in m.queue: items[e[0]] = int(items.get(e[0], 0)) + 1
	if not items.is_empty(): spill(items, p.global_position + Vector3(0, 0.6, 0), p.owner_peer)
	machine_removed.emit(p.pid)

func _on_block(cell: Vector3i, _old: int, id: int, _by: int) -> void:
	if id != 0 and BlockTable.solid[id] == 1:
		var k := BeltSim.key_of(cell)
		if sim.belts.has(k): _remove_belt(cell, 0)

## Server: the machine prop and its cell. Used when a player or a script moves a machine.
func _refresh_cells() -> void:
	for m: FMachine in machines.values():
		var p := world.props.get_prop(m.pid)
		if p == null: continue
		var c := Vector3i(p.global_position.floor())
		if c != m.cell:
			var k := BeltSim.key_of(m.cell)
			if machine_at.get(k) == m: machine_at.erase(k)
			m.cell = c; machine_at[BeltSim.key_of(c)] = m

# --- belts: requests ------------------------------------------------------------------------------------------------------

func _may_build(peer: int, cell: Vector3i, reach := PropNet.REACH) -> PlayerInfo:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not p.alive: return null
	if not PropNet.take(_buckets, peer, 25.0, 40.0): return null
	if not world.mode.can_use_tool(p, "belt", null): world.ping.refuse(peer, "Not here"); return null
	if world.players.eye(p).distance_to(Vector3(cell) + Vector3.ONE * 0.5) > reach + 2.0: return null
	if not world.voxels.in_bounds(cell) or not world.voxels.is_loaded(cell): return null
	if not world.mode.can_edit_block(p, cell, 1): world.ping.refuse(peer, "You cannot build here"); return null
	return p

func _sv_belt_set(peer: int, d: Array) -> void:
	var cell: Vector3i = d[0]
	var dir: int = d[1]; var slope: int = d[2]
	if dir < 0 or dir > 3 or slope < -1 or slope > 1: return
	if _may_build(peer, cell) == null: return
	set_belt(cell, dir, slope, peer)

func _sv_belt_del(peer: int, d: Array) -> void:
	var cell: Vector3i = d[0]
	if _may_build(peer, cell) == null: return
	_remove_belt(cell, peer)

## Server: lays a belt (checked against blocks, machines and the belt limit). Returns false when it cannot be there.
func set_belt(cell: Vector3i, dir: int, slope: int, owner := 0) -> bool:
	var k := BeltSim.key_of(cell)
	if world.voxels.is_solid(cell) or machine_at.has(k): return false
	if not sim.belts.has(k) and sim.belt_count() >= _max_belts:
		if owner > 1: world.ping.refuse(owner, "Belt limit reached (%d)" % _max_belts)
		return false
	var o := BeltSim.out_cell(cell, dir, slope)
	var spill_ids := sim.set_belt(cell, dir, slope)
	belt_owner[k] = owner
	_after_edit(cell, BeltSim.code_of(dir, slope))
	if not spill_ids.is_empty(): _spill_ids(spill_ids, Vector3(cell) + Vector3(0.5, 0.5, 0.5), owner)
	return true

func _remove_belt(cell: Vector3i, owner: int) -> void:
	var k := BeltSim.key_of(cell)
	if not sim.belts.has(k): return
	var ids := sim.remove_belt(cell)
	belt_owner.erase(k)
	_after_edit(cell, -1)
	_spill_ids(ids, Vector3(cell) + Vector3(0.5, 0.5, 0.5), owner)

func _spill_ids(ids: PackedByteArray, pos: Vector3, owner: int) -> void:
	if ids.is_empty(): return
	var items := {}
	for i in ids:
		var id := FactoryItems.id_of(i)
		items[id] = int(items.get(id, 0)) + 1
	spill(items, pos, owner)

func _after_edit(cell: Vector3i, code: int) -> void:
	belt_changed.emit(cell)
	Net.broadcast(FMsg.BELT_DELTA, [world.session, cell, code])

## Server: places a machine on the grid.
func _sv_place(peer: int, d: Array) -> void:
	var def_id: String = d[0]
	var cell: Vector3i = d[1]
	var rot: int = d[2]
	var def := Registry.prop(def_id)
	if not def.get("factory", false): return
	var p := _may_build(peer, cell, PropNet.REACH)
	if p == null: return
	if world.props.count_for(peer) >= world.mode.max_props() or world.props.props.size() >= int(Config.sv("max_props_total", 400)):
		world.ping.refuse(peer, Refusals.spawn(world, p, "limit")); return
	if not world.mode.can_spawn_prop(p, def_id, Vector3(cell) + Vector3.ONE * 0.5): world.ping.refuse(peer, Refusals.spawn(world, p, "mode")); return
	if world.voxels.is_solid(cell) or machine_at.has(BeltSim.key_of(cell)) or sim.belts.has(BeltSim.key_of(cell)): world.ping.refuse(peer, "That cell is taken"); return
	var prop := _place(def_id, cell, float(rot & 3) * PI * 0.5, peer)
	if prop != null:
		world.props.push_undo(peer, {"k": "spawn", "ids": [prop.pid]})
		world.props.fx("spawn", prop.global_position)

func _place(def_id: String, cell: Vector3i, yaw: float, owner: int) -> Prop:
	var k := BeltSim.key_of(cell)
	if world.voxels.is_solid(cell) or machine_at.has(k) or sim.belts.has(k): return null
	_placing = true
	var prop := world.props.spawn(def_id, Transform3D(Basis(Vector3.UP, yaw), Vector3(cell) + Vector3.ONE * 0.5), owner, true)
	_placing = false
	return prop

# --- the server loop -------------------------------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if not _sv or world == null or world.sim.frozen or paused: return
	if throttle < 1.0:
		_thr += throttle
		if _thr < 1.0: return
		_thr -= 1.0
	var t0 := Time.get_ticks_usec()
	_run(dt)
	cost_us += Time.get_ticks_usec() - t0

## Server: runs `seconds` of factory time at once (tests, catching up).
func advance(seconds: float, step := 0.05) -> void:
	var t := 0.0
	_forced = true
	while t < seconds:
		_run(step); t += step
	_forced = false

func _run(dt: float) -> void:
	clock += dt
	_eyes_t += dt
	if _eyes_t >= SCAN_STEP and not _forced:
		_eyes_t = 0.0; _refresh_eyes()
	anchors.tick(dt)
	farm.tick(dt)
	if not _blasts.is_empty():
		_blast_t += dt
		if _blast_t >= 1.0: _blast_t = 0.0; _release_blasts()
	_acc += dt
	var n := 0
	while _acc >= BeltSim.STEP and n < 3:
		_acc -= BeltSim.STEP; n += 1
		sim.step()
		_send_events()
	if n == 3: _acc = 0.0
	_macc += dt
	if _macc >= MACHINE_STEP:
		_machines(_macc); _macc = 0.0
	_sacc += dt
	if _sacc >= SCAN_STEP:
		_sacc = 0.0; _scan()
	_sec += dt
	if _sec >= 1.0:
		_sec -= 1.0; _second()

func _machines(dt: float) -> void:
	power.update(dt)
	for m: FMachine in machines.values():
		if not is_active(m.cell): continue
		var g: Gadget = world.logic.gadgets.get(m.pid)
		if g != null:
			m.enabled = float(g.ins.get("Enable", 1.0)) != 0.0
			if g.ins.has("Recipe"): m.recipe_id = str(g.ins.Recipe)
			if g.ins.has("Filter"): m.filter = str(g.ins.Filter)
			if g.ins.has("Ratio"): m.ratio = clampf(float(g.ins.Ratio), 0.0, 1.0)
		if power_provider.is_valid(): m.power = float(power_provider.call(m.pid))
		else: power.apply(m)
		m.tick(dt, self)

func _second() -> void:
	_tick += 1
	sim.refresh_active()
	_refresh_cells()
	_flush_drops()
	_retry_limbo()
	orders.tick(1.0); ledger.tick(1.0)
	for m: FMachine in machines.values():
		if not is_active(m.cell): continue
		m.roll()
		var g: Gadget = world.logic.gadgets.get(m.pid)
		if g != null: _publish(m, g)
	_send_corrections()
	_fire_t += 1.0
	if _fire_t >= FIRE_CHECK:
		_fire_t = 0.0; _burn_neighbours()

func _publish(m: FMachine, g: Gadget) -> void:
	var count := m.stock(m.filter) if m.logic == "store" else m.stock()
	world.logic.set_out(g, "Count", float(count))
	world.logic.set_out(g, "Rate", snappedf(m.rate_out_total(), 0.1))
	var full := m.total(m.outbuf) >= (int(m.def.cap) if m.logic == "store" else m.out_cap())
	world.logic.set_out(g, "Full", 1.0 if full else 0.0)
	world.logic.set_out(g, "Starved", 1.0 if m.starved and m.enabled else 0.0)
	world.logic.set_out(g, "Power", m.demand_kw() if m.working else 0.0)
	if m.logic == "drill": world.logic.set_out(g, "Depth", float(m.depth))
	world.logic.set_out(g, "Problem", float(m.problem_code() if m.enabled else 0))
	if m.logic == "generator": world.logic.set_out(g, "Supply", m.supply_kw)
	world.logic.set_out(g, "Working", 1.0 if m.working or (m.logic == "generator" and m.supply_kw > 0.0) else 0.0)
	if m.logic == "monitor":
		var st := ledger.stock()
		var all := 0
		for i: String in st: all += int(st[i])
		world.logic.set_out(g, "Count", float(all)); world.logic.set_out(g, "Rate", snappedf(ledger.total_rate(), 0.1))

## A burner that is lit can set fire to flammable blocks next to it (under the fire rule); a stone hearth is safe.
func _burn_neighbours() -> void:
	if world.sim == null or world.sim.level("fire") == "off": return
	for m: FMachine in machines.values():
		if not m.is_burner() or not m.lit(clock): continue
		for d in 6:
			var c := m.cell + (BeltSim.DIRS[d] if d < 4 else Vector3i(0, 1 if d == 4 else -1, 0))
			var id := world.voxels.get_block(c)
			if id != 0 and Materials.flam[BlockTable.mat[id]] > 0 and randf() < 0.35:
				world.sim.ignite(c, 0); break

# --- crates and hoppers ---------------------------------------------------------------------------------------------------

func _scan() -> void:
	if crates.is_empty(): return
	for pid: int in crates.keys():
		var p := world.props.get_prop(pid)
		if p == null or p.held_by != 0: continue
		var c: Array = crates[pid]
		var pos := p.global_position
		var cell := Vector3i(pos.floor())
		var k := BeltSim.key_of(cell)
		var item: String = c[0]
		# a crate lying on a belt feeds it, one item at a time
		var below := BeltSim.key_of(cell + Vector3i(0, -1, 0))
		var bk := k if sim.belts.has(k) and pos.y - float(cell.y) < BeltSim.SURF + 0.5 else (below if sim.belts.has(below) and pos.y - float(cell.y) < 0.4 else -1)
		if bk >= 0:
			var n := 0
			var bc := BeltSim.cell_of(bk)
			while n < 4 and int(c[1]) - n > 0:
				var placed := false
				for frac in [0.5, 0.2, 0.8]:
					if sim.insert(bc, FactoryItems.idx(item), frac): placed = true; break
				if not placed: break
				n += 1
			if n > 0: take_from_crate(pid, n)
			continue
		# a crate in a hopper's mouth
		for dy in [0, -1, -2]:
			var m: FMachine = machine_at.get(BeltSim.key_of(cell + Vector3i(0, dy, 0)))
			if m != null and m.logic == "hopper" and pos.y - float(cell.y + dy) > 0.9 and absf(pos.x - floorf(pos.x) - 0.5) < 0.42 and absf(pos.z - floorf(pos.z) - 0.5) < 0.42:
				var room := m.room_for_output()
				if room > 0:
					var got := take_from_crate(pid, room)
					m.outbuf[item] = int(m.outbuf.get(item, 0)) + got
					m._count(m._cnt_in, item, got)
				break

## SimLoose asks before a loose block (sand, gravel) starts to fall from `from` towards `land`: a hopper in that column swallows it and the
## block becomes items. True = the block is gone.
func catch_block(from: Vector3i, land: Vector3i, id: int, by: int) -> bool:
	if machines.is_empty(): return false
	var s := FactoryItems.source_of(str(Registry.blocks[id].key))
	if s.is_empty(): return false
	for y in range(from.y - 1, land.y - 1, -1):
		var m: FMachine = machine_at.get(BeltSim.key_of(Vector3i(from.x, y, from.z)))
		if m == null or m.logic != "hopper" or m.room_for_output() < int(s.units): continue
		if not world.voxels.set_block(from, 0, by): return false
		m.outbuf[str(s.item)] = int(m.outbuf.get(str(s.item), 0)) + int(s.units)
		m._count(m._cnt_in, str(s.item), int(s.units))
		return true
	return false

# --- network: server to clients -------------------------------------------------------------------------------------------

func _near_peers() -> Array:
	var out: Array = []
	for peer: int in Game.players:
		var p: PlayerInfo = Game.players[peer]
		if peer != 1 and p.ready: out.append(peer)
	return out

func _send_events() -> void:
	var ev := sim.drain_events()
	if ev.is_empty(): return
	for peer: int in _near_peers():
		var pos: Vector3 = (Game.players[peer] as PlayerInfo).position
		var mine: Array = []
		for e: Array in ev:
			if pos.distance_to(Vector3(BeltSim.cell_of(e[1]))) < NEAR: mine.append(e)
		if not mine.is_empty(): Net.send(peer, FMsg.EVENTS, [world.session, mine])

func _send_corrections() -> void:
	var peers := _near_peers()
	if peers.is_empty(): return
	var phase := _tick % CORRECT_EVERY
	var per_peer := {}
	for peer: int in peers: per_peer[peer] = PackedByteArray()
	for sg: BeltSim.Seg in sim.seg_list:
		if posmod((sg.key * 2654435761) >> 7, CORRECT_EVERY) != phase: continue
		var n := sg.ids.size()
		if n == 0 and sg.sent == 0.0: continue
		var bytes := sim.state_bytes(sg)
		var head := PackedByteArray(); head.resize(8); head.encode_s64(0, sg.key)
		sg.sent = float(n)
		var cell := Vector3(BeltSim.cell_of(sg.key))
		for peer: int in peers:
			if (Game.players[peer] as PlayerInfo).position.distance_to(cell) < NEAR:
				per_peer[peer].append_array(head); per_peer[peer].append_array(bytes)
	for peer: int in peers:
		var raw: PackedByteArray = per_peer[peer]
		if raw.is_empty(): continue
		Net.send(peer, FMsg.STATE, [world.session, raw.compress(FileAccess.COMPRESSION_DEFLATE), raw.size()])

## Everything a player who just arrived needs.
func sync_to(peer: int) -> void:
	if not _sv: return
	farm.sync_to(peer)
	if peer == 1: return
	var keys := sim.belts.keys()
	for i in range(0, keys.size(), 400):
		var flat := PackedInt32Array()
		for k: int in keys.slice(i, i + 400):
			var c := BeltSim.cell_of(k)
			flat.append(c.x); flat.append(c.y); flat.append(c.z); flat.append(sim.belts[k])
		Net.send(peer, FMsg.BELTS, [world.session, flat, i == 0])
	if keys.is_empty(): Net.send(peer, FMsg.BELTS, [world.session, PackedInt32Array(), true])
	for pid: int in crates: Net.send(peer, FMsg.CRATE, [world.session, pid, FactoryItems.idx(crates[pid][0]), crates[pid][1]])
	var raw := PackedByteArray()
	var pos := (Game.players[peer] as PlayerInfo).position if Game.players.has(peer) else Vector3.ZERO
	for sg: BeltSim.Seg in sim.seg_list:
		if sg.ids.is_empty() or pos.distance_to(Vector3(BeltSim.cell_of(sg.key))) > NEAR: continue
		var head := PackedByteArray(); head.resize(8); head.encode_s64(0, sg.key)
		raw.append_array(head); raw.append_array(sim.state_bytes(sg))
		if raw.size() > 30000:
			Net.send(peer, FMsg.STATE, [world.session, raw.compress(FileAccess.COMPRESSION_DEFLATE), raw.size()]); raw = PackedByteArray()
	if not raw.is_empty(): Net.send(peer, FMsg.STATE, [world.session, raw.compress(FileAccess.COMPRESSION_DEFLATE), raw.size()])

func player_left(peer: int) -> void:
	_buckets.erase(peer)
	anchors.player_left(peer)

# --- network: clients ----------------------------------------------------------------------------------------------------

func _cl_belts(d: Array) -> void:
	if Net.is_server() or d[0] != world.session: return
	if d[2]: sim.clear()
	var flat: PackedInt32Array = d[1]
	sim.begin_bulk()
	for i in range(0, flat.size() - 3, 4): sim.set_belt(Vector3i(flat[i], flat[i + 1], flat[i + 2]), BeltSim.dir_of(flat[i + 3]), BeltSim.slope_of(flat[i + 3]))
	sim.end_bulk()
	bodies.sync_all(sim)
	if view != null and view.belts != null: view.belts.mark_dirty()

func _cl_delta(d: Array) -> void:
	if Net.is_server() or d[0] != world.session: return
	var cell: Vector3i = d[1]
	if int(d[2]) < 0: sim.remove_belt(cell)
	else: sim.set_belt(cell, BeltSim.dir_of(d[2]), BeltSim.slope_of(d[2]))
	belt_changed.emit(cell)

func _cl_events(d: Array) -> void:
	if Net.is_server() or d[0] != world.session: return
	for e: Array in d[1]:
		if e[0] == BeltSim.EV_IN: sim.apply_in(e[1], e[2], e[3])
		else: sim.apply_out(e[1])

func _cl_state(d: Array) -> void:
	if Net.is_server() or d[0] != world.session: return
	var raw := (d[1] as PackedByteArray).decompress(int(d[2]), FileAccess.COMPRESSION_DEFLATE)
	var i := 0
	while i + 10 <= raw.size():
		var key := raw.decode_s64(i)
		var n := raw.decode_u16(i + 8)
		var len := 2 + n * 3
		if i + 8 + len > raw.size(): break
		sim.apply_state(key, raw.slice(i + 8, i + 8 + len))
		i += 8 + len

func _cl_crate(d: Array) -> void:
	if Net.is_server() or d[0] != world.session: return
	crates[d[1]] = [FactoryItems.id_of(d[2]), d[3]]

func _cl_panel(d: Array) -> void:
	if d[0] != world.session or view == null: return
	view.open_panel(d[1], d[2])

# --- using machines and crates -----------------------------------------------------------------------------------------

## Called first by LogicManager.on_use (E). True = handled.
func on_use(p: PlayerInfo, hit: Dictionary) -> bool:
	if not _sv: return false
	if farm.on_use(p, hit): return true
	if hit.get("kind", "") != "prop": return false
	var pid := int(hit.get("ref", 0))
	var pr := world.props.get_prop(pid)
	if pr == null or pr.global_position.distance_to(p.position + Vector3.UP) > 9.0: return false
	if machines.has(pid):
		if (machines[pid] as FMachine).logic == "board" and world.mode.has_method("board_use"): return world.mode.board_use(p)
		Net.send(p.id, FMsg.PANEL, [world.session, pid, panel_info(pid, p)]); return true
	var c: Array = crates.get(pid, [])
	if c.is_empty():
		if cargo != null and pr.def.get("vehicle", false) and cargo.total(pid) > 0:   # a look at the cargo; the vehicle is entered as usual
			var parts: Array[String] = []
			for i: String in cargo.cargo[pid]: parts.append("%d %s" % [int(cargo.cargo[pid][i]), FactoryItems.name_of(i)])
			world.ping.notify(p.id, "Cargo %d / %d: %s" % [cargo.total(pid), cargo.cap(pid), ", ".join(parts)])
		return false
	if heaps.has(pid):
		var got := take_from_crate(pid, FactoryItems.crate_size)
		if got > 0:
			make_crate(c[0], got, p.position + Vector3(0, 1.0, 0) + (world.players.eye(p) - p.position).normalized() * 0.0, p.id)
			world.ping.notify(p.id, "%d %s taken from the heap" % [got, FactoryItems.name_of(c[0])])
	else:
		world.ping.notify(p.id, "%s crate: %d" % [FactoryItems.name_of(c[0]), c[1]])
	return true

func panel_info(pid: int, who: PlayerInfo = null) -> Dictionary:
	var m: FMachine = machines.get(pid)
	if m == null: return {}
	var status := "idle"
	if not m.enabled: status = "switched off"
	elif m.working: status = "working"
	elif m.problem != 0: status = m.problem_text().to_lower()
	elif m.starved: status = "waiting for fuel, input or ground" if m.logic == "drill" else "waiting for fuel or ingredients"
	elif m.logic == "sorter" and m.hold == "": status = "empty"
	elif m.logic == "board": status = "open"
	elif m.logic == "monitor": status = "on"
	elif m.logic == "pylon": status = "linking machines within %d cells" % int(m.def.get("range", 7))
	var d := {"kind": m.kind, "logic": m.logic, "name": str(m.def.name), "status": status, "enabled": m.enabled, "in": m.inbuf.duplicate(), "out": m.outbuf.duplicate(),
		"fuel": m.fuel.duplicate(), "heat": snappedf(m.heat, 0.1), "burner": m.is_burner(), "recipe": m.recipe_id, "filter": m.filter,
		"rate_out": snappedf(m.rate_out_total(), 0.1), "kw": float(m.def.get("power_kw", 0.0)), "power": m.power, "depth": m.depth,
		"recipes": Recipes.for_machine(m.kind).filter(func(r: Dictionary) -> bool: return not recipe_gate.is_valid() or recipe_gate.call(r)).map(func(r: Dictionary) -> String: return str(r.id)),
		"hold": m.hold,
		"cap": int(m.def.get("cap", m.def.get("out_cap", 0)))}
	var items: Array = []
	for i: String in FactoryItems.ids(): items.append(i)
	d["items"] = items
	if m.logic == "anchor": d["anchor"] = anchors.info(pid)
	d["problem"] = m.problem if m.enabled else 0; d["problem_text"] = m.problem_text() if m.enabled else ""
	d["pw"] = power.info_of(pid); d["needs_power"] = m.needs_power(); d["supply_kw"] = m.supply_kw; d["cap_kw"] = float(m.def.get("supply_kw", 0.0)); d["ratio"] = m.ratio
	d["queue"] = m.queue.size(); d["linked"] = m.link_pid != 0
	match m.logic:
		"loader", "unloader":
			var vp := world.props.get_prop(m.link_pid) if m.link_pid != 0 else null
			if vp != null:
				d["vehicle"] = {"name": str(vp.def.get("name", "Vehicle")), "items": cargo.cargo.get(vp.pid, {}).duplicate(), "total": cargo.total(vp.pid), "cap": cargo.cap(vp.pid)}
		"board":
			var key := FactoryOrders.key_of(who) if who != null else ""
			d["orders"] = orders.list(key); d["marks"] = orders.balance(who) if who != null else 0; d["claims"] = orders.claims_of(key)
			d["catalogue"] = orders.catalogue()
			d["values"] = orders.catalogue().map(func(i: String) -> float: return snappedf(orders.value_of(i), 0.01))
		"monitor": d["report"] = ledger.report()
	return d

func _sv_panel_act(peer: int, d: Array) -> void:
	var pid: int = d[0]
	var m: FMachine = machines.get(pid)
	var p: PlayerInfo = Game.players.get(peer)
	var pr := world.props.get_prop(pid)
	if m == null or p == null or pr == null or pr.global_position.distance_to(p.position + Vector3.UP) > 10.0: return
	var g: Gadget = world.logic.gadgets.get(pid)
	var open: bool = d[1] != "close"
	match d[1]:
		"ratio":
			if m.logic == "splitter":
				m.ratio = clampf(float(d[2]), 0.0, 1.0)
				if g != null: g.ins["Ratio"] = m.ratio
		"deliver", "post", "cancel", "collect":
			if m.logic == "board": _board_act(peer, p, m, d[1], d[2])
		"take_cargo":
			if m.link_pid != 0 and cargo.count(m.link_pid, d[2]) > 0:
				var got := mini(cargo.count(m.link_pid, d[2]), FactoryItems.crate_size)
				if _crate_room(peer) and make_crate(d[2], got, pr.global_position + Vector3(0, 0.9, 0), peer) != null: cargo.take(m.link_pid, d[2], got)
				else: world.ping.refuse(peer, "Too many loose crates")
		"enable":
			if g != null: g.ins["Enable"] = 1.0 if d[2] == "1" else 0.0
			m.enabled = d[2] == "1"
		"recipe":
			if d[2] == "" or Recipes.recipe(d[2]).get("machine", "") == m.kind:
				m.recipe_id = d[2]
				if g != null: g.ins["Recipe"] = d[2]
		"filter":
			if d[2] == "" or FactoryItems.has(d[2]):
				m.filter = d[2]
				if g != null: g.ins["Filter"] = d[2]
		"take":
			var item: String = d[2]
			if m.outbuf.has(item) or m.fuel.has(item) or m.inbuf.has(item):
				var buf: Dictionary = m.outbuf if m.outbuf.has(item) else (m.inbuf if m.inbuf.has(item) else m.fuel)
				var n := mini(int(buf[item]), FactoryItems.crate_size)
				if _crate_room(peer) and make_crate(item, n, pr.global_position + Vector3(0, 0.9, 0), peer) != null:
					m._take(buf, item, n)
				else: world.ping.refuse(peer, "Too many loose crates")
	if open: Net.send(peer, FMsg.PANEL, [world.session, pid, panel_info(pid, p)])

func _board_act(peer: int, p: PlayerInfo, m: FMachine, act: String, arg: String) -> void:
	var msg := ""
	match act:
		"deliver": msg = orders.deliver(p, int(arg), m)
		"cancel": msg = orders.cancel(p, int(arg), world.logic.perm.is_admin(p))
		"collect": msg = orders.collect(p, arg, m)
		"post":
			var f := arg.split("|")
			msg = orders.post(p, f[0], int(f[1]), int(f[2]), int(f[3])) if f.size() >= 4 else ""
	if msg != "": world.ping.notify(peer, msg)

# --- chat command ----------------------------------------------------------------------------------------------------------

## "/factory ..." (Sandbox, admins and hosts): `demo` builds a small working line at your feet, `clear` removes every belt.
func chat_command(p: PlayerInfo, text: String) -> bool:
	if text.begins_with("/anchors"): return anchors.chat(p, text.substr(8).strip_edges())
	if not text.begins_with("/factory"): return false
	var arg := text.substr(8).strip_edges()
	if not (world.logic.perm.is_admin(p) or p.id == 1):
		world.ping.notify(p.id, "Only the host or an admin can use /factory"); return true
	match arg:
		"demo":
			FactoryDemo.build(world, Vector3i((p.position + Vector3(0, 0, -6)).floor()))
			world.ping.notify(p.id, "A small factory line stands in front of you: drill, smelter, belts, bin. Fuel the drill and the smelter with coal.")
		"marks":
			orders.marks[FactoryOrders.key_of(p)] = orders.balance(p) + 500
			world.ping.notify(p.id, "500 marks added: you have %d" % orders.balance(p))
		"clear":
			for k: int in sim.belts.keys(): _remove_belt(BeltSim.cell_of(k), p.id)
			world.ping.notify(p.id, "All belts removed")
		_: world.ping.notify(p.id, "/factory demo | /factory clear | /factory marks")
	return true

# --- saving ----------------------------------------------------------------------------------------------------------------

func prop_save(pid: int) -> Dictionary:
	var m: FMachine = machines.get(pid)
	if m != null:
		var d := m.save()
		if m.logic == "anchor": d["anchor"] = anchors.save_rec(pid)
		return d
	if cargo != null and cargo.cargo.has(pid): return cargo.prop_save(pid)
	var c: Array = crates.get(pid, [])
	if not c.is_empty(): return {"crate": [c[0], c[1]]}
	return {}

func prop_load(pid: int, d: Dictionary) -> void:
	var m: FMachine = machines.get(pid)
	if m != null:
		m.load_state(d)
		if d.get("anchor") is Dictionary: anchors.load_rec(pid, d.anchor)
		return
	if d.has("cargo") and cargo != null: cargo.prop_load(pid, d); return
	if d.get("crate") is Array and crates.has(pid) and FactoryItems.has(str(d.crate[0])):
		crates[pid] = [str(d.crate[0]), clampi(int(d.crate[1]), 1, 100000)]
		_set_crate(pid, int(crates[pid][1]))

## Belts, the items on them, part-dug vein cells and items on their way out of belt ends, as plain data for the world file.
func save_data() -> Array:
	var out: Array = _save_core()
	for n: String in parts:
		var d: Dictionary = parts[n].call("save_part")
		if not d.is_empty(): out.append({"t": "part", "name": n, "d": d})
	return out

func _save_core() -> Array:
	if sim.belts.is_empty() and veins.is_empty() and drops.is_empty() and limbo.is_empty() and orders.open.is_empty() and orders.marks.is_empty(): return []
	var belts: Array = []
	for k: int in sim.belts:
		var c := BeltSim.cell_of(k)
		belts.append([c.x, c.y, c.z, sim.belts[k], int(belt_owner.get(k, 0))])
	var segs: Array = []
	for sg: BeltSim.Seg in sim.seg_list:
		if sg.ids.is_empty(): continue
		var g: Array = []
		for i in sg.ids.size(): g.append(snappedf(sg.gaps[i], 0.001))
		var sc := BeltSim.cell_of(sg.key)
		segs.append([sc.x, sc.y, sc.z, Array(sg.ids), g])
	var vs: Array = []
	for k: int in veins:
		var c := BeltSim.cell_of(k)
		vs.append([c.x, c.y, c.z, veins[k]])
	var ds: Array = []
	for k: int in drops:
		var c := BeltSim.cell_of(k)
		for item: String in drops[k]: if item != "t": ds.append([c.x, c.y, c.z, item, drops[k][item]])
	for e: Array in limbo: ds.append([int(e[2].x), int(e[2].y), int(e[2].z), e[0], e[1]])
	return [{"t": "factory", "belts": belts, "segs": segs, "veins": vs, "drops": ds, "orders": orders.save()}]

func load_data(d: Array) -> void:
	_load_core(d)
	for e: Variant in d:   # after the belts and veins: an Anchor calculates the time away from them
		if e is Dictionary and e.get("t", "") == "part" and e.get("d") is Dictionary:
			var n := str(e.get("name", ""))
			if parts.has(n): parts[n].call("load_part", e.d)
			else: _pending_parts[n] = e.d

func _load_core(d: Array) -> void:
	for e: Variant in d:
		if not (e is Dictionary) or e.get("t", "") != "factory": continue
		sim.begin_bulk()
		for b: Variant in e.get("belts", []):
			if b is Array and (b as Array).size() >= 5:
				var code: int = int(b[3])
				if code < 0 or code > 11: continue
				var c := Vector3i(int(b[0]), int(b[1]), int(b[2]))
				sim.set_belt(c, BeltSim.dir_of(code), BeltSim.slope_of(code))
				belt_owner[BeltSim.key_of(c)] = int(b[4])
		sim.end_bulk()
		bodies.sync_all(sim)
		for s: Variant in e.get("segs", []):
			if not (s is Array) or (s as Array).size() < 5: continue
			var sg: BeltSim.Seg = sim.segs.get(BeltSim.key_of(Vector3i(int(s[0]), int(s[1]), int(s[2]))))
			if sg == null: continue
			var sum := 0.0
			for i in mini((s[3] as Array).size(), (s[4] as Array).size()):
				var id := int(s[3][i]); var g := float(s[4][i])
				if id < 0 or id >= FactoryItems.order.size() or g < 0.0 or sum + g > sg.len + 0.01: break
				sg.ids.append(id); sg.gaps.append(g); sum += g
			sg.tail = sum
		for v: Variant in e.get("veins", []):
			if v is Array and (v as Array).size() >= 4: veins[BeltSim.key_of(Vector3i(int(v[0]), int(v[1]), int(v[2])))] = int(v[3])
		if e.get("orders") is Dictionary and orders != null: orders.load_data(e.orders)
		for r: Variant in e.get("drops", []):
			if r is Array and (r as Array).size() >= 5 and FactoryItems.has(str(r[3])):
				limbo.append([str(r[3]), int(r[4]), Vector3(int(r[0]), int(r[1]), int(r[2])) + Vector3(0.5, 0.5, 0.5), 0])
