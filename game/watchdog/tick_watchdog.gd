class_name TickWatchdog
extends Node
## OWNER P3. The server tick watchdog (docs/LOOP_AND_CLIPS.md 2.5). A world member (`world.watchdog`), server only.
## It watches how long the physics step takes. When the slowest tenth of the steps in the last two seconds are slower than
## `watchdog_ms` (server.cfg [server], default 24 ms; a smooth step is 16.7 ms) for three seconds, it looks for the cause and takes the
## biggest one in hand, in fair steps six seconds apart:
##   1 tell the owner and the admins, in plain words, what is slow and what will happen next
##   2 ease it: put the bodies to sleep, run the chips half as often, give the simulation half its budget
##   3 calm it: hold the bodies still, run the chips a quarter as often on a smaller budget, a fifth of the budget for the simulation
##   4 hold it (chips and simulation only): stop the chips, pause the simulation
## It never deletes anything: bodies are only slept or held, chips keep their code and state, the simulation only defers work. When the
## steps have been smooth for twenty seconds it gives the steps back one at a time, the last one first. Causes it knows: a machine of
## welded parts, loose props, the chips of one player, water, fire, falling sand, the factory (belts and machines) and falling debris. Admin command: /watchdog [on|off|release].
signal reported(kind: String, text: String, owner: int)   ## a report was made (admins and the owner are told; tests read this)
const WINDOW := 120              ## steps kept (two seconds)
const CHECK := 0.5               ## seconds between looks
const TRIGGER := 3.0             ## seconds of slow steps before the first report
const STEP_WAIT := 6.0           ## seconds between two steps
const RECOVER_AFTER := 20.0      ## seconds of smooth steps before a step is given back
const RESAY_AFTER := 300.0       ## seconds before the same thing is announced again to the same people
const BASE_MS := 0.6             ## what the server needs for itself, never blamed on anybody
const WARMUP := 10.0             ## seconds after the world starts in which nothing is measured: loading the map, building the first machines and the first frames cost far more than a step ever does
const MAX_LEVEL := {"contraption": 3, "props": 3, "chips": 4, "water": 4, "fire": 4, "sand": 4, "factory": 4, "debris": 4}

var world: World
var enabled := true
var slow_ms := 24.0
var calm_ms := 16.0
var manual_ms := -1.0            ## tests: a step time to use instead of the real one (negative = measure)
var calm := {}                   ## key -> {kind, owner, label, level, pids, chips, held: {pid: true}, slept: {}, stopped: {}}
var p90 := 0.0                   ## slowest tenth of the recent steps, in ms
var log: Array[String] = []      ## the last reports
var clock := 0.0
var _ring := PackedFloat32Array()
var _acc := 0.0
var _slow_for := 0.0
var _smooth_for := 0.0
var _last_step := -99.0
var _idle_said := -99.0
var _win_start := 0
var _last_entry := 0             ## ticks_usec at the start of the previous step (live measuring)
var _warm := false               ## the warm-up is over and the ring holds real steps only
var _chip_ms := {}               ## chip pid -> milliseconds per step, smoothed
var _sim_ms := 0.0
var _fac_ms := 0.0               ## milliseconds a step the factory (belts, machines, farms, Anchors) uses, smoothed
var _deb_ms := 0.0               ## milliseconds a step the debris searches use, smoothed
var _memory := {}                ## key -> {level, until, said}: what a thing was calmed to before it was given back (no flapping)
var _relapses := 0               ## times the load came back after a release; each one doubles the wait before the next release

func setup(w: World) -> void:
	world = w
	enabled = Net.is_server() and bool(Config.sv("watchdog", true))
	slow_ms = float(Config.sv("watchdog_ms", 24.0))
	calm_ms = minf(16.0, slow_ms * 0.7)
	set_physics_process(Net.is_server())
	_win_start = Time.get_ticks_usec()

func _physics_process(dt: float) -> void:
	if not enabled or world == null: return
	var now := Time.get_ticks_usec()
	var gap := float(now - _last_entry) / 1000.0 if _last_entry > 0 else 0.0
	_last_entry = now
	clock += dt
	if clock < WARMUP:              # start-up spikes (loading, the first frames, shader compiles) are not a slow server: only the costs are read
		_acc += dt
		if _acc >= CHECK: _acc -= CHECK; _measure()
		return
	if not _warm:
		_warm = true; _ring.clear(); _acc = 0.0; _slow_for = 0.0; _smooth_for = 0.0
		return
	if manual_ms >= 0.0: feed(manual_ms)
	else:
		# The engine's number is the slowest step of the last whole second, held for the whole second: one hitch would fill a tenth of the
		# window sixty times over. The time since the previous step began is also an upper limit for this one (a step that took 30 ms is
		# followed by a wait of at least 30 ms), so a step counts only as long as both numbers say it was slow. A step that came right after a
		# stall (a long frame, a window that was not drawn) is not slow: the stall is in the gap, not in the step.
		var worst := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		feed(minf(worst, gap) if gap > 0.0 else 0.0)
	_acc += dt
	if _acc >= CHECK: _acc -= CHECK; _evaluate(CHECK)

