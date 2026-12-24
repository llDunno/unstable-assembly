class_name FloodMode
extends RoundMode
## Team P2. Flood: crews of one or more players get build time, raft points and free starter materials on their own boatyard, then
## the sea climbs step by step (SeaLevel: no water simulation, every open cell under the level counts as water, so buoyancy,
## swimming, fire and seats follow it). Rafts are props that float by the density of their material: wood and barrels carry,
## metal sinks, wood burns, explosives blow holes. A swimmer is in danger: after AIR_SECONDS under water they drown, after
## COLD_DELAY in the water the cold wears them down. From stage LAND_STAGE the storm strikes everybody who stays on dry ground (the
## island, the cliffs, a tower of blocks), so the last crew afloat cannot win by walking to the high ground. Nobody respawns during the flood; the last crew with a living member wins.
## Solo practice: the same flood with drones coming for you. Host option `flood_crews`: 0 automatic, 1 everybody on their own
## boatyard (crews of the same size), 2 two teams on opposite boatyards.
const START_LEVEL := 7
const STAGES := 10
const RISE := 2                      ## metres per stage
const STAGE_SECONDS := 28.0
const FIRST_RISE := 25.0
const CELL_SECONDS := 1.4            ## seconds the sea takes for one metre
const WARN_SECONDS := 5.0
const AIR_SECONDS := 14.0
const DROWN_DAMAGE := 6              ## every 0.25 s once the air is gone
const COLD_DELAY := 10.0
const COLD_DAMAGE := 1               ## every 0.5 s
const LAND_STAGE := 5                ## from this stage the dry ground is struck by the storm: only a floating raft is safe
const LAND_GRACE := 5.0              ## seconds on dry ground before it hurts
const LAND_DAMAGE := 4               ## every 0.5 s
const HAZARD_STEP := 0.25
const WAVE_SECONDS := 22.0
const MAX_WAVES := 9
const EYE := 1.55

var sea: SeaLevel
var stage := 0
var pads: Array[Vector3] = []
var round_stage_t := 0.0             ## seconds to the next rise (server)
var _warned := false
var _tick_sec := -1
var _hurt_t := 0.0
var _thaw_t := 0.0
var _check_t := 0.0
var _air := {}                       ## peer -> seconds with the head under water
var _land := {}                      ## peer -> seconds on dry ground since the storm began
var _cold := {}                      ## peer -> seconds with the chest in water
var _free := {}                      ## pid -> true: starter materials, they cost no raft points
var _out_at := {}                    ## peer -> seconds into the flood when they were lost
var _crews_out := {}                 ## crew -> true once announced
var _note_t := {}
var _wave := 0
var _wave_t := 0.0
# client side copy of the state
var cs := {}
var cs_at := 0.0

func title() -> String: return "Flood"
func description() -> String: return "Build a raft, then ride the rising sea. Sink the other rafts: the last crew afloat wins."
func min_players() -> int: return 2
func supports_solo() -> bool: return true
func build_seconds() -> float: return 150.0
func play_seconds() -> float: return FIRST_RISE + STAGE_SECONDS * float(STAGES - 1) + 70.0
func rule_max_props() -> int: return 80
func rule_shared_props() -> bool: return true

func setup_client() -> void:
	sea = SeaLevel.ensure(world)
	_pads()
	if not Net.is_dedicated():
		var h := FloodHud.new(); h.mode = self; h.name = "FloodHud"
		world.add_child(h)

func start() -> void:
	sea.snap(START_LEVEL)
	objective = "Build a raft that floats"

func _pads() -> void:
	pads.clear()
	for v: Vector3 in world.map.points("rafts"): pads.append(v)
	if pads.is_empty():
		for i in 4: pads.append(Vector3(30.0 + 22.0 * i, 8.0, 64.0))

func final_level() -> int: return START_LEVEL + STAGES * RISE

# --- crews ---------------------------------------------------------------------------------------------------
func crew_of(p: PlayerInfo) -> int: return int(p.meta.get("crew", -1)) if p != null else -1
func crew_of_peer(peer: int) -> int:
	if Net.is_server(): return crew_of(Game.players.get(peer))
	return int(cs.get("crew_of", {}).get(peer, -1))
