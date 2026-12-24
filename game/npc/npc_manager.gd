class_name NpcManager
extends Node3D
## OWNER N. Server-simulated walkers (zombies) with compact replication. Works for hordes of 60+.
## Walkers follow shared path-cost fields (NpcFlow) over the walkable cells (NpcGrid), steer locally, bash props and blocks
## that bar the way when `breaks` is set, and attack with a readable wind-up. Clients get 10-byte snapshots at 12.5 Hz.
## Messages 187-191.
signal died(npc: Npc, by: int, cause: String)              ## server
signal hit_player(npc: Npc, p: PlayerInfo, damage: int)    ## server, after the damage was dealt
signal damaged(npc: Npc, by: int, amount: float)           ## server: who dealt how much (also summed in npc.damage_by)
signal spawned(npc: Npc)                                   ## server
signal culled(npc: Npc)                                    ## server, streamed worlds: removed because no player is near (not a death)

const ADD := 187      ## S->C [[id, kind index, position, yaw, (1 = just spawned)]...]
const SNAP := 188     ## S->C unreliable [PackedByteArray of 10-byte entries: id u16, x y z u16, yaw u8, state u8]
const DEAD := 189     ## S->C [id, head, direction]
const REQ := 190      ## C->S []  (late join)
const EVT := 191      ## S->C [id, event, value]: 1 wind-up (seconds), 3 hurt, 4 clear everything
const SNAP_EVERY := 0.08
const FLOW_BUDGET_US := 500
const MAX_NPCS := 200
const SIGHT := 14.0
const CULL_DIST := 120.0        ## streamed worlds: walkers farther than this from every player are removed (columns around players reach 144 m)
const HIST_N := 12              ## server: samples of every npc's position kept for shots (HIST_N * HIST_DT = how far back a shot can look)
const HIST_DT := 0.04
const REWIND_SPEED := 8.0       ## m/s: no npc is taken to move faster than this within the look-back (runners 4.6, a shove more for a moment): a cheap first test for rays against many npcs
const KEEP_COLS := 5            ## streamed worlds: path pages are kept this many columns around players
const EVT_REMOVE := 5           ## S->C [id, 5, 0]: an npc left the viewer's interest (streamed worlds), no death animation

var world: World
var _list: Array[Npc] = []
var _by_id := {}
var _next_id := 1
var _grid: NpcGrid
var _fields := {}               ## key -> {flow, point: Vector3, players: bool, last: msec, src: PackedInt32Array}
var _pl: Array = []             ## [[PlayerInfo, position]] of walkable players
var _pl_t := 0.0
var _tick := 0
var _snap_t := 0.0
var _props: Array = []          ## props near the action: {p, c, h, solid}
var _prop_grid := {}
var _prop_t := 0.0
var _weight_t := 0.0
var _weight_cells := PackedInt64Array()
var _weight_sig := 0
var _bhp := {}                  ## block cell -> hit points left
var _head := PackedInt32Array()
var _next_in_cell := PackedInt32Array()
var _touched := PackedInt32Array()
var _views := {}                ## id -> NpcView (every non-dedicated peer)
var _frame := 0
var _snap_buf := StreamPeerBuffer.new()
var _us: Array[int] = []        ## server tick cost in microseconds (ring)
var _us_i := 0
var snap_bytes := 0             ## stats: bytes broadcast per client so far
var snap_count := 0
var flow_us := 0                ## stats: path field time in the last tick
var _flow_sum := 0
var _flow_n := 0
var streamed := false           ## streamed world: sparse path grid, per viewer snapshots, spawning and culling around players
var _known := {}                ## streamed worlds: peer -> {npc id: true} the peer has a view of
var _sent_q := {}               ## streamed worlds: peer -> {npc id: last sent quantised state}
var _house_t := 0.0
var culled_total := 0           ## stats
var _ht := PackedFloat64Array() ## server: seconds (Time.get_ticks_msec / 1000) of each position sample, a ring; every Npc.hist has the same slots
var _hi := 0                    ## ring slot of the newest sample
var _hn := 0                    ## samples taken so far (at most HIST_N)
var _h_acc := 0.0

func setup(w: World) -> void:
	world = w
	streamed = w.voxels.streaming
	Net.on_server(REQ, func(peer: int, _d: Array): sync_to(peer), [], 1.0)
	Net.on_client(ADD, _cl_add)
	Net.on_client(SNAP, _cl_snap)
	Net.on_client(DEAD, _cl_dead)
	Net.on_client(EVT, _cl_evt)
	_head.resize(64 * 64); _head.fill(-1)   # streamed worlds hash into 4096 buckets
	_us.resize(240)
	_ht.resize(HIST_N)
	if Net.is_server():
		w.voxels.block_changed.connect(_on_block)
		if streamed:
			w.voxels.region_loading.connect(func(_k: int, _d: Dictionary): if _grid != null: _grid.version += 1)
			w.voxels.region_unloading.connect(_on_region_unloading)
	elif not Net.is_dedicated(): Game.session_ready.connect(func(): Net.to_server(REQ), CONNECT_ONE_SHOT)

# ============================================================================ API
## kind: "walker", "runner", "brute", "crawler", "climber". opts: {hp, speed, damage, target: "players" | "point", point: Vector3,
## idle: bool (wanders until it sees or hears someone), breaks: bool (attacks props and blocks in its way)}
func spawn(kind: String, pos: Vector3, opts := {}) -> Npc:
	if not Net.is_server() or _list.size() >= MAX_NPCS: return null
	_ensure_grid()
	if streamed:   # a walker needs loaded ground under it
		var c := _grid.standing_at(pos)
		if c.x < 0: return null
		pos = Vector3(pos.x, float(c.y), pos.z)
	var n := Npc.new()
	n.nid = _next_id; _next_id += 1
	n.kind = kind if NpcKinds.KINDS.has(kind) else "walker"
	var d := NpcKinds.data(n.kind)
	n.data = d
	n.max_hp = float(opts.get("hp", d.hp)); n.hp = n.max_hp
	n.speed = float(opts.get("speed", d.speed))
	n.damage = int(opts.get("damage", d.damage))
	n.breaks = bool(opts.get("breaks", false))
	n.idle = bool(opts.get("idle", false))
	n.radius = d.radius; n.height = d.height; n.reach = d.reach
	n.pos = pos; n.last_pos = pos
	n.hist.resize(HIST_N); n.hist.fill(pos)   # a shot that looks back to before it was born meets it where it appeared
	n.born_ms = Time.get_ticks_msec()
	n.yaw = randf() * TAU
	n.off = Vector2(randf_range(-0.2, 0.2), randf_range(-0.2, 0.2))
	n.scan_t = randf() * 0.4
	n.name = "Npc%d" % n.nid
	n.position = pos
	n.set_physics_process(false)
	add_child(n)
	_list.append(n); _by_id[n.nid] = n
	retarget(n, str(opts.get("target", "players")) == "point", opts.get("point", Vector3.ZERO))
	if not Net.is_dedicated(): _make_view(n.nid, n.kind, pos, n.yaw, true)
	if not streamed: Net.broadcast(ADD, [[[n.nid, NpcKinds.index(n.kind), pos, n.yaw, 1]]])   # the fifth entry: freshly spawned, the view rises from the ground (streamed worlds introduce it to the peers that are near: _snapshot_streamed)
	spawned.emit(n)
	return n