## One step took `ms`.
func feed(ms: float) -> void:
	_ring.append(ms)
	if _ring.size() > WINDOW: _ring.remove_at(0)

## Tests and tools: runs `seconds` of steps that each take `ms`, without waiting.
func advance(seconds: float, ms: float) -> void:
	for i in roundi(seconds * 60.0):
		feed(ms); clock += 1.0 / 60.0; _acc += 1.0 / 60.0
		if _acc >= CHECK: _acc -= CHECK; _evaluate(CHECK)

func _p90() -> float:
	if _ring.is_empty(): return 0.0
	var s := _ring.duplicate(); s.sort()
	return s[mini(s.size() - 1, int(s.size() * 0.9))]

func _evaluate(dt: float) -> void:
	_measure()
	p90 = _p90()
	var slow := p90 > slow_ms
	if slow: _slow_for += dt; _smooth_for = 0.0
	elif p90 <= calm_ms: _smooth_for += dt; _slow_for = 0.0
	else: _slow_for = 0.0
	if slow and _slow_for >= TRIGGER and clock - _last_step >= STEP_WAIT: _step_up()
	elif _smooth_for >= RECOVER_AFTER * (1 << mini(_relapses, 3)) and not calm.is_empty(): _step_down()

## Reads what the chips and the simulation cost since the last look, smoothed.
func _measure() -> void:
	var now := Time.get_ticks_usec()
	var window := float(now - _win_start) / 1000000.0
	if window < 0.4: return
	var frames := window * 60.0
	for pid: int in world.logic.gadgets:
		var g: Gadget = world.logic.gadgets[pid]
		if g.kind != "chip": continue
		var ms := float(g.cost_us) / 1000.0 / frames
		g.cost_us = 0
		_chip_ms[pid] = lerpf(float(_chip_ms.get(pid, ms)), ms, 0.5)
	for pid: int in _chip_ms.keys(): if not world.logic.gadgets.has(pid): _chip_ms.erase(pid)
	_sim_ms = lerpf(_sim_ms, float(world.sim.tick_us) / 1000.0 / 6.0, 0.5)   # a simulation step runs every sixth frame
	if world.factory != null:
		_fac_ms = lerpf(_fac_ms, float(world.factory.cost_us) / 1000.0 / frames, 0.5); world.factory.cost_us = 0
	if world.debris != null:
		_deb_ms = lerpf(_deb_ms, float(world.debris.cost_us) / 1000.0 / frames + 0.02 * float(world.debris.bodies.size()), 0.5); world.debris.cost_us = 0
	_win_start = now

# --- finding the cause ------------------------------------------------------------------------------------
func _name_of(peer: int) -> String:
	var p: PlayerInfo = Game.players.get(peer)
	return p.name if p != null else ("somebody who left" if peer > 0 else "the map")

