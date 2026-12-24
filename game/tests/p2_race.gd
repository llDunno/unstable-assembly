extends Node
## Team P2: the race modes in one process (listen host). One script for the three versions, chosen by the mode:
## circuit (map race_ring), downhill (race_switchback), relay (race_ring). Build rules, the grid and the lights, real driving, gates
## in order, splits, laps, finishing, resets, results and records.
## ./gd run -- --host --map=race_ring --mode=racecircuit --port=32560 --no-ui --no-save --rule-scale=0.1 --race_laps=1 --test=res://tests/p2_race.gd
const T := preload("res://tests/b_util.gd")
var w: World
var m: RaceMode
var me: PlayerInfo
var tr: RaceTrack

func _ready() -> void:
	get_tree().create_timer(58.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "p2_race"))
	await get_tree().process_frame
	w = Game.world; m = w.mode as RaceMode; me = Game.players[1]; tr = m.track
	T.ok(m != null and tr != null and tr.gate_count() >= 8 and tr.pits.size() == 12, "%s on %s: %d gates, 12 pit bays, %.0f m" % [m.id, tr.title, tr.gate_count(), tr.length])
	await _build()
	await _grid()
	await _drive()
	await _retry()
	await _gates()
	await _finish()
	T.finish(get_tree(), "p2_race")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _build() -> void:
	m.solo = true
	m.force_phase(GameMode.Phase.BUILD)
	await wait(0.5)
	var c := m.chassis_of(me)
	T.ok(c != null and c.def_id == "vehicle_cart", "the build phase gives every player a cart in their bay")
	var bay := m._bay_of(me)
	T.ok(c != null and absf(c.global_position.x - bay.x) < 2.0 and absf(c.global_position.z - bay.z) < 2.0, "inside the own bay")
	# wave 8: the bare cart is swapped for another chassis (a car that works is one key away); a cart with parts on it is not
	T.ok(m.rule_can_spawn_prop(me, "vehicle_car_hatchback", bay + Vector3(2, 1, 2)) and m.chassis_of(me) == c, "another chassis is allowed over the bare cart, and the question alone takes nothing away")
	# a click the server refuses (a player stands there) must leave the builder his cart
	w.props._sv_spawn(1, ["vehicle_car_hatchback", me.position + Vector3(0, 0.9, 0), 0.0, false])
	await wait(0.2)
	c = m.chassis_of(me)
	T.ok(c != null and c.def_id == "vehicle_cart" and m._swap_old.has(1), "a chassis click that the server refuses after the rule said yes leaves the cart in the bay (%s)" % (c.def_id if c != null else "no chassis"))
	# the real request (hotbar 7, click in the bay): the bare cart goes, the hatchback comes, nothing else is left over
	w.props._sv_spawn(1, ["vehicle_car_hatchback", bay + Vector3(0, 1.0, 0.5), 0.0, false])
	await wait(0.2)
	var hb := m.chassis_of(me)
	T.ok(hb != null and hb.def_id == "vehicle_car_hatchback", "the spawn request for a hatchback in a bay with a bare cart gives the hatchback (%s)" % (hb.def_id if hb != null else "none"))
	var carts := 0
	for pr: Prop in w.props.props.values(): if pr.owner_peer == 1 and pr.def.get("vehicle", false): carts += 1
	T.ok(carts == 1, "and exactly one chassis is left (%d)" % carts)
	if hb != null: w.props.remove(hb.pid)
	m._ensure_chassis(me)
	c = m.chassis_of(me)
	T.ok(m.rule_can_spawn_prop(me, "proto_barrel_a", bay + Vector3(2, 1, 2)) and not m.rule_can_spawn_prop(me, "proto_barrel_a", bay + Vector3(30, 1, 2)), "parts only inside the bay")
	var spent := 0
	for i in 40:
		if not m.rule_can_spawn_prop(me, "proto_pallet_small", bay + Vector3(0, 1, 2)): break
		w.props.spawn("proto_pallet_small", Transform3D(Basis(), bay + Vector3(-6 + (i % 6), 1.0 + i / 6, 5)), 1); spent += 1
	T.ok(spent > 5 and spent < 40 and m._points_used(me) <= RaceMode.POINTS_PER_PLAYER, "the parts budget stops after %d pallets (%d of %d points)" % [spent, m._points_used(me), RaceMode.POINTS_PER_PLAYER])
	for pr: Prop in w.props.props.values(): if pr.def_id == "proto_pallet_small": w.props.remove(pr.pid)
	for i in 3: w.constraints.add("thruster", c.pid, 0, {"pos": Vector3(0, 0, -1), "dir": Vector3(0, 0, 1), "power": 1.0}, 1)
	T.ok(not m.rule_can_use_tool(me, "thruster", c), "three thrusters are the limit")
	T.ok(not m.rule_can_use_weapon(me) and not m.rule_can_damage(me, me), "no weapons, no damage")
	var barrel := w.props.spawn("proto_barrel_a", Transform3D(Basis(), bay + Vector3(3, 1, 3)), 1)
	w.constraints.add("weld", barrel.pid, c.pid, {"pos": c.global_position}, 1)
	T.ok(m._group(c).size() == 2, "a welded part belongs to the car's group")
	T.ok(not m.rule_can_spawn_prop(me, "vehicle_car_hatchback", bay + Vector3(2, 1, 2)) and m.chassis_of(me) == c, "a second chassis is refused while parts are welded on")
	# wave 8: ready ends the build phase early, the same key takes it back
	m._sv_ready(1)
	T.ok(m.state().race.ready == [1] and m.time_left <= RaceMode.READY_GAP + 0.01, "ready: the only racer is ready and the build clock runs out in a second (%.2f s)" % m.time_left)
	m._sv_ready(1)
	T.ok(m.state().race.ready == [] and m.time_left > RaceMode.READY_GAP + 1.0, "the same key again takes it back and gives the clock back (%.1f s)" % m.time_left)
	# a racer who arrives while everybody else is ready is waited for
	m._sv_ready(1)
	var late := PlayerInfo.new(); late.id = 41; late.name = "Late"; late.ready = true; late.alive = true; Game.players[41] = late
	m.joined(late)
	await wait(0.1)
	T.ok(m.state().race.ready == [1] and m.time_left > RaceMode.READY_GAP + 1.0, "a racer who joins while the others are ready gives the clock back (%.1f s)" % m.time_left)
	m.left(late); Game.players.erase(41); await wait(0.1)
	T.ok(m.state().race.ready == [1] and m.time_left <= RaceMode.READY_GAP + 0.01, "and when he leaves again the rest are ready and the clock runs out (%.2f s)" % m.time_left)
	m._sv_ready(1)

