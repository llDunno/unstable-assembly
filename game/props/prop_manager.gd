class_name PropManager
extends Node3D
## OWNER B. All props. Server simulates; remote clients mirror every prop as a frozen kinematic body fed by
## 20 Hz unreliable snapshots (awake props only) plus a reliable exact pose when a prop falls asleep.
## The listen host uses the real bodies.
signal prop_added(p: Prop)
signal prop_removed(p: Prop)
## Server: a tool froze, unfroze or painted a prop (the quick world counts it as a change; connect/services.gd).
signal prop_state_changed(p: Prop)
## Server: a prop lost `dv` m/s (above Prop.IMPACT_MIN) in one physics step. `other` is what it touched: a Prop, a
## block chunk body, a player proxy (meta "kind" and "ref" say which) or null. Emitted for every prop, breakable or not.
signal prop_impact(p: Prop, dv: float, other: Node)
## Server: a prop became another definition through swap().
signal prop_swapped(p: Prop, old_def_id: String)
const KILL_Y := -20.0
const UNDO_MAX := 64
const BATCH := 50
const MAX_ADD_ENTRIES := 256   ## a client ignores more entries than this in one message
const CLOCK_SPAN := 3.0        ## client: the offset between the server's snapshot clock and ours is the smallest of the last this many seconds

var props := {}  ## pid -> Prop
var live := {}   ## client: pid -> mirror that has snapshots to play; posed here in every drawn frame (Prop.render_rate_mirrors)
var world: World
var stats := {"snap_tx_bytes": 0, "snap_tx_packets": 0, "snap_rx_bytes": 0, "snap_rx_packets": 0, "pose_msgs": 0}
var _next_pid := 1
var _owned := {}      ## peer -> prop count
var _undo := {}       ## peer -> Array of entries
var _buckets := {}
var _left := {}       ## peer -> deadline (msec) for removing their props
var _awake := {}      ## pid -> true, server: bodies that are simulating
var _pose_pending: Array[int] = []
var _acc := {}        ## peer -> {pid: priority}
var _tick := 0
var _clock_n := -1     ## client: unwrapped snapshot tick count
var _clock_tick := 0
var _clock_win: Array = []   ## client: recent [arrival, arrival - tick time] pairs, at most CLOCK_SPAN seconds old
var _clock_off := 0.0
var _snap_t := 0.0
var _slow_t := 0.0

func setup(w: World) -> void:
	world = w
	process_priority = -100   # before every other _process: whatever reads a mirror's transform in a frame (riders, seats, ropes, beams) sees this frame's pose
	Net.on_server(PropNet.SPAWN_REQ, _sv_spawn, [Proto.S, Proto.V3, Proto.F, Proto.B], 8.0)
	Net.on_server(PropNet.UNDO_REQ, _sv_undo, [], 8.0)
	Net.on_server(PropNet.CLEANUP_REQ, _sv_cleanup, [], 3.0)
	Net.on_client(PropNet.ADD, _cl_add)
	Net.on_client(PropNet.DEL, _cl_del)
	Net.on_client(PropNet.STATE, _cl_state)
	Net.on_client(PropNet.POSE, _cl_pose)
	Net.on_client(PropNet.SNAP, _cl_snap)
	Net.on_client(PropNet.FX, _cl_fx)
	Net.on_client(DepthMsg.PROP_SWAP, _cl_swap)

func get_prop(pid: int) -> Prop: return props.get(pid)
func count_for(peer: int) -> int: return _owned.get(peer, 0)
func awake_count() -> int: return _awake.size()   ## server: bodies that are simulating (the F3 load display)
func awake_ids() -> Array: return _awake.keys()   ## server: pids of the bodies that are simulating

## True if the player may modify this prop with a tool.
func may_modify(p: PlayerInfo, prop: Prop) -> bool:
	return prop.owner_peer == p.id or prop.owner_peer == 0 or p.admin or world.mode.shared_props()