## The loads, biggest first: [{key, kind, owner, label, ms, pids, chips}]. `ms` is a share of the measured step time.
func diagnose() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var total := maxf(p90, 0.1)
	var by_owner := {}
	var chips_total := 0.0
	for pid: int in _chip_ms:
		var g: Gadget = world.logic.gadgets.get(pid)
		if g == null or g.state != Gadget.S_RUN or float(_chip_ms[pid]) < 0.005: continue
		var rec: Dictionary = by_owner.get_or_add(g.owner, {"ms": 0.0, "chips": []})
		rec.ms += float(_chip_ms[pid]); rec.chips.append(pid)
		chips_total += float(_chip_ms[pid])
	for owner: int in by_owner:
		var rec: Dictionary = by_owner[owner]
		out.append({"key": "chips:%d" % owner, "kind": "chips", "owner": owner, "ms": rec.ms, "pids": [], "chips": rec.chips,
			"label": "%s's %d chip%s" % [_name_of(owner), rec.chips.size(), "" if rec.chips.size() == 1 else "s"]})
	var sim := world.sim
	var row: Array = sim.load_now.get("row", [0, 0, 0, 0, 0, 0, 0])
	var shares := {"fire": float(row[0]) / CellSim.FIRE_CAP, "water": float(row[1]) / CellSim.WATER_CAP, "sand": float(row[2]) / CellSim.FALL_CAP}
	var share_sum := 0.0
	for k: String in shares: share_sum += shares[k]
	if share_sum > 0.0:
		var labels := {"fire": "The fire (%d cells burning)" % int(row[0]), "water": "The water (%d moves a step)" % int(row[1]), "sand": "The falling sand and gravel (%d blocks a step)" % int(row[2])}
		for k: String in shares:
			if shares[k] > 0.0: out.append({"key": "sim:" + k, "kind": k, "owner": 0, "ms": _sim_ms * shares[k] / share_sum, "pids": [], "chips": [], "label": labels[k]})
	if world.factory != null and _fac_ms > 0.05 and world.factory.machines.size() + world.factory.sim.belts.size() > 0:
		out.append({"key": "factory", "kind": "factory", "owner": 0, "ms": _fac_ms, "pids": [], "chips": [],
			"label": "The factory (%d machines, %d belts)" % [world.factory.machines.size(), world.factory.sim.belts.size()]})
	if world.debris != null and _deb_ms > 0.05:
		out.append({"key": "debris", "kind": "debris", "owner": 0, "ms": _deb_ms, "pids": [], "chips": [],
			"label": "The falling debris (%d bodies, %d blocks)" % [world.debris.bodies.size(), world.debris.cells_live]})
	var physics := maxf(0.0, total - BASE_MS - chips_total - _sim_ms - _fac_ms - _deb_ms)
	var groups := _awake_groups()
	var weight_sum := 0.0
	for g: Dictionary in groups: weight_sum += g.weight
	for g: Dictionary in groups:
		g["ms"] = physics * g.weight / maxf(weight_sum, 0.001)
		out.append(g)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.ms > b.ms)
	return out

## The awake bodies of the world as machines (welded or hinged groups with at least four parts or three joints) and loose props per owner.
func _awake_groups() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen := {}
	var loose := {}
	for pid: int in world.props.awake_ids():
		if seen.has(pid): continue
		var p := world.props.get_prop(pid)
		if p == null or p.held_by != 0 or p.freeze: continue
		var group: Array = world.constraints.connected_props(pid)
		var occupied := false
		for q: int in group:
			var qp := world.props.get_prop(q)
			if qp != null and (_occupied(qp) or _keep_awake(qp)): occupied = true
		if occupied:
			for q: int in group: seen[q] = true     # a machine somebody is riding in is never held; it is the last thing to blame
			continue
		var live: Array = []
		var joints := 0
		for q: int in group:
			seen[q] = true
			var o := world.props.get_prop(q)
			if o != null and not o.freeze: live.append(q)
			joints += world.constraints.constraints_of(q).size()
		joints /= 2
		var owner := p.owner_peer
		if group.size() >= 4 or joints >= 3:
			var first: int = group.min()
			out.append({"key": "machine:%d:%d" % [owner, first], "kind": "contraption", "owner": owner, "weight": float(live.size() + 2 * joints), "pids": live, "chips": [],
				"label": "%s's machine of %d parts" % [_name_of(owner), group.size()]})
		else:
			var rec: Dictionary = loose.get_or_add(owner, {"pids": [], "weight": 0.0})
			rec.pids.append_array(live); rec.weight += float(live.size())
	for owner: int in loose:
		var rec: Dictionary = loose[owner]
		out.append({"key": "props:%d" % owner, "kind": "props", "owner": owner, "weight": rec.weight, "pids": rec.pids, "chips": [],
			"label": "%d loose props that belong to %s" % [rec.pids.size(), _name_of(owner)]})
	return out

## A prop a mode needs to keep moving (the Rolling Fortress truck): never blamed, never slept, never held.
static func _keep_awake(p: Prop) -> bool: return p != null and p.has_meta("keep_awake")

func _occupied(p: Prop) -> bool:
	for i in world.vehicles.seats_of(p).size(): if world.vehicles.occupant(p, i) != 0: return true
	return false

