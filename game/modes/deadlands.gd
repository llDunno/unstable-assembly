extends RoundMode
## OWNER Y. Deadlands: scavenging survival against zombies on the Wasteland, in runs of 12 minutes of day and 4 minutes of
## night (host option deadlands_days loops several days; deadlands_pvp turns player damage on). By day the dead wander and
## you loot by building type, eat, drink, craft and board up a shelter with planks (Q-less: plank blocks, doors, gravity-gun
## props). Noise draws them: gunshots, sprinting, doors, hard prop impacts and the noisemaker you craft. At night hordes hunt
## you and bash barricades; fires give light. Win by ESCAPE: repair the truck (Car Battery + Spark Plugs + a keg of fuel, E at the
## truck, drive out the east road), or by SIGNAL: wire the radio tower (Radio Crystal + Coax Cable + fuel, E at the console, then
## hold the tower 45 seconds), or by living through the last night. Dead players drop their gear and return from camp while the
## shared respawns last. Messages 230-239 (YMsg).
const DAY_LEN := 720.0
const NIGHT_LEN := 240.0
const CYCLE := 960.0
const RADIO_SECONDS := 45.0
const FIRE_SECONDS := 180.0
const TRUCK := "vehicle_truck_green"
const FUEL := "dungeon_keg"
const TRUCK_PARTS := ["key:car_battery", "key:spark_plugs"]
const RADIO_PARTS := ["key:radio_crystal", "key:coax_cable"]
const PART_SPOTS := {"key:car_battery": ["gas", "garage"], "key:spark_plugs": ["store", "farm"], "key:radio_crystal": ["medical", "crash"], "key:coax_cable": ["industrial", "house"]}
const NIGHT_KINDS := [["walker", 45], ["runner", 25], ["crawler", 10], ["brute", 8], ["climber", 12]]
const DAY_KINDS := [["walker", 70], ["crawler", 15], ["runner", 10], ["brute", 5]]

var common: YCommon
var lazy: YLazy                   ## streamed worlds: loot and props wait for a player to come near (YLazy)
var streamed := false
var rng := RandomNumberGenerator.new()
var started := false
var days := 1
var pvp := false
var clock := 0.0                  ## design seconds since the run began
var day := 1
var night := false
var reserves := 0
var surv := {}                    ## peer -> YSurvival state
var truck_pid := 0
var truck_have := {}              ## part -> true
var truck_fuel := false
var radio_have := {}
var radio_fuel := false
var radio_left := -1.0            ## design seconds of broadcast left, -1 = not broadcasting
var _radio_away := 0.0
var _radio_burst := 0.0
var _kegs := {}                   ## prop id -> true
var _fires := {}                  ## id -> {"pos": Vector3, "until": float (clock)}
var _fire_id := 0
var _noisemakers: Array = []
var _seen := {}                   ## uid -> true: players that already count in the respawn pool
var _pending := {}                ## peers waiting to respawn
var _dawn_kills: Array = []       ## [npc id, clock when it burns]
var _acc := {"surv": 0.0, "stats": 0.0, "clock": 0.0, "idle": 0.0, "horde": 0.0, "fire": 0.0, "check": 0.0, "noise": 0.0, "kegs": 0.0}
var _last_pos := {}
var _over_t := 0.0
# client
var hud: YHud
var fx: YFx
var daynight: YDayNight
var _cs := {}
var _clock_c := 0.0
var _clock_at := 0
var _stats := [90.0, 90.0, 0, 0]
var _stats_seen := false   ## the first survival stats arrived: until then "Respawns left: 0" would be a wrong number

func title() -> String: return "Deadlands"
func go_text() -> String: return "Day 1"   # instead of GO!
const OBJECTIVE := "Escape: repair the truck or wire the radio"
func description() -> String: return "Scavenge by day, hold a shelter at night, and escape: repair the truck or wire the radio tower."
func min_players() -> int: return 1
func supports_solo() -> bool: return false
func play_seconds() -> float: return CYCLE * days
func uses_ammo() -> bool: return true
func drops_items() -> bool: return true