## Server: hands `prop` to `peer` (0 = nobody), keeps the per-player counts right and tells everybody.
func give_to(prop: Prop, peer: int) -> void:
	if prop.owner_peer == peer: return
	_owned[prop.owner_peer] = maxi(0, _owned.get(prop.owner_peer, 0) - 1)
	prop.owner_peer = peer
	_owned[peer] = _owned.get(peer, 0) + 1
	_send_state(prop)

# --- server: spawn / remove ----------------------------------------------------
func _alloc_pid() -> int:
	for i in 65535:
		var pid := _next_pid
		_next_pid = _next_pid % 65535 + 1
		if not props.has(pid): return pid
	return 0

## server; null if refused by the global limit
func spawn(def_id: String, xf: Transform3D, owner := 0, frozen := false) -> Prop:
	if not Net.is_server() or not Registry.has_prop(def_id): return null
	if props.size() >= int(Config.sv("max_props_total", 400)): return null
	var pid := _alloc_pid()
	if pid == 0: return null
	var p := Prop.new()
	p.setup(pid, def_id, false)
	p.owner_peer = owner
	p.transform = xf
	add_child(p)
	props[pid] = p
	_owned[owner] = _owned.get(owner, 0) + 1
	if frozen: p.set_frozen_state(true)
	else: _awake[pid] = true
	_broadcast_add([p], true)
	prop_added.emit(p)
	return p

## Server: the prop `pid` becomes the definition `def_id` (Candle to Candle Lit, Table to Table Broken) and every client
## follows. Keeps pid, pose, velocity, owner, tint, frozen state, held state, welds and ropes, undo history and prop
## count; the body is reshaped in place (Prop.reshape) and wakes up. Hit points start full. Returns the prop, or null
## when the prop or definition is unknown, both are the same, or either is a vehicle or logic gadget (their sims and
## chips are keyed to the definition).
func swap(pid: int, def_id: String) -> Prop:
	var p: Prop = props.get(pid)
	if not Net.is_server() or p == null or p.def_id == def_id or not Registry.has_prop(def_id): return null
	if _bound_to_def(p.def) or _bound_to_def(Registry.prop(def_id)): return null
	var old := p.def_id
	p.reshape(def_id)
	if not p.freeze: _awake[pid] = true
	Net.broadcast(DepthMsg.PROP_SWAP, [pid, Registry.prop_ids.find(def_id), world.session])
	prop_swapped.emit(p, old)
	return p

func _bound_to_def(d: Dictionary) -> bool: return d.get("vehicle", false) or d.get("gadget", "") != ""

func _cl_swap(d: Array) -> void:
	if Net.is_server() or d.size() < 3 or d[2] != world.session: return
	var p: Prop = props.get(d[0])
	if p == null or d[1] < 0 or d[1] >= Registry.prop_ids.size(): return
	var old := p.def_id
	p.reshape(Registry.prop_ids[d[1]])
	prop_swapped.emit(p, old)

## server
func remove(pid: int, broke := false) -> void:
	var p: Prop = props.get(pid)
	if p == null: return
	var pos := p.global_position
	var col := p.tint_color() if p.tint > 0 else Color(0, 0, 0, 0)
	var mat := p.mat
	var size_len := p.size.length()
	world.tools.release_prop(pid)
	world.constraints.remove_for_prop(pid)
	props.erase(pid); _awake.erase(pid)
	_owned[p.owner_peer] = maxi(0, _owned.get(p.owner_peer, 0) - 1)
	prop_removed.emit(p)
	remove_child(p)
	p.queue_free()
	Net.broadcast(PropNet.DEL, [pid, broke, world.session])
	if broke: world.matter.broke(pos, mat, size_len, col)

## server
func clear_owned_by(peer: int) -> void:
	for pid in props.keys():
		if props[pid].owner_peer == peer: remove(pid)
	world.constraints.remove_owned_by(peer)
	_undo.erase(peer)

## server
func set_user_frozen(p: Prop, on: bool) -> void:
	if p == null or p.user_frozen == on: return
	if on:
		p.linear_velocity = Vector3.ZERO; p.angular_velocity = Vector3.ZERO
		p.set_frozen_state(true)
		_awake.erase(p.pid)
		if not _pose_pending.has(p.pid): _pose_pending.append(p.pid)
	else:
		p.set_frozen_state(false)
		_awake[p.pid] = true
	_send_state(p)
	prop_state_changed.emit(p)

