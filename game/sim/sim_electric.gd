class_name SimElectric
extends RefCounted
## Electricity (docs/DEPTH.md items 231 to 233), a member of CellSim: `world.sim.electric`. Message ids 480-489.
##
## A net is everything a source can reach through conductors: blocks of a conducting material (Materials.conducts: metal,
## water), props that conduct (metal props) and props that are terminals (lamps, probes, machines), joined where their
## boxes touch (0.08 m of play). Wood, rubber, plastic, glass and stone never carry current, so they insulate and a plank
## cuts a line. Sources are Spark gadgets and whatever calls `set_supply`; machines ask for power with `set_demand`.
## Every 0.25 to 0.5 s the server traces each net again (only while a source exists: an idle world costs nothing):
##   supply   the watts of its enabled sources;  demand   the watts its terminals ask for;
##   factor   min(1, supply / demand): the share of its demand every terminal gets (a brown-out when below 1);
##   tripped  the net is off for TRIP_HOLD s after it was bigger than CELL_CAP cells ("overload") or, when a source is
##            `safe`, touched water or a soaked prop ("wet"). Raw sources (the Spark default) make touching water live
##            instead, and live water, metal and props shock players (SHOCK_DAMAGE every SHOCK_GAP s, wood and rubber
##            between them and the net insulate by not being part of it).
## The host rule `electric` decides: off (nothing is live), contained (nets stay within Rules.CONTAIN_RADIUS cells of
## their source), on.
##
## Interface for machines (the factory layer): `set_supply(pid, watts, safe)`, `set_demand(pid, watts)`,
## `supplied(pid)` (0..1, the share of its demand the terminal gets), `is_live`, `is_tripped`, `net_of`, `net_stats`, signal
## `net_changed`. All reads work on the server and on clients; `info` and `live` are replicated.

const STATE := 480      ## S->C [session, rows]: [pid, flags, factor 0..100, supply W, demand W, cells] of terminals and props on nets
const CELLS := 481      ## S->C [session, on, off]: live cells as PackedInt32Array x, y, z triplets
const ZAP := 482        ## S->C [session, kind, position, peer]: ZAP_* effect

const ZAP_SHOCK := 0    ## a player was shocked (peer)
const ZAP_TRIP := 1     ## a net tripped at position

const F_LIVE := 1       ## the terminal touches a net that is on
const F_TRIPPED := 2    ## its net is off
const F_WET := 4        ## its net touches water or a soaked prop
const F_SOURCE := 8     ## it supplies power
const F_LOAD := 16      ## it asks for power
const F_NET := 32       ## it is only a conductor on a net

const INFLATE := 0.08       ## metres of play when two boxes count as touching
const CELL_CAP := 256       ## cells and props of one net before it trips
const LIVE_CAP := 1024      ## live cells in the whole world
const TRACE_CAP := 1536     ## cells and props a trace follows before it gives up (a net over CELL_CAP is off, but its probes should still see it)
const SOLVE_GAP := 0.25     ## shortest time between two traces after a change
const SOLVE_IDLE := 0.5     ## longest time between two traces while a source exists (props move)
const TRIP_HOLD := 3.0      ## seconds a tripped net stays off after its cause is gone
const SHOCK_GAP := 0.5      ## seconds between two shocks of one player
const SHOCK_DAMAGE := 5     ## hit points per shock: 10 per second
const MARGIN := 0.12        ## how far from a live thing a body counts as touching it
const MAX_CANDIDATES := 600 ## props looked at per trace
const PROP_CELLS := 216     ## most cells one prop contributes
const BUCKET := 4.0         ## metres of a coarse cell: a trace measures only the props in the buckets it walks through
const DEFAULT_WATTS := 300.0
const KINDS := ["spark", "probe", "breaker"]
const DIRS: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]

signal net_changed(net: int)     ## server and clients: the state of a net or terminal changed (net 0 = a terminal left)
signal state_changed(pid: int)   ## server and clients: the row of this terminal changed

static var _table := {}
static var _table_ok := false

var sim: CellSim
var world: World
var info := {}                   ## pid -> [flags, factor 0..100, supply, demand, cells]; server and clients
var live := {}                   ## cell (Vector3i) -> true while the block is live; server and clients
var nets := {}                   ## server: net key (lowest source pid) -> {key, supply, demand, factor, size, live, tripped, reason, wet, pids, cells, by, pos}
var solves := 0
var solve_us := 0
var solve_peak_us := 0
var view: ElectricView           ## everything but a dedicated server