## Change what an npc goes for: the nearest player, or a point (the path cost there is walking time plus breaking time).
func retarget(n: Npc, to_point: bool, point := Vector3.ZERO) -> void:
	_ensure_grid()
	n.to_point = to_point; n.point = point
	var up: int = n.data.get("climb", 1)
	var tag := "b%du%d" % [1 if n.breaks else 0, up]
	n.fkey = (("pt%d,%d,%d" % [floori(point.x), floori(point.y), floori(point.z)]) if to_point else "pl") + tag
	if not _fields.has(n.fkey):
		_fields[n.fkey] = {"flow": _new_flow(n.breaks, up), "point": point, "players": not to_point, "last": 0, "src": _ids([])}
	n.cell = Vector3i(-1, -1, -1); n.next = -1

func list() -> Array: return _list.duplicate()
func count() -> int: return _list.size()
func get_npc(id: int) -> Npc: return _by_id.get(id)

func clear() -> void:
	for n in _list.duplicate(): _remove(n, false)
	if Net.is_server(): Net.broadcast(EVT, [0, 4, 0.0])
	for v: NpcView in _views.values(): v.queue_free()
	_views.clear()
	_known.clear(); _sent_q.clear()

## Idle npcs in range come to look (shots call this).
func noise(pos: Vector3, radius: float) -> void:
	if _list.is_empty(): return
	var r2 := radius * radius
	for n in _list:
		if n.idle and n.pos.distance_squared_to(pos) < r2: n.idle = false

## A noise that draws the dead to the place (Noise Is Physics, moonshot 134): like noise(), and every walker in range that is not busy with a
## player it can see walks to the spot for LURE_S seconds; one that was idle goes back to wandering when it gets there, the others to their hunt.
## Points are snapped to a 6 m lattice and at most LURE_KEYS of their path fields are kept, so a rain of noises costs a handful of fields.
const LURE_S := 12.0
const LURE_KEYS := 10
var _lure_keys: Array[String] = []
func noise_at(pos: Vector3, radius: float) -> void:
	if _list.is_empty() or not Net.is_server(): return
	noise(pos, radius)
	_ensure_grid()
	var snap := Vector3(roundf(pos.x / 6.0) * 6.0, pos.y, roundf(pos.z / 6.0) * 6.0)
	var c := _grid.standing_at(snap)
	if c.x < 0: c = _grid.standing_at(pos)
	if c.x < 0: return
	var point := Vector3(c.x + 0.5, c.y, c.z + 0.5)
	var until := Time.get_ticks_msec() / 1000.0 + LURE_S
	var r2 := radius * radius
	for n in _list:
		if not n.alive or n.pos.distance_squared_to(pos) > r2 or n.state in [Npc.S.WINDUP, Npc.S.ATTACK, Npc.S.BREAK]: continue
		if n.meta.get("sees", false) and n.target != 0 and not n.meta.has("lure"): continue   # fighting somebody: a noise does not turn it away
		if not n.meta.has("lure"): n.meta["lure_idle"] = n.idle
		n.idle = false
		n.meta["lure"] = until
		retarget(n, true, point)
		if n.fkey.begins_with("pt") and n.fkey not in _lure_keys: _lure_keys.append(n.fkey)
	while _lure_keys.size() > LURE_KEYS:
		var old: String = _lure_keys.pop_front()
		var used := false
		for n in _list: if n.fkey == old: used = true
		if used: _lure_keys.append(old); break
		_fields.erase(old)

func _end_lure(n: Npc) -> void:
	n.meta.erase("lure")
	var was_idle: bool = n.meta.get("lure_idle", false)
	n.meta.erase("lure_idle")
	retarget(n, false)
	if was_idle: n.idle = true; n.next = -1

## Extra path cost of a cell (0-40, in walking metres); e.g. a boarded window. Applies to every field.
func set_blocked_weight(cell: Vector3i, weight: int) -> void:
	_ensure_grid()
	if not _grid.contains(cell.x, cell.y, cell.z): return
	_grid.set_user_weight(_grid.nid(cell), clampi(weight, 0, 40))
	_grid.version += 1

func path_exists(from: Vector3, to: Vector3) -> bool:
	if not Net.is_server(): return true
	_ensure_grid()
	var a := _grid.standing_at(from); var b := _grid.standing_at(to)
	if a.x < 0 or b.x < 0: return false
	var f := _new_flow(false, 1)
	f.start(_ids([_grid.nid(b)]), _ids([_grid.nid(a)]))
	while not f.run(20000): pass
	return f.covered(_grid.nid(a))

## Server: [p50, p95, max] of the simulation cost per physics tick in microseconds over the last 240 ticks.
func perf() -> Array:
	var v := _us.duplicate(); v.sort()
	return [v[120], v[228], v[239], _flow_sum / maxi(_flow_n, 1)]

## Closest npc hit by a ray: {npc, t, head} or {}. `back` > 0 judges every npc where it was that many seconds ago (what the shooter
## saw: his round trip plus the 0.1 s a view takes to reach a snapshot (NpcView.INTERP; measured 0.097 s for walkers and runners), bounded by the caller and by HIST_N * HIST_DT); 0 = where it is now.
func ray(origin: Vector3, dir: Vector3, max_d: float, back := 0.0) -> Dictionary:
	var best := {}
	var bt := max_d
	var rw := _rewind(back)
	var slack := 0.0 if rw.is_empty() else minf(back, HIST_N * HIST_DT) * REWIND_SPEED + 0.3
	var ia: int = rw[0] if slack > 0.0 else 0
	var ib: int = rw[1] if slack > 0.0 else 0
	var k: float = rw[2] if slack > 0.0 else 0.0
	for n in _list:
		var p: Vector3 = n.pos
		var to := p - origin
		var along := to.dot(dir)
		var lim := n.height + 0.6 + slack
		if along < -1.0 - slack or along > bt + 1.0 + slack or (to - dir * along).length_squared() > lim * lim: continue   # far from the ray also in the past: no need to look it up
		if slack > 0.0:
			var pa: Vector3 = n.hist[ia]
			p = pa + ((n.pos if ib < 0 else n.hist[ib]) - pa) * k
			to = p - origin; along = to.dot(dir)
			if along < -1.0 or along > bt + 1.0 or (to - dir * along).length_squared() > (n.height + 0.6) * (n.height + 0.6): continue
		var h := shape_hit(origin, dir, p, n.height, n.radius)
		if h[0] >= 0.0 and h[0] < bt: bt = h[0]; best = {"npc": n, "t": h[0], "head": h[1]}
	return best