## server
func set_tint(p: Prop, i: int) -> void:
	if p == null: return
	p.set_tint(i)
	_send_state(p)
	prop_state_changed.emit(p)

## server; breaks props, triggers explosives via World.combat.explode
func damage(p: Prop, amount: float, by := 0, kind := "") -> void:
	if p == null or p.broken or not p.breakable or amount <= 0.0 or not Net.is_server(): return
	if by != 0: p.last_toucher = by
	var matter: PropMatter = world.matter if world != null else null   # tests build bare managers
	if matter != null: matter.on_damage(p, amount, by, kind)
	p.health -= amount
	if p.health > 0.0: return
	if matter != null and matter.event(p, "break", by): return   # wreckage: the Broken sibling takes its place
	p.broken = true
	var pos := p.global_position
	var boom := p.explosive
	remove(p.pid, true)
	if boom: world.combat.explode(pos, 4.5, 70.0, by)

## server: cosmetic effect + sound for everyone, or for one peer
func fx(name_: String, pos: Vector3, color := Color.WHITE, peer := 0) -> void:
	if peer == 0: Net.broadcast(PropNet.FX, [name_, pos, color])
	else: Net.send(peer, PropNet.FX, [name_, pos, color])

func _entry(p: Prop) -> Array:
	return [p.pid, Registry.net_index(p.def_id), p.global_transform, p.owner_peer, p.user_frozen, p.tint, p.held_by, p.grab_local, p.held_kind]

func _broadcast_add(list: Array, fresh: bool) -> void:
	for i in range(0, list.size(), BATCH):
		var entries := []
		for p: Prop in list.slice(i, i + BATCH): entries.append(_entry(p))
		Net.broadcast(PropNet.ADD, [fresh, entries, world.session])

func _send_state(p: Prop) -> void:
	Net.broadcast(PropNet.STATE, [p.pid, p.user_frozen, p.tint, p.owner_peer])

## server
func sync_to(peer: int) -> void:
	var list: Array = props.values()
	for i in range(0, list.size(), BATCH):
		var entries := []
		for p: Prop in list.slice(i, i + BATCH): entries.append(_entry(p))
		Net.send(peer, PropNet.ADD, [false, entries, world.session])

## server
func player_left(peer: int) -> void:
	_undo.erase(peer); _buckets.erase(peer); _acc.erase(peer)
	if count_for(peer) > 0 or world.constraints.count_owned(peer) > 0:
		_left[peer] = Time.get_ticks_msec() + int(float(Config.sv("disconnect_cleanup", 120.0)) * 1000.0)

# --- server: requests ------------------------------------------------------------
func _sv_spawn(peer: int, d: Array) -> void:
	var p := PropNet.player_info(peer)
	if p == null or not p.alive: return
	if not PropNet.take(_buckets, peer, 4.0, 3.0): world.ping.refuse(peer, Refusals.spawn(world, p, "rate")); return
	var def_id: String = d[0]; var pos: Vector3 = d[1]; var yaw: float = d[2]
	if not Registry.has_prop(def_id): return
	if not world.voxels.near_world(pos): return
	var size := Registry.prop_size(def_id)
	var reach := PropNet.REACH + size.length() * 0.5 + 1.0
	if world.players.eye(p).distance_to(pos) > reach: world.ping.refuse(peer, Refusals.spawn(world, p, "range")); return
	if count_for(peer) >= world.mode.max_props() or props.size() >= int(Config.sv("max_props_total", 400)):
		world.ping.refuse(peer, Refusals.spawn(world, p, "limit" if count_for(peer) >= world.mode.max_props() else "total")); return
	if not world.mode.can_spawn_prop(p, def_id, pos): world.ping.refuse(peer, Refusals.spawn(world, p, "mode")); return
	var b := Basis(Vector3.UP, yaw)
	var e := size * 0.5
	var half := Vector3(absf(b.x.x) * e.x + absf(b.y.x) * e.y + absf(b.z.x) * e.z, absf(b.x.y) * e.x + absf(b.y.y) * e.y + absf(b.z.y) * e.z,
		absf(b.x.z) * e.x + absf(b.y.z) * e.y + absf(b.z.z) * e.z)
	if world.players.overlaps_player(AABB(pos - half, half * 2.0)): world.ping.refuse(peer, Refusals.spawn(world, p, "player")); return
	var prop := spawn(def_id, Transform3D(b, pos), peer, d[3])
	if prop == null: return
	push_undo(peer, {"k": "spawn", "ids": [prop.pid]})
	fx("spawn", pos)

