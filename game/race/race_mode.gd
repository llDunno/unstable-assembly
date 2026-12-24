class_name RaceMode
extends RoundMode
## Team P2. Contraption Race Day, the shared base of the three versions (race_circuit.gd, race_downhill.gd, race_relay.gd).
## Flow: BUILD in a pit bay (a starter chassis, raft-point style budget of parts, welds, axes and up to three thrusters), then the
## cars are carried to the grid and held for a countdown, then PLAY. Gates are crossed in order; a lap is a full round, a car that is
## stuck, flipped or fallen off is put back at the last gate (a few seconds are added). Splits come against your best lap, or the
## par before you have one. The base owns the racers' state, gates, laps, finishing, standings, resets and records; a version only
## decides what a finish is worth (laps, runs, relay legs) in the `_on_*` hooks.
const GRID_SECONDS := 6.0
const FINISH_WINDOW := 45.0
const RESET_COOLDOWN := 3.0
const RESET_PENALTY := 3.0
const STUCK_SECONDS := 9.0
const FLIP_SECONDS := 2.5
const FOOT_SECONDS := 3.0            ## on foot for this long: back into the car (gates and finish only count in a car)
const READY_GAP := 1.0               ## everybody is ready: the build phase ends this many seconds later (a second to take it back)
const POINTS_PER_PLAYER := 70
const BAY_HALF := 9.0
const MAX_THRUSTERS := 3
const CHASSIS := ["vehicle_cart", "vehicle_car_hatchback", "vehicle_truck_red", "vehicle_motorcycle"]
const PLACE_POINTS := [10, 7, 5, 3, 2, 1]

var track: RaceTrack
var go := false                      ## the lights are out
var race_t := 0.0                    ## seconds since the start
var _grid_t := -1.0
var _cut_t := -1.0
var _finished: Array[int] = []       ## peers in the order they finished
var _slow_t := 0.0
var _saved_left := -1.0              ## the build clock before everybody was ready
var _push_t := 0.0
var _last_count := -1
var _note_t := {}
var _swap_old := {}                  ## peer -> [pid of the bare cart, msec]: removed once the chassis that replaces it exists
var _wrong := {}
# client copy
var cs := {}
var cs_at := 0.0
var client: RaceClient

func variant() -> String: return "circuit"
func laps() -> int: return 1
func min_players() -> int: return 2
func supports_solo() -> bool: return true
func build_seconds() -> float: return 150.0
func play_seconds() -> float: return 600.0
func rule_max_props() -> int: return 40
func rule_can_use_weapon(_p: PlayerInfo) -> bool: return false
func rule_can_damage(_a: PlayerInfo, _v: PlayerInfo) -> bool: return false
func rule_can_edit_block(_p: PlayerInfo, _c: Vector3i, _id: int) -> bool: return false
func rule_respawn_delay(_p: PlayerInfo) -> float: return 1.5
func rule_shared_props() -> bool: return false

func setup_client() -> void:
	track = (world.map as RaceMapBase).track() if world.map is RaceMapBase else null
	Net.on_server(RaceMsg.RESET, func(peer: int, _d: Array): _sv_reset(peer), [], 3.0)
	Net.on_server(RaceMsg.READY, func(peer: int, _d: Array): _sv_ready(peer), [], 4.0)
	if not Net.is_dedicated() and track != null:
		client = RaceClient.new(); client.mode = self; client.name = "RaceClient"
		world.add_child(client)

func start() -> void:
	objective = "Build your car in your pit bay"

# --- racers -----------------------------------------------------------------------------------------------------
func rs(p: PlayerInfo) -> Dictionary:
	if not p.meta.has("race"):
		p.meta["race"] = {"bay": -1, "next": 1, "lap": 0, "lap_start": 0.0, "splits": [], "best_lap": -1.0, "best_splits": [], "fin": -1.0, "pen": 0.0,
			"last_reset": 0, "flip": 0.0, "still": 0.0, "si": -1, "prev": Vector3.INF, "best_run": -1.0, "runs": 0, "run_start": 0.0, "place": 0, "top": 0.0, "waiting": false, "foot": 0.0}
	return p.meta["race"]

func racers() -> Array: return members()