# --- the steps ------------------------------------------------------------------------------------------------------
func _step_up() -> void:
	for c: Dictionary in diagnose():
		var st: Dictionary = calm.get(c.key, {})
		var level := int(st.get("level", 0))
		if level >= int(MAX_LEVEL[c.kind]): continue
		if st.is_empty():
			st = {"kind": c.kind, "owner": c.owner, "label": c.label, "level": 0, "pids": [], "chips": [], "held": {}, "stopped": {}}
			calm[c.key] = st
		st.label = c.label
		for pid in c.pids: if pid not in st.pids: st.pids.append(pid)
		for pid in c.chips: if pid not in st.chips: st.chips.append(pid)
		var mem: Dictionary = _memory.get(c.key, {})
		if not mem.is_empty() and clock > float(mem.until): _memory.erase(c.key); mem = {}
		if not mem.is_empty() and level < int(mem.level):
			# it came back right after a release: go straight back to where it was, and say it only now and then
			_set_level(st, int(mem.level))
			_last_step = clock
			_relapses += 1
			var quiet := clock - float(mem.said) < RESAY_AFTER
			if quiet:
				log.append("%s is held again (step %d)." % [_cap(st.label), st.level]); if log.size() > 20: log.remove_at(0)
			else:
				mem.said = clock
				_report_up(st, c)
			return
		_set_level(st, level + 1)
		_last_step = clock
		if not mem.is_empty(): mem.said = clock
		_report_up(st, c)
		return
	_last_step = clock
	if clock - _idle_said > 120.0:
		_idle_said = clock
		_say("watchdog", "The server is still slow (%.0f ms a step) but everything that could be eased already is. Nothing was deleted." % p90, 0)

func _step_down() -> void:
	var best_key := ""
	var best := 0
	for k: String in calm: if int(calm[k].level) > best: best = int(calm[k].level); best_key = k
	if best_key == "": return
	var st: Dictionary = calm[best_key]
	var mem: Dictionary = _memory.get_or_add(best_key, {"level": best, "until": 0.0, "said": -999.0})
	mem.level = maxi(int(mem.level), best); mem.until = clock + 300.0
	_set_level(st, best - 1)
	_smooth_for = RECOVER_AFTER * (1 << mini(_relapses, 3)) - 8.0     # the next step back follows soon if it stays smooth
	if int(st.level) <= 0:
		calm.erase(best_key)
		var text := "%s is back to normal." % _cap(st.label) + (" The server is calm again." if calm.is_empty() else "")
		if _relapses == 0: _say("calm", text, st.owner)       # after a relapse the all-clear would only repeat itself
		else: log.append(text)
	elif _relapses == 0:
		_say("calm", "%s eased one step back: %s" % [_cap(st.label), _what(st.kind, int(st.level))], st.owner)

## Brings a calmed thing to `level` (0 = fully released); idempotent in both directions.
func _set_level(st: Dictionary, level: int) -> void:
	st.level = level
	match str(st.kind):
		"contraption", "props": _set_bodies(st, level)
		"chips": _set_chips(st, level)
		"factory": _set_factory(st, level)
		"debris": _set_debris(st, level)
		_: _set_sim(st, level)

func _set_bodies(st: Dictionary, level: int) -> void:
	for pid: int in st.pids:
		var p := world.props.get_prop(pid)
		if p == null or not is_instance_valid(p) or _keep_awake(p): continue
		if level >= 3:
			if not p.freeze and not p.user_frozen and p.held_by == 0:
				p.linear_velocity = Vector3.ZERO; p.angular_velocity = Vector3.ZERO
				p.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC; p.freeze = true
				st.held[pid] = true
		else:
			if st.held.has(pid) and not p.user_frozen:
				p.freeze = false; p.sleeping = level == 2
			st.held.erase(pid)
			if level == 2 and not p.freeze and p.held_by == 0: p.sleeping = true

func _set_chips(st: Dictionary, level: int) -> void:
	var lm := world.logic
	for pid: int in st.chips:
		var g: Gadget = lm.gadgets.get(pid)
		if g == null: continue
		g.scratch["slow"] = 4 if level >= 3 else (2 if level == 2 else 1)
		if level >= 3: g.scratch["cap_ops"] = 5000; g.scratch["cap_ops_second"] = 50000
		elif not g.scratch.get("league", false): g.scratch.erase("cap_ops"); g.scratch.erase("cap_ops_second")
		if level >= 4:
			if g.state == Gadget.S_RUN: st.stopped[pid] = true; g.scratch["wd_stopped"] = true; lm.stop_chip(g)
		elif st.stopped.has(pid):
			st.stopped.erase(pid); g.scratch.erase("wd_stopped")
			if g.state == Gadget.S_STOPPED and g.code != "": lm.upload_code(g, g.code)
		if level < 1: g.scratch.erase("slow")

## The factory runs every second, fifth frame and not at all: belts and machines keep their items and state, they only wait.
func _set_factory(_st: Dictionary, level: int) -> void:
	var fm := world.factory
	if fm == null: return
	fm.throttle = 1.0 if level <= 1 else (0.5 if level == 2 else 0.2)
	fm.paused = level >= 4

