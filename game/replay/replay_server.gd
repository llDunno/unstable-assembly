class_name ReplayServer
extends Node
## OWNER H. Server side of replays: answers "may I record here?" (server setting allow_recording) and scores moments
## worth a clip (docs/LOOP_AND_CLIPS.md B4) by watching the simulation, then tells every client. It sends nothing but
## the kind, score, one line of text, a position and the peers involved. Attached by RoundMode (one line).
const COOLDOWN := {"explosion": 3.0, "multikill": 5.0, "collapse": 6.0, "punt_kill": 4.0, "airtime": 8.0, "tall_stack": 5.0, "decider": 1.0}
const TICK := 0.05

var world: World
var mode: GameMode
var allow := true
var sent: Array = []                  ## [[t, kind, score]] of this session (tests read it)
var _t := 0.0
var _acc := 0.0
var _removed := 0
var _removed_sum := Vector3.ZERO
var _speed := {}                      ## pid -> last speed
var _starts: Array = []               ## [t, pid, pos] props that were still and are fast now
var _kills := {}                      ## peer -> [times]
var _kills_seen := {}                 ## peer -> kills counter
var _alive := {}                      ## peer -> bool
var _last_kill := [-100.0, 0, Vector3.ZERO]
var _air := {}                        ## prop id -> seconds airborne with a driver
var _last := {}                       ## kind -> time of the last report
var _end_done := false

static func attach(m: GameMode) -> void:
	if not Net.is_server() or m.world == null: return
	var s := ReplayServer.new(); s.name = "ReplayServer"; s.world = m.world; s.mode = m
	m.world.add_child(s)

func _ready() -> void:
	allow = bool(Config.sv("allow_recording", true))
	Net.on_server(ReplayMsg.QUERY, func(peer: int, _d: Array) -> void: Net.send(peer, ReplayMsg.SETTINGS, [allow]), [], 2.0, false)
	if world.voxels == null: return
	world.voxels.block_changed.connect(func(_c: Vector3i, _o: int, n: int, _by: int) -> void:
		if n == 0: _removed += 1; _removed_sum += Vector3(_c) + Vector3.ONE * 0.5)

## Other modules can report their own moments (tall stack records, ...). peers = who was involved.
static func report(w: World, kind: String, pos: Vector3, peers: Array, text := "") -> void:
	var s := w.get_node_or_null("ReplayServer") as ReplayServer
	if s != null: s._emit(kind, pos, peers, text)

func _physics_process(dt: float) -> void:
	if not is_instance_valid(mode) or world.props == null or world.voxels == null: set_physics_process(false); return
	_t += dt; _acc += dt
	if _acc < TICK: return
	_acc = 0.0
	_watch_blocks()
	_watch_props()
	_watch_players()
	_watch_vehicles(TICK)
	_watch_end()

func _name_of(peer: int) -> String:
	var p: PlayerInfo = Game.players.get(peer)
	return p.name if p != null else "Someone"

func _emit(kind: String, pos: Vector3, peers: Array, text := "") -> void:
	if not allow: return
	if _t - float(_last.get(kind, -100.0)) < float(COOLDOWN.get(kind, 3.0)): return
	_last[kind] = _t
	var score: int = ReplayMsg.SCORES.get(kind, 3)
	var line: String = text if text != "" else ReplayMsg.LABELS.get(kind, kind)
	sent.append([_t, kind, score, line])
	Net.broadcast(ReplayMsg.HIGHLIGHT, [kind, score, line, pos, peers])

func _watch_blocks() -> void:
	if _removed >= 30:
		_emit("explosion", _removed_sum / float(_removed), [], "Big explosion: %d blocks gone" % _removed)
	_removed = 0; _removed_sum = Vector3.ZERO