func joined(p: PlayerInfo) -> void:
	if track == null: return   # a race mode on a map without a track: nothing to do (the host dialog never offers it)
	var used := {}
	for o: PlayerInfo in members(): if o != p: used[int(rs(o).bay)] = true
	var r := rs(p)
	for i in track.pits.size(): if not used.has(i): r.bay = i; break
	if int(r.bay) < 0: r.bay = randi() % track.pits.size()
	if phase == Phase.BUILD: _check_ready.call_deferred()   # somebody new who is not ready gives the saved build clock back

func pick_spawn(p: PlayerInfo) -> Transform3D:
	var bay := int(rs(p).bay)
	if track == null or bay < 0 or bay >= track.pits.size(): return super(p)
	var pit := track.pits[bay]
	return MapUtil.face(pit + Vector3(0, 0.1, (world.map as RaceMapBase).stand()), pit + Vector3(0, 0.1, 0.0))   # facing the own cart, not somebody else's bay

func spawned(p: PlayerInfo) -> void:
	Game.set_loadout(p, get_loadout(p))
	if track == null: return
	if phase == Phase.BUILD or phase == Phase.WARMUP:
		if phase == Phase.BUILD: _ensure_chassis(p)
	elif phase == Phase.PLAY and not _is_finished(p):
		if go: _late_start(p)
		else: _late_grid(p)

func chassis_of(p: PlayerInfo) -> Prop:
	for pr: Prop in world.props.props.values():
		if is_instance_valid(pr) and pr.owner_peer == p.id and pr.def.get("vehicle", false): return pr
	return null

func _ensure_chassis(p: PlayerInfo) -> Prop:
	var c := chassis_of(p)
	if c != null: return c
	var bay := int(rs(p).bay)
	var pit := track.pits[clampi(bay, 0, track.pits.size() - 1)]
	var size := Registry.prop_size("vehicle_cart")
	return world.props.spawn("vehicle_cart", Transform3D(Basis(Vector3.UP, PI), pit + Vector3(0, size.y * 0.5 + 0.7, 0)), p.id)

## Picking another chassis while the one in the bay is still bare replaces it: a car that works is one key (and a click) away.
## The predicate only notes the old cart; it goes when the new chassis exists (_swap_after), so a refused click costs nothing.
func _swap_chassis(p: PlayerInfo) -> bool:
	var c := chassis_of(p)
	if c == null: return true
	if _group(c).size() > 1: return false
	_swap_old[p.id] = [c.pid, Time.get_ticks_msec()]
	if not world.props.prop_added.is_connected(_swap_after): world.props.prop_added.connect(_swap_after)
	return true

func _swap_after(np: Prop) -> void:
	var s: Array = _swap_old.get(np.owner_peer, [])
	if s.is_empty() or not np.def.get("vehicle", false): return
	_swap_old.erase(np.owner_peer)
	var old := world.props.get_prop(int(s[0]))
	if old == null or old == np or Time.get_ticks_msec() - int(s[1]) > 2000 or _group(old).size() > 1: return
	var p: PlayerInfo = Game.players.get(np.owner_peer)
	if p != null and p.vehicle == old.pid: world.vehicles.exit(p)
	world.props.remove(old.pid)

func _bay_of(p: PlayerInfo) -> Vector3: return track.pits[clampi(int(rs(p).bay), 0, track.pits.size() - 1)]

func _say(p: PlayerInfo, text: String) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_note_t.get(p.id, 0)) < 1500: return
	_note_t[p.id] = now
	announce_to(p, text, Color(1, 0.75, 0.35), 1.8)

func _points_used(p: PlayerInfo) -> int:
	var n := 0
	for pr: Prop in world.props.props.values():
		if is_instance_valid(pr) and pr.owner_peer == p.id and not pr.def.get("vehicle", false): n += FloodCrews.cost(pr.def_id)
	return n

func _building() -> bool: return phase == Phase.WARMUP or phase == Phase.BUILD