var _srcs := {}                  ## pid -> [watts, safe]: sources registered through the API
var _loads := {}                 ## pid -> watts: demand of lamps and listed props
var _api_loads := {}             ## pid -> watts: demand set through the API (wins over _loads)
var _links := {}                 ## pid -> {pid: true}: wireless links set through the API (factory pylons), both directions
var _gad := {}                   ## pid -> kind of the Spark, Probe and Breaker gadgets
var _cand := {}                  ## pid -> true: props that can be part of a net
var _occ := {}                   ## pid -> {xf, c, h, b, box, cells}
var _memo := {}                  ## pid -> measured box of this trace (see _occ_of)
var _bucket := {}                ## coarse cell (BUCKET m) -> Array of pids whose bounding sphere reaches it (rebuilt every trace)
var _pid_net := {}               ## pid -> net key
var _trips := {}                 ## net key -> [until, reason]
var _auto_lit := {}              ## pid of a lamp this system switched on
var _sent_cells := {}
var _sent_rows := {}
var _t := 0.0
var _dirty := true
var _shock_t := 0.0
var _shock_at := {}              ## peer -> sim clock of the last shock
var _had := false                ## a trace left state behind that must be cleared once the last source is gone

func _init(s: CellSim) -> void:
	sim = s
	world = s.world

## Called by CellSim.setup after the sim exists.
func setup() -> void:
	Net.on_client(STATE, _cl_state)
	Net.on_client(CELLS, _cl_cells)
	Net.on_client(ZAP, _cl_zap)
	if Net.is_server():
		world.props.prop_added.connect(_note)
		world.props.prop_removed.connect(_forget)
		world.props.prop_swapped.connect(func(p: Prop, _old: String) -> void: _unnote(p); _note(p))
	if not Net.is_dedicated():
		view = ElectricView.new(); view.name = "Electric"; view.el = self

# --- data -------------------------------------------------------------------------------------------------------

static func _load_table() -> void:
	if _table_ok: return
	_table_ok = true
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/power.json"))
	_table = d if d is Dictionary else {}

## Watts a prop definition asks for while it sits on a live net: its row in data/power.json, else a lamp fixture of
## data/states.json (per_energy x light energy); 0 when it is not a consumer.
static func watts_of(def_id: String) -> float:
	_load_table()
	var rows: Dictionary = _table.get("props", {})
	if rows.has(def_id): return float(rows[def_id].get("w", 0.0))
	var f: Dictionary = PropState.fixture(def_id)
	if f.is_empty(): return 0.0
	var per: float = float(_table.get("fixtures", {}).get(str(f.kind), 0.0))
	return per * float(f.energy)

# --- registry (server) --------------------------------------------------------------------------------------------

func _note(p: Prop) -> void:
	var kind := world.logic.kind_of_prop(p) if world.logic != null else ""
	var w := watts_of(p.def_id)
	if kind in KINDS: _gad[p.pid] = kind
	if w > 0.0: _loads[p.pid] = w
	if kind in KINDS or w > 0.0 or _srcs.has(p.pid) or _api_loads.has(p.pid) or Materials.conducts[p.mat] == 1:
		_cand[p.pid] = true
	_dirty = true

## A prop changed definition: what the definition decides is measured again, what a machine registered stays.
func _unnote(p: Prop) -> void:
	var pid := p.pid
	_gad.erase(pid); _loads.erase(pid); _occ.erase(pid); _auto_lit.erase(pid)
	if not (_srcs.has(pid) or _api_loads.has(pid)): _cand.erase(pid)

func _forget(p: Prop) -> void:
	var pid := p.pid
	_unnote(p)
	_api_loads.erase(pid); _srcs.erase(pid); _cand.erase(pid); set_links(pid, [])
	if info.has(pid) or _sent_rows.has(pid): _dirty = true

## Server: `pid` supplies `watts` (0 removes it). A `safe` source trips its net when water touches it (machines); a raw one
## makes the water live (the Spark default). A `proof` source (a water wheel) works in water: the water around the prop itself does not trip its net.
## The prop must exist.
func set_supply(pid: int, watts: float, safe := true, proof := false) -> void:
	if not Net.is_server() or world == null: return
	if watts <= 0.0: _srcs.erase(pid)
	else:
		if world.props.get_prop(pid) == null: return
		_srcs[pid] = [watts, safe, proof]; _cand[pid] = true
	_dirty = true

## Server: `pid` asks for `watts` while it sits on a net (0 = idle, it stays a terminal). Read the answer with `supplied`.
func set_demand(pid: int, watts: float) -> void:
	if not Net.is_server() or world == null or world.props.get_prop(pid) == null: return
	if is_equal_approx(float(_api_loads.get(pid, -1.0)), watts): return
	_api_loads[pid] = maxf(watts, 0.0); _cand[pid] = true
	_dirty = true

