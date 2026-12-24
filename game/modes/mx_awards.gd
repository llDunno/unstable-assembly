class_name MxAwards
extends RefCounted
## Contraption awards in Sandbox (docs/LOOP_AND_CLIPS.md A5). While a Sandbox runs the server keeps the best of five numbers per
## builder: tallest structure, fastest vehicle with a rider, longest airtime, most welds in one machine and biggest collapse.
## /awards (host or admin) announces the winners, writes them to the server records and opens one vote for the best build:
## one vote each, not for yourself. Nothing here runs outside Sandbox.
const VOTE_SECONDS := 30.0
const SHOW_SECONDS := 25.0
const CATS := ["award_height", "award_speed", "award_air", "award_welds", "award_collapse"]
var mx: MxRules
var on := false
var height := {}            ## peer -> best structure height (m above the spawn level)
var speed := {}             ## peer -> best vehicle speed with them driving (m/s)
var air := {}               ## peer -> longest airtime with a vehicle (s)
var welds := {}             ## peer -> most welds in one connected machine
var collapse := {}          ## peer -> biggest drop of their structure within 4 s (m)
var names := {}             ## peer -> name, kept after they leave
var voting := false
var candidates: Array = []  ## peers who built something
var votes := {}             ## voter -> candidate peer
var lines: Array = []       ## result lines shown to everybody
var _cols := {}             ## Vector2i -> {"ys": {y: true}, "min", "max", "peer"}: the placed blocks of one column, kept as they change
var _pcols := {}            ## peer -> {column: height}
var _ptop := {}             ## peer -> tallest column of their placed blocks now
var _dirty := {}            ## peers whose tallest column may have shrunk
var _wcount := -1           ## constraint count at the last weld pass
var _w_t := 0.0
var _air_now := {}          ## vehicle pid -> seconds airborne now
var _hist := {}             ## peer -> [[msec, height]]
var _t := 0.0
var _slow_t := 0.0
var _base := 0.0
var _ends := 0
var _hide_at := 0

func _init(r: MxRules) -> void: mx = r

func begin() -> void:
	on = mx.mode.id == "sandbox" and Net.is_server()
	if not on: return
	var ys: Array = mx.world.map.spawns(0).map(func(xf: Transform3D): return xf.origin.y)
	_base = float(ys.min()) if not ys.is_empty() else 16.0
	mx.world.voxels.block_changed.connect(_block)

## Kept incrementally: a block change touches one column, so the 0.5 s pass never walks every placed cell.
func _block(c: Vector3i, _old: int, new: int, by: int) -> void:
	var key := Vector2i(c.x, c.z)
	var e: Dictionary = _cols.get(key, {})
	if new != 0:
		if by <= 0: return
		if e.is_empty(): e = {"ys": {}, "min": c.y, "max": c.y, "peer": by}; _cols[key] = e
		e.ys[c.y] = true; e.min = mini(int(e.min), c.y); e.max = maxi(int(e.max), c.y)
	else:
		if e.is_empty() or not e.ys.erase(c.y): return
		if e.ys.is_empty(): _cols.erase(key)
		elif c.y == int(e.min) or c.y == int(e.max):
			e.min = 99999; e.max = -1
			for y: int in e.ys: e.min = mini(int(e.min), y); e.max = maxi(int(e.max), y)
	var peer: int = int(e.get("peer", 0))
	if peer <= 0: return
	var pc: Dictionary = _pcols.get_or_add(peer, {})
	var old_h := int(pc.get(key, 0))
	var h := 0 if not _cols.has(key) else int(e.max) - int(e.min) + 1
	if h == 0: pc.erase(key)
	else: pc[key] = h
	if h >= int(_ptop.get(peer, 0)): _ptop[peer] = h
	elif old_h == int(_ptop.get(peer, 0)): _dirty[peer] = true

func _name(peer: int) -> String:
	var p: PlayerInfo = Game.players.get(peer)
	if p != null: names[peer] = p.name
	return str(names.get(peer, "Someone"))

func tick(dt: float) -> void:
	if not on: return
	_t += dt; _slow_t += dt
	if voting and (Time.get_ticks_msec() >= _ends or _all_voted()): _finish_vote()
	if _hide_at > 0 and Time.get_ticks_msec() >= _hide_at: _hide_at = 0; lines = []; mx.push()
	if _t >= 0.25: _watch_vehicles(_t); _t = 0.0
	if _slow_t >= 0.5: _slow_t = 0.0; _w_t += 0.5; _watch_structures(false)