# --- setup ----------------------------------------------------------------------------------------------------------------------
func setup_client() -> void:
	days = clampi(int(Config.sv("deadlands_days", 1)), 1, 7)
	pvp = bool(Config.sv("deadlands_pvp", false))
	common = YCommon.new(self)
	Net.on_client(YMsg.STATS, _cl_stats)
	Net.on_client(YMsg.CLOCK, _cl_clock)
	Net.on_client(YMsg.EVT, _cl_evt)
	Net.on_server(YMsg.CMD, _sv_cmd, [Proto.S, Proto.S], 10.0)
	if not Net.is_dedicated():
		YHud.ensure_actions()
		fx = YFx.new(); world.add_child(fx)
		hud = YHud.new(self, "deadlands"); world.add_child(hud)
		daynight = YDayNight.new(); add_child(daynight)

func start() -> void:
	rng.seed = int(Config.sv("seed", randi())) + 11
	streamed = world.voxels.streaming
	lazy = YLazy.new(world)
	common.load_doors(true)
	world.items.used.connect(_on_used)
	world.npcs.hit_player.connect(_on_zombie_hit)
	world.props.prop_removed.connect(func(pr: Prop): _kegs.erase(pr.pid))
	objective = OBJECTIVE

# --- rules ------------------------------------------------------------------------------------------------------------------------
func rule_can_edit_block(p: PlayerInfo, cell: Vector3i, id: int) -> bool: return started and phase == Phase.PLAY and common.can_edit(p, cell, id)
func rule_can_spawn_prop(_p: PlayerInfo, _prop_id: String, _pos: Vector3) -> bool: return false
func allows_spawning(_p: PlayerInfo = null) -> bool: return false
func rule_can_use_tool(_p: PlayerInfo, tool: String, _prop: Node) -> bool: return tool in ["gravgun", "weld"]
func rule_can_use_weapon(_p: PlayerInfo) -> bool: return phase != Phase.END
func rule_can_noclip(_p: PlayerInfo) -> bool: return false
func rule_loadout(p: PlayerInfo) -> Array: return world.items.hotbar_items(p)
func rule_can_damage(att: PlayerInfo, vic: PlayerInfo) -> bool:
	if phase != Phase.PLAY or not started: return false
	return att == null or pvp or att.id == vic.id
func rule_respawn_delay(p: PlayerInfo) -> float:
	if reserves <= 0 or phase != Phase.PLAY: return -1.0
	reserves -= 1; _pending[p.id] = true
	return sc(12.0)

# --- players ----------------------------------------------------------------------------------------------------------------------------
## A new life looks towards the truck: the first picture of the world holds the goal, not the back of a hill.
func pick_spawn(p: PlayerInfo) -> Transform3D:
	var t := super(p)
	var pts: Array = world.map.points("truck")
	return MapUtil.face(t.origin, pts[0]) if not pts.is_empty() else t

func joined(p: PlayerInfo) -> void:
	if started:
		surv[p.id] = YSurvival.fresh()
		if not _seen.has(p.uid): reserves += 1          # a new face brings a respawn, coming back does not
		_seen[p.uid] = true
		for id: int in _fires: Net.send(p.id, YMsg.EVT, ["fire", id, _fires[id].pos, sc(float(_fires[id].until) - clock)])
		Net.send(p.id, YMsg.CLOCK, [clock, day, night])

func spawned(p: PlayerInfo) -> void:
	common.adopt(p)
	_pending.erase(p.id)
	if not started or phase != Phase.PLAY: return
	if p.meta.get("kit", false):
		world.items.clear(p)
		world.items.give(p, "weapon:bat", 1); world.items.give(p, "heal:bandage", 1)
	else: _kit(p)
	surv[p.id] = YSurvival.fresh()
	_last_pos.erase(p.id)

func _kit(p: PlayerInfo) -> void:
	world.items.clear(p)
	for item: String in ["weapon:bat", "tool:gravgun"]: world.items.give(p, item, 1)
	world.items.give(p, "heal:bandage", 2); world.items.give(p, "drink:bottle", 1); world.items.give(p, "food:can", 1)
	p.meta["kit"] = true

func killed(_vic: PlayerInfo, _att: PlayerInfo, _cause: String) -> void:
	if started and phase == Phase.PLAY: _check_over()

func left(p: PlayerInfo) -> void:
	surv.erase(p.id); common.forget(p.id); _pending.erase(p.id); _last_pos.erase(p.id)
	if started and phase == Phase.PLAY: _check_over()