func _grid() -> void:
	m.force_phase(GameMode.Phase.PLAY)
	await wait(0.4)
	var c := m.chassis_of(me)
	var xf := tr.grid_slot(0)
	T.ok(c.global_position.distance_to(xf.origin) < 1.0, "the car stands on grid slot 0")
	T.ok(c.user_frozen and not m.go, "it is held while the lights count down")
	T.ok(me.vehicle == c.pid, "the driver sits in it")
	var barrel: Prop = null
	for pid: int in m._group(c): if pid != c.pid: barrel = w.props.get_prop(pid)
	T.ok(barrel != null and barrel.global_position.distance_to(c.global_position) < 5.0 and barrel.user_frozen, "and the welded part came along (%s, %.1f m)" % [str(barrel != null), barrel.global_position.distance_to(c.global_position) if barrel else -1.0])
	var t := 0.0
	while not m.go and t < 6.0: await wait(0.1); t += 0.1
	T.ok(m.go and not c.user_frozen, "GO: the car is released")

func _drive() -> void:
	var c := m.chassis_of(me)
	var sim := w.vehicles.sim_of(c)
	T.ok(sim != null, "the cart has a driving simulation")
	var start := c.global_position
	var top := 0.0
	for i in 150:
		sim.set_input(1.0, _steer(c), false)
		await get_tree().physics_frame
		top = maxf(top, c.linear_velocity.length())
	var d := c.global_position.distance_to(start)
	T.ok(d > 12.0 and top > 6.0, "driving: %.0f m in 2.5 s, top %.1f m/s" % [d, top])
	T.ok(sim.grounded > 0 and c.global_transform.basis.y.dot(Vector3.UP) > 0.9, "on its wheels")
	sim.set_input(0.0, 0.0, true)

## Wave 8, retry: the reset key to a moving car. Throttle held from the key on; counts physics frames until 2 m/s and prints it.
## (the server's own part, without the network: a listen host; tests/p2_race_net.sh has the same with a real client)
func _retry() -> void:
	var c := m.chassis_of(me)
	var sim := w.vehicles.sim_of(c)
	var r := m.rs(me)
	r.last_reset = 0
	if m.variant() == "downhill": r.waiting = true   # at the bottom: the key begins a new run
	var t0 := Time.get_ticks_msec()
	m._sv_reset(1)
	var n := 0
	var moving := -1
	while n < 240:
		sim.set_input(1.0, 0.0, false)
		await get_tree().physics_frame
		n += 1
		if moving < 0 and c.linear_velocity.length() >= 2.0: moving = n; break
	var secs := float(moving) / 60.0
	print("[p2_race] retry: key to 2 m/s in %d physics frames (%.2f s, %d ms of wall clock)" % [moving, secs, Time.get_ticks_msec() - t0])
	T.ok(moving > 0 and moving <= 120, "retry: from the reset key to moving in under 2 s (%.2f s)" % secs)
	T.ok(m.rs(me).last_reset > 0 and not m._reset_ok(me), "a second press inside the cooldown is answered, not dropped (the wait event)")
	if m.variant() == "downhill":   # the 3 s between two resets is a rule time and stays for the new run too
		r.waiting = true
		var lr := int(r.last_reset)
		m._sv_reset(1)
		T.ok(bool(r.waiting) and int(r.last_reset) == lr, "downhill: a second new run inside the 3 s is answered, not started")
		r.waiting = false
	r.last_reset = 0
	sim.set_input(0.0, 0.0, true)