## Server: `pid` is linked without touching to every prop in `others` (a pylon and the machines in its range); the old links of `pid` go.
## Both ends become terminals, so a link joins their nets like a cable would.
func set_links(pid: int, others: Array) -> void:
	if not Net.is_server() or world == null: return
	var old: Dictionary = _links.get(pid, {})
	var want := {}
	for o: Variant in others: if int(o) != pid: want[int(o)] = true
	if old.keys().size() == want.size() and old.keys().all(func(k: int) -> bool: return want.has(k)): return
	for k: int in old: if _links.has(k): (_links[k] as Dictionary).erase(pid)
	if want.is_empty(): _links.erase(pid)
	else:
		_links[pid] = want; _cand[pid] = true
		for k: int in want: (_links.get_or_add(k, {}) as Dictionary)[pid] = true; _cand[k] = true
	_dirty = true

## Server: the props `pid` is linked to.
func links_of(pid: int) -> Array: return (_links.get(pid, {}) as Dictionary).keys()

# --- queries (server and clients) ------------------------------------------------------------------------------------

## True while the block at `cell` is live.
func live_at(cell: Vector3i) -> bool: return live.has(cell)

## The share (0..1) of its demand the terminal `pid` gets: 1 when it asks for nothing, 0 when it is not on a net, the net
## is off or the supply is gone. 0.5 means a brown-out of half.
func supplied(pid: int) -> float:
	var r: Array = info.get(pid, [])
	if r.is_empty() or int(r[0]) & F_LIVE == 0: return 0.0
	return float(r[1]) / 100.0

func is_live(pid: int) -> bool: return int(info.get(pid, [0])[0]) & F_LIVE != 0

func is_tripped(pid: int) -> bool: return int(info.get(pid, [0])[0]) & F_TRIPPED != 0

## Brightness scale for a light that is powered by a net: the supplied share, 1 for a light that is not on a net.
func dim(pid: int) -> float:
	var r: Array = info.get(pid, [])
	if r.is_empty() or int(r[0]) & F_LOAD == 0: return 1.0
	return supplied(pid)

## Key of the net a terminal touches (the lowest pid among its sources), 0 when it is on none. Server only.
func net_of(pid: int) -> int: return int(_pid_net.get(pid, 0))

## Server: {supply, demand, factor, cells, live, tripped, reason, wet} of a net, empty for an unknown key.
func net_stats(key: int) -> Dictionary:
	var n: Dictionary = nets.get(key, {})
	if n.is_empty(): return {}
	return {"supply": n.supply, "demand": n.demand, "factor": n.factor, "cells": n.size, "live": n.live, "tripped": n.tripped, "reason": n.reason, "wet": n.wet}

## Text of the F3 overlay.
func load_text() -> String:
	return "power: %d nets, %d live cells, trace %.2f ms" % [nets.size(), live.size(), float(solve_peak_us) / 1000.0]

# --- stepping (server) ---------------------------------------------------------------------------------------------

## Called every 0.1 s by CellSim.step.
func tick() -> void:
	if not _active():
		if _had: _solve()
		return
	_t += CellSim.TICK; _shock_t += CellSim.TICK
	if (_dirty and _t >= SOLVE_GAP) or _t >= SOLVE_IDLE:
		_t = 0.0
		_solve()
	if _shock_t >= SHOCK_GAP:
		_shock_t = 0.0
		_shock()

func _active() -> bool:
	if not _srcs.is_empty(): return true
	for pid: int in _gad: if _gad[pid] == "spark": return true
	return false

## A block changed: a conductor appeared or went away, or water moved.
func on_block(old: int, id: int) -> void:
	if (Materials.conducts[BlockTable.mat[old]] == 1 and old != 0) or (Materials.conducts[BlockTable.mat[id]] == 1 and id != 0): _dirty = true

func on_rule() -> void: _dirty = true

func player_left(peer: int) -> void: _shock_at.erase(peer)

## Server: a late joiner gets every live cell and every row.
func sync_to(peer: int) -> void:
	if not Net.is_server() or world == null: return
	if not live.is_empty():
		var arr := PackedInt32Array()
		for c: Vector3i in live:
			arr.append(c.x); arr.append(c.y); arr.append(c.z)
			if arr.size() >= 768:
				Net.send(peer, CELLS, [world.session, arr, PackedInt32Array()], Proto.CH_CTRL); arr = PackedInt32Array()
		if not arr.is_empty(): Net.send(peer, CELLS, [world.session, arr, PackedInt32Array()], Proto.CH_CTRL)
	var rows: Array = []
	for pid: int in info:
		rows.append(_row(pid))
		if rows.size() >= 40:
			Net.send(peer, STATE, [world.session, rows], Proto.CH_CTRL); rows = []
	if not rows.is_empty(): Net.send(peer, STATE, [world.session, rows], Proto.CH_CTRL)

