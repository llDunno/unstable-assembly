class_name RaceRelay
extends RaceMode
## Team P2. Relay Rally: two teams, one lap of the circuit per runner. The first runner of each team starts on the grid; when a runner
## crosses the line the baton passes: their car goes back to the pit lane, the next teammate's car is on the line and released. The
## team time runs from the lights to the last runner across the line (plus reset penalties). Alone you run one lap against the par.
const PIT_LAT := 11.0
var _active := {}                    ## team -> peer of the runner on the track
var _legs_done := {}                 ## team -> legs finished
var _team_fin := {}                  ## team -> finishing time
var _team_dnf := {}                  ## team -> true: nobody was left to drive the leg
var _team_order: Array[int] = []     ## teams in the order they finished

func title() -> String: return "Relay Rally"
func description() -> String: return "Two teams, one lap each runner, one baton: pass the line and your teammate's car takes over."
func variant() -> String: return "relay"
func uses_teams() -> bool: return true
func play_seconds() -> float: return 420.0
func _go_text() -> String: return "Relay: one lap each"

func joined(p: PlayerInfo) -> void:
	super(p)
	var a := members(1).filter(func(o: PlayerInfo): return o != p).size()
	var b := members(2).filter(func(o: PlayerInfo): return o != p).size()
	Game.set_team(p, 1 if a <= b else 2)

func team_runners(t: int) -> Array:
	var ms := members(t)
	ms.sort_custom(func(a: PlayerInfo, b: PlayerInfo): return a.id < b.id)
	return ms

func _grid_order() -> Array:
	_active.clear(); _legs_done.clear(); _team_fin.clear(); _team_order.clear(); _team_dnf.clear()
	var out := []
	for t in [1, 2]:
		var rn := team_runners(t)
		if rn.is_empty(): continue
		_active[t] = rn[0].id; _legs_done[t] = 0
		out.append(rn[0])
	return out

func _after_grid() -> void:
	for t: int in _active.keys():
		var rn := team_runners(t)
		for j in range(1, rn.size()): _to_pit(rn[j], j)

func _to_pit(p: PlayerInfo, j: int) -> void:
	var r := _reset_state(p)
	r.waiting = true
	var c := _ensure_chassis_any(p)
	if c == null: return
	_place(p, c, track.slot(0, 8.0 + 5.0 * float(j), PIT_LAT))
	_hold(c, true)

func _holds(p: PlayerInfo) -> bool: return _active.get(p.team, 0) == p.id
## Someone who arrives (or respawns) while the relay runs: the active runner goes back on the track, a team that had nobody on the
## grid gets its first runner, the rest wait in the pit lane for the baton.
func _late_start(p: PlayerInfo) -> void:
	var t := p.team
	if _active.get(t, 0) == p.id: _respawn(p, "Back on the track", RESET_PENALTY)
	elif not _active.has(t) and not _team_dnf.has(t) and not _team_fin.has(t):
		_active[t] = p.id; _legs_done[t] = 0
		super(p)
	else: _to_pit(p, 3)

func _late_grid(p: PlayerInfo) -> void:
	var t := p.team
	if not _active.has(t) and not _team_dnf.has(t): _active[t] = p.id; _legs_done[t] = 0
	if _active.get(t, 0) == p.id: _to_grid(p, 0)
	else: _to_pit(p, 3)

func _check_all_done() -> void:
	if racers().all(func(p: PlayerInfo): return _is_finished(p) or _team_dnf.has(p.team)): _end_race("")

func _on_lap(p: PlayerInfo, r: Dictionary, _t: float) -> void:
	var t := p.team
	_legs_done[t] = int(_legs_done.get(t, 0)) + 1
	team_scores[t] = int(_legs_done[t])
	var rn := team_runners(t)
	var idx := rn.find(p)
	var nxt: PlayerInfo = null
	for k in range(idx + 1, rn.size()): if rn[k].alive: nxt = rn[k]; break
	if nxt == null:
		_team_done(t)
		return
	_baton(p, nxt)