func push_undo(peer: int, entry: Dictionary) -> void:
	if peer <= 0: return
	var st: Array = _undo.get_or_add(peer, [])
	entry["t"] = Time.get_ticks_msec()   # block undo (world.ping.edits) interleaves with these by time
	st.append(entry)
	if st.size() > UNDO_MAX: st.pop_front()

func _sv_undo(peer: int, _d: Array) -> void:
	var st: Array = _undo.get(peer, [])
	if world.ping.edits.undo(peer, int((st.back() as Dictionary).get("t", -1)) if not st.is_empty() else -1): return
	while not st.is_empty():
		var e: Dictionary = st.pop_back()
		if _undo_apply(e):
			fx("undo", PropNet.player_info(peer).position, Color.WHITE, peer); return
	if not world.ping.edits.undo(peer): world.ping.refuse(peer, "Nothing to undo")

func _undo_apply(e: Dictionary) -> bool:
	var done := false
	match e.k:
		"spawn":
			for pid: int in e.ids:
				if props.has(pid): remove(pid); done = true
		"cons":
			for cid: int in e.ids:
				if world.constraints.has(cid): world.constraints.remove(cid); done = true
		"tint":
			var p: Prop = props.get(e.pid)
			if p and p.tint != e.old: set_tint(p, e.old); done = true
		"bp":
			done = world.share.undo_paste(e)
		"freeze":
			for i in e.ids.size():
				var p: Prop = props.get(e.ids[i])
				if p and not e.old[i] and world.tools.cancel_ease(p.pid): done = true
				elif p and p.user_frozen != e.old[i]: set_user_frozen(p, e.old[i]); done = true
	return done

func _sv_cleanup(peer: int, _d: Array) -> void:
	clear_owned_by(peer)

# --- client: mirrors in every drawn frame (item 83) -------------------------------
func _process(_dt: float) -> void:
	if live.is_empty() or not Prop.render_rate_mirrors: return
	var t0 := Time.get_ticks_usec()
	var now := t0 * 0.000001
	var cam := get_viewport().get_camera_3d()
	var cp := cam.global_position if cam != null else Vector3.ZERO
	var far2 := Prop.mirror_far * Prop.mirror_far
	var done: Array[Prop] = []
	var n := 0
	for p: Prop in live.values():
		if not is_instance_valid(p): continue
		if now - p._posed_t < Prop.MIRROR_GAP: continue
		if cam != null and cp.distance_squared_to(p.global_position) > far2: continue   # far away: the physics tick is enough
		if not p.mirror_pose(now): done.append(p)
		n += 1
		if (n & 15) == 0 and Time.get_ticks_usec() - t0 > Prop.mirror_budget_us: break   # over budget: the rest waits for the physics tick
	for p in done: p.stop_mirror()
	Prop.mirror_loop_us += Time.get_ticks_usec() - t0

# --- server: simulation ---------------------------------------------------------
func _physics_process(dt: float) -> void:
	if not Net.is_server(): return
	_snap_t += dt; _slow_t += dt
	if _snap_t >= 1.0 / PropNet.SNAP_HZ - 0.0005:
		_snap_t = 0.0
		_snapshot_tick()
	if _slow_t >= 1.0:
		_slow_t = 0.0
		var now := Time.get_ticks_msec()
		for peer in _left.keys():
			if Game.players.has(peer): _left.erase(peer)
			elif now >= _left[peer]: _left.erase(peer); clear_owned_by(peer)

