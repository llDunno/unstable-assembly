extends RoundMode
## OWNER Y. Last Zone: last squad standing on the Wasteland (also Meadow). Everyone glides in from the sky, loots for tiers of
## guns and armour, and a zone shrinks in announced stages (damage outside it that armour cannot soak). Squads of 1 to 4 (host
## option lastzone_squad, 0 = automatic); one player alone gets a practice match against raiders. Supply crates fall as physical
## props and can be opened for the best loot. COMEBACK: the first player of a squad who falls rides the next supply drop back
## in ("Drop Rider"): everyone sees the crate fall and knows who is on it, so landing is a fight. Matches run about 6 to 8
## minutes. Out players spectate (E, LMB or the arrow buttons switch). Messages 230-239 (YMsg).
const STAGES := [   ## wait, shrink (design seconds), end radius, damage per second outside
	{"wait": 60.0, "shrink": 40.0, "r": 62.0, "dmg": 1},
	{"wait": 45.0, "shrink": 35.0, "r": 40.0, "dmg": 2},
	{"wait": 40.0, "shrink": 30.0, "r": 24.0, "dmg": 4},
	{"wait": 35.0, "shrink": 25.0, "r": 11.0, "dmg": 7},
	{"wait": 25.0, "shrink": 20.0, "r": 2.5, "dmg": 12}]
const DROP_SECONDS := 25.0
const START_RADIUS := 96.0
const COLLAPSE_DAMAGE := 30
const LATE_JOIN := 40.0
const COMEBACK_LAST_STAGE := 2       ## no comeback once this stage (0 based) has begun
const VEHICLES := ["vehicle_car_sedan", "vehicle_car_hatchback", "vehicle_car_stationwagon", "vehicle_car_taxi", "vehicle_motorcycle", "vehicle_truck_green"]
const STASH := {1: "kitchen_crate", 2: "dungeon_chest", 3: "dungeon_chest_gold"}
const SUPPLY_PROP := "space_cargo_b_packed"
const RAIDERS := 8
const ISLAND_MIN := 0.9              ## variant: the last island never gets smaller than this radius (m)
const ISLAND_RATE := 0.04            ## variant: m per design second the last island loses

var common: YCommon
var rng := RandomNumberGenerator.new()
var started := false
var squads := {}            ## squad id -> Array of peers at the start (and late joiners)
var squad_of := {}          ## peer -> squad id
var squad_base := {}        ## squad id -> where the squad drops in
var comeback: Array[int] = []
var crates := {}            ## prop id -> {"table": String, "count": int, "supply": bool, "landed": bool}
var raiders := {}           ## npc id -> true (solo practice)
var stage := -1
var clock := 0.0            ## design seconds since the drop
var zone_c := Vector2(64, 64)
var zone_r := START_RADIUS
var from_c := Vector2(64, 64)
var from_r := START_RADIUS
var to_c := Vector2(64, 64)
var to_r := START_RADIUS
var next_c := Vector2(64, 64)
var next_r := START_RADIUS
var shrink_at := -1.0       ## clock value at which the current shrink began (-1 = not shrinking)
var shrink_len := 1.0
var zone_dmg := 0
var _stage_at := 0.0        ## clock value at which the current stage began
var _supply_done := 0
var _zone_acc := 0.0
var _island_crumbling := false
var _end_t := 0.0
var _kills := {}
var ground: V4Ground         ## variant The Ground Leaves (idea 137): the ground outside the zone is removed instead of gas
var variant_on := false
var ground_ended := false     ## client: the server stopped removing ground (the round is over)
# client
var hud: YHud
var fx: YFx
var _cs := {}
var _cs_at := 0
var _drops := {}            ## client: prop id -> Vector3

func title() -> String: return "Last Zone"
func go_text() -> String: return "Drop!"   # instead of GO!
const OBJECTIVE := "Be the last squad standing: loot, and stay inside the zone"
func spectates_itself() -> bool: return true
func description() -> String: return "Drop in, loot up, stay inside the closing zone. Last squad standing wins."
func min_players() -> int: return 2
func supports_solo() -> bool: return true
func play_seconds() -> float: return 480.0
func uses_ammo() -> bool: return true
func drops_items() -> bool: return true