func _on_used(p: PlayerInfo, item: String) -> void:
	var s: Dictionary = surv.get(p.id, {})
	if s.is_empty(): return
	match item:
		"food:can": YSurvival.eat(s)
		"drink:bottle": YSurvival.drink(s)
		"heal:bandage", "heal:medkit": YSurvival.bandage(s)

func _on_zombie_hit(_n: Npc, p: PlayerInfo, _damage: int) -> void:
	var s: Dictionary = surv.get(p.id, {})
	if not s.is_empty() and YSurvival.wound(s, rng.randf()): announce_to(p, "You are bleeding: use a bandage", Color(1.0, 0.4, 0.35), 2.5)

# --- run flow ---------------------------------------------------------------------------------------------------------------------------
func play_started() -> void:
	started = true; clock = 0.0; day = 1; night = false; radio_left = -1.0
	reserves = 2 + members().size()
	for p: PlayerInfo in members(): _seen[p.uid] = true
	truck_have.clear(); truck_fuel = false; radio_have.clear(); radio_fuel = false; _kegs.clear(); _fires.clear(); _noisemakers.clear(); _dawn_kills.clear()
	world.items.clear_ground(); world.npcs.clear(); lazy.clear()
	common.load_doors(true)
	_scatter(0.62)
	_place_objectives()
	for p: PlayerInfo in members():
		_kit(p); surv[p.id] = YSurvival.fresh()
	_topup_idle(true)
	var cars := ["vehicle_car_sedan", "vehicle_car_hatchback", "vehicle_car_stationwagon", "vehicle_motorcycle"]
	var vp: Array = world.map.points("vehicles")
	for i in mini(4, vp.size()):
		world.props.spawn(cars[i % cars.size()], Transform3D(Basis(Vector3.UP, rng.randf() * TAU), (vp[i] as Vector3) + Vector3(0, 0.4, 0)), 0, false)
	Net.broadcast(YMsg.CLOCK, [0.0, 1, false])
	objective = OBJECTIVE
	push_state()

## Loot of the map's loot points. In a streamed world the roll is made now and the item appears when a player comes near.
func _scatter(chance: float) -> void:
	if not streamed:
		YLoot.scatter(world, rng, chance, false)
		return
	if lazy.pending() > 240: return
	for kind: String in YLoot.KINDS:
		for p: Vector3 in world.map.points("loot:" + kind):
			if rng.randf() <= chance: lazy.add_roll(p, kind, rng)

func _place_objectives() -> void:
	var tp: Vector3 = world.map.points("truck")[0]
	truck_pid = 0
	if streamed: lazy.add_prop(tp + Vector3(0, 1.0, 0), TRUCK, PI * 0.5, func(pr: Prop) -> void: truck_pid = pr.pid; push_state(), true)
	else:
		var tr := world.props.spawn(TRUCK, Transform3D(Basis(Vector3.UP, PI * 0.5), tp + Vector3(0, 1.0, 0)), 0, false)
		if tr != null: truck_pid = tr.pid
	var spots := {}
	for part: String in PART_SPOTS:
		var kinds: Array = PART_SPOTS[part]
		var pts: Array = world.map.points("loot:" + str(kinds[rng.randi() % kinds.size()]))
		if pts.is_empty(): continue
		var at: Vector3 = pts[rng.randi() % pts.size()]
		if streamed: lazy.add_item(at + Vector3(0, 0.3, 0), part, 1)
		else: world.items.drop(part, 1, at + Vector3(0, 0.3, 0))
		spots[part] = at
	for kind: String in ["gas", "industrial"]:
		var pts: Array = world.map.points("loot:" + kind)
		if pts.is_empty(): continue
		var at: Vector3 = pts[rng.randi() % pts.size()]
		if streamed: lazy.add_prop(at, FUEL, rng.randf() * TAU, func(pr: Prop) -> void: _kegs[pr.pid] = true)
		else:
			var keg := world.props.spawn(FUEL, MapUtil.prop_xf(FUEL, at, rng.randf() * TAU), 0, false)
			if keg != null: _kegs[keg.pid] = true

