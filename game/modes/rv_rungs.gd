class_name RvRungs
extends RvBase
## TEAM V3, Gun Game variant "Not All Rungs Are Guns" (idea 119). Four of the ten rungs ask for something other than a gun:
## rung 3 a kill with a prop thrown by the gravity gun, rung 5 a kill with an exploding barrel, rung 7 a kill from a vehicle
## (running somebody over counts), rung 8 a kill with a trap pad you armed with E. Every other rung is a weapon as before and the
## last is the knife. Barrels, crates, two vehicles and three trap pads are put out where they are needed. A rung that stalls
## somebody for 90 seconds is skipped for them. A kill with a gun does not move you on from a special rung.
const SKIP_SECONDS := 90.0
const RUNGS := [
	{"kind": "gun", "weapon": "repeater"}, {"kind": "gun", "weapon": "shotgun"},
	{"kind": "gravity", "name": "GRAVITY GUN", "hint": "Kill with a prop you threw (gravity gun: right click grabs, left click punts)"},
	{"kind": "gun", "weapon": "smg"},
	{"kind": "barrel", "name": "BARREL", "hint": "Kill with an exploding barrel: shoot one next to somebody"},
	{"kind": "gun", "weapon": "rifle"},
	{"kind": "vehicle", "name": "VEHICLE", "hint": "Kill from a vehicle: get in ({use}) and run somebody over"},
	{"kind": "trap", "name": "TRAP", "hint": "Arm a trap pad ({use} on it), then lure somebody onto it"},
	{"kind": "gun", "weapon": "bat"}, {"kind": "gun", "weapon": "knife"}]
const BARRELS := 6
const CRATES := 4
const BARREL_ID := "proto_barrel_c"
const CRATE_IDS := ["kitchen_crate", "city_box_a", "dungeon_box_large"]
const VEHICLE_ID := "vehicle_car_hatchback"
const PAD_ID := "gadget_plate"
const TRAP_SECONDS := 40.0
const RUN_SPEED := 4.5
var barrels: Array[int] = []
var crates: Array[int] = []
var vehicles: Array[int] = []
var pads := {}                      ## pid -> {owner, until}
var _blasts: Array = []             ## [[pos, by, msec]] of barrels that blew up
var _hit_at := {}                   ## victim peer -> msec of the last run-over
var _restock := 0.0
var _push_t := 0.0
var _hooked := false
var _spots: Array[Vector3] = []     ## flat open ground, found once (the search costs about 100 ms, far over a server tick)
var _prev_live: Variant = null
var _forced_thrown := false         ## the host had thrown_damage off: it is on while this variant plays, so the gravity rung can be cleared

func key() -> String: return "rungs"
func rules() -> Array:
	return ["Ten rungs. Most are guns, the last one is the knife. Every kill moves you up one.",
		"Rung 3: kill with a prop thrown by the gravity gun. 5: kill with an exploding barrel. 7: kill from a vehicle. 8: kill with a trap pad you armed.",
		"A gun kill does not move you on from those rungs. Stuck for 90 seconds? The rung is skipped for you."]
func chip() -> String: return "RUNGS 3 5 7 8"
func extra() -> Dictionary:
	var skip := {}
	for p: PlayerInfo in mode.members():
		if is_special(mode.level_of(p)): skip[p.id] = maxi(0, int((SKIP_SECONDS * Config.rule_scale - (Time.get_ticks_msec() - int(p.meta.get("gg_at", 0))) / 1000.0) / Config.rule_scale))
	return {"names": range(1, 11).map(func(l: int): return rung_name(l)), "hints": range(1, 11).map(func(l: int): return hint(l)), "skip": skip,
		"pads": pads.keys().map(func(pid: int): return [pid, int(pads[pid].owner)])}

# --- the ladder ------------------------------------------------------------------------------------------------
static func rung(level: int) -> Dictionary: return RUNGS[clampi(level, 1, 10) - 1]
static func kind(level: int) -> String: return str(rung(level).kind)
func is_special(level: int) -> bool: return kind(level) != "gun"
func rung_name(level: int) -> String:
	var r := rung(level)
	return str(r.name) if r.kind != "gun" else Registry.item_name("weapon:" + str(r.weapon))
func hint(level: int) -> String: return str(rung(level).get("hint", ""))