func _row(pid: int) -> Array:
	var r: Array = info[pid]
	return [pid, r[0], r[1], r[2], r[3], r[4]]

# --- the trace (server) ------------------------------------------------------------------------------------------------

func _sources() -> Dictionary:
	var out := {}
	for pid: int in _srcs:
		var p: Prop = world.props.get_prop(pid)
		if p != null: out[pid] = {"w": float(_srcs[pid][0]), "safe": bool(_srcs[pid][1]), "by": p.owner_peer}
	for pid: int in _gad:
		if _gad[pid] != "spark": continue
		var g: Gadget = world.logic.gadgets.get(pid)
		var p: Prop = world.props.get_prop(pid)
		if g == null or p == null or float(g.ins.get("Enable", 1.0)) == 0.0: continue
		out[pid] = {"w": clampf(float(g.cfg.get("watts", DEFAULT_WATTS)), 0.0, 5000.0), "safe": float(g.cfg.get("safe", 0.0)) != 0.0, "by": g.owner}
	return out

func _breaker_open(pid: int) -> bool:
	if _gad.get(pid, "") != "breaker": return false
	var g: Gadget = world.logic.gadgets.get(pid)
	return g != null and float(g.ins.get("Closed", 1.0)) == 0.0

## Files every candidate prop under the coarse cells its bounding sphere reaches. Precise boxes are measured later, only for the props
## a trace walks up to (`_occ_of`).
func _index_props() -> void:
	_bucket.clear(); _memo.clear()
	var n := 0
	for pid: int in _cand.keys():
		var p: Prop = world.props.get_prop(pid)
		if p == null or not is_instance_valid(p) or not p.is_inside_tree():
			_cand.erase(pid); _occ.erase(pid); continue
		if _breaker_open(pid):
			_occ.erase(pid); continue
		n += 1
		if n > MAX_CANDIDATES: break
		var c := p.global_position
		var r := p.size.length() * 0.5 + INFLATE
		var lo := Vector3i(((c - Vector3.ONE * r) / BUCKET).floor())
		var hi := Vector3i(((c + Vector3.ONE * r) / BUCKET).floor())
		for x in range(lo.x, mini(hi.x, lo.x + 3) + 1):
			for y in range(lo.y, mini(hi.y, lo.y + 3) + 1):
				for z in range(lo.z, mini(hi.z, lo.z + 3) + 1):
					var l: Array = _bucket.get_or_add(Vector3i(x, y, z), [])
					l.append(pid)

## Box and touched cells of prop `pid`, measured now unless it has not moved since the last time; {} when it is not a candidate.
func _occ_of(pid: int) -> Dictionary:
	var hit: Variant = _memo.get(pid)
	if hit != null: return hit
	var p: Prop = world.props.get_prop(pid)
	if p == null or not _cand.has(pid) or _breaker_open(pid): return {}
	var xf := p.global_transform
	var o: Dictionary = _occ.get(pid, {})
	if o.is_empty() or o.xf != xf:
		o = _build_occ(p, xf)
		_occ[pid] = o
	_memo[pid] = o
	return o

## The candidate props whose measured cells include `cell`.
func _props_at(cell: Vector3i) -> Array:
	var out: Array = []
	for pid: int in _bucket.get(Vector3i((Vector3(cell) / BUCKET).floor()), []):
		var o := _occ_of(pid)
		if not o.is_empty() and (o.set as Dictionary).has(cell): out.append(pid)
	return out

func _build_occ(p: Prop, xf: Transform3D) -> Dictionary:
	var b := xf.basis.orthonormalized()
	var h := p.size * 0.5 + Vector3.ONE * INFLATE
	var ext := Vector3(absf(b.x.x) * h.x + absf(b.y.x) * h.y + absf(b.z.x) * h.z, absf(b.x.y) * h.x + absf(b.y.y) * h.y + absf(b.z.y) * h.z,
		absf(b.x.z) * h.x + absf(b.y.z) * h.y + absf(b.z.z) * h.z)
	var c := xf.origin
	var lo := Vector3i((c - ext).floor())
	var hi := Vector3i((c + ext).floor())
	var cells: Array[Vector3i] = []
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				if cells.size() >= PROP_CELLS: break
				var cc := Vector3i(x, y, z)
				if obb_overlap(c, h, b, Vector3(cc) + Vector3.ONE * 0.5, Vector3.ONE * 0.5, Basis.IDENTITY): cells.append(cc)
	var set := {}
	for cc: Vector3i in cells: set[cc] = true
	return {"xf": xf, "c": c, "h": h, "b": b, "box": AABB(c - ext, ext * 2.0), "cells": cells, "set": set}