func tick(dt: float) -> void:
	if phase == Phase.END or not started or phase != Phase.PLAY: return
	clock += dt / Config.rule_scale
	var tod := fmod(clock, CYCLE)
	var is_night := tod >= DAY_LEN
	var new_day := int(clock / CYCLE) + 1
	if is_night and not night: _night_begins()
	if not is_night and (night or new_day != day): _dawn(new_day)
	night = is_night
	common.sync_hotbars(dt); common.noise_tick(dt)
	if streamed: lazy.tick(dt)
	_acc.surv += dt
	if _acc.surv >= sc(0.5): _survival_tick(_acc.surv / Config.rule_scale); _acc.surv = 0.0
	_acc.stats += dt
	if _acc.stats >= 0.5: _acc.stats = 0.0; _send_stats()
	_acc.clock += dt
	if _acc.clock >= 1.0: _acc.clock = 0.0; Net.broadcast(YMsg.CLOCK, [clock, day, night])
	_acc.idle += dt
	if _acc.idle >= 3.0: _acc.idle = 0.0; _topup_idle(false)
	if night: _horde_tick(dt)
	_fire_tick(dt)
	_acc.kegs += dt
	if _acc.kegs >= 0.5: _acc.kegs = 0.0; _objective_tick()
	_dawn_tick()
	_over_t -= dt
	if _over_t <= 0.0: _over_t = 1.0; _check_over()

func _night_begins() -> void:
	Game.announce("Night falls", Color(0.6, 0.7, 1.0), 3.0)
	_sfx("countdown")
	for n: Npc in world.npcs.list(): if n.idle: n.idle = false      # the dead are restless at night
	_acc.horde = 0.0
	push_state()

func _dawn(new_day: int) -> void:
	day = new_day
	Game.announce("Dawn: day %d" % day, Color(1.0, 0.9, 0.55), 3.0)
	_sfx("round_start")
	for n: Npc in world.npcs.list():
		if not n.idle: _dawn_kills.append([n.nid, clock + rng.randf() * 10.0])
	_scatter(0.3)
	for p: PlayerInfo in living(): world.combat.heal(p, 20)
	push_state()

func _dawn_tick() -> void:
	if _dawn_kills.is_empty(): return
	for e: Array in _dawn_kills.duplicate():
		if clock < float(e[1]): continue
		_dawn_kills.erase(e)
		var n := world.npcs.get_npc(int(e[0]))
		if n != null: n.take_damage(99999.0, 0)

# --- survival ----------------------------------------------------------------------------------------------------------------------------
func _survival_tick(design_dt: float) -> void:
	for p: PlayerInfo in living():
		var s: Dictionary = surv.get(p.id, {})
		if s.is_empty(): continue
		var sp := world.players.server_player(p.id)
		var sprinting: bool = sp != null and sp.sprint
		var dh := YSurvival.step(s, design_dt, sprinting, p.health)
		if dh < 0: common.hurt(p, -dh, "hunger" if s.bleed <= 0.0 else "bleeding")
		elif dh > 0: world.combat.heal(p, dh)
		var last: Vector3 = _last_pos.get(p.id, p.position)
		_last_pos[p.id] = p.position
		if sprinting and Vector2(p.position.x - last.x, p.position.z - last.z).length() > 0.3: world.npcs.noise(p.position, 13.0)
		if p.vehicle != 0: world.npcs.noise(p.position, 26.0)      # engines are loud

func _send_stats() -> void:
	for p: PlayerInfo in members():
		var s: Dictionary = surv.get(p.id, {})
		if s.is_empty(): continue
		Net.send(p.id, YMsg.STATS, [s.food, s.water, 1 if s.bleed > 0.0 else 0, reserves])

# --- zombies ------------------------------------------------------------------------------------------------------------------------------
func _pick_kind(table: Array) -> String:
	var total := 0
	for e: Array in table: total += int(e[1])
	var x := rng.randi() % total
	for e: Array in table:
		x -= int(e[1])
		if x < 0: return e[0]
	return "walker"

