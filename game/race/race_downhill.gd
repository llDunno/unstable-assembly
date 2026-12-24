class_name RaceDownhill
extends RaceMode
## Team P2. Downhill Dash: a one-way run from the plateau to the foot of the hill, in the car you built. Everybody starts at once;
## at the bottom (or before the first gate) Backspace (race_reset) puts you back on the grid for a new run, and the fastest run of the session counts
## (a reset in the middle of a run puts you back at the last gate and adds seconds). The round lasts the whole PLAY time.
func title() -> String: return "Downhill Dash"
func description() -> String: return "A one-way run down the hill in the car you built: hairpins, a jump, a barrel slalom, a narrow bridge. Fastest run wins."
func variant() -> String: return "downhill"
func build_seconds() -> float: return 100.0
func play_seconds() -> float: return 300.0
func _go_text() -> String: return "Downhill: the fastest run wins. Run again after every finish"

func _on_run(p: PlayerInfo, r: Dictionary, t: float) -> void:
	if float(r.best_run) == t and racers().size() > 1: Game.announce("%s: %s" % [p.name, fmt_time(t)], Color(0.6, 1, 0.7), 1.8)

## At the bottom or before the first gate the reset key begins a new run; in the middle of one it puts you back at the last gate.
func _reset_pressed(p: PlayerInfo) -> void:
	var r := rs(p)
	if bool(r.waiting) or int(r.next) <= 1:
		if _reset_ok(p): _new_run(p)   # the 3 s between resets stays, as in the base game
	else: super(p)

func _new_run(p: PlayerInfo) -> void:
	var r := rs(p)
	var c := chassis_of(p)
	if c == null: return
	r.next = 1; r.run_start = race_t; r.pen = 0.0; r.splits = []; r.flip = 0.0; r.still = 0.0; r.prev = Vector3.INF; r.si = -1; r.top = 0.0; r.waiting = false
	r.last_reset = Time.get_ticks_msec()
	_place(p, c, track.grid_slot(posmod(int(r.bay), 12)))
	Net.send(p.id, RaceMsg.EVENT, [world.session, "newrun", int(r.runs) + 1, 0.0])

func _results(ms: Array, _why: String) -> Dictionary:
	var by := ms.filter(func(p: PlayerInfo): return float(rs(p).best_run) > 0.0)
	if by.is_empty(): return {"title": "Nobody got down", "text": "", "winners": []}
	by.sort_custom(func(a: PlayerInfo, b: PlayerInfo): return float(rs(a).best_run) < float(rs(b).best_run))
	var lines := []
	for i in mini(by.size(), 4): lines.append("%s  %s %s" % [_ordinal(i + 1), by[i].name, fmt_time(float(rs(by[i]).best_run))])
	return {"title": "%s wins" % by[0].name, "text": "Fastest run.  " + "  |  ".join(lines), "winners": [by[0].id]}

func _records(_ms: Array) -> void: submit_best("race_run", "best_run")

func order() -> Array:
	var ms := racers()
	ms.sort_custom(func(a: PlayerInfo, b: PlayerInfo) -> bool:
		var ba := float(rs(a).best_run); var bb := float(rs(b).best_run)
		if ba > 0.0 and bb > 0.0: return ba < bb
		if ba > 0.0 or bb > 0.0: return ba > 0.0
		return float(rs(a).top) > float(rs(b).top))
	return ms