# --- setup ----------------------------------------------------------------------------------------------------------------------
func setup_client() -> void:
	common = YCommon.new(self)
	Net.on_client(YMsg.EVT, _cl_evt)
	Net.on_client(YMsg.SPEC, _cl_spec)
	Net.on_client(V4Msg.GROUND, _cl_ground)
	Net.on_server(YMsg.CMD, _sv_cmd, [Proto.S, Proto.S], 12.0)
	if not Net.is_dedicated():
		YHud.ensure_actions()
		fx = YFx.new(); world.add_child(fx)
		hud = YHud.new(self, "lastzone"); world.add_child(hud)

func start() -> void:
	rng.seed = int(Config.sv("seed", randi())) + 7
	variant_on = V4Variants.active("lastzone", Game.map_id)
	common.load_doors(true)
	world.props.prop_removed.connect(_on_prop_removed)
	world.npcs.died.connect(_on_npc_died)
	objective = OBJECTIVE

# --- rules ---------------------------------------------------------------------------------------------------------------------------
func rule_can_edit_block(p: PlayerInfo, cell: Vector3i, id: int) -> bool: return started and phase == Phase.PLAY and common.can_edit(p, cell, id)
func rule_can_spawn_prop(_p: PlayerInfo, _prop_id: String, _pos: Vector3) -> bool: return false
func allows_spawning(_p: PlayerInfo = null) -> bool: return false
func rule_can_use_tool(_p: PlayerInfo, _tool: String, _prop: Node) -> bool: return false
func rule_can_use_weapon(_p: PlayerInfo) -> bool: return phase != Phase.END
func rule_can_noclip(_p: PlayerInfo) -> bool: return false
func rule_respawn_delay(_p: PlayerInfo) -> float: return -1.0
func rule_loadout(p: PlayerInfo) -> Array: return world.items.hotbar_items(p)
func rule_can_damage(att: PlayerInfo, vic: PlayerInfo) -> bool:
	if phase != Phase.PLAY or not started: return false
	if att == null: return not common.fall_safe(vic)
	return att == vic or att.id == vic.id or squad_of.get(att.id, -1) != squad_of.get(vic.id, -2)

func pick_spawn(p: PlayerInfo) -> Transform3D:
	if p.meta.get("revenant", false):
		var at: Vector3 = p.meta.get("revenant_at", Vector3(64, 44, 64))
		return Transform3D(Basis(), at)
	if started and phase == Phase.PLAY and clock < LATE_JOIN: return Transform3D(Basis(), drop_point(p))
	return super(p)

## Where a player drops in: the squad's point on the ring around the map, a few metres apart.
func drop_point(p: PlayerInfo) -> Vector3:
	var sq: int = squad_of.get(p.id, 0)
	if not squad_base.has(sq):
		var pts := world.map.points("glide")
		squad_base[sq] = pts[rng.randi() % pts.size()] if not pts.is_empty() else Vector3(64, 44, 20)
	return (squad_base[sq] as Vector3) + Vector3(rng.randf_range(-3, 3), rng.randf_range(0, 3), rng.randf_range(-3, 3))

# --- players -------------------------------------------------------------------------------------------------------------------------
func joined(p: PlayerInfo) -> void:
	for pid: int in crates:
		if crates[pid].supply: Net.send(p.id, YMsg.EVT, ["drop", pid, crates[pid].pos, 0])
	if started and phase == Phase.PLAY and clock < LATE_JOIN and not squad_of.has(p.id):
		var id := squads.size() + 1
		squads[id] = [p.id]; squad_of[p.id] = id
		push_state()