## [distance, head] of a ray against an npc standing at `p` (feet) with this height and radius, distance -1 for a miss. One shape for the server's
## judgement and for the tracer a client draws.
static func shape_hit(origin: Vector3, dir: Vector3, p: Vector3, height: float, radius: float) -> Array:
	var r := radius * 1.1
	var hr := radius * 0.8
	var head_c := p + Vector3.UP * (height - hr)
	var th := Hitscan.ray_capsule(origin, dir, head_c, head_c, hr)
	var tb := Hitscan.ray_capsule(origin, dir, p + Vector3.UP * r, p + Vector3.UP * maxf(height - hr * 2.0, r), r)
	if th >= 0.0 and (tb < 0.0 or th <= tb + 0.05): return [th, true]
	return [tb, false]

## Client: the nearest npc a ray meets where it is DRAWN, {t, head} or {}. The shooter's own tracer ends here (the server judges the same shot
## against the same place, rewound by the round trip and the draw delay).
func view_ray(origin: Vector3, dir: Vector3, max_d: float) -> Dictionary:
	var best := {}
	var bt := max_d
	for v: NpcView in _views.values():
		if v.dead: continue
		var to := v.position - origin
		var along := to.dot(dir)
		if along < -1.0 or along > bt + 1.0 or (to - dir * along).length_squared() > 9.0: continue
		var d := NpcKinds.data(v.kind)
		var h := shape_hit(origin, dir, v.position, float(d.height), float(d.radius))
		if h[0] >= 0.0 and h[0] < bt: bt = h[0]; best = {"t": h[0], "head": h[1]}
	return best

## Position history: every HIST_DT seconds each npc's place is written into its own ring (Npc.hist), the times into one shared ring (_ht).
func _sample() -> void:
	_hi = (_hi + 1) % HIST_N
	_ht[_hi] = Time.get_ticks_msec() / 1000.0
	_hn = mini(_hn + 1, HIST_N)
	for n in _list: n.hist[_hi] = n.pos

## [slot a, slot b, k] for "back seconds ago": the place is hist[a] lerped to hist[b] (b = -1: to the live position) by k. Empty = use the live position.
func _rewind(back: float) -> Array:
	if back <= 0.0 or _hn == 0: return []
	var now := Time.get_ticks_msec() / 1000.0
	var t := now - minf(back, HIST_N * HIST_DT * 0.9)
	if t >= _ht[_hi]: return [_hi, -1, clampf((t - _ht[_hi]) / maxf(now - _ht[_hi], 0.0001), 0.0, 1.0)]
	for i in range(1, _hn):
		var a := (_hi - i + HIST_N) % HIST_N
		if _ht[a] <= t:
			var b := (a + 1) % HIST_N
			return [a, b, clampf((t - _ht[a]) / maxf(_ht[b] - _ht[a], 0.0001), 0.0, 1.0)]
	var o := (_hi - _hn + 1 + HIST_N) % HIST_N
	return [o, o, 0.0]   # older than anything kept: the oldest place (a bound, never further back)

func _pos_at(n: Npc, rw: Array) -> Vector3:
	return n.hist[rw[0]].lerp(n.pos if rw[1] < 0 else n.hist[rw[1]], rw[2])

func melee_targets(origin: Vector3, dir: Vector3, reach: float, cone_cos: float, back := 0.0) -> Array:
	var out := []
	var rw := _rewind(back)
	for n in _list:
		var to := (n.pos if rw.is_empty() else _pos_at(n, rw)) + Vector3.UP * (n.height * 0.5) - origin
		var dist := to.length()
		if dist > reach + n.radius + 0.3 or dist < 0.01 or dir.dot(to / dist) < cone_cos: continue
		out.append(n)
	return out

func explosion(pos: Vector3, radius: float, dmg: float, by: int) -> void:
	if _list.is_empty() or not Net.is_server(): return
	var ss := world.get_world_3d().direct_space_state
	for n: Npc in _list.duplicate():
		var c := n.pos + Vector3.UP * (n.height * 0.5)
		var d := pos.distance_to(c)
		if d > radius + n.radius: continue
		var fall := clampf(1.0 - d / radius, 0.0, 1.0)
		if not ss.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.1, c, Layers.WORLD)).is_empty(): fall *= 0.4
		var dir: Vector3 = (c - pos).normalized() if d > 0.05 else Vector3.UP
		n.knock(dir * fall * 14.0)
		n.take_damage(dmg * fall, by)
		if by > 0 and fall > 0.0: Net.send(by, PMsg.HIT_CONFIRM, [n.hp <= 0.0, roundi(dmg * fall)])   # the thrower or shooter of a blast sees that it hit

func sync_to(peer: int) -> void:
	if not Net.is_server() or _list.is_empty(): return
	if streamed: return   # streamed worlds introduce walkers near the peer from the snapshot (_snapshot_streamed); a full list would leave ghosts
	var batch := []
	for n in _list:
		batch.append([n.nid, NpcKinds.index(n.kind), n.pos, n.yaw])
		if batch.size() >= 40:
			Net.send(peer, ADD, [batch]); batch = []
	if not batch.is_empty(): Net.send(peer, ADD, [batch])

# ============================================================================ server simulation
func _ensure_grid() -> void:
	if _grid == null: _grid = NpcGridS.new(world.voxels) if streamed else NpcGrid.new(world.voxels)

func _new_flow(brk: bool, up: int) -> NpcFlow:
	return NpcFlowS.new(_grid, brk, up) if streamed else NpcFlow.new(_grid, brk, up)

func _ids(a: Array) -> Variant:
	return PackedInt64Array(a) if streamed else PackedInt32Array(a)

## A column left memory: its path page goes and so does everybody standing in it.
func _on_region_unloading(ck: int, _d: Dictionary) -> void:
	if _grid != null: _grid.column_gone(ck)
	if _list.is_empty(): return
	var vox := world.voxels
	for n: Npc in _list.duplicate():
		if clampi(floori(n.pos.z) >> 4, 0, vox.nz - 1) * vox.nx + clampi(floori(n.pos.x) >> 4, 0, vox.nx - 1) == ck: _drop(n)

## Removes an npc without a death (nobody is near, or its ground is gone).
func _drop(n: Npc) -> void:
	culled_total += 1
	culled.emit(n)
	_remove(n, false)
	if streamed: for peer: int in _known.keys(): if _known[peer].erase(n.nid): Net.send(peer, EVT, [n.nid, EVT_REMOVE, 0.0])

func _on_block(cell: Vector3i, _o: int, _n: int, _by: int) -> void:
	if _grid != null: _grid.invalidate(cell)
	_bhp.erase(cell)

func damage_npc(n: Npc, amount: float, by: int) -> void:
	var dealt := minf(amount, n.hp)
	n.hp -= amount
	n.damage_by[by] = n.damage_by.get(by, 0.0) + dealt
	damaged.emit(n, by, dealt)
	n.idle = false
	if n.hp <= 0.0:
		_remove(n, true, by, "weapon")
		return
	if n.state != Npc.S.STAGGER and (amount >= n.max_hp * 0.12 or n.last_hit_head) and n.kind != "brute":
		n.state = Npc.S.STAGGER; n.t = 0.3
		Net.broadcast(EVT, [n.nid, 3, 0.0], Proto.CH_SNAP)