## True when two oriented boxes overlap (centre, half extents, orientation each), by the separating axis test.
static func obb_overlap(ca: Vector3, ha: Vector3, ba: Basis, cb: Vector3, hb: Vector3, bb: Basis) -> bool:
	var t := cb - ca
	var aa: Array[Vector3] = [ba.x, ba.y, ba.z]
	var ab: Array[Vector3] = [bb.x, bb.y, bb.z]
	var axes: Array[Vector3] = []
	axes.append_array(aa); axes.append_array(ab)
	for u: Vector3 in aa:
		for v: Vector3 in ab:
			var cr := u.cross(v)
			if cr.length_squared() > 0.0004: axes.append(cr.normalized())
	for ax: Vector3 in axes:
		var ra := absf(ba.x.dot(ax)) * ha.x + absf(ba.y.dot(ax)) * ha.y + absf(ba.z.dot(ax)) * ha.z
		var rb := absf(bb.x.dot(ax)) * hb.x + absf(bb.y.dot(ax)) * hb.y + absf(bb.z.dot(ax)) * hb.z
		if absf(t.dot(ax)) > ra + rb: return false
	return true

func _touch(a: int, b: int) -> bool:
	var oa := _occ_of(a)
	var ob := _occ_of(b)
	if oa.is_empty() or ob.is_empty() or not (oa.box as AABB).intersects(ob.box): return false
	return obb_overlap(oa.c, oa.h, oa.b, ob.c, ob.h, ob.b)

## Is the block at `c` part of a net? Metal and, when `water`, water.
func _conducts(c: Vector3i, water: bool, origin: Vector3i, contain: bool) -> bool:
	var id := world.voxels.get_block(c)
	if id == 0 or Materials.conducts[BlockTable.mat[id]] != 1: return false
	if BlockTable.fluid[id] == 1 and not water: return false
	return not (contain and Vector3(c).distance_to(Vector3(origin)) > Rules.CONTAIN_RADIUS)

## Flood fill from the source prop `start`: {cells, props, wet, over}. `water` lets water carry the current.
func _trace(start: int, water: bool, origin: Vector3i, contain: bool) -> Dictionary:
	var cells := {}
	var props := {}
	var wet := false
	var size := 0
	var qc: Array[Vector3i] = []
	var qp: Array[int] = []
	props[start] = true; qp.append(start); size = 1
	while (not qc.is_empty() or not qp.is_empty()) and size <= TRACE_CAP:
		if not qp.is_empty():
			var pid: int = qp.pop_back()
			var o := _occ_of(pid)
			var p: Prop = world.props.get_prop(pid)
			var proof: bool = bool((_srcs.get(pid, []) as Array)[2]) if _srcs.has(pid) and (_srcs[pid] as Array).size() > 2 else false
			if p != null and not proof and world.matter.is_wet(p): wet = true
			for c: Vector3i in o.cells:
				if cells.has(c): continue
				if _conducts(c, water, origin, contain):
					cells[c] = true; qc.append(c); size += 1
				elif not proof and world.voxels.is_fluid(c) and Materials.conducts[Materials.water] == 1: wet = true
				for pid2: int in _props_at(c):
					if not props.has(pid2) and _touch(pid, pid2) and not (contain and Vector3(_cell_of(pid2)).distance_to(Vector3(origin)) > Rules.CONTAIN_RADIUS):
						props[pid2] = true; qp.append(pid2); size += 1
			for pid4: int in _links.get(pid, {}):
				if not props.has(pid4) and not _occ_of(pid4).is_empty(): props[pid4] = true; qp.append(pid4); size += 1
		else:
			var c2: Vector3i = qc.pop_back()
			for d: Vector3i in DIRS:
				var n := c2 + d
				if cells.has(n): continue
				if _conducts(n, water, origin, contain):
					cells[n] = true; qc.append(n); size += 1
				elif not water and world.voxels.is_fluid(n) and Materials.conducts[Materials.water] == 1: wet = true
			for pid3: int in _props_at(c2):
				if not props.has(pid3) and not (contain and Vector3(_cell_of(pid3)).distance_to(Vector3(origin)) > Rules.CONTAIN_RADIUS):
					props[pid3] = true; qp.append(pid3); size += 1
	return {"cells": cells, "props": props, "wet": wet, "over": size > CELL_CAP}

func _cell_of(pid: int) -> Vector3i: return Vector3i((_occ_of(pid).c as Vector3).floor())