func spawned(p: PlayerInfo) -> void:
	common.adopt(p)
	if phase != Phase.PLAY or not started:
		world.items.clear(p); world.items.give(p, "weapon:knife", 1)
		return
	if p.meta.get("revenant", false):
		p.meta["revenant"] = false
		p.health = 60; Game.push_info(p)
		common.start_glide(p, p.position, Vector3(p.position.x, 0, p.position.z) + Vector3(rng.randf_range(-8, 8), 0, rng.randf_range(-8, 8)))
		_sfx("round_start", p.id)
		return
	if not squad_of.has(p.id):   # too late to drop in: watch
		p.meta["out"] = true
		world.players.kill(p, null, "spectating")
		return
	_kit(p)
	common.start_glide(p, p.position, Vector3(64, 0, 64))

func _kit(p: PlayerInfo) -> void:
	world.items.clear(p)
	world.items.give(p, "weapon:knife", 1)
	world.items.give(p, "heal:bandage", 1)

func killed(vic: PlayerInfo, att: PlayerInfo, _cause: String) -> void:
	if not started or phase != Phase.PLAY or vic.meta.get("out", false): return
	if att != null and att != vic: _kills[att.id] = int(_kills.get(att.id, 0)) + 1
	vic.meta["out_at"] = clock
	push_state()
	var sq: int = squad_of.get(vic.id, 0)
	var left_n := _squads_alive()
	if not solo and stage < COMEBACK_LAST_STAGE and left_n >= 2 and not vic.meta.get("used_comeback", false):
		comeback.append(vic.id)
		announce_to(vic, "You return on the next supply drop", Color(1.0, 0.85, 0.4), 4.0)
	_pick_spectate(vic, att)
	_check_end()

func left(p: PlayerInfo) -> void:
	comeback.erase(p.id); common.forget(p.id)
	var sq: int = squad_of.get(p.id, 0)
	if sq != 0 and squads.has(sq): (squads[sq] as Array).erase(p.id)
	squad_of.erase(p.id)
	if started and phase == Phase.PLAY:
		_check_end(); push_state()

func _pick_spectate(vic: PlayerInfo, att: PlayerInfo) -> void:
	var cand: Array = []
	for q: PlayerInfo in living():
		if squad_of.get(q.id, -1) == squad_of.get(vic.id, -2): cand.append(q)
	if cand.is_empty() and att != null and att.alive: cand.append(att)
	if cand.is_empty(): cand = living()
	Net.send(vic.id, YMsg.SPEC, [(cand[0] as PlayerInfo).id if not cand.is_empty() else 0])