func _remove(n: Npc, dead: bool, by := 0, cause := "") -> void:
	if not n.alive: return
	n.alive = false
	_list.erase(n); _by_id.erase(n.nid)
	if dead:
		var dir := n.kvel.normalized() if n.kvel.length() > 0.5 else Vector3.ZERO
		if streamed:
			for peer: int in _known.keys(): if _known[peer].erase(n.nid): Net.send(peer, DEAD, [n.nid, n.last_hit_head, dir])
		else: Net.broadcast(DEAD, [n.nid, n.last_hit_head, dir])
		if not Net.is_dedicated(): _view_die(n.nid, dir)
		died.emit(n, by, cause)
	elif _views.has(n.nid):
		_views[n.nid].queue_free(); _views.erase(n.nid)
	n.queue_free()

func _physics_process(dt: float) -> void:
	if not Net.is_server() or (_list.is_empty() and _fields.is_empty()): return
	var t0 := Time.get_ticks_usec()
	_tick += 1
	_refresh_players(dt)
	if streamed: _house(dt)
	_refresh_props(dt)
	var tf := Time.get_ticks_usec()
	_step_fields()
	flow_us = Time.get_ticks_usec() - tf
	_build_grid_hash()
	for i in _list.size():
		if (i + _tick) & 1 == 0 and i < _list.size() and (_list[i].alive and world.factory.runs_at(_list[i].pos)): _step_npc(_list[i], dt * 2.0)   # unwatched walkers stand still (Anchor rule)
	_h_acc += dt
	if _h_acc >= HIST_DT: _h_acc = 0.0; _sample()
	_snap_t += dt
	if _snap_t >= SNAP_EVERY:
		_snap_t = 0.0; _snapshot()
	_us[_us_i] = Time.get_ticks_usec() - t0
	_flow_sum += flow_us; _flow_n += 1
	_us_i = (_us_i + 1) % _us.size()

func _refresh_players(dt: float) -> void:
	_pl_t -= dt
	if _pl_t > 0.0: return
	_pl_t = 0.1
	_pl.clear()
	for p: PlayerInfo in Game.players.values():
		if not p.alive or not p.ready or p.noclip: continue
		_pl.append([p, p.position])

func _step_fields() -> void:
	var now := Time.get_ticks_msec()
	var users := {}
	for n in _list: if not n.idle: users[n.fkey] = true
	var building := 0
	for key: String in _fields:
		if users.has(key) or _fields[key].flow.building: building += 1
	var share := FLOW_BUDGET_US / maxi(building, 1)
	for key: String in _fields:
		var f: Dictionary = _fields[key]
		var flow: NpcFlow = f.flow
		if flow.building:
			flow.run(share)
			continue
		if not users.has(key): continue
		var stale: bool = not flow.ready or (_grid.version != flow.cur_version and now - f.last > 400)
		if not stale and f.players and now - f.last > 700: stale = _moved(f)
		if not stale and f.players and now - f.last > 3000: stale = true
		if not stale: continue
		var src: Variant = _ids([])
		if f.players:
			for e: Array in _pl:
				var c := _grid.standing_at(e[1])
				if c.x >= 0: src.append(_grid.nid(c))
		else:
			var c := _grid.standing_at(f.point)
			if c.x >= 0: src.append(_grid.nid(c))
		if src.is_empty(): continue
		var stand: Variant = _ids([])
		for n in _list:
			if n.fkey != key or n.idle: continue
			var c := _grid.standing_at(n.pos)
			if c.x >= 0: stand.append(_grid.nid(c))
		f.last = now; f.src = src
		flow.start(src, stand)
		flow.run(share)

func _moved(f: Dictionary) -> bool:
	var cells: Variant = _ids([])
	for e: Array in _pl:
		var c := _grid.standing_at(e[1])
		if c.x >= 0: cells.append(_grid.nid(c))
	if cells.size() != f.src.size(): return true
	for c in cells:
		var ok := false
		var cc := _grid.cell(c)
		for s in f.src:
			var sc := _grid.cell(s)
			if absi(cc.x - sc.x) + absi(cc.z - sc.z) + absi(cc.y - sc.y) <= 2:
				ok = true; break
		if not ok: return true
	return false

# --- streamed worlds: spawning, culling and path pages around players ----------------------------------------
## Every second: walkers with no player within CULL_DIST go, path pages far from every player are freed.
func _house(dt: float) -> void:
	_house_t -= dt
	if _house_t > 0.0: return
	_house_t = 1.0
	var keep := {}
	var vox := world.voxels
	for p: PlayerInfo in Game.players.values():
		if not p.ready: continue
		var cx := clampi(floori(p.position.x) >> 4, 0, vox.nx - 1)
		var cz := clampi(floori(p.position.z) >> 4, 0, vox.nz - 1)
		for dz in range(-KEEP_COLS, KEEP_COLS + 1):
			for dx in range(-KEEP_COLS, KEEP_COLS + 1):
				var x := cx + dx; var z := cz + dz
				if x >= 0 and z >= 0 and x < vox.nx and z < vox.nz: keep[z * vox.nx + x] = true
	if _grid != null: _grid.prune(keep)
	cull_far(CULL_DIST)

## Streamed worlds: removes every walker farther than `max_d` metres from all players (not a death). Returns how many went.
func cull_far(max_d: float) -> int:
	if not streamed or not Net.is_server() or _list.is_empty(): return 0
	var near: Array[Vector3] = []
	for p: PlayerInfo in Game.players.values(): if p.ready: near.append(p.position)
	if near.is_empty(): return 0
	var lim := max_d * max_d
	var gone := 0
	for n: Npc in _list.duplicate():
		var close := false
		for q in near: if q.distance_squared_to(n.pos) <= lim: close = true; break
		if not close: _drop(n); gone += 1
	return gone

## Streamed worlds: a spot for a new walker between `min_d` and `max_d` metres from `around` and at least `min_d` from every player
## that is on dry loaded ground with a standing cell, or Vector3.INF when none was found in `tries` attempts.
func find_spawn(around: Vector3, min_d: float, max_d: float, tries := 20) -> Vector3:
	if not streamed or not Net.is_server(): return Vector3.INF
	_ensure_grid()
	var sea := world.voxels.sea
	for i in tries:
		var a := randf() * TAU
		var d := randf_range(min_d, max_d)
		var x := floori(around.x + cos(a) * d); var z := floori(around.z + sin(a) * d)
		if not _grid.loaded(x, z): continue
		var top := mini(floori(around.y) + 14, world.voxels.size.y - 4)
		for y in range(top, maxi(floori(around.y) - 16, 2), -1):
			if _grid.flag(x, y, z) != 2: continue
			if y < sea or world.voxels.is_fluid(Vector3i(x, y, z)): break
			var pos := Vector3(x + 0.5, float(y), z + 0.5)
			var far := true
			for e: Array in _pl: if (e[1] as Vector3).distance_to(pos) < min_d: far = false; break
			if far: return pos
			break
	return Vector3.INF