# --- rules --------------------------------------------------------------------------------------------------------
func rule_can_spawn_prop(p: PlayerInfo, prop_id: String, pos: Vector3) -> bool:
	if not _building(): return false
	var bay := _bay_of(p)
	if absf(pos.x - bay.x) > BAY_HALF or absf(pos.z - bay.z) > BAY_HALF or pos.y < bay.y - 2.0 or pos.y > bay.y + 10.0: _say(p, "Build in your own pit bay"); return false
	if Registry.prop(prop_id).get("vehicle", false):
		if prop_id not in CHASSIS: return false
		if chassis_of(p) != null and not _swap_chassis(p): _say(p, "Your chassis has parts on it: take them off first (remover tool)"); return false
		return true
	var k := FloodCrews.cost(prop_id)
	if k <= 0: return false
	if _points_used(p) + k > POINTS_PER_PLAYER: _say(p, "Out of parts points (%d needed)" % k); return false
	return true

func rule_can_use_tool(p: PlayerInfo, tool: String, prop: Node) -> bool:
	if not _building(): return false
	if tool == "thruster" and world.constraints.count_kind(p.id, "thruster") >= MAX_THRUSTERS: _say(p, "Three thrusters at most"); return false
	if prop is Prop:
		var pr := prop as Prop
		if pr.owner_peer == 0: return false
		return pr.owner_peer == p.id
	return true

func rule_loadout(_p: PlayerInfo) -> Array:
	if phase == Phase.PLAY: return []
	return ["tool:physgun", "tool:weld", "tool:axis", "tool:thruster", "tool:remover", "vehicle:vehicle_cart", "vehicle:vehicle_car_hatchback", "vehicle:vehicle_truck_red", "vehicle:vehicle_motorcycle"]

# --- the flow -------------------------------------------------------------------------------------------------------
func solo_setup() -> void: objective = "Practice: beat the par time"

func build_started() -> void:
	if track == null: return
	_saved_left = -1.0
	for p: PlayerInfo in members(): rs(p).ready = false
	for p: PlayerInfo in members(): _ensure_chassis(p)
	objective = ""   # the build card (race_client.gd) says it, with the keys
	for p: PlayerInfo in members(): Game.set_loadout(p, get_loadout(p))
	push_state()

func play_started() -> void:
	if track == null: return
	go = false; race_t = 0.0; _cut_t = -1.0; _finished.clear(); _last_count = -1
	_grid_t = sc(GRID_SECONDS)
	var ms := _grid_order()
	for k in ms.size(): _to_grid(ms[k], k)
	for p: PlayerInfo in members(): Game.set_loadout(p, [])
	_after_grid()
	objective = "Get ready"
	push_state()

## Racers in start order: the version decides (relay starts the first runner of every team).
func _grid_order() -> Array: return members()
func _after_grid() -> void: pass

func _reset_state(p: PlayerInfo) -> Dictionary:
	var r := rs(p)
	r.next = 1; r.lap = 0; r.lap_start = 0.0; r.splits = []; r.fin = -1.0; r.pen = 0.0; r.flip = 0.0; r.still = 0.0; r.si = -1; r.prev = Vector3.INF
	r.run_start = 0.0; r.place = 0; r.pts = 0; r.top = 0.0; r.waiting = false; r.foot = 0.0
	return r

## Put the car of `p` (built on, or a fresh cart) on the grid slot k, hold it, seat the driver.
func _to_grid(p: PlayerInfo, k: int) -> void:
	_reset_state(p)
	var c := _ensure_chassis_any(p)
	if c == null: return
	var xf := track.grid_slot(k)
	_place(p, c, xf)
	_hold(c, true)

func _ensure_chassis_any(p: PlayerInfo) -> Prop:
	var c := chassis_of(p)
	if c != null: return c
	var size := Registry.prop_size("vehicle_cart")
	return world.props.spawn("vehicle_cart", Transform3D(Basis(), _bay_of(p) + Vector3(0, size.y * 0.5 + 0.7, 0)), p.id)

func _group(c: Prop) -> Array: return world.constraints.connected_props(c.pid)

## Move the whole welded group of the chassis so that the chassis is at `xf`, stop it, and seat the driver.
func _place(p: PlayerInfo, c: Prop, xf: Transform3D) -> void:
	var inv := c.global_transform.affine_inverse()
	for pid: int in _group(c):
		var q := world.props.get_prop(pid)
		if q == null: continue
		var rel := inv * q.global_transform
		q.teleport_to(xf * rel)
		PhysicsServer3D.body_set_state(q.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, q.global_transform)   # now, not at the next step: a freeze in the same frame would keep the old pose
		q.linear_velocity = Vector3.ZERO; q.angular_velocity = Vector3.ZERO; q.sleeping = false
	if p.vehicle != c.pid:
		if p.vehicle != 0: world.vehicles.exit(p)
		world.players.teleport(p, Transform3D(Basis(), xf.origin + Vector3.UP * 1.5))
		world.vehicles.enter(p, c)

