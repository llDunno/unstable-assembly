class_name PlanManager
extends Node
## Ghost Plans (moonshot 61), one per World (`world.plans`). A plan is a blueprint (blocks and props) laid out in the world as a translucent ghost that anybody fills in, piece by
## piece. A block piece counts when the block of the plan stands in its cell; a prop piece when a prop of its kind stands within 0.6 m of its place, turned about right. Pieces that
## are taken away stop counting. The server owns everything; clients get the blueprint once (in chunks), the progress as small messages, and work out for themselves which ghost blocks
## are still missing by looking at their own copy of the world (plans/plan_view.gd). Plans are saved with the world (a part of the factory data) and counted again on loading.
## Messages 570 to 575 (this team's range 570-579). server.cfg: plans_per_player (3), plans_max (12).
const NEW := 570      ## C->S [token of an uploaded blueprint, position, yaw, name]
const ACT := 571      ## C->S [plan id, command "remove" | "fill" | "near" | "prop", cell]
const REQ := 572      ## C->S [] after joining: send me the plans
const DEF := 573      ## S->C [session, id, name, owner name, origin, yaw, chunk, count, bytes] the blueprint of a plan in chunks
const STATE := 574    ## S->C [session, id, blocks done, blocks total, prop pieces done as bytes, who built how much, blocked cells]
const GONE := 575     ## S->C [session, id]
const CHUNK := 3000
const STATE_GAP := 0.5
const SCAN_GAP := 1.0
const NEAR_COUNT := 8
const REACH := 6.0

class Plan extends RefCounted:
	var id := 0
	var name := ""
	var owner := 0
	var owner_uid := ""
	var owner_name := ""
	var bp: Dictionary
	var bytes := PackedByteArray()
	var origin := Vector3.ZERO
	var yaw := 0.0
	var cells: Array = []          ## [cell, block id] of the blocks of the plan
	var want := {}                 ## cell key -> block id
	var done := {}                 ## cell key -> true while the block of the plan stands there
	var pieces: Array = []         ## props: {d: def id, xf: Transform3D, pid: int (0 = not there)}
	var contrib := {}              ## player name -> pieces they set
	var dirty := true
	var sent := -9.0
	func blocks_done() -> int: return done.size()
	func props_done() -> int:
		var n := 0
		for pc: Dictionary in pieces: if int(pc.pid) != 0: n += 1
		return n
	func total() -> int: return want.size() + pieces.size()
	func finished() -> int: return blocks_done() + props_done()
	func percent() -> int: return 100 if total() == 0 else int(floorf(100.0 * finished() / total()))

var world: World
var plans := {}                    ## id -> Plan (server)
var view: PlanView                 ## clients (and a listen host)
var _next := 1
var _sv := false
var _index := {}                   ## cell key -> Array of plan ids
var _scan_t := 0.0
var _clock := 0.0
var _q: Array = []                 ## outgoing blueprint chunks: {peer, id, next, parts, head}
var _buckets := {}

func setup(w: World) -> void:
	world = w
	_sv = Net.is_server()
	Net.on_server(NEW, _sv_new, [Proto.I, Proto.V3, Proto.F, Proto.S], 3.0)
	Net.on_server(ACT, _sv_act, [Proto.I, Proto.S, Proto.V3I], 6.0)
	Net.on_server(REQ, func(peer: int, _d: Array) -> void: sync_to(peer), [], 1.0)
	if Net.is_client():
		view = PlanView.new(); view.name = "PlanView"; add_child(view); view.setup(self)
		if not _sv and not Net.is_dedicated(): Game.session_ready.connect(func() -> void: Net.to_server(REQ), CONNECT_ONE_SHOT)
	if _sv:
		w.voxels.block_changed.connect(_on_block)
		Net.peer_left.connect(func(peer: int) -> void: _buckets.erase(peer))
		w.factory.register_part("plans", self)

func _physics_process(dt: float) -> void:
	if not _sv: return
	_clock += dt
	_pump()
	if plans.is_empty(): return
	_scan_t += dt
	if _scan_t >= SCAN_GAP: _scan_t = 0.0; _scan_props()
	for p: Plan in plans.values():
		if p.dirty and _clock - p.sent >= STATE_GAP: _send_state(p)

