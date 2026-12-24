class_name VehicleSound
extends Node
## Client listener (a child of the Sfx autoload): the sounds of vehicles, read from what VehicleManager already replicates (speed and
## driver per vehicle, my seat). Nothing in vehicles/ plays them. A running engine is two loops (a low one for rumble and a high one for
## revs) pitched by speed through four gears and mixed by load; a motorcycle has its own pair, carts and space trucks a whine.
## Starting the engine and the engine running down have one-shots; the door of my own seat is UseSound's. The vehicle I sit in (driver or
## passenger) is flat (own sound) and has a tyre loop by speed; other vehicles are positional and fall off with distance. When a vehicle
## turns from mine to not mine (or back) its loops are restarted in the other form. The door and the starter play only when the driver
## changes from nobody to somebody while I watch (`_seen`), never because a running car came into range. At most 1 + MAX_OTHERS vehicles
## sound at once, so the loops stay inside the cap. The old engine pulses of VehicleManager are switched off by `live`.
const NEAR := 70.0
const MAX_OTHERS := 2
const GEARS := [0.0, 0.16, 0.34, 0.56, 1.01]
const START_DELAY := 0.55       ## the starter turns this long before the engine catches
static var live := true
var _st := {}                  ## pid -> engine state
var _seen := {}                ## pid -> the driver I saw last, at any distance

## rpm 0..1 for a speed fraction: it climbs in each of four gears and falls back at the shift.
static func rpm_of(frac: float) -> float:
	var g := 0
	while g < 3 and frac >= GEARS[g + 1]: g += 1
	var k := clampf((frac - GEARS[g]) / (GEARS[g + 1] - GEARS[g]), 0.0, 1.0)
	return lerpf(0.3 if g > 0 else 0.05, 1.0, k)

## Which sound set a vehicle def uses: "bike", "whine" (carts, space trucks), "truck" or "car".
static func kind_of(def_id: String) -> String:
	if def_id.contains("motorcycle"): return "bike"
	if def_id.contains("cart") or def_id.contains("spacetruck"): return "whine"
	if def_id.contains("truck"): return "truck"
	return "car"

func _process(dt: float) -> void:
	var w: World = Game.world
	if w == null or w.vehicles == null or w.players == null:
		_stop_all(); _seen.clear(); return
	var cam := w.players.camera()
	if cam == null: _stop_all(); return
	var my := w.vehicles.my_pid()
	var views: Dictionary = w.vehicles._views
	var boarded := {}   # a driver got in while I watched (a car first seen at rest with a driver counts: its first state message is the first sight)
	for pid: int in views:
		var dr := int(views[pid].driver)
		if (_seen.has(pid) and int(_seen[pid]) == 0 and dr != 0) or (not _seen.has(pid) and dr != 0 and absf(float(views[pid].speed)) < 1.0): boarded[pid] = true
		_seen[pid] = dr
	for pid: int in _seen.keys(): if not views.has(pid): _seen.erase(pid)
	var cands: Array = []
	for pid: int in views:
		var v: Dictionary = views[pid]
		if int(v.driver) == 0 and pid != my: continue
		var prop := w.props.get_prop(pid)
		if prop == null or not is_instance_valid(prop): continue
		var d := prop.global_position.distance_to(cam.global_position)
		if pid == my or d < NEAR: cands.append([-1.0 if pid == my else d, pid, prop, v])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var keep := {}
	for i in mini(cands.size(), 1 + MAX_OTHERS):
		var c: Array = cands[i]
		keep[c[1]] = true
		_update(c[1], c[2], c[3], dt, c[1] == my, boarded.has(c[1]))
	for pid: int in _st.keys():
		if not keep.has(pid): _end(pid, views.has(pid) and int(views[pid].driver) == 0)   # the driver got out: the engine runs down, in range or not