func _hold(c: Prop, on: bool) -> void:
	for pid: int in _group(c):
		var q := world.props.get_prop(pid)
		if q != null: world.props.set_user_frozen(q, on)

func _is_finished(p: PlayerInfo) -> bool: return float(rs(p).fin) >= 0.0

## A player who arrives while the race runs: a cart at the start line, racing from the first gate.
func _late_start(p: PlayerInfo) -> void:
	_reset_state(p)
	var c := _ensure_chassis_any(p)
	if c == null: return
	_place(p, c, track.slot(0, 6.0, 0.0))
	rs(p).lap_start = race_t

## A player who arrives during the countdown: a car on a free grid slot, held until the lights go out.
func _late_grid(p: PlayerInfo) -> void: _to_grid(p, maxi(0, members().find(p)))

func tick(dt: float) -> void:
	if phase != Phase.PLAY or track == null: return
	if _grid_t > 0.0:
		_grid_t -= dt
		var n := ceili(_grid_t / Config.rule_scale)
		if n != _last_count and n <= 3 and n > 0: _last_count = n; Game.announce(str(n), Color(1, 0.8, 0.3), 0.9); _sfx("countdown")
		if _grid_t <= 0.0: _go()
		return
	if not go: return
	race_t += dt
	_slow_t -= dt; _push_t -= dt
	for p: PlayerInfo in racers():
		if p.alive and not _is_finished(p) and not rs(p).waiting: _step_racer(p, dt)
	if _slow_t <= 0.0: _slow_t = 0.5; _slow_checks()
	if _push_t <= 0.0: _push_t = 1.0; push_state()
	if _cut_t > 0.0:
		_cut_t -= dt
		if _cut_t <= 0.0: _end_race("Time is up for the rest")

func _go() -> void:
	go = true; race_t = 0.0
	for p: PlayerInfo in members():
		var c := chassis_of(p)
		if c != null and _holds(p): _hold(c, false)
		rs(p).lap_start = 0.0; rs(p).run_start = 0.0
	Game.announce("GO!", Color(0.5, 1, 0.5), 1.2); _sfx("round_start")
	objective = _go_text()
	push_state()

func _holds(_p: PlayerInfo) -> bool: return true
## Building is over, the cars go to the grid; the lights then say "GO!" (never "Fight!" in a race).
func build_end_text() -> String: return "To the grid!"
func _go_text() -> String: return "Race!"

func _pos(p: PlayerInfo) -> Vector3:
	var c := world.props.get_prop(p.vehicle) if p.vehicle != 0 else null
	return c.global_position if c != null else p.position

func _step_racer(p: PlayerInfo, dt: float) -> void:
	var r := rs(p)
	if p.vehicle == 0 or world.props.get_prop(p.vehicle) == null:
		r.prev = Vector3.INF
		r.foot = float(r.get("foot", 0.0)) + dt
		if float(r.foot) > FOOT_SECONDS: r.foot = 0.0; _respawn(p, "Back in your car", 0.0)
		return
	r.foot = 0.0
	var pos := _pos(p)
	var prev: Vector3 = r.prev if (r.prev as Vector3).is_finite() else pos
	r.prev = pos
	var gi := int(r.next)
	if gi < track.gate_count() and track.crossed(gi, prev, pos): _gate(p, r, gi)
	var si := track.nearest(pos, int(r.si))
	r.si = si
	r.top = maxf(float(r.top), track.rel(si) + float(r.lap) * track.length if track.closed else track.rel(si))
	var c := world.props.get_prop(p.vehicle) if p.vehicle != 0 else null
	if pos.y < track.kill_y: _respawn(p, "You fell off", 0.0); return
	if c != null:
		var up := c.global_transform.basis.y.dot(Vector3.UP)
		r.flip = float(r.flip) + dt if up < 0.25 else 0.0
		r.still = float(r.still) + dt if c.linear_velocity.length() < 1.2 else 0.0
		if float(r.flip) > FLIP_SECONDS or float(r.still) > STUCK_SECONDS: _respawn(p, "Back on the track", RESET_PENALTY * 0.5)