func _snapshot_tick() -> void:
	_tick = (_tick + 1) & 0xffff
	var fell: Array[int] = []
	for p: Prop in props.values():
		var live := not p.freeze and not p.sleeping
		if live:
			_awake[p.pid] = true
			if p.global_position.y < KILL_Y: fell.append(p.pid)
		elif _awake.has(p.pid):
			_awake.erase(p.pid); _pose_pending.append(p.pid)
		elif p.global_position.y < KILL_Y: fell.append(p.pid)
	for pid in fell: remove(pid)
	_flush_poses()
	var peers := Net.peers()
	for peer in _acc.keys(): if peer not in peers: _acc.erase(peer)
	if peers.is_empty() or _awake.is_empty(): return
	var all_ids: Array = _awake.keys()
	var quant := {}
	if not Proto.large:
		for pid: int in all_ids:
			var p: Prop = props[pid]
			var b := StreamPeerBuffer.new()
			Proto.put_pos(b, p.global_position); Proto.put_quat(b, p.global_transform.basis.get_rotation_quaternion())
			quant[pid] = b.data_array
	var group_holder := {}   ## pid -> holder, for the props welded to a held one (they get the held prop's weight)
	if all_ids.size() > PropNet.MAX_SNAP_PROPS:
		for pid: int in all_ids:
			var hp: Prop = props[pid]
			if hp.held_by != 0:
				for g: int in world.constraints.connected_props(pid): group_holder[g] = hp.held_by
	for peer: int in peers:
		var acc: Dictionary = _acc.get_or_add(peer, {})
		var pl := PropNet.player_info(peer)
		var origin := pl.position if pl else Vector3.ZERO
		var ids: Array = all_ids
		if Proto.large:   # interest management: only props the viewer can be shown, positions relative to the viewer
			ids = all_ids.filter(func(pid: int) -> bool: return Proto.near(origin, (props[pid] as Prop).global_position))
			if ids.is_empty(): continue
		var chosen: Array = ids
		if ids.size() > PropNet.MAX_SNAP_PROPS:
			for pid: int in ids:
				var p: Prop = props[pid]
				var w := 1.0 + 6.0 * clampf(1.0 - p.global_position.distance_to(origin) / 50.0, 0.0, 1.0)
				var holder: int = p.held_by if p.held_by != 0 else int(group_holder.get(pid, 0))
				if holder == peer: w += 100.0
				elif holder != 0: w += 40.0
				acc[pid] = acc.get(pid, 0.0) + w
			chosen = ids.duplicate()
			chosen.sort_custom(func(a: int, b: int) -> bool: return acc[a] > acc[b])
			chosen.resize(PropNet.MAX_SNAP_PROPS)
			for pid: int in chosen: acc[pid] = 0.0
			for pid in acc.keys(): if not _awake.has(pid): acc.erase(pid)
		var buf := StreamPeerBuffer.new()
		buf.put_u16(_tick)
		if Proto.large:
			Proto.begin_view(origin); Proto.write_origin(buf)
			for pid: int in chosen:
				var p: Prop = props[pid]
				buf.put_u16(pid)
				Proto.put_pos(buf, p.global_position); Proto.put_quat(buf, p.global_transform.basis.get_rotation_quaternion())
			Proto.end_view()
		else:
			for pid: int in chosen:
				buf.put_u16(pid); buf.put_data(quant[pid])
		var bytes := buf.data_array
		Net.send(peer, PropNet.SNAP, [bytes], Proto.CH_SNAP)
		stats.snap_tx_bytes += bytes.size(); stats.snap_tx_packets += 1

func _flush_poses() -> void:
	if _pose_pending.is_empty(): return
	var ids := _pose_pending.duplicate()
	_pose_pending.clear()
	var buf := StreamPeerBuffer.new()
	var n := 0
	buf.put_u16(_tick)
	for pid in ids:
		var p: Prop = props.get(pid)
		if p == null: continue
		var q := p.global_transform.basis.get_rotation_quaternion()
		buf.put_u16(pid)
		for v in [p.global_position.x, p.global_position.y, p.global_position.z, q.x, q.y, q.z, q.w]: buf.put_float(v)
		n += 1
		if n == 30:
			Net.broadcast(PropNet.POSE, [buf.data_array]); stats.pose_msgs += 1
			buf = StreamPeerBuffer.new(); buf.put_u16(_tick); n = 0
	if n > 0:
		Net.broadcast(PropNet.POSE, [buf.data_array]); stats.pose_msgs += 1