func _far_point(min_dist: float) -> Vector3:
	if streamed:   # around a player, on loaded ground, never nearer than min_dist to anybody
		var who := living()
		if who.is_empty(): return Vector3.ZERO
		var at: Vector3 = world.npcs.find_spawn(who[rng.randi() % who.size()].position, maxf(min_dist, 22.0), maxf(min_dist, 22.0) + 36.0)
		return at if at != Vector3.INF else Vector3.ZERO
	var pts: Array = world.map.points("zombies")
	pts.shuffle()
	for p: Vector3 in pts:
		var ok := true
		for q: PlayerInfo in living(): if q.position.distance_to(p) < min_dist: ok = false; break
		if ok: return p
	return Vector3.ZERO

func _topup_idle(initial: bool) -> void:
	if night: return
	var target := (10 + 6 * members().size()) if streamed else (16 + 2 * members().size())
	var have := 0
	for n: Npc in world.npcs.list(): if n.idle: have += 1
	var need := target - have
	if not initial: need = mini(need, 2)
	for i in maxi(need, 0):
		var p := _far_point(0.0 if initial else 28.0)
		if p == Vector3.ZERO: break
		world.npcs.spawn(_pick_kind(DAY_KINDS), p + Vector3(0, 0.2, 0), {"idle": true})

func _horde_tick(dt: float) -> void:
	_acc.horde -= dt
	if _acc.horde > 0.0: return
	_acc.horde = sc(9.0)
	var n_players := maxi(living().size(), 1)
	var cap := mini(40 + 8 * n_players, 120)
	if world.npcs.count() >= cap: return
	var group := 2 + int(n_players * 0.8) + int(clock / CYCLE)
	var at := _far_point(30.0)
	if at == Vector3.ZERO: return
	for i in group:
		var off := Vector3(rng.randf_range(-2.5, 2.5), 0.2, rng.randf_range(-2.5, 2.5))
		var z := world.npcs.spawn(_pick_kind(NIGHT_KINDS), at + off, {"breaks": true})
		if z != null: z.meta["horde"] = true

func burst_at(pos: Vector3, count: int) -> void:
	for i in count:
		var z := world.npcs.spawn(_pick_kind(NIGHT_KINDS), pos + Vector3(rng.randf_range(-3, 3), 0.2, rng.randf_range(-3, 3)), {"breaks": true})
		if z != null: z.meta["horde"] = true

# --- fire and crafting --------------------------------------------------------------------------------------------------------------------
func _fire_tick(dt: float) -> void:
	_acc.fire += dt
	if _acc.fire < sc(2.5): return
	_acc.fire = 0.0
	for id: int in _fires.keys():
		if clock >= float(_fires[id].until): _fires.erase(id); Net.broadcast(YMsg.EVT, ["fire_end", id, Vector3.ZERO, 0.0]); continue
		for p: PlayerInfo in living():
			if p.position.distance_to(_fires[id].pos) < 4.5 and p.health < 100: world.combat.heal(p, 2)
	for nm: Dictionary in _noisemakers.duplicate():
		world.npcs.noise(nm.pos, 48.0)
		if clock >= float(nm.until): _noisemakers.erase(nm)

func make_fire(pos: Vector3) -> int:
	_fire_id += 1
	if _fires.size() >= 6:
		var oldest: int = _fires.keys()[0]
		_fires.erase(oldest); Net.broadcast(YMsg.EVT, ["fire_end", oldest, Vector3.ZERO, 0.0])
	_fires[_fire_id] = {"pos": pos, "until": clock + FIRE_SECONDS}
	Net.broadcast(YMsg.EVT, ["fire", _fire_id, pos, sc(FIRE_SECONDS)])
	return _fire_id

const COSTS := {"campfire": {"mat:plank": 4}, "bandage": {"mat:scrap": 2}, "noisemaker": {"mat:scrap": 2, "food:can": 1}, "weld": {"mat:scrap": 3}}