func loadout(level: int) -> Array:
	var r := rung(level)
	var items: Array = []
	match str(r.kind):
		"gun": items.append("weapon:" + str(r.weapon))
		"gravity": items.append_array(["tool:gravgun", "weapon:" + GunGame.pick_gun("repeater")])
		_: items.append("weapon:" + GunGame.pick_gun("blaster"))
	if Registry.weapons.has("knife") and "weapon:knife" not in items: items.append("weapon:knife")
	return items

func can_use_tool(p: PlayerInfo, tool: String, _prop: Node) -> bool:
	return tool == "gravgun" and kind(mode.level_of(p)) == "gravity" and mode.phase == GameMode.Phase.PLAY

## Does this kill count for the rung the killer is on?
func qualifies(att: PlayerInfo, _vic: PlayerInfo, cause: String) -> bool:
	match kind(mode.level_of(att)):
		"gun": return true
		"gravity": return cause == "thrown"
		"barrel": return cause == "explosion" and _blasts.any(func(b: Array) -> bool: return int(b[1]) == att.id and Time.get_ticks_msec() - int(b[2]) < 2000)
		"vehicle": return att.vehicle != 0 or cause == "vehicle"
		"trap": return cause == "trap" or cause == "electric"
	return true

# --- setting the stage ----------------------------------------------------------------------------------------
func play_started() -> void:
	if not applies(): return
	if not _hooked:
		_hooked = true
		world.props.prop_removed.connect(_on_removed)
	_clear()
	if not Config.rule("thrown_damage"):
		_prev_live = Config._rules_live.get("thrown_damage", null)
		Config.set_rule("thrown_damage", "on"); _forced_thrown = true
	_spots = PUtil.flat_spots(world, 14, 2.5, 7.0)
	var spots := _spots
	var i := 0
	for n in BARRELS:
		if spots.is_empty(): break
		_spawn(BARREL_ID, spots[i % spots.size()] + Vector3(randf_range(-1, 1), 0.6, randf_range(-1, 1)), barrels); i += 1
	for n in CRATES:
		if spots.is_empty(): break
		_spawn(CRATE_IDS[n % CRATE_IDS.size()], spots[i % spots.size()] + Vector3(randf_range(-1, 1), 0.6, randf_range(-1, 1)), crates); i += 1
	var vpts: Array = world.map.points("vehicles")
	for n in 2:
		var at: Vector3 = vpts[n] if n < vpts.size() else (spots[i % maxi(spots.size(), 1)] + Vector3.UP if not spots.is_empty() else Vector3(64, 20, 64))
		_spawn(VEHICLE_ID, at, vehicles); i += 1
	for n in 3:
		if spots.is_empty(): break
		var pr := _spawn(PAD_ID, spots[i % spots.size()] + Vector3(0, 0.1, 0), [], true)
		if pr != null: pads[pr.pid] = {"owner": 0, "until": 0.0}
		i += 1
	for p: PlayerInfo in mode.members(): Game.set_loadout(p, mode.get_loadout(p))
	mode.objective = "Not every rung is a gun: gravity, barrel, vehicle, trap"
	mode.push_state()

func _spawn(id: String, pos: Vector3, into: Array, frozen := false) -> Prop:
	var pr := world.props.spawn(id, Transform3D(Basis(Vector3.UP, randf() * TAU), pos), 0, frozen)
	if pr != null: into.append(pr.pid)
	return pr

func _clear() -> void:
	for list: Array in [barrels, crates, vehicles, pads.keys()]:
		for pid: int in list: if world.props.get_prop(pid) != null: world.props.remove(pid)
	barrels.clear(); crates.clear(); vehicles.clear(); pads.clear(); _blasts.clear()

func finish() -> void:
	if _forced_thrown:
		_forced_thrown = false
		Config.reset_rule("thrown_damage")
		if _prev_live != null: Config.set_rule("thrown_damage", _prev_live)

func _on_removed(pr: Prop) -> void:
	if pr.explosive: _blasts.append([pr.global_position, pr.last_toucher, Time.get_ticks_msec()])
	while _blasts.size() > 12: _blasts.pop_front()

# --- running ------------------------------------------------------------------------------------------------------
func tick(dt: float) -> void:
	if mode.phase != GameMode.Phase.PLAY or not applies(): return
	_runover()
	_traps()
	_restock -= dt
	if _restock <= 0.0:
		_restock = mode.sc(12.0)
		_top_up()
		_skip_stalled()
	_push_t -= dt
	if _push_t <= 0.0: _push_t = 2.0; mode.push_state()