func _solve() -> void:
	var t0 := Time.get_ticks_usec()
	_t = 0.0; _dirty = false; solves += 1
	var lv := sim.level("electric")
	var srcs := _sources()
	var found: Array = []
	var now := sim.now
	if lv != "off" and not srcs.is_empty():
		_index_props()
		var order := srcs.keys()
		order.sort()
		var done := {}
		var total := 0
		for pid: int in order:
			if done.has(pid) or _occ_of(pid).is_empty(): continue
			var origin := _cell_of(pid)
			var contain := lv == "contained"
			var tr := _trace(pid, false, origin, contain)
			var members: Array = []
			var safe := false
			for q: int in order:
				if tr.props.has(q): members.append(q); safe = safe or bool(srcs[q].safe)
			var reason := ""
			if tr.over: reason = "overload"
			elif tr.wet and safe: reason = "wet"
			elif tr.wet:
				tr = _trace(pid, true, origin, contain)
				members.clear()
				for q: int in order:
					if tr.props.has(q): members.append(q)
				if tr.over: reason = "overload"
			for q: int in members: done[q] = true
			var key: int = members.min()
			var hold: Array = _trips.get(key, [])
			if reason != "": _trips[key] = [now + TRIP_HOLD, reason]
			elif not hold.is_empty() and now < float(hold[0]): reason = str(hold[1])
			else: _trips.erase(key)
			var supply := 0.0
			for q: int in members: supply += float(srcs[q].w)
			var demand := 0.0
			for q: int in tr.props: demand += float(_api_loads.get(q, _loads.get(q, 0.0)))
			var size: int = tr.cells.size() + tr.props.size()
			if reason == "" and total + tr.cells.size() > LIVE_CAP: reason = "limit"
			var live_now: bool = reason == ""
			if live_now: total += tr.cells.size()
			var by: int = srcs[members[0]].by
			found.append({"key": key, "supply": supply, "demand": demand, "factor": 1.0 if demand <= 0.0 else clampf(supply / demand, 0.0, 1.0),
				"size": size, "live": live_now and supply > 0.0, "tripped": reason != "", "reason": reason, "wet": tr.wet, "pids": tr.props.keys(),
				"cells": tr.cells.keys(), "by": by, "pos": Vector3(_cell_of(members[0])) + Vector3(0.5, 0.5, 0.5), "sources": members})
		for k: int in _trips.keys():
			if float((_trips[k] as Array)[0]) < now and not found.any(func(n: Dictionary) -> bool: return n.key == k): _trips.erase(k)
	_apply(found, srcs)
	solve_us = Time.get_ticks_usec() - t0
	solve_peak_us = maxi(solve_peak_us, solve_us)

# --- results (server) ----------------------------------------------------------------------------------------------------

func _apply(found: Array, srcs: Dictionary) -> void:
	var old_nets := nets
	nets = {}
	_pid_net.clear()
	var new_live := {}
	var rows := {}   # pid -> [flags, factor, supply, demand, cells]
	for n: Dictionary in found:
		nets[n.key] = n
		var tripped_before: bool = old_nets.has(n.key) and bool(old_nets[n.key].tripped)
		if n.tripped and not tripped_before: _trip_event(n)
		if n.live: for c: Vector3i in n.cells: new_live[c] = n.key
		var pct := roundi(float(n.factor) * 100.0) if n.live else 0
		for pid: int in n.pids:
			_pid_net[pid] = n.key
			var f := 0
			if n.live: f |= F_LIVE
			if n.tripped: f |= F_TRIPPED
			if n.wet: f |= F_WET
			if srcs.has(pid): f |= F_SOURCE
			if _api_loads.has(pid) or _loads.has(pid): f |= F_LOAD
			if f & (F_SOURCE | F_LOAD) == 0 and not _gad.has(pid): f |= F_NET
			rows[pid] = [f, pct, roundi(n.supply), roundi(n.demand), n.size]
	# terminals that touch nothing still get a row, so a probe on a dead net reads zero instead of stale numbers
	for pid: int in _gad: if not rows.has(pid): rows[pid] = [0, 0, 0, 0, 0]
	_send_cells(new_live)
	_send_rows(rows)
	_drive(found, srcs)
	_had = not found.is_empty() or not live.is_empty()
	if old_nets.size() != nets.size(): net_changed.emit(0)
	for k: int in nets: net_changed.emit(k)

func _send_cells(new_live: Dictionary) -> void:
	var on := PackedInt32Array()
	var off := PackedInt32Array()
	for c: Vector3i in new_live: if not _sent_cells.has(c): on.append(c.x); on.append(c.y); on.append(c.z)
	for c: Vector3i in _sent_cells: if not new_live.has(c): off.append(c.x); off.append(c.y); off.append(c.z)
	_sent_cells = new_live
	if on.is_empty() and off.is_empty(): return
	_cells_apply(on, off)
	for i in range(0, maxi(on.size(), off.size()), 768):
		Net.broadcast(CELLS, [world.session, on.slice(i, i + 768), off.slice(i, i + 768)], Proto.CH_CTRL)