func _sv_cmd(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not p.alive or not started or phase != Phase.PLAY or d[0] != "craft" or not COSTS.has(d[1]): return
	craft(p, d[1])

func craft(p: PlayerInfo, recipe: String) -> bool:
	var cost: Dictionary = COSTS[recipe]
	for item: String in cost: if world.items.count_of(p, item) < int(cost[item]): announce_to(p, "Missing materials", Color(1, 0.5, 0.4), 1.5); return false
	var ahead := p.position + world.players.look(p) * Vector3(1, 0, 1) * 1.3
	for item: String in cost: world.items.take(p, item, int(cost[item]))
	match recipe:
		"campfire": make_fire(ahead)
		"bandage": world.items.give(p, "heal:bandage", 2)
		"weld": world.items.give(p, "tool:weld", 1)
		"noisemaker":
			_noisemakers.append({"pos": ahead, "until": clock + 18.0})
			Net.broadcast(YMsg.EVT, ["beep", 0, ahead, 0.0])
	_sfx("spawn", p.id)
	announce_to(p, "Crafted: %s" % recipe, Color(0.7, 1.0, 0.6), 1.5)
	return true

# --- objectives -------------------------------------------------------------------------------------------------------------------------------
func on_use(p: PlayerInfo, hit: Dictionary) -> bool:
	if not started or phase != Phase.PLAY: return false
	var radio: Vector3 = world.map.points("radio")[0]
	if common.use_door(hit): return true
	if p.position.distance_to(radio) < 4.5: return _use_radio(p)
	if hit.get("kind", "") == "prop" and int(hit.ref) == truck_pid and truck_pid != 0: return _use_truck(p)
	return false

func truck_ready() -> bool: return truck_fuel and TRUCK_PARTS.all(func(k: String) -> bool: return truck_have.has(k))
func radio_ready() -> bool: return radio_fuel and RADIO_PARTS.all(func(k: String) -> bool: return radio_have.has(k))

func _use_truck(p: PlayerInfo) -> bool:
	if truck_ready(): return false
	for part: String in TRUCK_PARTS:
		if not truck_have.has(part) and world.items.take(p, part, 1): truck_have[part] = true; announce_to(p, "%s fitted" % ItemDefs.display_name(part), Color(0.7, 1.0, 0.6), 2.0)
	if truck_ready(): _truck_fixed()
	else: announce_to(p, "Truck needs: %s" % ", ".join(_missing_truck()), Color(1.0, 0.8, 0.4), 3.0)
	push_state()
	return true

func _missing_truck() -> Array:
	var m := []
	for part: String in TRUCK_PARTS: if not truck_have.has(part): m.append(ItemDefs.display_name(part))
	if not truck_fuel: m.append("a keg of fuel (carry it here)")
	return m

func _truck_fixed() -> void:
	Game.announce("The truck starts! Drive out through the east road", Color(0.5, 1.0, 0.6), 4.0)
	_sfx("engine")
	var tr: Prop = world.props.get_prop(truck_pid)
	if tr != null:
		world.npcs.noise(tr.global_position, 70.0)
		burst_at(_far_point(25.0), 4 + members().size())

func _use_radio(p: PlayerInfo) -> bool:
	for part: String in RADIO_PARTS:
		if not radio_have.has(part) and world.items.take(p, part, 1): radio_have[part] = true; announce_to(p, "%s wired in" % ItemDefs.display_name(part), Color(0.7, 1.0, 0.6), 2.0)
	if radio_ready() and radio_left < 0.0:
		radio_left = RADIO_SECONDS; _radio_away = 0.0
		Game.announce("Broadcasting! Hold the tower for %d s" % int(RADIO_SECONDS), Color(1.0, 0.85, 0.4), 4.0)
		_sfx("round_start")
	elif not radio_ready():
		var m := []
		for part: String in RADIO_PARTS: if not radio_have.has(part): m.append(ItemDefs.display_name(part))
		if not radio_fuel: m.append("a keg of fuel for the generator")
		announce_to(p, "Radio needs: %s" % ", ".join(m), Color(1.0, 0.8, 0.4), 3.0)
	push_state()
	return true

func _objective_tick() -> void:
	# kegs carried next to the truck or the radio feed them
	var radio: Vector3 = world.map.points("radio")[0]
	var tr: Prop = world.props.get_prop(truck_pid)
	for pid: int in _kegs.keys():
		var k: Prop = world.props.get_prop(pid)
		if k == null: _kegs.erase(pid); continue
		if tr != null and not truck_fuel and k.global_position.distance_to(tr.global_position) < 5.0 and k.held_by == 0:
			truck_fuel = true; world.props.set_user_frozen(k, true); _kegs.erase(pid)       # it stays by the truck, frozen, as the loaded fuel
			Game.announce("Fuel loaded into the truck", Color(0.7, 1.0, 0.6), 2.5)
			if truck_ready(): _truck_fixed()
			push_state()
		elif not radio_fuel and k.global_position.distance_to(radio) < 6.0 and k.held_by == 0:
			radio_fuel = true; world.props.set_user_frozen(k, true); _kegs.erase(pid)
			Game.announce("Generator fuelled", Color(0.7, 1.0, 0.6), 2.5)
			push_state()
	# radio broadcast
	if radio_left >= 0.0:
		var near := living().filter(func(q: PlayerInfo) -> bool: return q.position.distance_to(radio) < 30.0)
		radio_left -= 0.5 / Config.rule_scale
		_radio_away = 0.0 if not near.is_empty() else _radio_away + 0.5 / Config.rule_scale
		_radio_burst -= 0.5 / Config.rule_scale
		if _radio_burst <= 0.0:
			_radio_burst = 6.0
			burst_at(radio + Vector3(rng.randf_range(-20, 20), 0, rng.randf_range(-20, 20)), 2 + members().size() / 2)
		if _radio_away > 12.0:
			radio_left = -1.0; Game.announce("Signal lost: nobody was at the tower", Color(1, 0.5, 0.4), 3.0)
		elif radio_left <= 0.0: _win_radio(near)
		push_state()
	# truck escape
	if tr != null and truck_ready():
		var ex: Vector3 = world.map.points("exit")[0]
		if Vector2(tr.global_position.x - ex.x, tr.global_position.z - ex.z).length() < 9.0:
			var crew := living().filter(func(q: PlayerInfo) -> bool: return q.vehicle == truck_pid or q.position.distance_to(tr.global_position) < 20.0)
			if not crew.is_empty() and living().any(func(q: PlayerInfo) -> bool: return q.vehicle == truck_pid):
				end_round({"title": "Escaped!", "text": "The truck rolled out through the east road", "winners": crew.map(func(q: PlayerInfo) -> int: return q.id)})

func _win_radio(near: Array) -> void:
	end_round({"title": "Rescued!", "text": "The broadcast was heard", "winners": near.map(func(q: PlayerInfo) -> int: return q.id)})

func _check_over() -> void:
	if not started or phase != Phase.PLAY: return
	if living().is_empty() and _pending.is_empty() and not members().is_empty():
		end_round({"title": "Overrun", "text": "The dead took the valley", "winners": []})

func time_up() -> void:
	if phase != Phase.PLAY: return
	var live := living()
	if live.is_empty(): end_round({"title": "Overrun", "text": "The dead took the valley", "winners": []})
	else: end_round({"title": "Survivors", "text": "You lived through %d day%s, but nobody got away" % [days, "" if days == 1 else "s"], "winners": live.map(func(q: PlayerInfo) -> int: return q.id), "quiet": true})

func on_block_changed(cell: Vector3i, _old: int, new_id: int, by: int) -> void:
	common.block_changed(cell, new_id)
	if by != 0 and Net.is_server() and started: world.npcs.noise(Vector3(cell) + Vector3(0.5, 0.5, 0.5), 12.0)

# --- state ---------------------------------------------------------------------------------------------------------------------------------------
func state() -> Dictionary:
	var s := super()
	s["dl"] = {"started": started, "day": day, "days": days, "night": night, "clock": clock, "truck": truck_pid, "truck_have": truck_have.keys(), "truck_fuel": truck_fuel,
		"radio_have": radio_have.keys(), "radio_fuel": radio_fuel, "radio_left": radio_left, "reserves": reserves, "scale": Config.rule_scale, "pvp": pvp}
	return s

func client_state(s: Dictionary) -> void:
	_cs = s.get("dl", {})
	if not _cs.is_empty():
		_clock_c = float(_cs.clock); _clock_at = Time.get_ticks_msec()

func clock_now() -> float:
	return _clock_c + float(Time.get_ticks_msec() - _clock_at) / 1000.0 / Config.rule_scale

func _process(_dt: float) -> void:
	if daynight == null or _cs.is_empty(): return
	if daynight.gfx == null and world != null: daynight.attach(world)
	if daynight.gfx != null: daynight.set_time(clock_now() if bool(_cs.get("started", false)) else 200.0)

func hud_info() -> Dictionary:
	var info := {"markers": [], "zones": [], "lines": [], "squad": [], "bars": [], "started": false}
	if _cs.is_empty(): return info
	var t := clock_now()
	var tod := fmod(t, CYCLE)
	var left := (DAY_LEN - tod) if tod < DAY_LEN else (CYCLE - tod)
	info["zone_text"] = ("Day %d   Night ends in %d:%02d" if tod >= DAY_LEN else "Day %d   Dusk in %d:%02d") % [int(t / CYCLE) + 1, int(left) / 60, int(left) % 60]
	info["zone_color"] = Color(0.65, 0.75, 1.0) if tod >= DAY_LEN else Color(1.0, 0.9, 0.6)
	info["bars"] = [["Food", float(_stats[0]) / 100.0, Color(0.85, 0.65, 0.25)], ["Water", float(_stats[1]) / 100.0, Color(0.3, 0.6, 0.95)]]
	var st := "Bleeding: use a bandage" if int(_stats[2]) == 1 else ("Starving" if float(_stats[0]) <= 0.0 else ("Dehydrated" if float(_stats[1]) <= 0.0 else ""))
	info["status"] = st
	var th: Array = _cs.truck_have; var rh: Array = _cs.radio_have
	var lines: Array = [{"h": "Repair the truck"}, {"t": "Car battery", "ok": th.has("key:car_battery"), "sub": "garage or gas station"}, {"t": "Spark plugs", "ok": th.has("key:spark_plugs"), "sub": "shop or farm"},
		{"t": "Fuel", "ok": bool(_cs.truck_fuel), "sub": "keg at the gas station or warehouse"},
		{"h": "Or wire the radio"}, {"t": "Crystal", "ok": rh.has("key:radio_crystal"), "sub": "clinic or crash site"}, {"t": "Cable", "ok": rh.has("key:coax_cable"), "sub": "warehouse or house"}, {"t": "Fuel", "ok": bool(_cs.radio_fuel), "sub": "keg for the generator"}]
	if _stats_seen: lines.append("Respawns left: %d" % int(_stats[3]))
	if float(_cs.radio_left) >= 0.0: lines.append("BROADCASTING  %d s" % ceili(float(_cs.radio_left)))
	info["lines"] = lines
	var w := Game.world
	if w != null and int(_cs.truck) != 0:
		var tr: Prop = w.props.get_prop(int(_cs.truck))
		if tr != null: info.markers.append({"p": tr.global_position, "k": "square", "c": Color(1.0, 0.85, 0.3), "compass": true, "name": "Truck"})
	if int(_cs.truck) == 0 and w != null and w.voxels.streaming:   # streamed worlds: the truck is placed once somebody has come near its park
		info.markers.append({"p": w.map.points("truck")[0], "k": "square", "c": Color(1.0, 0.85, 0.3), "compass": true, "name": "Truck"})
	info.markers.append({"p": w.map.points("radio")[0], "k": "ring", "c": Color(0.5, 0.9, 1.0), "compass": true, "name": "Radio"})
	info.markers.append({"p": w.map.points("exit")[0], "k": "ring", "c": Color(0.5, 1.0, 0.5), "compass": true, "name": "Exit"})
	for q: Vector3 in w.map.points("poi"): info.markers.append({"p": q, "k": "dot", "c": Color(1, 1, 1, 0.8)})
	for id: int in _cl_fires: info.markers.append({"p": _cl_fires[id], "k": "dot", "c": Color(1.0, 0.55, 0.2)})
	return info

var _cl_fires := {}

func _cl_stats(d: Array) -> void: _stats = d; _stats_seen = true

func _cl_clock(d: Array) -> void:
	_clock_c = float(d[0]); _clock_at = Time.get_ticks_msec()

func _exit_tree() -> void:
	YCommon.release_handlers([YMsg.STATS, YMsg.CLOCK, YMsg.EVT])

func _cl_evt(d: Array) -> void:
	if fx == null: return
	match d[0]:
		"fire": fx.fire(int(d[1]), d[2], float(d[3])); _cl_fires[int(d[1])] = d[2]
		"fire_end": fx.end_fire(int(d[1])); _cl_fires.erase(int(d[1]))
		"beep": Sfx.play("tool", d[2])