func crew_members(c: int) -> Array: return members().filter(func(p: PlayerInfo): return crew_of(p) == c)
func crew_count() -> int: return pads.size()
func crew_name(c: int) -> String: return FloodCrews.NAMES[clampi(c, 0, FloodCrews.NAMES.size() - 1)]

func _usable_crews() -> Array:
	var out := []
	for c: int in FloodCrews.ORDER: if c < pads.size() and (int(Config.sv("flood_crews", 0)) != 2 or c in [0, 2]): out.append(c)
	return out

## The boatyard with the fewest players (the first in ORDER among equals); a crew that is already out is skipped during the flood.
func _assign(p: PlayerInfo) -> void:
	var best := -1
	var best_n := 999
	for c: int in _usable_crews():
		if phase == Phase.PLAY and _crews_out.has(c) and _usable_crews().size() > _crews_out.size(): continue
		var n := crew_members(c).filter(func(o: PlayerInfo): return o != p).size()
		if n < best_n: best_n = n; best = c
	p.meta["crew"] = best
	var teams := int(Config.sv("flood_crews", 0)) == 2
	Game.set_team(p, (1 if best == 0 else 2) if teams else 0)

func joined(p: PlayerInfo) -> void:
	_assign(p)
	if phase in [Phase.WARMUP, Phase.BUILD]: _claim(crew_of(p), p)

func left(_p: PlayerInfo) -> void:
	_check_t = 0.0

## Starter materials of the boatyard go to a member of the crew, so that the crew's tools work on them.
func _claim(c: int, p: PlayerInfo) -> void:
	if c < 0 or c >= pads.size(): return
	for pr: Prop in world.props.props.values():
		if not is_instance_valid(pr) or pr.owner_peer != 0 or pr.def.get("vehicle", false): continue
		if FloodCrews.in_zone(pads[c], pr.global_position): world.props.give_to(pr, p.id); _free[pr.pid] = true

func budget_of(c: int) -> int: return crew_members(c).size() * FloodCrews.POINTS_PER_PLAYER

func spent_of(c: int) -> int:
	var n := 0
	for pr: Prop in world.props.props.values():
		if not is_instance_valid(pr) or pr.owner_peer <= 0 or _free.has(pr.pid) or crew_of_peer(pr.owner_peer) != c: continue
		n += FloodCrews.cost(pr.def_id)
	return n

func _say(p: PlayerInfo, text: String) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_note_t.get(p.id, 0)) < 1500: return
	_note_t[p.id] = now
	announce_to(p, text, Color(1, 0.75, 0.35), 1.8)

# --- the rules -------------------------------------------------------------------------------------------------
func _building() -> bool: return phase == Phase.WARMUP or phase == Phase.BUILD

func rule_can_spawn_prop(p: PlayerInfo, prop_id: String, pos: Vector3) -> bool:
	var c := crew_of(p)
	var k := FloodCrews.cost(prop_id)
	if c < 0 or k <= 0 or phase == Phase.END: return false
	if _building():
		if not FloodCrews.in_zone(pads[c], pos): _say(p, "Build on your own boatyard"); return false
	elif pos.distance_to(p.position) > 9.0: return false
	if spent_of(c) + k > budget_of(c): _say(p, "Out of raft points (%d needed)" % k); return false
	return true

func rule_can_edit_block(p: PlayerInfo, cell: Vector3i, id: int) -> bool:
	var c := crew_of(p)
	if c < 0 or not _building(): return false
	if id == 0 and cell.y < int(pads[c].y): return false
	return FloodCrews.in_zone(pads[c], Vector3(cell) + Vector3.ONE * 0.5)

func rule_can_use_tool(p: PlayerInfo, tool: String, prop: Node) -> bool:
	if phase == Phase.END: return false
	if tool in ["flint", "bucket"]: return phase == Phase.PLAY
	if prop is Prop:
		var pr := prop as Prop
		var c := crew_of(p)
		if pr.owner_peer == 0: return _building() and c >= 0 and FloodCrews.in_zone(pads[c], pr.global_position)
		return crew_of_peer(pr.owner_peer) == c
	return true

func rule_can_use_weapon(p: PlayerInfo) -> bool: return phase == Phase.PLAY and not _under(p)