# --- props ---------------------------------------------------------------------------------------
func _refresh_props(dt: float) -> void:
	_prop_t -= dt
	_weight_t -= dt
	if _prop_t > 0.0: return
	_prop_t = 0.4
	_props.clear(); _prop_grid.clear()
	for p: Prop in world.props.props.values():
		if not is_instance_valid(p) or p.broken or p.held_by != 0: continue
		var s := p.size
		var off := Vector3.ZERO
		if p.def.has("npc_box"):   # a prop with a walking box of its own (the fortress truck of Barricade: walkers climb its deck, not its cab): [x, y, z, size x, size y, size z] from the centre
			var nb: Array = p.def.npc_box
			off = Vector3(nb[0], nb[1], nb[2]); s = Vector3(nb[3], nb[4], nb[5])
		if s.y < 0.3: continue
		var b := p.global_transform.basis
		var half := Vector3(absf(b.x.x) * s.x + absf(b.y.x) * s.y + absf(b.z.x) * s.z, absf(b.x.y) * s.x + absf(b.y.y) * s.y + absf(b.z.y) * s.z,
			absf(b.x.z) * s.x + absf(b.y.z) * s.y + absf(b.z.z) * s.z) * 0.5
		var c := p.global_position + b * off
		var solid := p.freeze or p.mass >= 90.0 or not world.constraints.constraints_of(p.pid).is_empty()
		var e := {"p": p, "c": c, "h": half, "solid": solid}
		_props.append(e)
		for gx in range(floori((c.x - half.x) / 3.0), floori((c.x + half.x) / 3.0) + 1):
			for gz in range(floori((c.z - half.z) / 3.0), floori((c.z + half.z) / 3.0) + 1):
				var k := Vector2i(gx, gz)
				if not _prop_grid.has(k): _prop_grid[k] = []
				_prop_grid[k].append(e)
	if _weight_t <= 0.0:
		_weight_t = 1.0
		_apply_prop_weights()

## Heavy props add path cost to the cells they fill, so walkers prefer an opening over a barricade.
func _apply_prop_weights() -> void:
	if _grid == null: return
	var cells := PackedInt64Array()
	var ws := PackedInt32Array()
	var sig := 0
	for e: Dictionary in _props:
		if not e.solid: continue
		var p: Prop = e.p
		var w := clampi(roundi(p.health / 8.0), 3, 40)
		var lo := Vector3i((e.c - e.h + Vector3.ONE * 0.1).floor())
		var hi := Vector3i((e.c + e.h - Vector3.ONE * 0.1).floor())
		if (hi.x - lo.x + 1) * (hi.y - lo.y + 1) * (hi.z - lo.z + 1) > 40: continue
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				for z in range(lo.z, hi.z + 1):
					if not _grid.contains(x, y, z): continue
					var id := _grid.nid(Vector3i(x, y, z))
					cells.append(id); ws.append(w)
					sig = (sig * 31 + id + w) & 0x7fffffff
	if sig == _weight_sig and cells.size() == _weight_cells.size(): return
	_weight_sig = sig
	for i in _weight_cells: _grid.set_prop_weight(i, 0)
	_weight_cells = cells
	for j in cells.size(): _grid.set_prop_weight(cells[j], maxi(_grid.prop_weight(cells[j]), ws[j]))
	_grid.version += 1

func _props_near(pos: Vector3) -> Array:
	var out := []
	var gx := floori(pos.x / 3.0)
	var gz := floori(pos.z / 3.0)
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var l: Variant = _prop_grid.get(Vector2i(gx + dx, gz + dz))
			if l != null:
				for e in l: if not out.has(e): out.append(e)
	return out

# --- local steering helpers -------------------------------------------------------------------------
func _build_grid_hash() -> void:
	for c in _touched: _head[c] = -1
	_touched.resize(0)
	if _next_in_cell.size() < _list.size(): _next_in_cell.resize(_list.size() + 32)
	for i in _list.size():
		_list[i].slot = i
		var p := _list[i].pos
		var c := _hkey(int(p.x * 0.5), int(p.z * 0.5))
		_next_in_cell[i] = _head[c]
		if _head[c] == -1: _touched.append(c)
		_head[c] = i

## Bucket of the 2 m cell (cx, cz): a plain 64 x 64 square in the default world, a hash (collisions only add work) in streamed worlds.
func _hkey(cx: int, cz: int) -> int:
	if streamed: return (((cx * 73856093) ^ (cz * 19349663)) >> 3) & 4095
	return (clampi(cz, 0, 63) << 6) | clampi(cx, 0, 63)

func _separation(n: Npc, idx_n: int) -> Vector2:
	var cx := int(n.pos.x * 0.5) if streamed else clampi(int(n.pos.x * 0.5), 0, 63)
	var cz := int(n.pos.z * 0.5) if streamed else clampi(int(n.pos.z * 0.5), 0, 63)
	var push := Vector2.ZERO
	for z in range(cz - 1, cz + 2):
		for x in range(cx - 1, cx + 2):
			if not streamed and (x < 0 or z < 0 or x > 63 or z > 63): continue
			var j := _head[_hkey(x, z)]
			while j != -1:
				if j != idx_n:
					var o := _list[j]
					var dxm := n.pos.x - o.pos.x
					var dzm := n.pos.z - o.pos.z
					var min_d := n.radius + o.radius
					var d2 := dxm * dxm + dzm * dzm
					if d2 < min_d * min_d and absf(n.pos.y - o.pos.y) < 1.2:
						var d := sqrt(d2) + 0.001
						push += Vector2(dxm, dzm) / d * (min_d - d)
				j = _next_in_cell[j]
	return push

func _los(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, Layers.WORLD)
	return world.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _nearest_player(n: Npc) -> Array:
	var best: Array = []
	var bd := 1e9
	for e: Array in _pl:
		var d := n.pos.distance_squared_to(e[1])
		if d < bd:
			bd = d; best = e
	return best

# --- the walker ------------------------------------------------------------------------------------
func _step_npc(n: Npc, dt: float) -> void:
	if not n.alive: return
	n.t -= dt; n.cool -= dt; n.scan_t -= dt; n.side_t -= dt
	if n.kvel.length_squared() > 0.04:
		var np := n.pos + Vector3(n.kvel.x, 0.0, n.kvel.z) * dt
		if _grid.flag(floori(np.x), floori(n.pos.y + 0.1), floori(np.z)) == 2: n.pos = np
		else: n.kvel = Vector3.ZERO
		n.kvel *= maxf(0.0, 1.0 - 8.0 * dt)
	match n.state:
		Npc.S.STAGGER:
			if n.t <= 0.0: n.state = Npc.S.RUN
		Npc.S.WINDUP, Npc.S.BREAK:
			_face(n, dt)
			if n.t <= 0.0: _resolve_attack(n)
		Npc.S.ATTACK:
			if n.t <= 0.0: n.state = Npc.S.RUN
		_:
			_locomote(n, dt)
	n.position = n.pos