func _update(pid: int, prop: Prop, v: Dictionary, dt: float, own: bool, boarded := false) -> void:
	var driven := int(v.driver) != 0
	var st: Dictionary = _st.get(pid, {})
	if st.is_empty():
		if not driven: return
		st = {"t": 0.0, "speed": absf(float(v.speed)), "acc": 0.0, "rpm": 0.0, "load": 0.0, "kind": kind_of(str(prop.def_id)), "own": own}
		_st[pid] = st
		if boarded:
			var pos := prop.global_position
			if not own: Sfx.play("veh_enter", pos)
			Sfx.play("engine_start", null if own else pos)
		else:   # a car that is already running: its loops start in tune, without a door or a starter
			st.t = START_DELAY + 0.35
			st.rpm = rpm_of(absf(float(v.speed)) / maxf(1.0, float(Registry.prop(prop.def_id).get("top_speed", 25.0))))
	elif not driven:
		_end(pid, true); return
	if bool(st.own) != own:   # I got in (or out): the loops cannot change from flat to positional, so they start again in the other form
		for s in ["lo", "hi", "w", "ty"]: Sfx.stop_loop("eng_%d_%s" % [pid, s], 0.2)
		st.own = own
	st.t += dt
	var top := maxf(1.0, float(Registry.prop(prop.def_id).get("top_speed", 25.0)))
	var spd := absf(float(v.speed))
	var prev: float = st.speed
	st.speed = lerpf(prev, spd, 1.0 - exp(-dt * 6.0))
	st.acc = lerpf(st.acc, (st.speed - prev) / maxf(dt, 0.001), 1.0 - exp(-dt * 4.0))
	var throttle := 0.0
	var driving := own and int(v.driver) == Net.my_id()   # a passenger has no pedal
	if driving and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED: throttle = maxf(Input.get_axis("back", "forward"), 0.0)
	var ld := clampf(maxf(throttle, 0.15 + st.acc / 4.0), 0.0, 1.0) if driving else clampf(0.2 + st.acc / 3.0, 0.0, 1.0)
	st.load = lerpf(st.load, ld, 1.0 - exp(-dt * 6.0))
	var goal := rpm_of(st.speed / top) if st.t > START_DELAY else 0.0
	st.rpm = lerpf(st.rpm, maxf(goal, 0.05 + 0.5 * st.load * 0.3), 1.0 - exp(-dt * 9.0))
	var fade := clampf((st.t - START_DELAY) / 0.35, 0.0, 1.0)   # the engine comes in as the starter ends
	if fade <= 0.0: return
	var pos: Variant = null if own else prop.global_position
	# the loops carry no caption of their own: another player's engine is said once a second (it was a pulse of the old engine sound before the loops)
	st.cap = float(st.get("cap", 0.0)) - dt
	if not own and st.cap <= 0.0: st.cap = 1.0; SoundTable.heard("engine", pos)
	var base := -11.0 if own else -8.0
	var r: float = st.rpm
	var kind: String = st.kind
	if kind == "whine":
		_sound_loop("eng_%d_w" % pid, "engine_whine", pos, base - 5.0 + 6.0 * st.load + linear_to_db(fade), lerpf(0.75, 1.9, r))
		_tyre(pid, own, st, dt); return
	var bike := kind == "bike"
	var f0 := 0.72 if kind == "truck" else 1.0
	var g_lo := 1.0 - 0.65 * r
	var g_hi: float = (0.12 + 0.88 * r) * (0.4 + 0.6 * st.load)
	_sound_loop("eng_%d_lo" % pid, "engine_bike_lo" if bike else "engine_lo", pos, base + linear_to_db(g_lo * fade), f0 * lerpf(0.9, 2.1, r))
	_sound_loop("eng_%d_hi" % pid, "engine_bike_hi" if bike else "engine_hi", pos, base - 2.0 + linear_to_db(maxf(g_hi, 0.02) * fade), f0 * lerpf(0.8, 1.7, r))
	_tyre(pid, own, st, dt)

func _tyre(pid: int, own: bool, st: Dictionary, _dt: float) -> void:
	if not own: return
	var k := clampf((float(st.speed) - 1.5) / 16.0, 0.0, 1.0)
	if k <= 0.0:
		Sfx.stop_loop("eng_%d_ty" % pid, 0.15); return
	_sound_loop("eng_%d_ty" % pid, "tyre_roll", null, lerpf(-34.0, -14.0, k), lerpf(0.8, 1.3, k))

## Starts or steers one loop of the engine (the sound names stand in the calls, so that the sound table can follow them).
func _sound_loop(key: String, name: String, pos: Variant, db: float, pitch: float) -> void:
	if Sfx.has_loop(key): Sfx.set_loop(key, db, pitch, pos)
	else: Sfx.start_loop(key, name, pos, db, pitch, 8.0, NEAR)

## Ends the loops of a vehicle. `stopped`: the driver left, so the engine runs down with a sound.
func _end(pid: int, stopped := false) -> void:
	var st: Dictionary = _st.get(pid, {})
	_st.erase(pid)
	for s in ["lo", "hi", "w", "ty"]: Sfx.stop_loop("eng_%d_%s" % [pid, s], 0.25)
	if stopped and not st.is_empty():
		var w: World = Game.world
		var prop: Prop = w.props.get_prop(pid) if w != null else null
		if st.own: Sfx.play("engine_stop")
		elif prop != null: Sfx.play("engine_stop", prop.global_position); Sfx.play("veh_exit", prop.global_position)

func _stop_all() -> void:
	for pid: int in _st.keys(): _end(pid)
