extends RoundMode
## OWNER S. Slipstream (surf). Floating stages of ramps: slide, steer in the air, keep your speed, beat the clock. Movement is
## owner-authoritative through SurfDriver; the server watches the speed and energy of every player (validate_move) and
## re-simulates submitted input logs before it believes a time (SVerify). Records, ghosts, practice and spectating live in
## SClient on the clients. Messages 280-289 are declared in SurfMsg.
const SESSION_SECONDS := 600.0
const VERIFY_TICKS := 40          ## simulation ticks per physics frame spent on record verification
const ENERGY_RATE := 45.0         ## J/kg per second that strafing, jumping and ground acceleration can add
const ENERGY_CAP := 90.0
const WARM_CAP := 4.0            ## seconds of warm-up at most (the base gives 15 s to the first player of a fresh server)
const GATE_REACH := 14.0          ## a gate event is believed when the player was this close to the gate a moment ago

var course: SCourse
var records := SRecords.new()
var client: SClient
var _jobs: Array[SVerify] = []
var _asm := {}                    ## peer -> {kind, stage, total, ticks, pos, parts}
var _save_t := 0.0
var sessions_started := 0

func title() -> String: return "Slipstream"
func description() -> String: return "Surf the ramps. Keep your speed through the air, hit every gate, beat the clock."
func has_rounds() -> bool: return true
func supports_solo() -> bool: return true
func min_players() -> int: return 1
func play_seconds() -> float: return SESSION_SECONDS
func rule_can_damage(_a: PlayerInfo, _v: PlayerInfo) -> bool: return false
func rule_can_use_weapon(_p: PlayerInfo) -> bool: return false
func rule_can_edit_block(_p: PlayerInfo, _c: Vector3i, _id: int) -> bool: return false
func rule_can_spawn_prop(_p: PlayerInfo, _id: String, _pos: Vector3) -> bool: return false
func allows_spawning(_p: PlayerInfo = null) -> bool: return false
func rule_can_use_tool(_p: PlayerInfo, _t: String, _pr: Node) -> bool: return false
func rule_respawn_delay(_p: PlayerInfo) -> float: return 0.5
func rule_max_props() -> int: return 0

func setup_client() -> void:
	course = null if (world.map is SurfCustom and Net.is_remote_client()) else _course_from_map()   # a custom course comes from the server
	Net.on_client(SurfMsg.COURSE, _cl_course)
	Net.on_server(SurfMsg.EVENT, _sv_event, [Proto.I, Proto.I, Proto.I, Proto.V3], 12.0)
	Net.on_server(SurfMsg.SUBMIT, _sv_submit, [Proto.I, Proto.I, Proto.I, Proto.I, Proto.I, Proto.V3, Proto.BYTES], 30.0)
	Net.on_server(SurfMsg.CTRL, _sv_ctrl, [Proto.I, Proto.I], 8.0)
	if course != null: _make_client()

func _make_client() -> void:
	if Net.is_dedicated() or client != null: return
	client = SClient.new(); client.mode = self; client.name = "SurfClient"
	world.add_child(client)

func _cl_course(d: Array) -> void:
	if Net.is_server() or course != null: return
	course = SCourse.decode(d[0])
	if course == null: return
	course.accent = Color(0.55, 0.9, 0.5)
	SCourseView.build(world.decor, course)
	_make_client()

func _course_from_map() -> SCourse:
	if world.map is SurfBase: return (world.map as SurfBase).course()
	return null

func start() -> void:
	records.load_file()
	objective = "%s: %d stages" % [course.name, course.stage_count()] if course else "Slipstream"

## The warm-up left "Get ready" on the banner: from the first second of play it names the course again.
func play_started() -> void:
	objective = "%s: %d stages. Reach every gate" % [course.name, course.stage_count()] if course else "Slipstream"
	push_state()
func last_ten_text() -> String: return "10 seconds left in the session"
func state() -> Dictionary:
	var s := super()
	s["no_hp"] = true   # nothing can hurt a runner: the hud has no health bar
	return s

func pick_spawn(p: PlayerInfo) -> Transform3D:
	return course.start_xf(int(_st(p).stage))

func get_stage_spawns() -> Array: return range(course.stage_count()).map(func(i): return course.start_xf(i))

func joined(p: PlayerInfo) -> void:
	_st(p)
	if world.map is SurfCustom and p.id != 1: Net.send(p.id, SurfMsg.COURSE, [course.encode()])
	_send_info(p.id)

func left(p: PlayerInfo) -> void:
	_asm.erase(p.id)
	_jobs = _jobs.filter(func(j: SVerify): return j.peer != p.id)

func _st(p: PlayerInfo) -> Dictionary:
	if not p.meta.has("surf"):
		p.meta["surf"] = {"stage": 0, "practice": false, "corr": -1, "pos": Vector3.ZERO, "budget": 0.0, "credit": 0.0, "gates": 0, "far": 0}
	return p.meta["surf"]