func _face(n: Npc, dt: float) -> void:
	var look := Vector3.ZERO
	if n.state == Npc.S.BREAK and n.prop_target != null and is_instance_valid(n.prop_target) and n.prop_target.is_inside_tree(): look = n.prop_target.global_position - n.pos
	elif n.state == Npc.S.BREAK and n.block_cell.x >= 0: look = Vector3(n.block_cell) + Vector3(0.5, 0.5, 0.5) - n.pos
	elif n.target != 0 and Game.players.has(n.target): look = Game.players[n.target].position - n.pos
	if Vector2(look.x, look.z).length() > 0.05: n.yaw = lerp_angle(n.yaw, atan2(-look.x, -look.z), minf(dt * 14.0, 1.0))

func _locomote(n: Npc, dt: float) -> void:
	if n.scan_t <= 0.0:
		n.scan_t = 0.3 + randf() * 0.1
		_scan(n)
	var has_target: bool = n.target != 0 and Game.players.has(n.target) and Game.players[n.target].alive
	var tpos: Vector3 = Game.players[n.target].position if has_target else Vector3.ZERO
	if has_target and n.cool <= 0.0 and not n.idle:
		var dxz := Vector2(tpos.x - n.pos.x, tpos.z - n.pos.z).length()
		if dxz < n.reach and absf(tpos.y - n.pos.y) < 1.6:
			_begin_attack(n, Npc.S.WINDUP)
			return
	if n.idle:
		_wander(n, dt)
		return
	var flow: NpcFlow = _fields[n.fkey].flow
	var direct := false
	if has_target and not n.to_point:
		var d := n.pos.distance_to(tpos)
		direct = d < 2.5 or (d < 10.0 and n.meta.get("sees", false) and absf(tpos.y - n.pos.y) < 1.2)
	elif n.to_point and n.pos.distance_to(n.point) < 1.2:
		n.state = Npc.S.IDLE
		return
	var wish := Vector3.ZERO
	if direct:
		wish = tpos
		n.next = -1
	else:
		wish = _path_goal(n, flow)
		if wish == Vector3.INF:
			if has_target and not n.to_point and n.pos.distance_to(tpos) < 25.0 and n.meta.get("sees", false): wish = tpos; direct = true
			else:
				n.state = Npc.S.IDLE
				return
	if n.state == Npc.S.BREAK: return
	_move_toward(n, wish, dt, direct)

## The position of the next cell on the way to the field's target, or INF when there is none. Starts a block attack when the
## next cell is walled with breakable blocks.
func _path_goal(n: Npc, flow: NpcFlow) -> Vector3:
	if n.next >= 0:
		var nc := _grid.cell(n.next)
		var goal := Vector3(nc.x + 0.5 + n.off.x, nc.y, nc.z + 0.5 + n.off.y)
		var hd := Vector2(goal.x - n.pos.x, goal.z - n.pos.z).length()
		if hd < 0.4 and absf(goal.y - n.pos.y + n.lift) < 0.6:
			n.cell = nc; n.next = -1
		else:
			if _grid.kind_at(n.next) == 3 and n.breaks and hd < 1.4 and _start_block_attack(n, nc): return n.pos
			return goal
	if n.cell.x < 0 or Vector2(n.cell.x + 0.5 - n.pos.x, n.cell.z + 0.5 - n.pos.z).length() > 1.6 or absf(n.cell.y - n.pos.y) > 1.6:
		n.cell = _grid.standing_at(n.pos)
		if n.cell.x < 0: return Vector3.INF
	var m := flow.step(n.cell.x, n.cell.y, n.cell.z)
	if m < 0:
		if n.to_point and flow.cost(_grid.nid(n.cell)) == 0: return n.point
		return Vector3.INF
	n.next = m
	var mc := _grid.cell(m)
	return Vector3(mc.x + 0.5 + n.off.x, mc.y, mc.z + 0.5 + n.off.y)

func _start_block_attack(n: Npc, c: Vector3i) -> bool:
	for y in [c.y, c.y + 1]:
		var cc := Vector3i(c.x, y, c.z)
		if world.voxels.get_block(cc) != 0:
			n.block_cell = cc
			_begin_attack(n, Npc.S.BREAK)
			return true
	return false

func _begin_attack(n: Npc, st: int) -> void:
	n.state = st
	n.t = float(n.data.windup)
	Net.broadcast(EVT, [n.nid, 1, n.t], Proto.CH_SNAP)
	n.stuck = 0

func _resolve_attack(n: Npc) -> void:
	var was_break := n.state == Npc.S.BREAK
	n.state = Npc.S.ATTACK
	n.t = 0.25
	n.cool = float(n.data.cooldown)
	if was_break:
		var bd: float = n.data.block_dmg
		if n.prop_target != null and is_instance_valid(n.prop_target):
			var pr := n.prop_target
			var away := (pr.global_position - n.pos).normalized()
			world.props.damage(pr, bd * 1.5, 0)
			if is_instance_valid(pr) and not pr.broken and pr.is_inside_tree():
				pr.sleeping = false
				pr.apply_central_impulse(away * minf(pr.mass, 400.0) * (6.0 if n.kind == "brute" else 1.0))
		elif n.block_cell.x >= 0:
			_hit_block(n.block_cell, bd)
		n.prop_target = null
		n.block_cell = Vector3i(-1, -1, -1)
		n.state = Npc.S.RUN
		return
	var p: PlayerInfo = Game.players.get(n.target)
	if p == null or not p.alive: return
	var d := Vector2(p.position.x - n.pos.x, p.position.z - n.pos.z).length()
	if d < n.reach * 1.35 and absf(p.position.y - n.pos.y) < 1.8:
		var dir := (p.position - n.pos).normalized()
		world.combat.damage(p, n.damage, null, "zombie", dir)
		world.players.impulse(p, dir * 3.0)
		hit_player.emit(n, p, n.damage)

func _hit_block(c: Vector3i, dmg: float) -> void:
	var id := world.voxels.get_block(c)
	if id == 0: return
	var hp: float = _bhp.get(c, float(_grid.block_hp(id)))
	if hp <= 0.0: return
	hp -= dmg
	Net.broadcast(PMsg.FX, ["spark", Vector3(c) + Vector3(0.5, 0.5, 0.5), Vector3.UP], Proto.CH_SNAP)
	if hp <= 0.0:
		_bhp.erase(c)
		world.voxels.set_block(c, 0, 0)
	else: _bhp[c] = hp

func _scan(n: Npc) -> void:
	var e := _nearest_player(n)
	if e.is_empty():
		n.target = 0; n.meta["sees"] = false
		return
	var p: PlayerInfo = e[0]
	n.target = p.id
	var d: float = n.pos.distance_to(e[1])
	var sees := false
	if d < 40.0: sees = _los(n.pos + Vector3.UP * 1.4, p.position + Vector3.UP * 1.4)
	n.meta["sees"] = sees
	if n.meta.has("lure"):
		if (sees and d < SIGHT) or Time.get_ticks_msec() / 1000.0 > float(n.meta.lure) or (n.to_point and n.pos.distance_to(n.point) < 2.5):
			var seen: bool = sees and d < SIGHT
			_end_lure(n)
			if seen: n.idle = false
	if n.idle and d < SIGHT and sees: n.idle = false
	n.near_props = _props_near(n.pos) if not _prop_grid.is_empty() else []

