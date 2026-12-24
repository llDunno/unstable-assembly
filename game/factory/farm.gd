class_name FarmManager
extends Node
## Limited farming (docs/FACTORY.md addendum, data/farm.json): a few crops that grow through four stages on grass or dirt while they have water
## close by and light, and stop (never die) without them. The Seed Bag tool plants and harvests, E harvests. Crops grow where players are near and
## inside the area of an active Anchor, on the same clock as the machines. Server: the truth; clients: `shown` (key -> [kind index, stage]) drawn by FarmView.
## Messages 470-472. server.cfg: farm_per_player (150), farm_max (600).
const REACH := 6.0

static var defs := {}                  ## kind -> {name, grow, water, yield, color, leaf}
static var kinds: Array[String] = []
static var soil: Array = []
static var _loaded := false

var fm: FactoryManager
var crops := {}                        ## server: cell key -> {kind, p (seconds grown), stage, owner (uid), ok, chk}
var shown := {}                        ## everywhere: cell key -> [kind index, stage]
var view: FarmView
var _acc := 0.0
var _sv := false

static func ensure() -> void:
	if _loaded: return
	_loaded = true
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/farm.json"))
	if not (v is Dictionary): push_error("Could not read data/farm.json"); return
	soil = v.get("soil", ["grass", "dirt"])
	var c: Dictionary = v.get("crops", {})
	for k: String in c:
		defs[k] = c[k]; kinds.append(k)

static func stage_of(kind: String, p: float) -> int:
	return clampi(int(p / float((defs[kind] as Dictionary).grow) * 3.9999), 0, 3)

func setup(f: FactoryManager) -> void:
	fm = f; _sv = Net.is_server()
	ensure()
	Net.on_server(FMsg.CROP_ACT, _sv_act, [Proto.V3I, Proto.S], 8.0)
	Net.on_client(FMsg.CROPS, _cl_crops)
	Net.on_client(FMsg.CROP_DELTA, _cl_delta)
	if Net.is_client() and not Net.is_dedicated():
		view = FarmView.new(); view.name = "View"; add_child(view); view.setup(self)
		var h := FarmHandler.new(); h.farm = self; h.world = fm.world
		fm.world.add_handler(h)
	if _sv: fm.world.voxels.block_changed.connect(_on_block)

## Server: a crop needs a free cell above grass or dirt. Digging out the soil, building on the crop or water and sand landing on it ends it.
func _on_block(cell: Vector3i, _old: int, id: int, _by: int) -> void:
	if crops.is_empty(): return
	if crops.has(BeltSim.key_of(cell)) and (id != 0 and (BlockTable.solid[id] == 1 or Materials.of_block(id) == Materials.water)):
		remove_at(cell)
	var above := cell + Vector3i(0, 1, 0)
	if crops.has(BeltSim.key_of(above)) and not (str(Registry.block(id).key) in soil):
		remove_at(above)

# --- conditions ------------------------------------------------------------------------------------------------------------

func _transparent(id: int) -> bool:
	return id == 0 or BlockTable.solid[id] == 0 or float(Registry.block(id).get("alpha", 1.0)) < 0.99

## {water, light} at a crop cell.
func conditions(cell: Vector3i, kind: String) -> Dictionary:
	var v := fm.world.voxels
	var r := int((defs[kind] as Dictionary).water)
	var water := false
	for dy in range(-2, 2):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var id := v.get_block(cell + Vector3i(dx, dy, dz))
				if id != 0 and Materials.of_block(id) == Materials.water: water = true; break
			if water: break
		if water: break
	var light := true
	for dy in range(1, 25):
		var c := cell + Vector3i(0, dy, 0)
		if not v.in_bounds(c): break
		if not _transparent(v.get_block(c)): light = false; break
	if not light:
		for dy in range(-1, 4):
			for dz in range(-5, 6):
				for dx in range(-5, 6):
					var id := v.get_block(cell + Vector3i(dx, dy, dz))
					if id != 0 and bool(Registry.block(id).get("light", false)): light = true; break
				if light: break
			if light: break
	if not light and fm.world.matter != null:
		var here := Vector3(cell) + Vector3(0.5, 0.5, 0.5)
		for pid: int in fm.world.matter.flags:
			var pr := fm.world.props.get_prop(pid)
			if pr != null and fm.world.matter.is_lit(pr) and pr.global_position.distance_to(here) < 6.0: light = true; break
	return {"water": water, "light": light}

func why_not(key: int) -> String:
	var c: Dictionary = crops.get(key, {})
	if c.is_empty(): return ""
	var cond := conditions(BeltSim.cell_of(key), str(c.kind))
	if not cond.water: return "needs water within %d blocks" % int((defs[c.kind] as Dictionary).water)
	if not cond.light: return "needs light (open sky or a lamp)"
	return ""

# --- planting and harvesting ---------------------------------------------------------------------------------------------