func tick(dt: float) -> void:
	if phase == Phase.WARMUP and _counting and time_left > sc(WARM_CAP): time_left = sc(WARM_CAP); push_state()   # a time trial has nobody to wait for
	if not _jobs.is_empty():
		var j := _jobs[0]
		j.run(VERIFY_TICKS)
		if j.done(): _jobs.pop_front(); _verified(j)
	_save_t += dt
	if _save_t > 20.0: _save_t = 0.0; records.save_file()

func time_up() -> void:
	records.save_file()
	var best := records.top(course.name, course.stage_count())
	var text := "No finished runs this session."
	if not best.is_empty(): text = "Fastest: %s  %s" % [best[0].name, fmt(int(best[0].ticks))]
	else:
		var far: PlayerInfo = null
		for p: PlayerInfo in members(): if far == null or _st(p).far > _st(far).far: far = p   # the stage reached, not gate events (a retry would count again)
		if far != null and _st(far).far > 0: text = "No finished runs. Furthest: %s, %d gate%s." % [far.name, _st(far).far, "" if _st(far).far == 1 else "s"]
	end_round({"title": "Session over", "text": text, "winners": []})

static func fmt(ticks: int) -> String:
	var t := ticks / 60.0
	return "%d:%05.2f" % [int(t) / 60, fmod(t, 60.0)]

# --- validation of the live movement ---------------------------------------------------------------
## Replaces ServerPlayer.validate while Slipstream runs: legitimate surf speed up to the course limit, no teleports, no
## free energy (kinetic + potential may only grow as fast as air strafing can make it).
func validate_move(sp: Object, p: PlayerInfo, pos: Vector3, vel: Vector3, dt: float) -> String:
	if not pos.is_finite() or pos.x < -8.0 or pos.x > 136.0 or pos.z < -8.0 or pos.z > 136.0 or pos.y < -64.0 or pos.y > 120.0: return "out of bounds"
	var s := _st(p)
	var vmax := course.vmax
	if s.corr != sp.corr_id:    # the server moved this player: start counting again from here
		s.corr = sp.corr_id; s.pos = pos; s.budget = vmax * 0.4 + 6.0; s.credit = 60.0
		s.vel = vel
		return ""
	var v := vel.length()
	if v > vmax * 1.08 + 1.0: return "surf speed %.1f m/s" % v
	var pv: float = (s.vel as Vector3).length() if s.has("vel") else v
	var d := pos.distance_to(s.pos)
	# distance travelled must be explained by the claimed velocity (a position that outruns it is a teleport or a speed hack)
	var kin := maxf(course.kinetic_speed_at(clampi(int(s.stage), 0, course.stage_count() - 1), pos), course.kinetic_speed_at(clampi(int(s.stage), 0, course.stage_count() - 1), s.pos))   # a moving piece can carry the player: its speed is allowed on top, near it only
	s.budget = minf(s.budget + maxf(v, pv) * dt * 1.3 + (2.0 + kin * 1.3) * dt, 6.0 + v * 0.12 + maxf(v, pv) * maxf(dt - 0.25, 0.0) * 1.3) - d
	if s.budget < 0.0: return "step %.1f m (claimed %.1f m/s)" % [d, v]
	# energy (kinetic + potential) may only rise as fast as air strafing, a jump or ground acceleration can add it
	if s.has("vel"):
		var gain: float = 0.5 * (v * v - pv * pv) + SurfMove.GRAVITY * (pos.y - s.pos.y)
		s.credit = minf(s.credit + (ENERGY_RATE + SurfMove.GRAVITY * kin) * dt, ENERGY_CAP + SurfMove.GRAVITY * kin)
		if gain > 0.0:
			s.credit -= gain
			if s.credit < 0.0: return "energy +%.0f J/kg" % gain
	s.pos = pos; s.vel = vel
	return ""