func _canon(id: int) -> int:
	var k := LbDefs.kind(id)
	return LbDefs.id_for(k, LbDefs.facing(id), false) if k != 0 and LbDefs.is_on(id) else id

func owner_limit() -> int: return int(Config.sv("plans_per_player", 3))
func server_limit() -> int: return int(Config.sv("plans_max", 12))

func _bucket(peer: int, name_: String, gap: float) -> bool:
	var b: Dictionary = _buckets.get_or_add(peer, {})
	if _clock - float(b.get(name_, -9.0)) < gap: return false
	b[name_] = _clock
	return true

# --- making a plan ----------------------------------------------------------------------------------------------------------------

func _sv_new(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not p.alive: return
	var e: Variant = world.share._kept.get(peer, {}).get(d[0])
	if e == null or e.kind != "bp": world.ping.refuse(peer, "That blueprint is no longer on the server. Pick it again."); return
	if not _bucket(peer, "new", 1.0): return
	if world.players.eye(p).distance_to(d[1]) > 60.0: world.ping.refuse(peer, "Too far away for a plan."); return
	var why := create(peer, e.bp, d[1], d[2], str(d[3]))
	if why != "": world.ping.refuse(peer, why)

## Server. Returns "" when the plan stands, else why not.
func create(peer: int, bp: Dictionary, origin: Vector3, yaw: float, name_: String) -> String:
	var who: PlayerInfo = Game.players.get(peer)
	if bp.get("abs", false): return "That is cartridge data, it cannot be a plan."
	if who != null and not world.mode.can_use_tool(who, "blueprint", null): return "This game mode does not allow plans."
	if plans.size() >= server_limit(): return "The server holds %d plans already." % plans.size()
	var mine := 0
	for q: Plan in plans.values(): if q.owner == peer or (who != null and who.uid != "" and q.owner_uid == who.uid): mine += 1
	if who != null and mine >= owner_limit(): return "You have %d plans already. Remove one first." % mine
	if bp.has("box"): yaw = roundf(yaw / (PI / 2.0)) * (PI / 2.0)
	var pl := Plan.new()
	pl.id = _next; pl.name = name_.strip_edges().substr(0, 32) if name_.strip_edges() != "" else "Plan %d" % _next
	pl.owner = peer; pl.owner_uid = who.uid if who != null else ""; pl.owner_name = who.name if who != null else "server"
	pl.bp = bp; pl.origin = origin; pl.yaw = yaw
	pl.bytes = Blueprint.encode(bp)
	if pl.bytes.size() > 150000: return "That plan is too big to share (%d KB)." % (pl.bytes.size() / 1024)
	_fill_pieces(pl)
	if pl.total() == 0: return "There is nothing in that blueprint to build."
	_next += 1
	plans[pl.id] = pl
	_index_plan(pl)
	_check_all(pl)
	for pr: int in Net.peers(): _enqueue(pr, pl)
	if Net.is_client(): _enqueue(1, pl)
	world.ping.notify(peer, "Plan '%s' is up: %d pieces. Anybody can build it." % [pl.name, pl.total()])
	return ""

func _fill_pieces(pl: Plan) -> void:
	var abs: bool = pl.bp.get("abs", false)
	for c: Array in Blueprint.block_cells(pl.bp, pl.origin, pl.yaw):
		var id := Registry.block_id(str(c[1]))
		if id == 0 or not world.voxels.in_bounds(c[0]): continue
		var k := BeltSim.key_of(c[0])
		if pl.want.has(k): continue
		id = _canon(id)
		pl.want[k] = id; pl.cells.append([c[0], id])
	for e: Dictionary in pl.bp.props:
		if not Registry.has_prop(str(e.d)): continue
		pl.pieces.append({"d": str(e.d), "xf": Blueprint.prop_transform(e, pl.origin, pl.yaw, abs), "pid": 0})

func _index_plan(pl: Plan) -> void:
	for k: int in pl.want: (_index.get_or_add(k, []) as Array).append(pl.id)

func _unindex(pl: Plan) -> void:
	for k: int in pl.want:
		var l: Array = _index.get(k, [])
		l.erase(pl.id)
		if l.is_empty(): _index.erase(k)

func remove_plan(id: int) -> void:
	var pl: Plan = plans.get(id)
	if pl == null: return
	_unindex(pl)
	plans.erase(id)
	Net.broadcast(GONE, [world.session, id])
	_q = _q.filter(func(e: Dictionary) -> bool: return e.id != id)

# --- counting ---------------------------------------------------------------------------------------------------------------------------

func _check_all(pl: Plan) -> void:
	pl.done.clear()
	for c: Array in pl.cells:
		if _canon(world.voxels.get_block(c[0])) == int(c[1]): pl.done[BeltSim.key_of(c[0])] = true
	_scan_props(pl)
	pl.dirty = true

func _on_block(cell: Vector3i, _old: int, new: int, by: int) -> void:
	if plans.is_empty(): return
	var k := BeltSim.key_of(cell)
	var ids: Array = _index.get(k, [])
	if ids.is_empty(): return
	for id: int in ids:
		var pl: Plan = plans.get(id)
		if pl == null: continue
		pl.dirty = true   # the count of blocked cells may have changed
		var ok := _canon(new) == int(pl.want[k])
		if ok and not pl.done.has(k):
			pl.done[k] = true; pl.dirty = true
			var who: PlayerInfo = Game.players.get(by)
			var nm := who.name if who != null else "the world"
			pl.contrib[nm] = int(pl.contrib.get(nm, 0)) + 1
		elif not ok and pl.done.has(k):
			pl.done.erase(k); pl.dirty = true

func _scan_props(only: Plan = null) -> void:
	var any := false
	var list: Array = plans.values() if only == null else [only]
	for pl: Plan in list: if not pl.pieces.is_empty(): any = true
	if not any: return
	var by_def := {}
	for pl: Plan in list:
		for pc: Dictionary in pl.pieces: by_def[pc.d] = true
	var cand := {}
	for pr: Prop in world.props.props.values():
		if is_instance_valid(pr) and by_def.has(pr.def_id): (cand.get_or_add(pr.def_id, []) as Array).append(pr)
	for pl: Plan in list:
		var taken := {}
		for pc: Dictionary in pl.pieces: if int(pc.pid) != 0: taken[pc.pid] = true
		for pc: Dictionary in pl.pieces:
			var was := int(pc.pid)
			if was != 0:
				var cur: Prop = world.props.get_prop(was)
				if cur != null and is_instance_valid(cur) and _fits(cur, pc.xf): continue
				pc.pid = 0; taken.erase(was); pl.dirty = true
			for pr: Prop in cand.get(pc.d, []):
				if taken.has(pr.pid) or not _fits(pr, pc.xf): continue
				pc.pid = pr.pid; taken[pr.pid] = true; pl.dirty = true
				var who: PlayerInfo = Game.players.get(pr.owner_peer)
				var nm := who.name if who != null else "the world"
				pl.contrib[nm] = int(pl.contrib.get(nm, 0)) + 1
				break

func _fits(pr: Prop, xf: Transform3D) -> bool:
	if pr.global_position.distance_to(xf.origin) > 0.6: return false
	var q := Quaternion(pr.global_basis.orthonormalized())
	var q0 := Quaternion(xf.basis.orthonormalized())
	if q.angle_to(q0) <= 0.7: return true
	if absf(pr.size.x - pr.size.z) > 0.12 * maxf(pr.size.x, pr.size.z): return false
	for i in range(1, 4):
		if q.angle_to(q0 * Quaternion(Vector3.UP, PI / 2.0 * i)) <= 0.5: return true
	return false

## Cells of the plan where something else stands (terrain, a wall, another block): they can never be filled until somebody digs them out. `near` limits it to cells within reach of `eye`.
func blocked_count(pl: Plan, eye := Vector3.ZERO, near := false) -> int:
	var n := 0
	var v := world.voxels
	for c: Array in pl.cells:
		var cell: Vector3i = c[0]
		if pl.done.has(BeltSim.key_of(cell)) or not v.is_loaded(cell): continue
		var cur := v.get_block(cell)
		if cur == 0 or BlockTable.fluid[cur] == 1: continue
		if near and eye.distance_to(Vector3(cell) + Vector3.ONE * 0.5) > REACH: continue
		n += 1
	return n

# --- acting on a plan -------------------------------------------------------------------------------------------------------------------

func _sv_act(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	var pl: Plan = plans.get(int(d[0]))
	if p == null or pl == null or not p.alive: return
	match str(d[1]):
		"remove":
			if peer == pl.owner or (pl.owner_uid != "" and p.uid == pl.owner_uid) or p.admin or peer == 1:
				remove_plan(pl.id); world.ping.notify(peer, "Plan '%s' removed" % pl.name)
			else: world.ping.refuse(peer, "Only %s or an admin can remove that plan" % pl.owner_name)
		"fill":
			if not _bucket(peer, "fill", 0.12): return
			var why := fill_block(p, pl, d[2])
			if why != "": world.ping.refuse(peer, why)
		"near":
			if not _bucket(peer, "near", 0.4): return
			var n := fill_near(p, pl, NEAR_COUNT)
			if n == 0:
				var bl := blocked_count(pl, world.players.eye(p), true)
				world.ping.refuse(peer, "Nothing left to place within reach" if bl == 0 else "%d cells of the plan within reach are blocked by terrain or other blocks. Dig them out first." % bl)
		"prop":
			if not _bucket(peer, "prop", 0.4): return
			var why := fill_prop(p, pl)
			if why != "": world.ping.refuse(peer, why)

## Places the block of the plan in `cell` for the player, with the rules of a hand edit. Returns "" or why not.
func fill_block(p: PlayerInfo, pl: Plan, cell: Vector3i) -> String:
	var k := BeltSim.key_of(cell)
	if not pl.want.has(k): return "That cell is not part of the plan"
	if pl.done.has(k): return ""
	var id: int = pl.want[k]
	var cur := world.voxels.get_block(cell)
	if not (cur == 0 or BlockTable.fluid[cur] == 1): return "Something else is in the way"
	var eye := world.players.eye(p)
	if eye.distance_to(eye.clamp(Vector3(cell), Vector3(cell) + Vector3.ONE)) > REACH + 0.5: return "Too far away"
	if BlockTable.solid[id] == 1 and world.players.overlaps_player(AABB(Vector3(cell), Vector3.ONE)): return "A player is in the way"
	if not world.mode.can_edit_block(p, cell, id): return "You cannot build there in this game mode"
	world.voxels.set_block_hand(cell, id, p.id)
	return ""

## The nearest `n` missing blocks that can be placed from where the player stands (those next to something or the ground come first, so a wall rises from the bottom).
func fill_near(p: PlayerInfo, pl: Plan, n: int) -> int:
	var eye := world.players.eye(p)
	var cand: Array = []
	for c: Array in pl.cells:
		var cell: Vector3i = c[0]
		if pl.done.has(BeltSim.key_of(cell)): continue
		var d := eye.distance_to(Vector3(cell) + Vector3.ONE * 0.5)
		if d > REACH: continue
		cand.append([cell.y * 1000.0 + d, cell])
	cand.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var placed := 0
	for e: Array in cand:
		if placed >= n: break
		if fill_block(p, pl, e[1]) == "" and pl.done.has(BeltSim.key_of(e[1])): placed += 1
	return placed

## Spawns the nearest missing prop of the plan within 14 m of the player (the prop rules of a spawn apply).
func fill_prop(p: PlayerInfo, pl: Plan) -> String:
	var best: Dictionary = {}
	var bd := 1e9
	for pc: Dictionary in pl.pieces:
		if int(pc.pid) != 0: continue
		var d := p.position.distance_to((pc.xf as Transform3D).origin)
		if d < bd: bd = d; best = pc
	if best.is_empty(): return "Every prop of the plan stands already"
	if bd > 14.0: return "No prop of the plan within reach, walk closer"
	var xf: Transform3D = best.xf
	if not world.mode.can_spawn_prop(p, str(best.d), xf.origin): return "This game mode does not allow spawning here"
	if world.props.count_for(p.id) >= world.mode.max_props(): return "You have all the props you may place"
	var half: Vector3 = Registry.prop_size(str(best.d)) * 0.5
	if world.players.overlaps_player(AABB(xf.origin - half, half * 2.0)): return "A player is in the way"
	var pr := world.props.spawn(str(best.d), xf, p.id, true)   # frozen: it stays exactly where the plan wants it (the owner can unfreeze it)
	if pr == null: return "The server could not make that prop"
	best.pid = pr.pid; pl.dirty = true
	pl.contrib[p.name] = int(pl.contrib.get(p.name, 0)) + 1
	return ""

# --- telling the clients --------------------------------------------------------------------------------------------------------------

func sync_to(peer: int) -> void:
	for pl: Plan in plans.values(): _enqueue(peer, pl)

func _enqueue(peer: int, pl: Plan) -> void:
	var parts: Array = []
	var n := maxi(1, ceili(pl.bytes.size() / float(CHUNK)))
	for i in n: parts.append(pl.bytes.slice(i * CHUNK, (i + 1) * CHUNK))
	_q.append({"peer": peer, "id": pl.id, "next": 0, "parts": parts, "head": [world.session, pl.id, pl.name, pl.owner_name, pl.origin, pl.yaw]})

func _pump() -> void:
	var n := 0
	while not _q.is_empty() and n < 6:
		var e: Dictionary = _q[0]
		var pl: Plan = plans.get(e.id)
		if pl == null: _q.pop_front(); continue
		var h: Array = e.head
		Net.send(int(e.peer), DEF, [h[0], h[1], h[2], h[3], h[4], h[5], e.next, (e.parts as Array).size(), e.parts[e.next]], Proto.CH_WORLD)
		e.next += 1; n += 1
		if e.next >= (e.parts as Array).size():
			_q.pop_front()
			_send_state(pl, int(e.peer))

func _send_state(pl: Plan, peer := 0) -> void:
	pl.dirty = false; pl.sent = _clock
	var mask := PackedByteArray()
	mask.resize(ceili(pl.pieces.size() / 8.0))
	for i in pl.pieces.size(): if int(pl.pieces[i].pid) != 0: mask[i >> 3] |= 1 << (i & 7)
	var names: Array = pl.contrib.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return int(pl.contrib[a]) > int(pl.contrib[b]))
	var parts: Array[String] = []
	for nm: String in names.slice(0, 4): parts.append("%s (%d)" % [nm, int(pl.contrib[nm])])
	var data := [world.session, pl.id, pl.blocks_done(), pl.want.size(), mask, ", ".join(parts), blocked_count(pl)]
	if peer == 0: Net.broadcast(STATE, data)
	else: Net.send(peer, STATE, data)

# --- saving --------------------------------------------------------------------------------------------------------------------------------

func save_part() -> Dictionary:
	if plans.is_empty(): return {}
	var list: Array = []
	for pl: Plan in plans.values():
		list.append({"name": pl.name, "uid": pl.owner_uid, "by": pl.owner_name, "o": [pl.origin.x, pl.origin.y, pl.origin.z], "yaw": pl.yaw,
			"bp": Marshalls.raw_to_base64(pl.bytes), "contrib": pl.contrib.duplicate()})
	return {"plans": list}

func load_part(d: Dictionary) -> void:
	for e: Variant in d.get("plans", []):
		if not (e is Dictionary) or plans.size() >= server_limit(): continue
		var r := Blueprint.parse(Marshalls.base64_to_raw(str(e.get("bp", ""))))
		if not r.ok or not (e.get("o") is Array) or (e.o as Array).size() < 3: continue
		var pl := Plan.new()
		pl.id = _next; _next += 1
		pl.name = str(e.get("name", "Plan")).substr(0, 32); pl.owner_uid = str(e.get("uid", "")); pl.owner_name = str(e.get("by", "")); pl.owner = 0
		pl.bp = r.bp; pl.bytes = Blueprint.encode(r.bp)
		pl.origin = Vector3(float(e.o[0]), float(e.o[1]), float(e.o[2])); pl.yaw = float(e.get("yaw", 0.0))
		var ct: Variant = e.get("contrib", {})
		if ct is Dictionary: for k: String in ct: pl.contrib[k] = int(ct[k])
		_fill_pieces(pl)
		plans[pl.id] = pl
		_index_plan(pl)
		_check_all(pl)
		if Net.is_client(): _enqueue(1, pl)

## The plans in a list for the workshop: [{id, name, owner, percent, text, mine}] (client side data from the last messages).
func list_for_ui() -> Array:
	var out: Array = []
	if view == null: return out
	for pv: PlanView.Ghost in view.ghosts.values():
		out.append({"id": pv.id, "name": pv.name, "owner": pv.owner, "percent": pv.percent(), "text": pv.progress_text(), "who": pv.who, "origin": pv.origin, "where": pv.where_text()})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.id < b.id)
	return out

func ask(id: int, cmd: String, cell := Vector3i.ZERO) -> void: Net.to_server(ACT, [id, cmd, cell])