func rule_can_damage(att: PlayerInfo, vic: PlayerInfo) -> bool:
	if phase != Phase.PLAY: return false
	return att == null or att == vic or crew_of(att) != crew_of(vic)

func rule_respawn_delay(_p: PlayerInfo) -> float: return -1.0 if phase == Phase.PLAY else 1.5

func rule_loadout(_p: PlayerInfo) -> Array:
	if phase == Phase.PLAY:
		return ["tool:physgun", "tool:weld", "tool:thruster", "weapon:blaster", "weapon:shotgun", "weapon:launcher", "weapon:grenade", "tool:flint", "tool:remover"]
	return ["tool:physgun", "tool:weld", "tool:axis", "tool:rope", "tool:thruster", "tool:remover", "tool:paint", "block:planks", "block:log"]

func _under(p: PlayerInfo) -> bool:
	return world.voxels.is_fluid(Vector3i((p.position + Vector3.UP * EYE).floor()))

## True when the player stands on solid ground that is not covered by the sea (a raft or a prop under the feet does not count).
func _on_dry_land(p: PlayerInfo) -> bool: return dry_at(p.position)

## The same for a point: the HUD of a remote client asks with the local controller's position (PlayerInfo.position of oneself is not replicated there).
func dry_at(pos: Vector3) -> bool:
	return world.voxels.is_solid(Vector3i((pos + Vector3.DOWN * 0.2).floor())) and pos.y >= float(sea.level) - 0.5

func _chest(p: PlayerInfo) -> bool:
	return world.voxels.is_fluid(Vector3i((p.position + Vector3.UP * 0.9).floor()))

# --- spawning -----------------------------------------------------------------------------------------------------
func pick_spawn(p: PlayerInfo) -> Transform3D:
	var c := crew_of(p)
	if c < 0 or c >= pads.size(): return super(p)
	var pad := pads[c]
	var mid := Vector3(64, pad.y, 64)
	var to_mid := (mid - pad).normalized()
	var side := Vector3(-to_mid.z, 0, to_mid.x)
	var k := crew_members(c).find(p)
	var at := pad + to_mid * 3.0 + side * ((float(maxi(k, 0)) - 1.5) * 1.5)
	if phase == Phase.PLAY and float(sea.level) > pad.y - 0.3:
		at = _raft_spot(c, Vector3(pad.x, float(sea.level) + 1.0, pad.z)) + side * (float(maxi(k, 0)) - 0.5 * float(crew_members(c).size() - 1)) * 0.7   # a crew on one raft is spread out, not stacked
	return MapUtil.face(at + Vector3(0, 0.05, 0), mid)

## The top of the crew's highest floating prop, else `fallback`.
func _raft_spot(c: int, fallback: Vector3) -> Vector3:
	var best := fallback
	var best_y := -INF
	for pr: Prop in world.props.props.values():
		if not is_instance_valid(pr) or pr.owner_peer <= 0 or crew_of_peer(pr.owner_peer) != c or pr.size.x * pr.size.z < 0.8: continue
		var top := pr.global_position + Vector3(0, pr.size.y * 0.5 + 0.1, 0)
		if top.y > float(sea.level) - 0.2 and top.y > best_y: best_y = top.y; best = top
	return best

func spawned(p: PlayerInfo) -> void:
	Game.set_loadout(p, get_loadout(p))
	sea.sync_to(p.id)

# --- rounds -----------------------------------------------------------------------------------------------------
func build_end_text() -> String: return "The sea is coming!"   # instead of "Fight!"

func solo_setup() -> void: objective = "Ride out the flood. Drones are coming for your raft"

func build_started() -> void:
	for p: PlayerInfo in members(): _claim(crew_of(p), p)
	objective = "Build a raft ({spawn_menu} spawns parts). Wood floats, metal sinks"
	_loadouts(); push_state()

func play_started() -> void:
	stage = 0; round_stage_t = sc(FIRST_RISE); _warned = false; _wave = 0; _wave_t = sc(FIRST_RISE + 10.0)
	_crews_out.clear(); _out_at.clear(); _air.clear(); _cold.clear(); _land.clear()
	_thaw()
	objective = "Last crew afloat wins" if not solo else "Ride out the flood"
	_loadouts(); push_state()