# --- client ---------------------------------------------------------------------
func _cl_add(d: Array) -> void:
	if Net.is_server() or d.size() < 3 or d[2] != world.session: return
	for e: Array in d[1].slice(0, MAX_ADD_ENTRIES):
		if e.size() < 9: continue
		if props.has(e[0]) or Registry.id_at(e[1]) == "": continue
		var p := Prop.new()
		p.setup(e[0], Registry.id_at(e[1]), true)
		p.owner_peer = e[3]; p.user_frozen = e[4]; p.tint = e[5]; p.held_by = e[6]; p.grab_local = e[7]; p.held_kind = e[8]
		p.transform = e[2]
		add_child(p)
		props[p.pid] = p
		if p.held_by != 0:
			p.set_highlight(1)
			if world.tools.beams: world.tools.beams.set_hold(p.pid, p.held_by, p.held_kind)
		p.apply_look()
		prop_added.emit(p)

func _cl_del(d: Array) -> void:
	if Net.is_server() or d.size() < 3 or d[2] != world.session: return
	var p: Prop = props.get(d[0])
	if p == null: return
	props.erase(d[0]); live.erase(d[0])
	prop_removed.emit(p)
	remove_child(p); p.queue_free()

func _cl_state(d: Array) -> void:
	if Net.is_server(): return
	var p: Prop = props.get(d[0])
	if p == null: return
	p.user_frozen = d[1]; p.owner_peer = d[3]
	if p.tint != d[2]: p.set_tint(d[2])

func _cl_pose(d: Array) -> void:
	if Net.is_server(): return
	var b := StreamPeerBuffer.new(); b.data_array = d[0]
	var tick := b.get_u16()
	var now := _snap_time(tick)
	while b.get_available_bytes() >= 30:
		var p: Prop = props.get(b.get_u16())
		var v: Array[float] = []
		for i in 7: v.append(b.get_float())
		if p == null: continue
		p.asleep = true; p.pose_tick = tick
		p.push_sample(Vector3(v[0], v[1], v[2]), Quaternion(v[3], v[4], v[5], v[6]).normalized(), now)

## Local-clock time of a snapshot. The server's tick counter runs at SNAP_HZ, so ticks give evenly spaced times; the
## offset to the local clock is the fastest recent packet, which keeps network jitter out of the motion of props.
func _snap_time(tick: int) -> float:
	var arrival := Time.get_ticks_usec() * 0.000001
	if _clock_n < 0 or not PropNet.newer(tick, _clock_tick) and tick != _clock_tick:
		if _clock_n < 0 or ((_clock_tick - tick) & 0xffff) > 200:
			_clock_n = tick; _clock_tick = tick; _clock_win.clear(); _clock_off = arrival - tick / PropNet.SNAP_HZ
	else:
		_clock_n += (tick - _clock_tick) & 0xffff; _clock_tick = tick
	var t := _clock_n / PropNet.SNAP_HZ
	_clock_win.append([arrival, arrival - t])
	while _clock_win.size() > 1 and arrival - float(_clock_win[0][0]) > CLOCK_SPAN: _clock_win.pop_front()   # by time, not by count: after a quiet stretch the old offsets are not evidence (the server's clock may have drifted)
	var best := INF
	for e: Array in _clock_win: best = minf(best, float(e[1]))
	_clock_off = best if absf(best - _clock_off) > 0.25 else lerpf(_clock_off, best, 0.05)
	return t + _clock_off