func _send_rows(rows: Dictionary) -> void:
	var out: Array = []
	for pid: int in rows:
		if _sent_rows.get(pid) != rows[pid]:
			_sent_rows[pid] = rows[pid]
			if int(rows[pid][0]) == 0 and int(rows[pid][4]) == 0: info.erase(pid)
			else: info[pid] = rows[pid]
			out.append([pid] + (rows[pid] as Array))
	for pid: int in _sent_rows.keys():
		if rows.has(pid): continue
		_sent_rows.erase(pid); info.erase(pid)
		out.append([pid, 0, 0, 0, 0, 0])
	for r: Array in out: state_changed.emit(int(r[0]))
	for i in range(0, out.size(), 40): Net.broadcast(STATE, [world.session, out.slice(i, i + 40)], Proto.CH_CTRL)

## Gadget outputs, lamps and the trip notice.
func _drive(found: Array, srcs: Dictionary) -> void:
	var lit := {}
	for n: Dictionary in found:
		for pid: int in n.pids:
			var kind: String = _gad.get(pid, "")
			var g: Gadget = world.logic.gadgets.get(pid) if kind != "" else null
			if g != null:
				world.logic.set_out(g, "Live", 1.0 if n.live else 0.0)
				if kind == "spark" or kind == "probe":
					world.logic.set_out(g, "Power", roundf(n.supply)); world.logic.set_out(g, "Load", roundf(n.demand))
					world.logic.set_out(g, "Tripped", 1.0 if n.tripped else 0.0)
				if kind == "probe":
					world.logic.set_out(g, "Cells", float(n.size)); world.logic.set_out(g, "Wet", 1.0 if n.wet else 0.0)
			if n.live and float(n.factor) > 0.05 and _loads.has(pid):
				var lp: Prop = world.props.get_prop(pid)
				if lp != null and PropState.toggles(lp.def_id): lit[pid] = true
	for pid: int in _gad:
		if not _pid_net.has(pid):
			var g2: Gadget = world.logic.gadgets.get(pid)
			if g2 == null: continue
			for o: String in ["Live", "Power", "Load", "Tripped", "Cells", "Wet"]: if g2.out_type(o) != "": world.logic.set_out(g2, o, 0.0)
	for pid: int in lit:
		var p: Prop = world.props.get_prop(pid)
		if p != null and not world.matter.is_lit(p) and world.matter.set_lit(p, true): _auto_lit[pid] = true
		elif p != null and world.matter.is_lit(p): _auto_lit[pid] = true
	for pid: int in _auto_lit.keys():
		if lit.has(pid): continue
		_auto_lit.erase(pid)
		var q: Prop = world.props.get_prop(pid)
		if q != null: world.matter.set_lit(q, false)

func _trip_event(n: Dictionary) -> void:
	Net.broadcast(ZAP, [world.session, ZAP_TRIP, n.pos, 0], Proto.CH_CTRL)
	world.ping.noise.emit("trip", n.pos, int(n.by))
	var why := "water touches the line" if n.reason == "wet" else ("too many live cells in the world (%d)" % LIVE_CAP if n.reason == "limit" else "the net is bigger than %d cells" % CELL_CAP)
	var text := "Power tripped: %s." % why
	if Game.players.has(n.by): world.ping.notify(int(n.by), text, n.pos)

# --- players (server) ---------------------------------------------------------------------------------------------------------

func _shock() -> void:
	if live.is_empty() or sim.level("electric") == "off": return
	var live_boxes: Array = []
	for pid: int in _pid_net:
		var n: Dictionary = nets.get(_pid_net[pid], {})
		if not n.is_empty() and n.live and not _occ_of(pid).is_empty(): live_boxes.append(pid)
	for pl: PlayerInfo in Game.players.values():
		if not pl.ready or not pl.alive or pl.noclip or pl.vehicle != 0: continue
		if sim.now - float(_shock_at.get(pl.id, -9.0)) < SHOCK_GAP * 0.9: continue
		var key := _touching(pl.position, live_boxes)
		if key == 0: continue
		var by: int = int(nets[key].by) if nets.has(key) else 0
		var att: PlayerInfo = Game.players.get(by)
		if not world.mode.can_damage(att, pl): continue   # where a shock cannot hurt (the default Sandbox), it does not throw or flash either
		_shock_at[pl.id] = sim.now
		var dir := Vector3(sim.rng.randf_range(-1.0, 1.0), 0.0, sim.rng.randf_range(-1.0, 1.0)).normalized()
		world.combat.damage(pl, SHOCK_DAMAGE, att, "electric", dir)
		world.players.impulse(pl, dir * 2.2 + Vector3.UP * 3.0)
		Net.broadcast(ZAP, [world.session, ZAP_SHOCK, pl.position + Vector3.UP, pl.id], Proto.CH_CTRL)
		world.ping.noise.emit("zap", pl.position, by)
	if world.npcs == null: return
	for n: Npc in world.npcs.list():
		if not n.alive or sim.now - float(_shock_at.get(-n.nid, -9.0)) < SHOCK_GAP * 0.9: continue
		var key2 := _touching(n.pos, live_boxes, n.radius, n.height)
		if key2 == 0: continue
		_shock_at[-n.nid] = sim.now
		var by2: int = int(nets[key2].by) if nets.has(key2) else 0
		var dir2 := Vector3(sim.rng.randf_range(-1.0, 1.0), 0.0, sim.rng.randf_range(-1.0, 1.0)).normalized()
		n.knock(dir2 * 2.2 + Vector3.UP * 3.0)
		n.take_damage(SHOCK_DAMAGE * 2.0, by2)   # a walker has 100 hit points and no feelings about insulation
		Net.broadcast(ZAP, [world.session, ZAP_SHOCK, n.pos + Vector3.UP, 0], Proto.CH_CTRL)