func _gate(p: PlayerInfo, r: Dictionary, gi: int) -> void:
	var t := race_t - float(r.lap_start)
	var splits: Array = r.splits
	splits.append(t)
	var ref := _ref_split(r, gi, splits.size() - 1)
	Net.send(p.id, RaceMsg.EVENT, [world.session, "gate", gi, t, t - ref])
	var n := track.gate_count()
	if gi == 0 and track.closed:
		var snap: Array = splits.duplicate()
		r.splits = []
		_lap_done(p, r, t, snap)
		return
	if gi == n - 1 and not track.closed:
		_run_done(p, r, race_t - float(r.run_start) + float(r.pen))
		return
	r.next = 0 if (track.closed and gi == n - 1) else gi + 1

## Time of this crossing in the best lap, else the par spread over the lap by distance.
func _ref_split(r: Dictionary, gi: int, k: int) -> float:
	var best: Array = r.best_splits
	if k < best.size(): return float(best[k])
	var g: Dictionary = track.gates[gi]
	var frac := (float(g.s) - float(track.gates[0].s)) / track.length
	if track.closed and frac <= 0.0: frac += 1.0
	return track.par_lap * (frac if track.closed else float(g.s) / track.length)

func _lap_done(p: PlayerInfo, r: Dictionary, lap_time: float, snap: Array) -> void:
	r.lap = int(r.lap) + 1
	if float(r.best_lap) < 0.0 or lap_time < float(r.best_lap): r.best_lap = lap_time; r.best_splits = snap
	r.lap_start = race_t
	r.next = 1
	Net.send(p.id, RaceMsg.EVENT, [world.session, "lap", int(r.lap), lap_time, float(r.best_lap)])
	_on_lap(p, r, lap_time)

func _run_done(p: PlayerInfo, r: Dictionary, run_time: float) -> void:
	r.runs = int(r.runs) + 1
	if float(r.best_run) < 0.0 or run_time < float(r.best_run): r.best_run = run_time
	r.waiting = true; r.next = track.gate_count()
	Net.send(p.id, RaceMsg.EVENT, [world.session, "run", int(r.runs), run_time, float(r.best_run)])
	_on_run(p, r, run_time)

func _on_lap(_p: PlayerInfo, _r: Dictionary, _t: float) -> void: pass
func _on_run(_p: PlayerInfo, _r: Dictionary, _t: float) -> void: pass

## The racer crossed the finish: place, points, the first finisher starts the cut-off.
func _finish(p: PlayerInfo, total: float) -> void:
	var r := rs(p)
	r.fin = total
	_finished.append(p.id)
	_place_finishers(p)
	Net.send(p.id, RaceMsg.EVENT, [world.session, "finish", int(r.place), total])
	Game.announce("%s finished %s: %s" % [p.name, _ordinal(int(r.place)), fmt_time(total)], Color(1, 0.85, 0.35), 2.5)
	if _finished.size() == 1 and racers().size() > 1 and not solo: _cut_t = sc(FINISH_WINDOW)
	_check_all_done()

## Places and points go by the total time with penalties, which is also how the result names the winner: a racer who crossed the line first with a
## penalty is placed behind one who crossed later with less. `by` is the racer who has just finished: a finisher he pushes down is told. Called at every finish; each finisher's points are corrected, never added twice.
func _place_finishers(by: PlayerInfo = null) -> void:
	var done: Array = _finished.map(func(i: int) -> PlayerInfo: return Game.players.get(i)).filter(func(q: PlayerInfo) -> bool: return q != null)
	done.sort_custom(func(a: PlayerInfo, b: PlayerInfo) -> bool:   # equal times keep the order they crossed in
		var fa := float(rs(a).fin); var fb := float(rs(b).fin)
		return fa < fb or (fa == fb and _finished.find(a.id) < _finished.find(b.id)))
	for i in done.size():
		var q: PlayerInfo = done[i]
		var want: int = PLACE_POINTS[i] if i < PLACE_POINTS.size() else 0
		var had: int = int(rs(q).get("pts", 0))
		var before: int = int(rs(q).place)
		rs(q).place = i + 1
		if by != null and q != by and before > 0 and before != i + 1: Net.send(q.id, RaceMsg.EVENT, [world.session, "place", i + 1, by.name])   # overtaken on time: his line must not go on saying 1st
		if want != had: add_score(q, want - had)
		rs(q).pts = want