func _wander(n: Npc, dt: float) -> void:
	n.wander_t -= dt
	if n.next < 0:
		n.state = Npc.S.IDLE
		if n.wander_t > 0.0: return
		n.cell = _grid.standing_at(n.pos)
		if n.cell.x < 0: return
		var k := _grid.succ(n.cell.x, n.cell.y, n.cell.z, false, 1)
		n.wander_t = 1.0 + randf() * 3.0
		if k == 0: return
		n.next = _grid.nb_id[randi() % k]
		return
	var nc := _grid.cell(n.next)
	var goal := Vector3(nc.x + 0.5, nc.y, nc.z + 0.5)
	if Vector2(goal.x - n.pos.x, goal.z - n.pos.z).length() < 0.35:
		n.cell = nc; n.next = -1
		return
	_move_toward(n, goal, dt, false, 0.35)

func _move_toward(n: Npc, goal: Vector3, dt: float, direct: bool, speed_mul := 1.0) -> void:
	var to := Vector2(goal.x - n.pos.x, goal.z - n.pos.z)
	var dist := to.length()
	var spd := n.speed * speed_mul
	if n.data.get("climb", 1) > 1 and absf(goal.y - n.pos.y) > 1.1: spd = 3.0
	var dir := to / maxf(dist, 0.001)
	if n.side_t > 0.0: dir = (dir + Vector2(-dir.y, dir.x) * n.side * 0.9).normalized()
	var sep := _separation(n, n.slot)
	var step := (dir * spd + sep * 4.0) * dt
	var climbing := goal.y + n.lift - n.pos.y > 1.05 and not direct
	if climbing and dist < 0.9: step = Vector2.ZERO    # climbers rise before they move onto the wall
	var before := n.pos
	n.pos.x += step.x; n.pos.z += step.y
	if dist > 0.01: n.yaw = lerp_angle(n.yaw, atan2(-dir.x, -dir.y), minf(dt * 10.0, 1.0))
	var gy := goal.y
	if direct:
		var c2 := _grid.standing_at(n.pos)
		if c2.x >= 0:
			gy = float(c2.y); n.cell = c2
		else: n.pos = before
	var want := gy + n.lift
	if absf(want - n.pos.y) > 0.005 and (dist < (1.4 if climbing else 1.0) or direct):
		n.pos.y = move_toward(n.pos.y, want, (14.0 if want < n.pos.y else (3.0 if n.data.get("climb", 1) > 1 else 6.0)) * dt)
	n.state = Npc.S.RUN if (n.speed * speed_mul >= 3.4) else Npc.S.WALK
	_collide_props(n, dt)
	n.stuck_t += dt
	if n.stuck_t >= 1.0:
		var moved := n.pos.distance_to(n.last_pos)
		n.last_pos = n.pos; n.stuck_t = 0.0
		if moved < 0.2 * n.speed * speed_mul: _unstick(n)
		else: n.stuck = maxi(n.stuck - 1, 0)

func _unstick(n: Npc) -> void:
	n.stuck += 1
	n.side = 1.0 if randf() < 0.5 else -1.0
	n.side_t = 0.8
	n.next = -1
	if n.stuck >= 2: n.cell = Vector3i(-1, -1, -1)
	if n.stuck >= 3 and n.breaks:
		var fwd := Vector3(-sin(n.yaw), 0.0, -cos(n.yaw))
		for e in n.near_props:
			if e.solid and is_instance_valid(e.p) and (e.c as Vector3).distance_to(n.pos + fwd) < maxf(e.h.x, e.h.z) + 1.2:
				n.prop_target = e.p; _begin_attack(n, Npc.S.BREAK)
				return
		var c := Vector3i((n.pos + fwd * 0.8).floor())
		for y in [c.y, c.y + 1]:
			if world.voxels.get_block(Vector3i(c.x, y, c.z)) != 0:
				n.block_cell = Vector3i(c.x, y, c.z); _begin_attack(n, Npc.S.BREAK)
				return
	if n.stuck >= 6:
		n.state = Npc.S.STAGGER; n.t = 1.5; n.stuck = 0

func _collide_props(n: Npc, dt: float) -> void:
	if n.near_props.is_empty(): return
	var low := 0.0
	var blocked: Prop = null
	for e in n.near_props:
		if not is_instance_valid(e.p) or not (e.p as Node).is_inside_tree(): continue
		var p: Prop = e.p
		var c: Vector3 = e.c
		var h: Vector3 = e.h
		var top := c.y + h.y
		if top < n.pos.y + 0.3 or c.y - h.y > n.pos.y + n.height: continue
		var dx := n.pos.x - c.x
		var dz := n.pos.z - c.z
		var ox := h.x + n.radius - absf(dx)
		var oz := h.z + n.radius - absf(dz)
		if ox <= 0.0 or oz <= 0.0: continue
		if top - n.pos.y <= 1.05:
			low = maxf(low, top - n.pos.y)
			continue
		if not e.solid or n.kind == "brute":
			p.sleeping = false
			var away := Vector3(dx, 0.0, dz).normalized()
			p.apply_central_impulse(away * minf(p.mass, 300.0) * (7.0 if n.kind == "brute" else 1.6) * dt * 30.0)
			if n.kind == "brute": world.props.damage(p, 20.0 * dt, 0)
			if not e.solid: continue
		if ox < oz: n.pos.x += ox * (signf(dx) if dx != 0.0 else 1.0)
		else: n.pos.z += oz * (signf(dz) if dz != 0.0 else 1.0)
		blocked = p
	n.lift = move_toward(n.lift, low, 6.0 * dt)
	if blocked != null and n.breaks and n.prop_target == null and n.state != Npc.S.BREAK:
		n.meta["blocked_t"] = n.meta.get("blocked_t", 0.0) + dt
		if n.meta.blocked_t > 0.5:
			n.meta["blocked_t"] = 0.0
			n.prop_target = blocked
			_begin_attack(n, Npc.S.BREAK)
	elif blocked == null: n.meta["blocked_t"] = 0.0

# ============================================================================ replication (server side)
func _snapshot() -> void:
	if streamed: _snapshot_streamed(); return
	if _list.is_empty(): return
	var buf := _snap_buf
	buf.clear()
	var count := 0
	for n in _list:
		var q := PackedInt32Array([clampi(roundi((n.pos.x + 64.0) / 256.0 * 65535.0), 0, 65535), clampi(roundi((n.pos.y + 64.0) / 256.0 * 65535.0), 0, 65535),
			clampi(roundi((n.pos.z + 64.0) / 256.0 * 65535.0), 0, 65535), roundi(wrapf(n.yaw, 0.0, TAU) / TAU * 255.0) & 255, n.state])
		if q == n.sent: continue
		n.sent = q
		buf.put_u16(n.nid & 0xffff); buf.put_u16(q[0]); buf.put_u16(q[1]); buf.put_u16(q[2]); buf.put_u8(q[3]); buf.put_u8(q[4])
		count += 1
		if not Net.is_dedicated() and _views.has(n.nid): (_views[n.nid] as NpcView).push(n.pos, n.yaw, n.state)
		if count >= 100:
			Net.broadcast(SNAP, [buf.data_array], Proto.CH_SNAP)
			snap_bytes += buf.data_array.size(); snap_count += 1
			buf.clear(); count = 0
	if count > 0:
		Net.broadcast(SNAP, [buf.data_array], Proto.CH_SNAP)
		snap_bytes += buf.data_array.size(); snap_count += 1