func _sv_cmd(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or p.alive or d[0] != "spec": return
	var all: Array = living()
	if all.is_empty(): return
	var cur: int = int(p.meta.get("spec", 0))
	var idx := -1
	for i in all.size(): if (all[i] as PlayerInfo).id == cur: idx = i
	idx = posmod(idx + (1 if int(d[1]) >= 0 else -1), all.size())
	p.meta["spec"] = (all[idx] as PlayerInfo).id
	Net.send(peer, YMsg.SPEC, [p.meta["spec"]])

# --- squads ---------------------------------------------------------------------------------------------------------------------------
func squad_size(n: int) -> int:
	var host := int(Config.sv("lastzone_squad", 0))
	if host >= 1: return clampi(host, 1, 4)
	if n < 4: return 1
	return 2 if n < 8 else 4

func _assign_squads() -> void:
	squads.clear(); squad_of.clear(); squad_base.clear()
	var all: Array = members()
	all.shuffle()
	var size := squad_size(all.size())
	if size > 1 and ceili(float(all.size()) / size) < 2: size = 1      # one big squad would end the match at once
	var id := 0
	for i in all.size():
		if i % size == 0: id += 1; squads[id] = []
		(squads[id] as Array).append((all[i] as PlayerInfo).id); squad_of[(all[i] as PlayerInfo).id] = id
	if size > 1 and squads.size() > 1 and (squads[id] as Array).size() == 1 and (squads[id - 1] as Array).size() < 4:
		var lone: int = (squads[id] as Array)[0]
		squads.erase(id); (squads[id - 1] as Array).append(lone); squad_of[lone] = id - 1

func _squad_alive(sq: int) -> int:
	var n := 0
	for peer: int in squads.get(sq, []):
		var p: PlayerInfo = Game.players.get(peer)
		if p != null and p.alive: n += 1
	return n

func _squads_alive() -> int:
	var n := 0
	for sq: int in squads: if _squad_alive(sq) > 0: n += 1
	return n

# --- match flow ---------------------------------------------------------------------------------------------------------------------
func solo_setup() -> void:
	objective = "Practice: clear the raiders or outlast the zone"

func play_started() -> void:
	started = true; clock = 0.0; stage = -1; _supply_done = 0; comeback.clear(); crates.clear(); raiders.clear(); _kills.clear()
	_assign_squads()
	ground = V4Ground.new(world) if variant_on else null
	world.items.clear_ground()
	common.load_doors(true)
	YLoot.scatter(world, rng, 0.75, true, 1 if solo else 0)
	_spawn_crates(); _spawn_vehicles()
	zone_c = Vector2(64, 64); zone_r = START_RADIUS; from_c = zone_c; from_r = zone_r; to_c = zone_c; to_r = zone_r; shrink_at = -1.0; zone_dmg = 0
	var pts := world.map.points("glide")
	var order: Array = squads.keys()
	for i in order.size(): squad_base[order[i]] = pts[(i * 5 + 1) % pts.size()]
	for p: PlayerInfo in members():
		_kit(p); p.meta.erase("out"); p.meta["used_comeback"] = false; p.health = 100; Game.push_info(p)
		if p.alive: common.start_glide(p, drop_point(p), Vector3(64, 0, 64))
		else: world.players.spawn(p)
		_sfx("round_start", p.id)
	if solo: _spawn_raiders()
	objective = OBJECTIVE if not solo else "Practice: clear the raiders or outlast the zone"
	push_state()

func _spawn_crates() -> void:
	for e: Array in world.map.points("crates"):
		var tier: int = e[1]
		var pr := world.props.spawn(STASH[tier], Transform3D(Basis(Vector3.UP, rng.randf() * TAU), (e[0] as Vector3) + Vector3(0, 0.7, 0)), 0, false)
		if pr != null: crates[pr.pid] = {"table": "tier%d" % tier, "count": 2 + tier, "supply": false, "landed": true}

func _spawn_vehicles() -> void:
	for p: Vector3 in world.map.points("vehicles"):
		world.props.spawn(VEHICLES[rng.randi() % VEHICLES.size()], Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p + Vector3(0, 0.4, 0)), 0, false)

func _spawn_raiders() -> void:
	var pts: Array = world.map.points("zombies")
	pts.shuffle()
	for i in mini(RAIDERS, pts.size()):
		var n := world.npcs.spawn("walker" if i % 3 != 0 else "runner", pts[i] + Vector3(0, 0.2, 0), {"idle": true, "hp": 80.0})
		if n != null: raiders[n.nid] = true

func _on_npc_died(n: Npc, by: int, _cause: String) -> void:
	if not raiders.has(n.nid): return
	raiders.erase(n.nid)
	if rng.randf() < 0.5: YLoot.spill(world, rng, "tier1", n.pos, 1)
	if solo and raiders.is_empty() and phase == Phase.PLAY:
		var p: PlayerInfo = Game.players.get(by)
		end_round({"title": "Raiders cleared", "text": "Practice complete", "winners": members().map(func(m: PlayerInfo): return m.id) if p != null else []})

func tick(dt: float) -> void:
	if phase == Phase.END:
		return
	if not started or phase != Phase.PLAY: return
	clock += dt / Config.rule_scale
	common.glide_tick(); common.sync_hotbars(dt)
	_stage_tick()
	_zone_tick(dt)
	if ground != null: ground.step(dt, zone_c, zone_r)
	_supply_tick()
	_end_t -= dt
	if _end_t <= 0.0: _end_t = 0.5; _check_end()