func _check_all_done() -> void:
	if racers().all(func(p: PlayerInfo): return _is_finished(p)): _end_race("")

static func _ordinal(n: int) -> String: return ["", "1st", "2nd", "3rd"][n] if n <= 3 else "%dth" % n
static func fmt_time(t: float) -> String:
	return "%d:%05.2f" % [int(t) / 60, fmod(t, 60.0)] if t >= 60.0 else "%.2f s" % t

func _slow_checks() -> void:
	for p: PlayerInfo in racers():
		var c := world.props.get_prop(p.vehicle) if p.vehicle != 0 else null
		if c == null or not p.alive or _is_finished(p) or rs(p).waiting: continue
		var r := rs(p)
		var dir: Vector3 = track.samples[clampi(int(r.si), 0, track.samples.size() - 1)].tan if int(r.si) >= 0 else Vector3.ZERO
		_wrong[p.id] = c.linear_velocity.dot(dir) < -2.5

# --- ready ------------------------------------------------------------------------------------------------------------------
## "I am done": a racer who is happy with the car says so, and when every racer has, the build phase ends (the clock would only keep a
## solo player waiting). The same key again takes it back.
func _sv_ready(peer: int) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or phase != Phase.BUILD or track == null or not members().has(p): return
	var r := rs(p)
	r.ready = not bool(r.get("ready", false))
	_check_ready()
	push_state()

func _check_ready() -> void:
	if phase != Phase.BUILD or time_left < 0.0: return
	var ms := members()
	if ms.is_empty() or not ms.all(func(p: PlayerInfo) -> bool: return bool(rs(p).get("ready", false))):
		if _saved_left >= 0.0: time_left = _saved_left; _saved_left = -1.0   # somebody took it back inside the last second
		return
	if _saved_left < 0.0: _saved_left = time_left
	time_left = minf(time_left, READY_GAP)   # then the phase ends: "To the grid!" and the cars on the line

func _ready_peers() -> Array:
	var out := []
	if phase == Phase.BUILD: for p: PlayerInfo in members(): if bool(rs(p).get("ready", false)): out.append(p.id)
	return out

# --- resets ----------------------------------------------------------------------------------------------------------------
func _sv_reset(peer: int) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or phase != Phase.PLAY or not go: return
	if _is_finished(p): return
	_reset_pressed(p)

func _reset_pressed(p: PlayerInfo) -> void:
	if _reset_ok(p): _respawn(p, "Back on the track", RESET_PENALTY)

## The reset has a cooldown (RESET_COOLDOWN); a press inside it is answered with the seconds left instead of being dropped without a word.
func _reset_ok(p: PlayerInfo) -> bool:
	var wait := RESET_COOLDOWN - float(Time.get_ticks_msec() - int(rs(p).last_reset)) / 1000.0
	if wait <= 0.0: return true
	Net.send(p.id, RaceMsg.EVENT, [world.session, "wait", "Reset again in %d s" % ceili(wait), wait])
	return false

## Put the car back at the last gate passed.
func _respawn(p: PlayerInfo, why: String, penalty: float) -> void:
	var r := rs(p)
	r.last_reset = Time.get_ticks_msec(); r.flip = 0.0; r.still = 0.0
	var c := chassis_of(p)
	if c == null: return
	var gi := posmod(int(r.next) - 1, maxi(1, track.gate_count()))
	if not track.closed and int(r.next) <= 1: gi = 0
	var xf := track.slot(gi, 0.0, 0.0, 1.3)
	var speed := c.linear_velocity.length()
	if speed > 16.0: ReplayServer.report(world, "race_crash", c.global_position, [p.id], "%s wiped out at %d km/h" % [p.name, roundi(speed * 3.6)])
	_place(p, c, xf)
	if penalty > 0.0 and _counts_penalty(): r.pen = float(r.pen) + penalty
	Net.send(p.id, RaceMsg.EVENT, [world.session, "reset", why, penalty])