func _cl_snap(d: Array) -> void:
	if Net.is_server(): return
	var bytes: PackedByteArray = d[0]
	stats.snap_rx_bytes += bytes.size(); stats.snap_rx_packets += 1
	var b := StreamPeerBuffer.new(); b.data_array = bytes
	var tick := b.get_u16()
	Proto.read_origin(b)
	var now := _snap_time(tick)
	while b.get_available_bytes() >= 14:
		var p: Prop = props.get(b.get_u16())
		var pos := Proto.get_pos(b)
		var q := Proto.get_quat(b)
		if p == null: continue
		if p.asleep:
			if not PropNet.newer(tick, p.pose_tick): continue
			p.asleep = false
		p.push_sample(pos, q, now)
	Proto.end_view()

func _cl_fx(d: Array) -> void:
	var pos: Vector3 = d[1]
	match d[0]:
		"break":
			Sfx.play("break", pos)
			PropFx.burst(self, pos, d[2])
		_:
			Sfx.play(d[0], pos, 0.0, PropWeight.pitch(d[0], pos))
			if world.tools != null: world.tools.on_fx(d[0], pos)

# --- client requests -----------------------------------------------------------
func request_spawn(def_id: String, pos: Vector3, yaw: float, frozen := false) -> void:
	Net.to_server(PropNet.SPAWN_REQ, [def_id, pos, yaw, frozen])

func request_undo() -> void: Net.to_server(PropNet.UNDO_REQ, [])
func request_cleanup() -> void: Net.to_server(PropNet.CLEANUP_REQ, [])

# --- persistence ---------------------------------------------------------------
## server: for world saves. Props first, then constraints (which refer to the saved ids).
func save_data() -> Array:
	var out := []
	for p: Prop in props.values():
		var q := p.global_transform.basis.get_rotation_quaternion()
		var o := p.global_position
		out.append({"t": "prop", "id": p.pid, "def": p.def_id, "x": [o.x, o.y, o.z, q.x, q.y, q.z, q.w], "frozen": p.user_frozen, "tint": p.tint, "logic": world.logic.prop_save(p.pid), "use": world.verbs.prop_save(p.pid), "factory": world.factory.prop_save(p.pid), "lit": world.matter != null and PropState.toggles(p.def_id) and world.matter.is_lit(p)})
	out.append_array(world.forge.save_data())
	out.append_array(world.constraints.save_data())
	out.append_array(world.factory.save_data())
	var wires := world.logic.wires_save()
	if not wires.is_empty(): out.append({"t": "wires", "list": wires})
	return out

## server: every prop goes (with its welds, ropes and wires). A save is the whole world, so it is applied on a cleared one: the
## props the map made on its own would otherwise be there twice, and again after every Continue.
func clear_all() -> void:
	for pid: int in props.keys(): remove(pid)
	_undo.clear()

func load_data(d: Array) -> void:
	world.forge.load_data(d)
	var map := {}
	for e: Variant in d:
		if not (e is Dictionary) or e.get("t", "") != "prop": continue
		if not (e.get("x") is Array and (e.x as Array).size() >= 7 and e.get("def") is String and e.has("id")): continue   # a hand-edited or foreign file
		var x: Array = e.x
		var xf := Transform3D(Basis(Quaternion(x[3], x[4], x[5], x[6]).normalized()), Vector3(x[0], x[1], x[2]))
		var p := spawn(e.def, xf, 0, e.get("frozen", false))
		if p == null: continue
		map[int(e.id)] = p.pid
		if e.get("tint", 0) > 0: set_tint(p, e.tint)
		if e.get("lit", false) and world.matter != null: world.matter.restore_lit(p)
	world.constraints.load_data(d, map)
	for e: Variant in d:   # after every prop exists
		if e is Dictionary and e.get("t", "") == "prop" and e.has("id") and map.has(int(e.id)):
			if e.get("logic", {}) is Dictionary: world.logic.prop_load(map[int(e.id)], e.get("logic", {}))
			if e.get("use", {}) is Dictionary: world.verbs.prop_load(map[int(e.id)], e.get("use", {}))
			if e.get("factory", {}) is Dictionary: world.factory.prop_load(map[int(e.id)], e.get("factory", {}))
	world.factory.load_data(d)
	for e: Variant in d:
		if e is Dictionary and e.get("t", "") == "wires" and e.get("list") is Array: world.logic.wires_load(e.list, map)