## Streamed worlds: every remote viewer gets the walkers within Proto.INTEREST, positions relative to the viewer (Proto.begin_view),
## an ADD the first time one comes near and EVT_REMOVE when it leaves; the listen host's own views are pushed directly.
func _snapshot_streamed() -> void:
	for n in _list:
		var q := PackedInt32Array([roundi(n.pos.x * 50.0), roundi(n.pos.y * 50.0), roundi(n.pos.z * 50.0), roundi(wrapf(n.yaw, 0.0, TAU) / TAU * 255.0) & 255, n.state])
		if q == n.sent: continue
		n.sent = q
		if not Net.is_dedicated() and _views.has(n.nid): (_views[n.nid] as NpcView).push(n.pos, n.yaw, n.state)
	var live := Net.peers()
	for peer: int in _known.keys(): if not (peer in live): _known.erase(peer); _sent_q.erase(peer)
	for peer: int in live:
		var pl: PlayerInfo = Game.players.get(peer)
		if pl == null or not pl.ready: continue
		var known: Dictionary = _known.get_or_add(peer, {})
		var sent: Dictionary = _sent_q.get_or_add(peer, {})
		var origin := pl.position
		var adds := []
		var buf := StreamPeerBuffer.new()
		var count := 0
		Proto.begin_view(origin); Proto.write_origin(buf)
		var near_ids := {}
		for n in _list:
			var d := n.pos - origin
			if absf(d.x) > Proto.INTEREST + 24.0 or absf(d.z) > Proto.INTEREST + 24.0 or absf(d.y) > Proto.INTEREST + 24.0: continue
			near_ids[n.nid] = true
			if not Proto.near(origin, n.pos): continue
			if not known.has(n.nid):
				known[n.nid] = true
				adds.append([n.nid, NpcKinds.index(n.kind), n.pos, n.yaw, 1] if Time.get_ticks_msec() - n.born_ms < 1500 else [n.nid, NpcKinds.index(n.kind), n.pos, n.yaw])   # a fresh one rises from the ground (fifth entry)
			var q := PackedInt32Array()
			for i in 3: q.append(clampi(roundi((n.pos[i] - Proto.pos_min[i]) / Proto.pos_range * 65535.0), 0, 65535))
			q.append(roundi(wrapf(n.yaw, 0.0, TAU) / TAU * 255.0) & 255); q.append(n.state)
			if q == sent.get(n.nid): continue
			sent[n.nid] = q
			buf.put_u16(n.nid & 0xffff); buf.put_u16(q[0]); buf.put_u16(q[1]); buf.put_u16(q[2]); buf.put_u8(q[3]); buf.put_u8(q[4])
			count += 1
			if count >= 100:
				Net.send(peer, SNAP, [buf.data_array], Proto.CH_SNAP)
				snap_bytes += buf.data_array.size(); snap_count += 1
				buf = StreamPeerBuffer.new(); Proto.write_origin(buf); count = 0
		if count > 0:
			Net.send(peer, SNAP, [buf.data_array], Proto.CH_SNAP)
			snap_bytes += buf.data_array.size(); snap_count += 1
		Proto.end_view()
		for i in range(0, adds.size(), 40): Net.send(peer, ADD, [adds.slice(i, i + 40)])
		for id: int in known.keys():
			if near_ids.has(id): continue
			known.erase(id); sent.erase(id)
			Net.send(peer, EVT, [id, EVT_REMOVE, 0.0])

# ============================================================================ client
func _make_view(id: int, kind: String, pos: Vector3, yaw: float, rise := false) -> void:
	if _views.has(id): return
	var v := NpcView.new()
	add_child(v)
	v.setup(id, kind, pos, yaw, rise)
	_views[id] = v

func _view_die(id: int, dir: Vector3) -> void:
	var v: NpcView = _views.get(id)
	if v == null: return
	v.die(dir)
	NSfx.play("zdeath", v.position + Vector3.UP, 0.0, randf_range(0.9, 1.1))

func _cl_add(d: Array) -> void:
	if Net.is_server() or Net.is_dedicated(): return
	for e: Array in d[0].slice(0, 40):    # the server sends at most 40 per message
		if _views.size() >= MAX_NPCS or e.size() < 4: break
		_make_view(e[0], NpcKinds.IDS[clampi(e[1], 0, NpcKinds.IDS.size() - 1)], e[2], e[3], e.size() > 4 and int(e[4]) == 1)

func _cl_snap(d: Array) -> void:
	if Net.is_server() or Net.is_dedicated(): return
	var b := StreamPeerBuffer.new()
	b.data_array = d[0]
	Proto.read_origin(b)
	while b.get_available_bytes() >= 10:
		var id := b.get_u16()
		var pos := Vector3(b.get_u16(), b.get_u16(), b.get_u16()) / 65535.0 * Proto.pos_range + Proto.pos_min
		var yaw := b.get_u8() / 255.0 * TAU
		var st := b.get_u8()
		var v: NpcView = _views.get(id)
		if v != null: v.push(pos, yaw, st)

func _cl_dead(d: Array) -> void:
	if Net.is_server() or Net.is_dedicated(): return
	_view_die(d[0], d[2])

func _cl_evt(d: Array) -> void:
	if Net.is_dedicated(): return
	if d[1] == 4:
		if Net.is_server(): return
		for v: NpcView in _views.values(): v.queue_free()
		_views.clear()
		return
	var v: NpcView = _views.get(d[0])
	if v == null: return
	if d[1] == EVT_REMOVE:
		v.queue_free(); _views.erase(d[0])
		return
	if d[1] == 1: NSfx.play("zwindup", v.position + Vector3.UP, -4.0, randf_range(0.85, 1.15))
	elif d[1] == 3: NSfx.play("zattack", v.position + Vector3.UP, -8.0, randf_range(1.1, 1.3))

func _process(dt: float) -> void:
	if _views.is_empty() or Net.is_dedicated(): return
	_frame += 1
	var cam := get_viewport().get_camera_3d()
	var cp := cam.global_position if cam != null else Vector3.ZERO
	var gone := []
	for id: int in _views:
		var v: NpcView = _views[id]
		var d2 := v.position.distance_squared_to(cp)
		var lod := 0 if d2 < 144.0 else (2 if d2 < 900.0 else (4 if d2 < 3600.0 else 8))
		if v.step(dt, _frame, lod, d2): gone.append(id)
	for id in gone:
		_views[id].queue_free(); _views.erase(id)
	if _frame % 240 == 0 and _views.size() > 0:
		var v := _views.values()[randi() % _views.size()] as NpcView
		if not v.dead: NSfx.play("zgroan_a" if randf() < 0.5 else "zgroan_b", v.position + Vector3.UP * 1.5, -6.0, randf_range(0.8, 1.1))