func _watch_vehicles(dt: float) -> void:
	for p: PlayerInfo in Game.players.values():
		if p.vehicle == 0 or not p.alive: continue
		var prop: Prop = mx.world.props.get_prop(p.vehicle)
		if prop == null: continue
		_name(p.id)
		var sim := mx.world.vehicles.sim_of(prop)
		# Speed counts on the ground only: falling off a cliff does not make a fast car.
		var v := prop.linear_velocity
		if sim == null or sim.grounded > 0: speed[p.id] = maxf(float(speed.get(p.id, 0.0)), Vector2(v.x, v.z).length())
		if sim == null: continue
		if sim.grounded > 0: _air_now[p.vehicle] = 0.0
		else:
			_air_now[p.vehicle] = float(_air_now.get(p.vehicle, 0.0)) + dt
			air[p.id] = maxf(float(air.get(p.id, 0.0)), float(_air_now[p.vehicle]))

## Heights of every builder's resting props and placed blocks, welds per machine, and collapses.
func _watch_structures(force_welds := true) -> void:
	var now := Time.get_ticks_msec()
	var top := {}
	var vox: VoxelWorld = mx.world.voxels
	for peer: int in _dirty:
		var m := 0
		for h: int in (_pcols.get(peer, {}) as Dictionary).values(): m = maxi(m, h)
		_ptop[peer] = m
	_dirty.clear()
	for peer: int in _ptop: if int(_ptop[peer]) > 0: top[peer] = float(_ptop[peer])
	for pr: Prop in mx.world.props.props.values():
		if not is_instance_valid(pr) or pr.owner_peer <= 0 or not (pr.freeze or pr.sleeping) or pr.def.get("vehicle", false): continue
		var x := floori(pr.global_position.x); var z := floori(pr.global_position.z)
		var ground := float(vox.height_at(x, z)) if x >= 0 and z >= 0 and x < vox.size.x and z < vox.size.z else _base
		var h := pr.global_position.y + pr.size.y * 0.5 - ground
		if h <= float(top.get(pr.owner_peer, 0.0)): continue
		# A prop frozen in mid-air is not a structure: it needs something under it.
		if pr.freeze and not pr.sleeping and mx.world.aim(pr.global_position, Vector3.DOWN, pr.size.y * 0.5 + 0.6, Layers.WORLD | Layers.PROPS, [pr.get_rid()]).is_empty(): continue
		top[pr.owner_peer] = h
	for peer: int in top:
		_name(peer)
		var h: float = top[peer]
		height[peer] = maxf(float(height.get(peer, 0.0)), h)
		var hist: Array = _hist.get_or_add(peer, [])
		hist.append([now, h])
		while not hist.is_empty() and now - int(hist[0][0]) > 4000: hist.pop_front()
		var peak := 0.0
		for e: Array in hist: peak = maxf(peak, float(e[1]))
		if peak >= 3.0 and peak - h > float(collapse.get(peer, 0.0)): collapse[peer] = peak - h
	for peer: int in _hist.keys(): if not top.has(peer): _hist[peer].append([now, 0.0])
	# Welds only change when a constraint is added or removed, and the pass is the dear one: at most every 2 s.
	var n: int = mx.world.constraints.cons.size()
	if force_welds or (n != _wcount and _w_t >= 2.0):
		_wcount = n; _w_t = 0.0
		_count_welds()

func _count_welds() -> void:
	var seen := {}
	for pr: Prop in mx.world.props.props.values():
		if not is_instance_valid(pr) or seen.has(pr.pid) or pr.owner_peer <= 0: continue
		var group: Array = mx.world.constraints.connected_props(pr.pid)
		var cids := {}
		var owners := {}
		for pid: int in group:
			seen[pid] = true
			for cid: int in mx.world.constraints.constraints_of(pid):
				if mx.world.constraints.cons[cid].kind == "weld": cids[cid] = true
			var q: Prop = mx.world.props.get_prop(pid)
			if q != null: owners[q.owner_peer] = int(owners.get(q.owner_peer, 0)) + 1
		var owner := 0; var most := 0
		for o: int in owners: if owners[o] > most and o > 0: owner = o; most = owners[o]
		if owner > 0 and cids.size() > int(welds.get(owner, 0)): welds[owner] = cids.size(); _name(owner)