func _baton(from: PlayerInfo, to: PlayerInfo) -> void:
	var t := from.team
	var fr := rs(from)
	fr.waiting = true
	var c_from := chassis_of(from)
	if c_from != null: _place(from, c_from, track.slot(0, 8.0, PIT_LAT)); _hold(c_from, true)
	var r := _reset_state(to)
	r.lap_start = race_t
	var c_to := _ensure_chassis_any(to)
	_hold(c_to, true)
	_place(to, c_to, track.slot(0, 1.5, 0.0))
	_hold(c_to, false)
	_active[t] = to.id
	ReplayServer.report(world, "relay_pass", c_to.global_position, [from.id, to.id], "%s hands over to %s" % [from.name, to.name])
	Game.announce("%s takes over for %s" % [to.name, PlayerInfo.TEAM_NAMES[t]], PlayerInfo.TEAM_COLORS[t], 2.0)
	push_state()

func _team_done(t: int) -> void:
	var pen := 0.0
	for p: PlayerInfo in members(t): pen += float(rs(p).pen)
	var total := race_t + pen
	_team_fin[t] = total
	_team_order.append(t)
	for p: PlayerInfo in members(t):
		var r := rs(p)
		r.fin = total; r.place = _team_order.size(); r.waiting = true
		_finished.append(p.id)
		if int(r.place) <= PLACE_POINTS.size(): add_score(p, PLACE_POINTS[int(r.place) - 1])
		Net.send(p.id, RaceMsg.EVENT, [world.session, "finish", int(r.place), total])
	Game.announce("%s team is home: %s" % [PlayerInfo.TEAM_NAMES[t], fmt_time(total)], PlayerInfo.TEAM_COLORS[t], 2.5)
	if _team_order.size() == 1 and _active.size() > 1: _cut_t = sc(FINISH_WINDOW)
	_check_all_done()

func left(p: PlayerInfo) -> void:
	var t := p.team
	if phase == Phase.PLAY and not go and _active.get(t, 0) == p.id:   # the lights are not out yet: the next runner takes the grid slot
		var nx := team_runners(t).filter(func(o: PlayerInfo): return o != p and o.alive)
		if nx.is_empty(): _team_dnf[t] = true; _active.erase(t)
		else: _active[t] = nx[0].id; _to_grid(nx[0], 0)
	if phase == Phase.PLAY and go and _active.get(t, 0) == p.id and not _team_fin.has(t):
		var rn := team_runners(t).filter(func(o: PlayerInfo): return o != p and o.alive and not _is_finished(o) and int(rs(o).lap) == 0 and bool(rs(o).waiting))
		if rn.is_empty():
			_team_dnf[t] = true; _active.erase(t)   # nobody can take the baton: no finish, no place, no record
			Game.announce("%s team has no runner left" % PlayerInfo.TEAM_NAMES[t], PlayerInfo.TEAM_COLORS[t], 2.0)
		else: _baton(p, rn[0])
	super(p)

func _results(ms: Array, _why: String) -> Dictionary:
	if _team_order.is_empty(): return {"title": "Nobody finished", "text": "", "winners": []}
	var w: int = _team_order[0]
	var lines := []
	for i in _team_order.size(): lines.append("%s  %s %s" % [_ordinal(i + 1), PlayerInfo.TEAM_NAMES[_team_order[i]], fmt_time(float(_team_fin[_team_order[i]]))])
	return {"title": "%s team wins" % PlayerInfo.TEAM_NAMES[w], "text": "  |  ".join(lines), "winners": members(w).map(func(p: PlayerInfo): return p.id)}

func _records(ms: Array) -> void:
	submit_best("race_lap", "best_lap")
	if not _team_order.is_empty():
		var t: int = _team_order[0]
		Game.services.submit_record("race_total", members(t), float(_team_fin[t]))

func order() -> Array:
	var ms := racers()
	var key := func(p: PlayerInfo) -> float:
		if _team_fin.has(p.team): return -1000000.0 + float(_team_fin[p.team])
		return -float(int(_legs_done.get(p.team, 0))) * 10000.0 - float(rs(p).top) * 0.0
	ms.sort_custom(func(a: PlayerInfo, b: PlayerInfo) -> bool:
		var ka: float = key.call(a); var kb: float = key.call(b)
		if ka != kb: return ka < kb
		if a.team != b.team: return a.team < b.team
		return a.id < b.id)
	return ms

func _extra_state() -> Dictionary:
	var t := []
	for team: int in _active.keys(): t.append([team, _active[team], int(_legs_done.get(team, 0)), team_runners(team).size(), float(_team_fin.get(team, -1.0))])
	return {"teams": t}