func _stage_tick() -> void:
	var t := DROP_SECONDS
	for k in STAGES.size():
		var wait: float = STAGES[k].wait; var shr: float = STAGES[k].shrink
		if stage < k and clock >= t:
			stage = k; _stage_at = t; _begin_stage(k)
		if stage == k and shrink_at < 0.0 and clock >= t + wait and clock < t + wait + shr: _begin_shrink(k, t + wait, shr)
		if stage == k and shrink_at >= 0.0 and clock >= t + wait + shr:
			zone_c = to_c; zone_r = to_r; shrink_at = -1.0; push_state()
		t += wait + shr
	if variant_on:   # the last island keeps crumbling from its rim, so a final fight cannot be waited out
		if stage == STAGES.size() - 1 and clock >= t:
			if not _island_crumbling: _island_crumbling = true; Game.announce("The island is crumbling!", Color(1, 0.3, 0.3), 3.0); push_state()
			zone_r = maxf(ISLAND_MIN, float(STAGES[stage].r) - (clock - t) * ISLAND_RATE)
	elif stage == STAGES.size() - 1 and clock >= t and zone_dmg != COLLAPSE_DAMAGE:
		zone_dmg = COLLAPSE_DAMAGE; Game.announce("The zone collapses!", Color(1, 0.3, 0.3), 3.0); push_state()
	if shrink_at >= 0.0:
		var u := clampf((clock - shrink_at) / shrink_len, 0.0, 1.0)
		zone_c = from_c.lerp(to_c, u); zone_r = lerpf(from_r, to_r, u)

func _begin_stage(k: int) -> void:
	from_c = zone_c; from_r = zone_r
	next_r = float(STAGES[k].r)
	var reach := maxf(zone_r - next_r, 0.0) * 0.75
	var a := rng.randf() * TAU
	var margin := minf(next_r * 0.5 + 6.0, 40.0)
	next_c = (zone_c + Vector2(cos(a), sin(a)) * rng.randf() * reach).clamp(Vector2(margin, margin), Vector2(128.0 - margin, 128.0 - margin))
	zone_dmg = 0 if variant_on else (STAGES[k].dmg if k > 0 else 0)
	Game.announce(("Ring %d: the ground beyond the line leaves in %d s" if variant_on else "Zone %d: closes in %d s (see the map)") % [k + 1, int(STAGES[k].wait)], Color(0.5, 0.85, 1.0), 3.5)
	_sfx("countdown")
	push_state()

func _begin_shrink(k: int, at: float, len: float) -> void:
	shrink_at = at; shrink_len = len; to_c = next_c; to_r = next_r
	zone_dmg = 0 if variant_on else STAGES[k].dmg
	Game.announce("The ground is leaving!" if variant_on else "The zone is closing!", Color(1.0, 0.55, 0.35), 2.5)
	push_state()

func _zone_tick(dt: float) -> void:
	if zone_dmg <= 0 or variant_on: return
	_zone_acc += dt
	if _zone_acc < sc(1.0): return
	_zone_acc = 0.0
	for p: PlayerInfo in living():
		if Vector2(p.position.x, p.position.z).distance_to(zone_c) > zone_r: common.hurt(p, zone_dmg, "zone")

# --- supply drops and the comeback ------------------------------------------------------------------------------------------------------
func _supply_tick() -> void:
	var t := DROP_SECONDS
	for k in 3:
		if k >= STAGES.size(): break
		if clock >= t + 12.0 and _supply_done == k: _supply_done = k + 1; _launch_supply(k)
		t += float(STAGES[k].wait) + float(STAGES[k].shrink)
	for pid: int in crates.keys():
		var c: Dictionary = crates[pid]
		if not c.supply or c.landed: continue
		var pr: Prop = world.props.get_prop(pid)
		if pr == null: crates.erase(pid); continue
		if pr.global_position.y < 34.0 and pr.linear_velocity.length() < 1.5:
			c.landed = true
			Net.broadcast(YMsg.EVT, ["land", pid, pr.global_position, 0])
			world.npcs.noise(pr.global_position, 30.0)
			_sfx("explode", 0, pr.global_position)