func _watch_props() -> void:
	var jumped := []
	for p: Prop in world.props.props.values():
		var v := 0.0 if (p.freeze or p.sleeping) else p.linear_velocity.length()
		var was: float = _speed.get(p.pid, 0.0)
		_speed[p.pid] = v
		if v > 3.0 and was < 1.5: jumped.append([_t, p.pid, p.global_position])
	for pid: int in _speed.keys(): if not world.props.props.has(pid): _speed.erase(pid)
	if jumped.size() >= 8:
		var c := Vector3.ZERO
		for j: Array in jumped: c += j[2]
		_emit("explosion", c / jumped.size(), [], "Big explosion: %d props flung" % jumped.size())
		_starts.clear(); return
	_starts.append_array(jumped)
	while not _starts.is_empty() and _t - float(_starts[0][0]) > 2.0: _starts.pop_front()
	if _starts.size() >= 12 and _t - float(_last.get("explosion", -100.0)) > 1.5:
		for s: Array in _starts:
			var near := 0
			var c := Vector3.ZERO
			for o: Array in _starts:
				if (o[2] as Vector3).distance_to(s[2]) < 6.0: near += 1; c += o[2]
			if near >= 12: _emit("collapse", c / near, [], "Collapse: %d props came down" % near); _starts.clear(); break

func _watch_players() -> void:
	for p: PlayerInfo in Game.players.values():
		if not p.ready: continue
		var kc: int = _kills_seen.get(p.id, p.kills)
		if p.kills > kc:
			var ts: Array = _kills.get_or_add(p.id, [])
			for i in p.kills - kc: ts.append(_t)
			while not ts.is_empty() and _t - float(ts[0]) > 5.0: ts.pop_front()
			if ts.size() >= 3:
				_emit("multikill", p.position, [p.id], "%s: %s" % [_name_of(p.id), ["", "", "double kill", "triple kill", "quad kill"][mini(ts.size(), 4)] if ts.size() < 5 else "%d kills in a row" % ts.size()])
			_last_kill = [_t, p.id, p.position]
		_kills_seen[p.id] = p.kills
		var was: bool = _alive.get(p.id, p.alive)
		_alive[p.id] = p.alive
		if was and not p.alive: _check_punt(p)

func _check_punt(victim: PlayerInfo) -> void:
	for p: Prop in world.props.props.values():
		if p.last_toucher == 0 or p.last_toucher == victim.id or p.global_position.distance_to(victim.position + Vector3.UP) > 3.0: continue
		if p.linear_velocity.length() < 5.0 and float(_speed.get(p.pid, 0.0)) < 5.0: continue
		var thrower: PlayerInfo = Game.players.get(p.last_toucher)
		if thrower != null and thrower.position.distance_to(victim.position) >= 25.0:
			_emit("punt_kill", victim.position, [thrower.id, victim.id], "%s punted %s from %d m" % [_name_of(thrower.id), _name_of(victim.id), roundi(thrower.position.distance_to(victim.position))])
			return

func _watch_vehicles(dt: float) -> void:
	for p: PlayerInfo in Game.players.values():
		if p.vehicle == 0 or not p.alive:
			_air.erase(p.vehicle); continue
		var prop: Prop = world.props.get_prop(p.vehicle)
		var sim := world.vehicles.sim_of(prop) if prop != null else null
		if sim == null: continue
		if sim.grounded > 0: _air[p.vehicle] = 0.0; continue
		_air[p.vehicle] = float(_air.get(p.vehicle, 0.0)) + dt
		if _air[p.vehicle] >= 2.0 and prop.global_position.y > 0.0:
			_emit("airtime", prop.global_position, [p.id], "%s: %.1f s of air" % [_name_of(p.id), _air[p.vehicle]])

func _watch_end() -> void:
	if mode.phase != GameMode.Phase.END: _end_done = false; return
	if _end_done: return
	_end_done = true
	if _t - float(_last_kill[0]) < 4.0:
		_emit("decider", _last_kill[2], [_last_kill[1]], "%s decided the round" % _name_of(_last_kill[1]))