func _counts_penalty() -> bool: return true

func left(p: PlayerInfo) -> void:
	if phase == Phase.BUILD: _check_ready.call_deferred()   # the one who held the others back may have been the one who left
	if phase == Phase.PLAY and go: _check_all_done()
	if p.vehicle != 0: world.vehicles.exit(p)

# --- ending ------------------------------------------------------------------------------------------------------------------
## Standing order: finished by time, then the rest by distance covered.
func order() -> Array:
	var ms := racers()
	ms.sort_custom(func(a: PlayerInfo, b: PlayerInfo) -> bool:
		var fa := float(rs(a).fin); var fb := float(rs(b).fin)
		if fa >= 0.0 and fb >= 0.0: return fa < fb
		if fa >= 0.0 or fb >= 0.0: return fa >= 0.0
		return float(rs(a).top) > float(rs(b).top))
	return ms

func time_up() -> void: _end_race("Time is up")

func _end_race(why: String) -> void:
	if phase != Phase.PLAY: return
	var ms := order()
	if ms.is_empty(): end_round({"title": "Nobody raced", "text": "", "winners": []}); return
	var top: PlayerInfo = ms[0]
	var res := _results(ms, why)
	if not res.has("winners"): res["winners"] = [top.id] if _is_finished(top) else []
	_records(ms)
	if ms.size() > 1 and _is_finished(ms[0]) and _is_finished(ms[1]) and float(rs(ms[1]).fin) - float(rs(ms[0]).fin) < 1.0:
		ReplayServer.report(world, "race_finish", _pos(top), [ms[0].id, ms[1].id], "Photo finish: %s by %.2f s" % [top.name, float(rs(ms[1]).fin) - float(rs(ms[0]).fin)])
	end_round(res)

func _results(ms: Array, why: String) -> Dictionary:
	var top: PlayerInfo = ms[0]
	if not _is_finished(top): return {"title": "Nobody finished", "text": why, "winners": []}
	var lines := []
	for i in mini(ms.size(), 4): lines.append("%s  %s" % [_ordinal(i + 1), ms[i].name + (" " + fmt_time(float(rs(ms[i]).fin)) if _is_finished(ms[i]) else " (did not finish)")])
	return {"title": "%s wins" % top.name, "text": "  |  ".join(lines), "winners": [top.id]}

func _records(_ms: Array) -> void: pass

func submit_best(cat: String, key: String, only_finished := false) -> void:
	var best := INF; var who: PlayerInfo = null
	for p: PlayerInfo in racers():
		var v := float(rs(p).get(key, -1.0))
		if v > 0.0 and v < best and (not only_finished or _is_finished(p)): best = v; who = p
	if who != null: Game.services.submit_record(cat, [who], best)

# --- state ---------------------------------------------------------------------------------------------------------------------
func state() -> Dictionary:
	var s := super()
	if not Net.is_server() or track == null: return s
	var order_: Array = []
	for p: PlayerInfo in order():
		var r := rs(p)
		order_.append([p.id, int(r.lap), int(r.next), float(r.fin), float(r.best_lap), float(r.best_run), float(r.lap_start), float(r.pen), p.team, int(r.runs), float(r.run_start)])
	s["race"] = {"variant": variant(), "laps": laps(), "gates": track.gate_count(), "go": go, "grid": maxf(0.0, _grid_t), "t": race_t, "order": order_, "par": track.par_lap,
		"closed": track.closed, "cut": maxf(_cut_t, 0.0), "wrong": _wrong.duplicate(), "points": POINTS_PER_PLAYER, "used": _used_map(), "ready": _ready_peers(), "extra": _extra_state()}
	s["no_hp"] = true   # nothing can hurt a racer: the hud has no health bar
	return s

func _used_map() -> Dictionary:
	var d := {}
	if _building(): for p: PlayerInfo in members(): d[p.id] = _points_used(p)
	return d

func _extra_state() -> Dictionary: return {}

func client_state(s: Dictionary) -> void:
	cs = s.get("race", {}); cs_at = Time.get_ticks_msec() / 1000.0