func _launch_supply(k: int) -> void:
	var pos2 := next_c + Vector2(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.5, 0.5)) * minf(next_r, 40.0)
	pos2 = pos2.clamp(Vector2(10, 10), Vector2(118, 118))
	var pr := world.props.spawn(SUPPLY_PROP, Transform3D(Basis(), Vector3(pos2.x, 46.0, pos2.y)), 0, false)
	if pr == null: return
	pr.linear_damp = 2.4; pr.angular_damp = 6.0
	var ground_at := Vector3(pos2.x, world.map.surface_y(pos2.x, pos2.y), pos2.y)
	crates[pr.pid] = {"table": "tier3", "count": 5, "supply": true, "landed": false, "pos": ground_at}
	var rev := _next_revenant()
	if rev != null:
		rev.meta["revenant"] = true; rev.meta["used_comeback"] = true
		rev.meta["revenant_at"] = Vector3(pos2.x, 45.0, pos2.y)
		_kit(rev)
		world.players.spawn(rev)
		Game.announce("%s rides the supply drop!" % rev.name, Color(1.0, 0.85, 0.3), 3.5)
	else:
		Game.announce("Supply drop incoming", Color(1.0, 0.85, 0.3), 3.0)
	Net.broadcast(YMsg.EVT, ["drop", pr.pid, ground_at, k])
	_sfx("countdown")
	push_state()

func _next_revenant() -> PlayerInfo:
	while not comeback.is_empty():
		var p: PlayerInfo = Game.players.get(comeback.pop_front())
		if p != null and p.ready and not p.alive and _squads_alive() >= 2: return p
	return null

func on_use(p: PlayerInfo, hit: Dictionary) -> bool:
	if not started or phase != Phase.PLAY: return false
	if common.use_door(hit): return true
	if hit.get("kind", "") == "prop":
		var pid := int(hit.ref)
		if crates.has(pid) and bool(crates[pid].landed):
			world.props.remove(pid, true)
			return true
	return false

func _on_prop_removed(pr: Prop) -> void:
	if not crates.has(pr.pid): return
	var c: Dictionary = crates[pr.pid]
	crates.erase(pr.pid)
	if not Net.is_server(): return
	var pos := pr.global_position
	YLoot.spill(world, rng, c.table, pos, int(c.count))
	if c.supply:
		world.items.drop("armor:plate", 1, pos + Vector3(0, 0.6, 0), -1, Vector3(1.5, 4.0, 0.0))
		world.items.drop("heal:medkit", 1, pos + Vector3(0, 0.6, 0), -1, Vector3(-1.5, 4.0, 0.0))
	Net.broadcast(YMsg.EVT, ["open", pr.pid, pos, 1 if c.supply else 0])
	world.npcs.noise(pos, 22.0)

func on_block_changed(cell: Vector3i, _old: int, new_id: int, _by: int) -> void:
	common.block_changed(cell, new_id)

# --- ending ---------------------------------------------------------------------------------------------------------------------------------
func end_round(res: Dictionary, seconds := END_SECONDS) -> void:
	if ground != null: ground.stop()
	super(res, seconds)

func _check_end() -> void:
	if not started or phase != Phase.PLAY: return
	if solo:
		if living().is_empty(): _finish_solo(false)
		elif stage == STAGES.size() - 1 and (zone_dmg == COLLAPSE_DAMAGE or _island_crumbling) and clock > DROP_SECONDS + 380.0: _finish_solo(true)
		return
	var alive_sq: Array = []
	for sq: int in squads: if _squad_alive(sq) > 0: alive_sq.append(sq)
	if alive_sq.size() > 1: return
	if alive_sq.is_empty():
		end_round({"title": "Nobody survived", "text": "The zone took everyone", "winners": []})
		return
	var sq: int = alive_sq[0]
	var winners: Array = (squads[sq] as Array).duplicate()
	var names: Array = winners.map(func(i: int) -> String: return (Game.players[i] as PlayerInfo).name if Game.players.has(i) else "?")
	end_round({"title": RoundMode.wins_title(names, true), "text": _top_killer(), "winners": winners})   # the panel lists the winners itself; nobody knows their squad number