## Net key of a live block or live prop the body at `feet` touches (within MARGIN), 0 when it touches none. A body that only
## touches it from below (its feet) is insulated by anything non-conducting under it, however thin: a rug, a board, a mat.
func _touching(feet: Vector3, live_props: Array, radius := 0.35, height := 1.8) -> int:
	var full := _touch_key(feet, live_props, radius, height, -MARGIN)
	if full == 0: return 0
	var sides := _touch_key(feet, live_props, radius, height, 0.1)
	if sides != 0 or not _insulated(feet, radius, live_props): return full
	return 0

func _touch_key(feet: Vector3, live_props: Array, radius: float, height: float, lift: float) -> int:
	var box := AABB(feet + Vector3(-radius - MARGIN, lift, -radius - MARGIN), Vector3(radius * 2.0 + MARGIN * 2.0, height + MARGIN - lift, radius * 2.0 + MARGIN * 2.0))
	var lo := Vector3i(box.position.floor())
	var hi := Vector3i(box.end.floor())
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				var k: int = int(_sent_cells.get(Vector3i(x, y, z), 0))
				if k != 0: return k
	var bc := box.get_center()
	for pid: int in live_props:
		var o := _occ_of(pid)
		if not o.is_empty() and (o.box as AABB).intersects(box) and obb_overlap(o.c, o.h, o.b, bc, box.size * 0.5, Basis.IDENTITY): return int(_pid_net[pid])
	return 0

## A prop that does not conduct lies under the feet (its box reaches the strip just below them).
func _insulated(feet: Vector3, radius: float, live_props: Array) -> bool:
	var col := AABB(feet + Vector3(-radius * 0.8, -0.14, -radius * 0.8), Vector3(radius * 1.6, 0.18, radius * 1.6))
	var cc := col.get_center()
	for p: Prop in world.props.props.values():
		if not is_instance_valid(p) or not p.is_inside_tree() or live_props.has(p.pid) or Materials.conducts[p.mat] == 1: continue
		if p.global_position.distance_to(cc) > p.size.length() * 0.5 + 1.0: continue
		var xf := p.global_transform
		var b := xf.basis.orthonormalized()
		if obb_overlap(xf.origin, p.size * 0.5, b, cc, col.size * 0.5, Basis.IDENTITY): return true
	return false

# --- clients ---------------------------------------------------------------------------------------------------------------------

func _cells_apply(on: PackedInt32Array, off: PackedInt32Array) -> void:
	for i in range(0, off.size() - 2, 3): live.erase(Vector3i(off[i], off[i + 1], off[i + 2]))
	for i in range(0, on.size() - 2, 3): live[Vector3i(on[i], on[i + 1], on[i + 2])] = true
	if view != null: view.cells_changed(on, off)

func _cl_cells(d: Array) -> void:
	if Net.is_server() or d.size() < 3 or d[0] != world.session: return
	_cells_apply(d[1], d[2])

func _cl_state(d: Array) -> void:
	if Net.is_server() or d.size() < 2 or d[0] != world.session: return
	for r: Array in d[1]:
		var pid := int(r[0])
		if int(r[1]) == 0 and int(r[5]) == 0: info.erase(pid)
		else: info[pid] = [int(r[1]), int(r[2]), int(r[3]), int(r[4]), int(r[5])]
		state_changed.emit(pid)

func _cl_zap(d: Array) -> void:
	if d.size() < 4 or d[0] != world.session or view == null: return
	view.zap(int(d[1]), d[2], int(d[3]))