func _sv_act(peer: int, d: Array) -> void:
	var cell: Vector3i = d[0]
	var kind: String = d[1]
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not p.alive: return
	if fm.world.players.eye(p).distance_to(Vector3(cell) + Vector3.ONE * 0.5) > REACH + 1.0: return
	if not fm.world.mode.can_use_tool(p, "seeds", null): fm.world.ping.refuse(peer, "Not here"); return
	if kind == "!": harvest_or_uproot(p, cell); return
	if not defs.has(kind): return
	var why := plant(p.id, cell, kind)
	if why != "": fm.world.ping.refuse(peer, why)

## Plants a crop; returns "" or the reason it did not work.
func plant(peer: int, cell: Vector3i, kind: String) -> String:
	var v := fm.world.voxels
	if not v.in_bounds(cell) or not v.is_loaded(cell): return "Cannot plant there"
	var p: PlayerInfo = Game.players.get(peer)
	if p != null and not fm.world.mode.can_edit_block(p, cell, 1): return "You cannot build here"
	var key := BeltSim.key_of(cell)
	if crops.has(key): return "Something already grows there"
	if v.get_block(cell) != 0 or fm.machine_at.has(key) or fm.sim.belts.has(key): return "The cell is not free"
	if not (str(Registry.block(v.get_block(cell + Vector3i(0, -1, 0))).key) in soil): return "Crops need grass or dirt under them"
	var uid := fm.anchors._key_of(peer)
	var mine := 0
	for c: Dictionary in crops.values(): if str(c.owner) == uid: mine += 1
	if mine >= int(Config.sv("farm_per_player", 150)): return "You have planted %d crops, the most you may" % mine
	if crops.size() >= int(Config.sv("farm_max", 600)): return "The farm limit of this server is reached (%d crops)" % crops.size()
	crops[key] = {"kind": kind, "p": 0.0, "stage": 0, "owner": uid, "ok": false, "chk": -1.0}
	_changed(key)
	return ""

## Server: a ripe crop is harvested (and starts again), an unripe one is pulled out. Returns true when something happened.
func harvest_or_uproot(p: PlayerInfo, cell: Vector3i) -> bool:
	var key := BeltSim.key_of(cell)
	var c: Dictionary = crops.get(key, {})
	if c.is_empty(): return false
	if int(c.stage) >= 3:
		var made := fm.spill((defs[c.kind] as Dictionary).yield.duplicate(), Vector3(cell) + Vector3(0.5, 0.3, 0.5), p.id)
		c.p = 0.0; c.stage = 0
		_changed(key)
		fm.world.ping.notify(p.id, "%s harvested: %d items" % [(defs[c.kind] as Dictionary).name, int(made.items)])
		return true
	crops.erase(key)
	_changed(key, true)
	fm.world.ping.notify(p.id, "%s pulled out" % (defs[c.kind] as Dictionary).name)
	return true

func remove_at(cell: Vector3i) -> void:
	var key := BeltSim.key_of(cell)
	if crops.erase(key): _changed(key, true)

## E on a crop (the ray hits the soil below it): harvest when ripe, else say how it is doing.
func on_use(p: PlayerInfo, hit: Dictionary) -> bool:
	if crops.is_empty() or hit.get("kind", "") != "block": return false
	for c: Vector3i in [hit.get("place", Vector3i.ZERO), (hit.get("cell", Vector3i.ZERO) as Vector3i) + Vector3i(0, 1, 0)]:
		var key := BeltSim.key_of(c)
		if not crops.has(key): continue
		if fm.world.players.eye(p).distance_to(Vector3(c) + Vector3.ONE * 0.5) > 5.0: return false
		var cr: Dictionary = crops[key]
		if int(cr.stage) >= 3: return harvest_or_uproot(p, c)
		var why := why_not(key)
		fm.world.ping.notify(p.id, "%s: %d%% grown%s" % [(defs[cr.kind] as Dictionary).name, int(float(cr.p) / float((defs[cr.kind] as Dictionary).grow) * 100.0),
			(", " + why) if why != "" else ""])
		return true
	return false

# --- growing -----------------------------------------------------------------------------------------------------------------

## Called by FactoryManager every step (also from advance()).
func tick(dt: float) -> void:
	if not _sv or crops.is_empty(): return
	_acc += dt
	if _acc < 1.0: return
	var sec := _acc; _acc = 0.0
	for key: int in crops.keys():
		if fm.is_active(BeltSim.cell_of(key)): _grow(key, sec)