func _finish_solo(win: bool) -> void:
	var ids: Array = members().map(func(m: PlayerInfo) -> int: return m.id)
	if win: end_round({"title": "You outlasted the zone", "text": "Practice complete", "winners": ids})
	else: end_round({"title": "Down", "text": "Practice over. Try again", "winners": []})

func _top_killer() -> String:
	var best := 0; var who := ""
	for peer: int in _kills:
		if int(_kills[peer]) > best and Game.players.has(peer): best = int(_kills[peer]); who = (Game.players[peer] as PlayerInfo).name
	return "Most eliminations: %s (%d)" % [who, best] if best > 0 else "No eliminations"

func time_up() -> void:
	if phase != Phase.PLAY: return
	if solo: _finish_solo(false); return
	var best: PlayerInfo = null
	for p: PlayerInfo in living(): if best == null or p.health > best.health: best = p
	if best == null: end_round({"title": "Time is up", "text": "", "winners": []})
	else: end_round({"title": "%s wins!" % best.name, "text": "Time is up: highest health", "winners": [best.id]})

# --- state ------------------------------------------------------------------------------------------------------------------------------------
func state() -> Dictionary:
	var s := super()
	var wait_left := 0.0
	if started and stage >= 0 and shrink_at < 0.0:
		wait_left = maxf(0.0, _stage_at + float(STAGES[stage].wait) - clock)
	s["lz"] = {"started": started, "stage": stage, "c": zone_c, "r": zone_r, "to_c": to_c, "to_r": to_r, "next_c": next_c, "next_r": next_r,
		"shrink_left": maxf(0.0, shrink_at + shrink_len - clock) if shrink_at >= 0.0 else 0.0, "shrink_len": shrink_len, "wait_left": wait_left, "dmg": zone_dmg,
		"variant": variant_on, "alive": living().size(), "squads_left": _squads_alive(), "sq": squad_of.duplicate(), "solo": solo, "raiders": raiders.size(), "scale": Config.rule_scale}
	return s

# --- client ----------------------------------------------------------------------------------------------------------------------------------
func client_state(s: Dictionary) -> void:
	_cs = s.get("lz", {}); _cs_at = Time.get_ticks_msec()
	if fx == null: return
	var z := zone_now()
	fx.set_wall(z.c, z.r, _wall_color(z.shrinking))

## The zone as the client sees it now: centre and radius, moved on from the last state by the time since.
func zone_now() -> Dictionary:
	if _cs.is_empty(): return {"c": Vector2(64, 64), "r": 200.0, "next_c": Vector2(64, 64), "next_r": 0.0, "shrinking": false}
	var passed := float(Time.get_ticks_msec() - _cs_at) / 1000.0 / float(_cs.get("scale", 1.0))
	var left := float(_cs.get("shrink_left", 0.0))
	var c: Vector2 = _cs.c; var r: float = _cs.r
	if left > 0.0:
		var t := clampf(passed / left, 0.0, 1.0)
		c = (_cs.c as Vector2).lerp(_cs.to_c, t); r = lerpf(float(_cs.r), float(_cs.to_r), t)
	return {"c": c, "r": r, "next_c": _cs.next_c, "next_r": _cs.next_r, "shrinking": left > 0.0, "wait": maxf(0.0, float(_cs.get("wait_left", 0.0)) - passed), "left": maxf(0.0, left - passed)}

func _process(_dt: float) -> void:
	if fx == null or _cs.is_empty(): return
	var z := zone_now()
	fx.set_wall(z.c, z.r, _wall_color(z.shrinking))