## Steering towards a point 8 samples ahead on the track (positive turns left).
func _steer(c: Prop) -> float:
	var si := tr.nearest(c.global_position)
	var target := tr.samples[posmod(si + 8, tr.samples.size()) if tr.closed else mini(si + 8, tr.samples.size() - 1)].pos
	var fwd := c.global_transform.basis.z; fwd.y = 0.0
	var to := target - c.global_position; to.y = 0.0
	return clampf(fwd.signed_angle_to(to, Vector3.UP) * 1.8, -1.0, 1.0)

## Wait `secs` while holding the throttle down, so the car keeps rolling through the gate.
func _roll(secs: float) -> void:
	var c := m.chassis_of(me)
	var sim := w.vehicles.sim_of(c)
	for i in roundi(secs * 60.0):
		sim.set_input(1.0, 0.0, false)
		await get_tree().physics_frame

func _carry(gate: int, back: float) -> void:
	var c := m.chassis_of(me)
	var xf := tr.slot(gate, back, 0.0, 1.0)
	m._place(me, c, xf)
	c.linear_velocity = xf.basis.z * 14.0

func _gates() -> void:
	var r := m.rs(me)
	T.ok(int(r.next) >= 1, "the first gate to cross is gate %d" % int(r.next))
	if m.variant() == "downhill": r.next = 1
	var n := tr.gate_count()
	var order := range(1, n)
	if tr.closed: order.append(0)
	var splits := 0
	var got := []
	Net.on_client(RaceMsg.EVENT, func(d: Array): got.append(d))
	# skipping a gate does nothing
	_carry(3 if n > 4 else 2, 4.0)
	await _roll(0.6)
	T.ok(int(r.next) == 1, "a later gate does not count before the one before it")
	for gi: int in order:
		_carry(gi, 3.0)
		await _roll(1.0)
		splits += 1
	var gate_events := got.filter(func(d: Array): return d[1] == "gate").size()
	T.ok(gate_events >= order.size() - 1, "every gate sent a split to its driver (%d)" % gate_events)
	match m.variant():
		"downhill":
			T.ok(int(r.runs) == 1 and float(r.best_run) > 0.0 and bool(r.waiting), "the last gate finishes the run (%.1f s)" % float(r.best_run))
		_:
			T.ok(int(r.lap) >= 1 and float(r.best_lap) > 0.0, "a full round of gates is a lap (%.1f s)" % float(r.best_lap))

func _finish() -> void:
	var r := m.rs(me)
	match m.variant():
		"circuit":
			T.ok(m.phase == GameMode.Phase.END and m.result.get("winners", []) == [1], "one lap race: the lone racer finishes and wins: %s" % str(m.result.get("title")))
			T.ok(float(r.fin) > 0.0 and int(r.place) == 1, "placed first with %.1f s" % float(r.fin))
		"relay":
			T.ok(m.phase == GameMode.Phase.END and 1 in m.result.get("winners", []), "relay: the one-man team finishes the leg and the race ends: %s" % str(m.result.get("title")))
		"downhill":
			m._sv_reset(1); await wait(0.3)
			T.ok(not bool(r.waiting) and int(r.next) == 1, "U at the bottom starts a new run")
			m.time_up()
			T.ok(m.phase == GameMode.Phase.END and m.result.get("winners", []) == [1], "at the end the fastest run wins: %s" % str(m.result.get("title")))
	var cat := "race_run" if m.variant() == "downhill" else "race_lap"
	T.ok(Game.services.records.server.has(Records.key(Game.map_id, m.id, cat)), "the best %s went into the record book" % cat)
	var s := m.state()
	T.ok(s.has("race") and s.race.order.size() == 1 and int(s.race.gates) == tr.gate_count(), "the state carries the standings")
	T.ok(m.vote_options.size() >= 1 and m.vote_options[0][1] == m.id and Registry.maps_for(m.id).has(m.vote_options[0][0]), "the vote offers the rematch on a map that suits the mode (%s)" % str(m.vote_options[0] if not m.vote_options.is_empty() else []))
	T.ok(not m.mutator_options.is_empty() and m.mutator_options.all(func(id: String): return Mutators.is_allowed(m.id, id)), "and declared twists: %s" % str(m.mutator_options))