func _loadouts() -> void:
	for p: PlayerInfo in members(): Game.set_loadout(p, get_loadout(p))

func _thaw() -> void:
	for pr: Prop in world.props.props.values(): if is_instance_valid(pr) and pr.owner_peer > 0 and pr.user_frozen: world.props.set_user_frozen(pr, false)

func tick(dt: float) -> void:
	if phase != Phase.PLAY: return
	round_stage_t -= dt
	if stage < STAGES:
		if round_stage_t <= sc(WARN_SECONDS) and not _warned:
			_warned = true; Game.announce("The water is about to rise", Color(0.6, 0.85, 1.0), 2.0); _sfx("countdown")
		var sec := ceili(round_stage_t / Config.rule_scale)   # the last three seconds before a rise: a number and a tick, like the countdown of a start
		if sec != _tick_sec:
			_tick_sec = sec
			if sec >= 1 and sec <= 3 and round_stage_t > 0.0: Game.announce(str(sec), Color(0.6, 0.85, 1.0), 0.9); _sfx("countdown")
		if round_stage_t <= 0.0:
			stage += 1; _warned = false; round_stage_t = sc(STAGE_SECONDS)
			sea.rise_to(START_LEVEL + RISE * stage, sc(CELL_SECONDS))
			if stage == STAGES: Game.announce("Final flood!", Color(1, 0.5, 0.35), 2.5)
			elif stage == LAND_STAGE: Game.announce("Storm over the land: get on a raft!", Color(1, 0.85, 0.4), 3.0)
			push_state()
	_thaw_t -= dt; _hurt_t -= dt; _check_t -= dt
	if _thaw_t <= 0.0: _thaw_t = 0.5; _thaw()
	if _hurt_t <= 0.0: _hurt(HAZARD_STEP); _hurt_t = HAZARD_STEP
	if _check_t <= 0.0: _check_t = 0.5; _check_end()
	if solo: _waves(dt)

## Swimmers: the head under water for AIR_SECONDS drowns, the chest in water for COLD_DELAY slowly wears down. Sitters are stood up.
func _hurt(step: float) -> void:
	for p: PlayerInfo in members():
		if not p.alive: continue
		var under := _under(p)
		if under and p.vehicle != 0: world.vehicles.exit(p)
		_air[p.id] = float(_air.get(p.id, 0.0)) + step if under else maxf(0.0, float(_air.get(p.id, 0.0)) - step * 4.0)
		_cold[p.id] = float(_cold.get(p.id, 0.0)) + step if _chest(p) else maxf(0.0, float(_cold.get(p.id, 0.0)) - step * 0.5)
		var dry := stage >= LAND_STAGE and p.vehicle == 0 and _on_dry_land(p)
		_land[p.id] = float(_land.get(p.id, 0.0)) + step if dry else maxf(0.0, float(_land.get(p.id, 0.0)) - step * 2.0)
		if dry and float(_land[p.id]) > LAND_GRACE and int(Time.get_ticks_msec() / 500) % 2 == 0: world.combat.damage(p, LAND_DAMAGE, null, "the storm")   # only while on dry land: the counter falls slowly after a step onto a raft
		if under and float(_air[p.id]) > AIR_SECONDS: world.combat.damage(p, DROWN_DAMAGE, null, "drowned")
		elif float(_cold[p.id]) > COLD_DELAY and int(Time.get_ticks_msec() / 500) % 2 == 0: world.combat.damage(p, COLD_DAMAGE, null, "cold water")

func _waves(dt: float) -> void:
	_wave_t -= dt
	if _wave_t > 0.0 or _wave >= MAX_WAVES: return
	_wave += 1; _wave_t = sc(WAVE_SECONDS)
	var spawns := world.map.points("drone_spawns")
	for i in mini(2 + _wave, 8):
		var pos: Vector3 = spawns[i % spawns.size()] if not spawns.is_empty() else Vector3(64, 36, 64)
		drones.spawn(pos + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3)))

func on_drone_killed(_d: Drone, by: int) -> void:
	var p: PlayerInfo = Game.players.get(by)
	if p != null: add_score(p, 2)