func hud_info() -> Dictionary:
	var info := {"started": bool(_cs.get("started", false)), "markers": [], "zones": [], "lines": [], "squad": [], "bars": [],
		"crate_hint": int(_cs.get("stage", -1)) <= 0}   # the "open crate" key is taught until the first zone starts to close
	var z := zone_now()
	if bool(_cs.get("started", false)):
		info.zones.append({"c": z.c, "r": z.r, "col": Color(0.4, 0.85, 1.0)})
		if float(z.next_r) > 0.0 and float(z.next_r) < float(z.r) - 0.5: info.zones.append({"c": z.next_c, "r": z.next_r, "col": Color(1, 1, 1, 0.9)})
		var txt := "Alive %d   Squads %d" % [int(_cs.get("alive", 0)), int(_cs.get("squads_left", 0))]
		var noun := "Ground leaving" if bool(_cs.get("variant", false)) else "Zone closing"
		if z.shrinking: txt += "   %s %d s" % [noun, ceili(z.left)]
		elif int(_cs.get("stage", -1)) >= 0: txt += "   Next %s %d s" % ["ring" if bool(_cs.get("variant", false)) else "shrink", ceili(z.wait)]
		info["zone_text"] = txt
		info["zone_color"] = Color(1.0, 0.7, 0.45) if z.shrinking else Color.WHITE
		var mine: int = (_cs.get("sq", {}) as Dictionary).get(Net.my_id(), -1)
		var team: Array = []
		for peer: int in (_cs.get("sq", {}) as Dictionary):
			if peer != Net.my_id() and (_cs.sq as Dictionary)[peer] == mine and Game.players.has(peer): team.append(peer)
		info["squad"] = team
	for pid: int in _drops:
		info.markers.append({"p": _drops[pid], "k": "square", "c": Color(1.0, 0.85, 0.3), "compass": true, "name": "Supply"})
	_zone_help(info, z)
	return info

## Outside the safe circle: say what it costs and show the way (a diamond on the compass), not only a red edge on the screen.
func _zone_help(info: Dictionary, z: Dictionary) -> void:
	if not bool(_cs.get("started", false)) or Game.world == null or Game.world.players.local == null: return
	var me := Game.me()
	if me == null or not me.alive: return
	var pos := Game.world.players.local.global_position
	var here := Vector2(pos.x, pos.z)
	var safe_c: Vector2 = z.c; var safe_r: float = z.r
	if float(z.next_r) > 0.0 and float(z.next_r) < float(z.r) - 0.5 and z.shrinking: safe_c = z.next_c; safe_r = float(z.next_r)   # while it closes: the circle it is closing to
	if here.distance_to(safe_c) <= safe_r: return
	var dmg := int(_cs.get("dmg", 0))
	if bool(_cs.get("variant", false)): info["zone_warn"] = "Beyond the line the ground is going. Head for Zone on the compass"
	else: info["zone_warn"] = ("Outside the zone: %d damage a second. Head for Zone on the compass" % dmg) if dmg > 0 else "Outside the zone: it will hurt. Head for Zone on the compass"
	info.markers.append({"p": Vector3(safe_c.x, pos.y, safe_c.y), "k": "square", "c": Color(0.45, 0.85, 1.0), "compass": true, "name": "Zone"})

## Cyan for the gas, amber for the edge of the ground (and a hotter orange while it is leaving).
func _wall_color(shrinking: bool) -> Color:
	if bool(_cs.get("variant", false)): return Color(1.0, 0.45, 0.2) if shrinking else Color(0.95, 0.64, 0.23)
	return Color(1.0, 0.5, 0.3) if shrinking else Color(0.35, 0.8, 1.0)

func _cl_ground(d: Array) -> void:
	if Net.is_server() or d[0] != world.session: return
	if d[1] == "crumble": Sfx.play("break", d[2], -6.0)
	elif d[1] == "end": ground_ended = true


func _cl_spec(d: Array) -> void:
	if hud != null: hud.set_spectate(int(d[0]))

func _exit_tree() -> void:
	YCommon.release_handlers([YMsg.EVT, YMsg.SPEC, V4Msg.GROUND])

func _cl_evt(d: Array) -> void:
	if fx == null: return
	match d[0]:
		"drop":
			_drops[d[1]] = d[2]; fx.beacon(int(d[1]), d[2], Color(1.0, 0.8, 0.25))
		"land": Sfx.play("explode", d[2])
		"open":
			_drops.erase(d[1]); fx.end_beacon(int(d[1])); Sfx.play("coin", d[2])