func _top_up() -> void:
	for list: Array in [barrels, crates, vehicles]:
		list.assign(list.filter(func(pid: int) -> bool: return world.props.get_prop(pid) != null))
	if barrels.size() >= BARRELS - 2 and crates.size() >= CRATES - 1 and vehicles.size() >= 2: return
	var spots := _spots.duplicate()
	spots.shuffle()
	if spots.is_empty(): return
	var k := 0
	while barrels.size() < BARRELS - 2 and k < 4: _spawn(BARREL_ID, spots[k % spots.size()] + Vector3(0, 0.6, 0), barrels); k += 1
	while crates.size() < CRATES - 1 and k < 6: _spawn(CRATE_IDS[k % CRATE_IDS.size()], spots[k % spots.size()] + Vector3(1, 0.6, 0), crates); k += 1
	var vpts: Array = world.map.points("vehicles")
	while vehicles.size() < 2 and k < 8:
		_spawn(VEHICLE_ID, vpts[k % vpts.size()] if not vpts.is_empty() else spots[0] + Vector3.UP, vehicles); k += 1

func _skip_stalled() -> void:
	var now := Time.get_ticks_msec()
	for p: PlayerInfo in mode.members():
		var lvl: int = mode.level_of(p)
		if is_special(lvl) and (now - int(p.meta.get("gg_at", now))) / 1000.0 >= mode.sc(SKIP_SECONDS):
			mode.announce_to(p, "Rung skipped: it took too long", BYTheme.AMBER, 2.0)
			mode._set_level(p, lvl + 1)

## A vehicle with a driver that hits somebody at speed hurts them; the driver gets the kill.
func _runover() -> void:
	var now := Time.get_ticks_msec()
	for pid: int in vehicles:
		var pr := world.props.get_prop(pid)
		if pr == null or not is_instance_valid(pr): continue
		var driver := world.vehicles.driver_of(pr)
		var att: PlayerInfo = Game.players.get(driver)
		var speed := pr.linear_velocity.length()
		if att == null or speed < RUN_SPEED: continue
		var reach := Registry.prop_size(pr.def_id).length() * 0.5 + 0.3
		for v: PlayerInfo in mode.members():
			if v == att or not v.alive or v.vehicle != 0 or now - int(_hit_at.get(v.id, 0)) < 700: continue
			if PUtil.hdist(v.position, pr.global_position) > reach or absf(v.position.y - pr.global_position.y) > 2.2: continue
			_hit_at[v.id] = now
			var dir := pr.linear_velocity.normalized()
			world.combat.damage(v, clampi(int((speed - 3.0) * 12.0), 15, 100), att, "vehicle", dir)
			world.players.impulse(v, dir * 6.0 + Vector3.UP * 3.0)

func on_use(p: PlayerInfo, hit: Dictionary) -> bool:
	if not applies() or hit.is_empty() or hit.get("kind", "") != "prop" or not pads.has(int(hit.get("ref", 0))): return false
	if kind(mode.level_of(p)) != "trap":
		mode.announce_to(p, "Trap pads are for the trap rung (rung 8)", Color(1, 0.7, 0.3), 2.0); return true
	for pid: int in pads: if int(pads[pid].owner) == p.id: _disarm(pid)
	var pid := int(hit.ref)
	pads[pid] = {"owner": p.id, "until": Time.get_ticks_msec() / 1000.0 + mode.sc(TRAP_SECONDS)}
	world.props.set_tint(world.props.get_prop(pid), 3)
	mode.announce_to(p, "Trap armed: lure somebody onto it", BYTheme.AMBER, 2.5)
	mode._sfx("click", p.id)
	mode.push_state()
	return true

func _disarm(pid: int) -> void:
	pads[pid] = {"owner": 0, "until": 0.0}
	var pr := world.props.get_prop(pid)
	if pr != null: world.props.set_tint(pr, 0)

func _traps() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for pid: int in pads.keys():
		var t: Dictionary = pads[pid]
		if int(t.owner) == 0: continue
		var pr := world.props.get_prop(pid)
		if pr == null: pads.erase(pid); continue
		var owner: PlayerInfo = Game.players.get(int(t.owner))
		if owner == null or now > float(t.until): _disarm(pid); continue
		for v: PlayerInfo in mode.members():
			if v == owner or not v.alive or PUtil.hdist(v.position, pr.global_position) > 1.0 or absf(v.position.y - pr.global_position.y) > 1.6: continue
			_disarm(pid)
			if world.combat != null: world.combat.fx("explosion", pr.global_position)
			world.combat.damage(v, 100, owner, "trap", Vector3.UP)
			break