## Debris: searches for loose pieces run every second, fifth step and not at all. Bodies in the air keep falling and nothing is dropped.
func _set_debris(_st: Dictionary, level: int) -> void:
	var d := world.debris
	if d == null: return
	d.throttle = 1.0 if level <= 1 else (0.5 if level == 2 else 0.2)
	d.paused = level >= 4

func _set_sim(st: Dictionary, level: int) -> void:
	var sim := world.sim
	sim.throttle = 1.0 if level <= 1 else (0.5 if level == 2 else 0.2)
	if level >= 4 and not sim.frozen: st.held["paused"] = true; sim.set_frozen(true, "the watchdog")
	elif level < 4 and st.held.has("paused"):
		st.held.erase("paused"); sim.set_frozen(false, "the watchdog")
	if level <= 0: sim.throttle = 1.0

## Gives everything back at once.
func release_all() -> void:
	for k: String in calm.keys(): _set_level(calm[k], 0)
	calm.clear(); _memory.clear(); _relapses = 0
	_slow_for = 0.0

# --- words ------------------------------------------------------------------------------------------------------------
static func _cap(s: String) -> String: return s.substr(0, 1).to_upper() + s.substr(1) if s != "" else s

func _what(kind: String, level: int) -> String:
	match kind:
		"contraption", "props":
			return "it is asleep and wakes when something touches it." if level == 2 else ("it is held still until the server is calm." if level >= 3 else "it is only reported, nothing is held.")
		"chips":
			return {1: "they are only reported, nothing is held.", 2: "they run half as often.", 3: "they run a quarter as often and on a smaller instruction budget.", 4: "they are stopped (their code is kept: open a chip and start it again)."}.get(level, "")
		_:
			return {1: "it is only reported, nothing is held.", 2: "it works at half speed.", 3: "it works at a fifth of its speed.", 4: "it is paused."}.get(level, "")

func _report_up(st: Dictionary, c: Dictionary) -> void:
	var lvl := int(st.level)
	var text := ""
	if lvl == 1:
		var next: String = {"contraption": "put to sleep", "props": "put to sleep", "chips": "run half as often", "water": "slowed down", "fire": "slowed down", "sand": "slowed down", "factory": "slowed down", "debris": "slowed down"}[st.kind]
		var hint: String = {"contraption": "Fewer moving parts help.", "props": "Fewer loose props help.", "chips": "Lighter chip programs help.", "water": "Less water at once helps.", "fire": "Less fire at once helps.", "sand": "Less falling sand at once helps.", "factory": "Fewer machines and belts at once, or an Anchor only where it is needed, help.", "debris": "Smaller cuts and fewer hanging structures help."}[st.kind]
		text = "The server is running slowly: a step takes %.0f ms where 17 is smooth. The biggest load is %s. If it stays slow it will be %s. Nothing is deleted. %s" % [p90, st.label, next, hint]
	else:
		text = "%s: %s Still slow (%.0f ms a step). Nothing was deleted; it is released when the server is calm again." % [_cap(st.label), _cap(_what(st.kind, lvl)), p90]
	_say("watchdog", text, st.owner)

## Tells the admins (chat) and the owner (chat and a notice), prints it, and emits `reported`.
func _say(kind: String, text: String, owner: int) -> void:
	print("[watchdog] ", text)
	log.append(text)
	if log.size() > 20: log.remove_at(0)
	reported.emit(kind, text, owner)
	if world == null or not Net.is_server(): return
	var told := {}
	for p: PlayerInfo in Game.players.values():
		if p.admin or (p.id == 1 and not Net.is_dedicated()) or p.id == owner:
			Net.send(p.id, Services.CHAT_MSG, ["", text, Services.ERROR]); told[p.id] = true
	if owner > 0 and told.has(owner) and world.ping != null: world.ping.notify(owner, text.substr(0, 180))

func admin_command(arg: String) -> String:
	match arg.strip_edges().to_lower():
		"off": enabled = false; release_all(); return "The tick watchdog is off. Everything it held was released."
		"on": enabled = true; return "The tick watchdog is on."
		"release": release_all(); return "Everything the watchdog held was released."
	var held: Array = []
	for k: String in calm: held.append("%s (step %d)" % [calm[k].label, calm[k].level])
	return "Tick watchdog %s. Steps take %.1f ms (slow above %.0f). %s" % ["on" if enabled else "off", p90, slow_ms, ("Eased: " + ", ".join(held)) if not held.is_empty() else "Nothing is eased."]