func killed(vic: PlayerInfo, att: PlayerInfo, cause: String) -> void:
	if phase != Phase.PLAY: return
	_out_at[vic.id] = round_elapsed()
	if att != null and att != vic and crew_of(att) != crew_of(vic): add_score(att, 10)
	if att == null: Game.announce("%s was lost to the sea (%s)" % [vic.name, cause], Color(0.6, 0.8, 1.0), 2.5)
	_check_t = 0.0

func _alive_crews() -> Array:
	var out := []
	for c: int in _usable_crews():
		if not crew_members(c).filter(func(p: PlayerInfo): return p.alive).is_empty(): out.append(c)
	return out

func _check_end() -> void:
	if phase != Phase.PLAY: return
	var alive := _alive_crews()
	for c: int in _usable_crews():
		if not crew_members(c).is_empty() and c not in alive and not _crews_out.has(c):
			_crews_out[c] = true
			if not solo:
				Game.announce("The %s crew is out!" % crew_name(c), FloodCrews.color(c), 2.5)
				ReplayServer.report(world, "crew_out", pads[c] + Vector3(0, float(sea.level) - pads[c].y, 0), crew_members(c).map(func(p: PlayerInfo): return p.id), "The %s crew went down" % crew_name(c))
	if solo:
		if alive.is_empty(): _end("Swept away", "The flood took your raft. You lasted %d s." % roundi(round_elapsed()), [])
	elif alive.size() <= 1 and _usable_crews().filter(func(c: int): return not crew_members(c).is_empty()).size() >= 2:
		if alive.is_empty(): _end("Nobody afloat", "The sea took everybody.", [])
		else: _crew_wins(alive[0], "Last crew afloat")
	push_state()

func _crew_wins(c: int, why: String) -> void:
	_end("%s crew wins" % crew_name(c), why, winners_of_crew(c))

func winners_of_crew(c: int) -> Array: return crew_members(c).map(func(p: PlayerInfo): return p.id)

func _end(title_: String, text: String, winners: Array, quiet := false) -> void:
	if phase != Phase.PLAY: return
	for id: int in winners: var w: PlayerInfo = Game.players.get(id); if w != null: add_score(w, 20)
	var secs := round_elapsed()
	if not winners.is_empty() and secs >= 60.0:
		var who := winners.map(func(i: int): return Game.players.get(i)).filter(func(p): return p != null)
		if not who.is_empty(): Game.services.submit_record("flood_afloat", who, secs)
	end_round({"title": title_, "text": text, "winners": winners, "quiet": quiet})

func time_up() -> void:
	var alive := _alive_crews()
	if solo:
		if alive.is_empty(): _end("Swept away", "", [])
		else: _end("You rode it out", "The sea is still rising, but you are still afloat.", members().map(func(p: PlayerInfo): return p.id))
		return
	var best := 0
	for c: int in alive: best = maxi(best, crew_members(c).filter(func(p: PlayerInfo): return p.alive).size())
	var top := alive.filter(func(c: int): return crew_members(c).filter(func(p: PlayerInfo): return p.alive).size() == best)
	if top.size() == 1: _crew_wins(top[0], "Most of the crew still afloat")
	else:
		var ids := []
		for c: int in top: ids.append_array(winners_of_crew(c))
		_end("Too close to call", "Several crews are still afloat.", ids, true)   # a draw: no You win chip

# --- state ------------------------------------------------------------------------------------------------------
func state() -> Dictionary:
	var s := super()
	if not Net.is_server() or world == null or sea == null: return s
	var crews := []
	var crew_of_map := {}
	for c: int in crew_count():
		var ms := crew_members(c)
		crews.append([c, ms.size(), ms.filter(func(p: PlayerInfo): return p.alive).size(), spent_of(c), budget_of(c)])
		for p: PlayerInfo in ms: crew_of_map[p.id] = c
	s["flood"] = {"sea": sea.level, "target": sea.target, "stage": stage, "stages": STAGES, "next": maxf(round_stage_t, 0.0), "start": START_LEVEL,
		"final": final_level(), "crews": crews, "crew_of": crew_of_map, "solo": solo, "cell": sea.seconds_per_cell}
	return s

func client_state(s: Dictionary) -> void:
	cs = s.get("flood", {}); cs_at = Time.get_ticks_msec() / 1000.0