func _grow(key: int, dt: float) -> void:
	var c: Dictionary = crops.get(key, {})
	if c.is_empty(): return
	var cell := BeltSim.cell_of(key)
	if not fm.world.voxels.is_loaded(cell): return
	c.chk = float(c.chk) - dt
	if float(c.chk) <= 0.0:
		var cond := conditions(cell, str(c.kind))
		c.ok = bool(cond.water) and bool(cond.light)
		c.chk = 4.0
	if not bool(c.ok): return
	c.p = float(c.p) + dt
	var st := stage_of(str(c.kind), float(c.p))
	if st != int(c.stage): c.stage = st; _changed(key)
	if float(c.p) > float((defs[c.kind] as Dictionary).grow): c.p = float((defs[c.kind] as Dictionary).grow)

## Crops in the rectangle that nobody watches (an Anchor area).
func has_unwatched(rect: Rect2i) -> bool:
	for key: int in crops:
		var c := BeltSim.cell_of(key)
		if rect.has_point(Vector2i(c.x, c.z)) and not fm.is_active(c): return true
	return false

## Anchor flow: the unwatched crops of an area grow by `dt` seconds, on their last known conditions.
func grow_zone(rect: Rect2i, dt: float) -> void:
	for key: int in crops.keys():
		var c := BeltSim.cell_of(key)
		if not rect.has_point(Vector2i(c.x, c.z)) or fm.is_active(c): continue
		var cr: Dictionary = crops[key]
		if float(cr.chk) < 0.0 or not fm.world.voxels.is_loaded(c):
			if fm.world.voxels.is_loaded(c):
				var cond := conditions(c, str(cr.kind)); cr.ok = bool(cond.water) and bool(cond.light); cr.chk = 4.0
		_grow_by(key, dt)

func _grow_by(key: int, dt: float) -> void:
	var c: Dictionary = crops.get(key, {})
	if c.is_empty() or not bool(c.ok): return
	var grow := float((defs[c.kind] as Dictionary).grow)
	c.p = minf(grow, float(c.p) + dt)
	var st := stage_of(str(c.kind), float(c.p))
	if st != int(c.stage): c.stage = st; _changed(key)

func _changed(key: int, gone := false) -> void:
	var c: Dictionary = crops.get(key, {})
	var ki := kinds.find(str(c.get("kind", ""))) if not gone else 0
	var st := -1 if gone or c.is_empty() else int(c.stage)
	_show(key, ki, st)
	Net.broadcast(FMsg.CROP_DELTA, [fm.world.session, BeltSim.cell_of(key), ki, st])

func _show(key: int, kind_idx: int, stage: int) -> void:
	if stage < 0: shown.erase(key)
	else: shown[key] = [kind_idx, stage]
	if view != null: view.changed(key)

# --- network -------------------------------------------------------------------------------------------------------------------

func sync_to(peer: int) -> void:
	if peer == 1 or not _sv: return
	var keys := crops.keys()
	for i in range(0, maxi(keys.size(), 1), 300):
		var flat := PackedInt32Array()
		for key: int in keys.slice(i, i + 300):
			var cell := BeltSim.cell_of(key)
			var c: Dictionary = crops[key]
			flat.append(cell.x); flat.append(cell.y); flat.append(cell.z); flat.append(kinds.find(str(c.kind)) * 8 + int(c.stage))
		Net.send(peer, FMsg.CROPS, [fm.world.session, flat, i == 0, fm.anchors.zone_size()])

func _cl_crops(d: Array) -> void:
	if Net.is_server() or d[0] != fm.world.session: return
	if d[2]:
		shown.clear()
		if view != null: view.clear()
	if d.size() > 3: fm.zone_px = int(d[3])
	var flat: PackedInt32Array = d[1]
	for i in range(0, flat.size() - 3, 4):
		_show(BeltSim.key_of(Vector3i(flat[i], flat[i + 1], flat[i + 2])), flat[i + 3] / 8, flat[i + 3] % 8)

func _cl_delta(d: Array) -> void:
	if Net.is_server() or d[0] != fm.world.session: return
	_show(BeltSim.key_of(d[1]), int(d[2]), int(d[3]))

# --- saving --------------------------------------------------------------------------------------------------------------------

func save_part() -> Dictionary:
	if crops.is_empty(): return {}
	var out: Array = []
	for key: int in crops:
		var cell := BeltSim.cell_of(key)
		var c: Dictionary = crops[key]
		out.append([cell.x, cell.y, cell.z, str(c.kind), snappedf(float(c.p), 0.1), str(c.owner)])
	return {"crops": out}

func load_part(d: Dictionary) -> void:
	for e: Variant in d.get("crops", []):
		if not (e is Array) or (e as Array).size() < 5 or not defs.has(str(e[3])): continue
		var cell := Vector3i(int(e[0]), int(e[1]), int(e[2]))
		var key := BeltSim.key_of(cell)
		var p := clampf(float(e[4]), 0.0, float((defs[str(e[3])] as Dictionary).grow))
		crops[key] = {"kind": str(e[3]), "p": p, "stage": stage_of(str(e[3]), p), "owner": str(e[5]) if (e as Array).size() > 5 else "", "ok": false, "chk": -1.0}
		_changed(key)