# --- events from the clients ---------------------------------------------------------------------------
func _sv_event(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not p.alive or course == null: return
	var s := _st(p)
	var kind: int = d[0]
	var stage := clampi(d[1], 0, course.stage_count() - 1)
	var idx: int = d[2]
	var pos: Vector3 = d[3]
	var dest := Transform3D.IDENTITY
	var tele := true
	match kind:
		SurfMsg.E_GATE:
			var g: Vector3 = course.stages[stage].gate.p
			if stage != s.stage or p.position.distance_to(g) > GATE_REACH: tele = false
			else:
				s.stage = stage + 1; s.gates += 1; s.far = maxi(s.far, s.stage)
				p.score += 1; Game.push_info(p)
				dest = course.start_xf(s.stage)
				_sfx("coin", peer)
		SurfMsg.E_FALL:
			dest = course.start_xf(stage, idx if idx >= 0 and idx < course.stages[stage].cps.size() else -1)
			s.stage = stage
			p.deaths += 1; Game.push_info(p)
		SurfMsg.E_RESTART_STAGE:
			dest = course.start_xf(stage); s.stage = stage
		SurfMsg.E_RESTART_MAP:
			dest = course.start_xf(0); s.stage = 0
		SurfMsg.E_PRACTICE_LOAD:
			var bb := course.stage_bounds(stage).grow(14.0)
			if not s.practice or not bb.has_point(pos): tele = false
			else: dest = Transform3D(Basis(Vector3.UP, p.yaw), pos); s.stage = stage
		SurfMsg.E_FINISH:
			s.stage = course.stage_count() - 1; s.far = course.stage_count()
			p.score += 1; Game.push_info(p)
			Game.announce("%s finished %s" % [p.name, course.name], Color(0.5, 0.9, 1.0), 3.0)
			return
		_: return
	if not tele: dest = Transform3D(Basis(Vector3.UP, p.yaw), p.position)
	world.players.teleport(p, dest)

func _sv_ctrl(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null: return
	var s := _st(p)
	match int(d[0]):
		SurfMsg.C_PRACTICE: s.practice = d[1] != 0
		SurfMsg.C_STAGE: s.stage = clampi(d[1], 0, course.stage_count() - 1)

# --- record submissions --------------------------------------------------------------------------------------
func _sv_submit(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or course == null: return
	var kind: int = d[0]; var stage: int = d[1]; var idx: int = d[2]; var total: int = d[3]
	if kind < 0 or kind > 1 or stage < 0 or stage >= course.stage_count() or total < 1 or total > 40 or idx < 0 or idx >= total: return
	if _st(p).practice: return
	var a: Dictionary = _asm.get(peer, {})
	if idx == 0 or a.is_empty() or a.kind != kind or a.stage != stage or a.total != total:
		if idx != 0: return
		a = {"kind": kind, "stage": stage, "total": total, "ticks": d[4], "pos": d[5], "parts": {}}
		_asm[peer] = a
	a.parts[idx] = d[6]
	if a.parts.size() < total: return
	_asm.erase(peer)
	var bytes := PackedByteArray()
	for i in total:
		if not a.parts.has(i): return
		bytes.append_array(a.parts[i])
	var lg := SLog.unpack(bytes)
	if lg.is_empty(): _reject(p, "unreadable log"); return
	if _jobs.size() >= 8: _reject(p, "server busy"); return
	var j := SVerify.new(course, kind, stage, lg)
	j.peer = peer; j.uid = p.uid; j.name = p.name; j.claim_ticks = a.ticks; j.claim_pos = a.pos; j.packed = bytes
	_jobs.append(j)

func _reject(p: PlayerInfo, why: String) -> void:
	print("[surf] rejected run of %s: %s" % [p.name, why])
	Net.send(p.id, SurfMsg.INFO, [{"result": {"ok": false, "why": why}}])

func _verified(j: SVerify) -> void:
	var p: PlayerInfo = Game.players.get(j.peer)
	if not j.ok:
		print("[surf] rejected %s: %s" % [j.name, j.why])
		if p != null: Net.send(p.id, SurfMsg.INFO, [{"result": {"ok": false, "why": j.why}}])
		return
	var n := course.stage_count()
	var r := records.submit(course.name, n, j.kind, j.stage, j.uid, j.name, j.ticks, j.packed)
	print("[surf] verified %s %s %d: %s%s" % [j.name, "map" if j.kind == 0 else "stage %d" % j.stage, j.ticks, fmt(j.ticks), " (server record)" if r.wr else ""])
	if p != null:
		Net.send(p.id, SurfMsg.INFO, [{"result": {"ok": true, "kind": j.kind, "stage": j.stage, "ticks": j.ticks, "pb": r.pb, "wr": r.wr}}])
	if r.wr:
		var what := course.name if j.kind == 0 else "stage %d" % (j.stage + 1)
		Game.announce("New record: %s  %s  (%s)" % [what, fmt(j.ticks), j.name], Color(1.0, 0.85, 0.35), 4.0)
		_sfx("round_win")
		for q: PlayerInfo in members():
			_send_info(q.id)
			if j.kind == 1: Net.send(q.id, SurfMsg.REC, [j.stage, j.ticks, j.name, j.packed])
	records.save_file()

# --- info for the clients -------------------------------------------------------------------------------------
func _send_info(peer: int) -> void:
	if course == null: return
	var p: PlayerInfo = Game.players.get(peer)
	var n := course.stage_count()
	var stage_wr := []
	for i in n:
		var r = records.record(course.name, n, 1, i)
		stage_wr.append([int(r.ticks), r.name] if r != null else [0, ""])
	var mr = records.record(course.name, n, 0, 0)
	var info := {"course": course.name, "stages": n, "vmax": course.vmax, "wr_map": [int(mr.ticks), mr.name] if mr != null else [0, ""],
		"wr_stages": stage_wr, "top": records.top(course.name, n).map(func(e): return [e.name, int(e.ticks)]),
		"pb": records.pb_of(course.name, n, p.uid) if p != null else {}}
	Net.send(peer, SurfMsg.INFO, [info])
	for i in n:
		var r2 = records.record(course.name, n, 1, i)
		if r2 != null: Net.send(peer, SurfMsg.REC, [i, int(r2.ticks), r2.name, SRecords.log_of(r2)])