# --- awards ----------------------------------------------------------------------------------------------------
func _best(d: Dictionary) -> Array:
	var who := 0; var v := 0.0
	for peer: int in d: if float(d[peer]) > v: who = peer; v = float(d[peer])
	return [who, v]

## The five winners as [category, title, peer, value, text].
func results() -> Array:
	_watch_structures(); _watch_vehicles(0.0)
	var out := []
	var spec := [[CATS[0], "Tallest structure", height, "%.1f m"], [CATS[1], "Fastest vehicle with a rider", speed, "%.0f m/s"],
		[CATS[2], "Longest airtime", air, "%.1f s"], [CATS[3], "Most welds in one machine", welds, "%d welds"], [CATS[4], "Biggest collapse", collapse, "%.1f m"]]
	for s: Array in spec:
		var b := _best(s[2])
		if b[0] == 0 or b[1] < 0.5: continue
		var val: Variant = int(b[1]) if "%d" in s[3] else b[1]
		out.append([s[0], s[1], b[0], b[1], "%s: %s (%s)" % [s[1], _name(b[0]), s[3] % val]])
	return out

## Server: announce, write the records, and open the vote.
func start() -> String:
	if not on: return "Awards are only given in Sandbox."
	if voting: return "The best-build vote is already open."
	var res := results()
	lines = []
	for r: Array in res:
		lines.append(r[4])
		var p: PlayerInfo = Game.players.get(r[2])
		if p != null: Game.services.submit_record(r[0], [p], float(r[3]))
		Game.services.system_message("Award - " + r[4])
	if res.is_empty(): lines.append("Nothing built yet. Build something, then call the awards again.")
	candidates = []
	var has := {}
	for pr: Prop in mx.world.props.props.values(): if is_instance_valid(pr) and pr.owner_peer > 0: has[pr.owner_peer] = true
	for peer: int in _pcols: if not (_pcols[peer] as Dictionary).is_empty(): has[peer] = true
	for peer: int in has: if Game.players.has(peer): candidates.append(peer)
	votes.clear()
	voting = candidates.size() >= 1 and not res.is_empty()
	if voting:
		_ends = Time.get_ticks_msec() + int(maxf(4.0, mx.mode.sc(VOTE_SECONDS)) * 1000.0)
		Game.announce("Awards! Vote for the best build", Color(1.0, 0.8, 0.35), 3.5)
	else: _hide_at = Time.get_ticks_msec() + int(SHOW_SECONDS * 1000.0)
	mx.mode._sfx("round_win")
	mx.push()
	return ""

func vote(voter: int, peer: int) -> void:
	if not voting or voter == peer or peer not in candidates or not Game.is_ready(voter): return
	votes[voter] = peer
	mx.push()

func counts() -> Array:
	return candidates.map(func(c: int) -> int: return votes.values().count(c))

func _all_voted() -> bool:
	var voters := Game.players.values().filter(func(p: PlayerInfo): return p.ready and (candidates.size() > 1 or p.id != candidates[0]))
	return not voters.is_empty() and voters.all(func(p: PlayerInfo): return votes.has(p.id))

func _finish_vote() -> void:
	voting = false
	var cs := counts()
	var best: int = cs.max() if not cs.is_empty() else 0
	if best > 0:
		var winners: Array = []
		for i in candidates.size(): if cs[i] == best: winners.append(candidates[i])
		var wnames := ", ".join(winners.map(func(c: int): return _name(c)))
		lines.append("Best build: %s (%d vote%s)" % [wnames, best, "" if best == 1 else "s"])
		Game.announce("Best build: %s" % wnames, Color(1.0, 0.85, 0.35), 4.0)
		Game.services.system_message("Best build: %s with %d vote%s." % [wnames, best, "" if best == 1 else "s"])
		for c: int in winners:
			var p: PlayerInfo = Game.players.get(c)
			if p != null: Game.services.submit_record("award_votes", [p], float(best))
	else:
		lines.append("Nobody voted. No best build tonight.")
	_hide_at = Time.get_ticks_msec() + int(SHOW_SECONDS * 1000.0)
	mx.push()

func state() -> Dictionary:
	if not voting and lines.is_empty(): return {}
	var s := {"lines": lines.duplicate(), "voting": voting}
	if voting:
		s["cands"] = candidates.map(func(c: int): return [c, _name(c)])
		s["counts"] = counts()
		s["left"] = maxf(0.0, (_ends - Time.get_ticks_msec()) / 1000.0)
	return s
