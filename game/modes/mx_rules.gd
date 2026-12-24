class_name MxRules
extends RefCounted
## Server side of the mode extras for one RoundMode: the active mutators and the timed effects of the Game Master, the rule
## filters that RoundMode runs after its own rule_* hooks, and the sub-systems (rule ballot, Game Master seat, challenge
## night, contraption awards). Clients only receive state() inside the mode state and show it (modes/mx_client.gd).
const GIANT := 1.8
const BARREL := "proto_barrel_c"
const RAIN_EVERY := 30.0
const SWAP_EVERY := 45.0
const GRAVITY_LOW := 0.4
const GRIP_ICE := 0.12

var mode: RoundMode
var world: World
var active: Array = []          ## mutator ids in force this round
var timed := {}                 ## effect id -> msec at which it ends (Game Master: "low_gravity", "slippery", "double_speed", "fog")
var mods: Array = [1.0, 1.0, 1.0, 1.0]   ## gravity, jump, speed, grip: what the movement code of every peer uses
var fog := false
var ballot: MxBallot
var gm: MxGm
var awards: MxAwards
var night_note := ""            ## one line about the night shown on the end screen
var _rain_t := 0.0
var _swap_t := 0.0
var _barrels: Array = []
var _played := false

func _init(m: RoundMode) -> void:
	mode = m
	ballot = MxBallot.new(self); gm = MxGm.new(self); awards = MxAwards.new(self)

# --- life of a world --------------------------------------------------------------------------------
func begin() -> void:
	world = mode.world
	if not Net.is_server(): return
	Mutators.network_session_check()
	if mode.has_rounds() and bool(Config.sv("mutators", true)):
		for id: String in Mutators.take_for(mode.id): _enable(id)
	else:
		Mutators.queue = []; Mutators.chain = false
	gm.begin(); awards.begin(); MxNight.world_started(self)
	if not world.props.prop_added.is_connected(_prop_added): world.props.prop_added.connect(_prop_added)
	recompute()

func finish() -> void:
	PMsg.set_mods([1.0, 1.0, 1.0, 1.0])
	Engine.time_scale = 1.0

## The round starts: things a mutator does once.
func play_started() -> void:
	if not Net.is_server(): return
	_played = true
	_rain_t = mode.sc(RAIN_EVERY); _swap_t = mode.sc(SWAP_EVERY)
	for id: String in active: _on_play(id)
	if not active.is_empty():
		var names := active.map(func(id: String): return Mutators.title(id))
		var line := "Twist: " + " + ".join(names)
		mode.get_tree().create_timer(1.7).timeout.connect(func():   # after "GO!" has been seen
			if is_instance_valid(mode) and mode.phase == GameMode.Phase.PLAY: Game.announce(line, Color(1.0, 0.8, 0.35), 3.5))
	push()

func push() -> void: mode.push_state()

# --- mutators ----------------------------------------------------------------------------------------
func has(id: String) -> bool: return id in active

## Adds a mutator (at the start of a round, or by a ballot or an admin in the middle of one).
func add(id: String) -> bool:
	if id in active or active.size() >= Mutators.MAX_ACTIVE or not Mutators.is_allowed(mode.id, id): return false
	_enable(id)
	if _played: _on_play(id)
	recompute(); push()
	return true

func _enable(id: String) -> void:
	if id in active: return
	active.append(id)
	if id == "giant_props" and world != null: for pr: Prop in world.props.props.values(): _grow(pr)

func _on_play(id: String) -> void:
	match id:
		"tiny_pads": _shrink_pads()
		"one_hit": for p: PlayerInfo in mode.living(): _one_hp(p)
		"barrel_people": for p: PlayerInfo in mode.living(): _barrel(p)
		"physgun_only":
			for p: PlayerInfo in mode.members(): Game.set_loadout(p, mode.get_loadout(p))
			_scatter_props()
		"barrel_rain": _rain_t = mode.sc(RAIN_EVERY)
		"swap_places": _swap_t = mode.sc(SWAP_EVERY)

## Movement numbers from the mutators and the timed effects together.
func recompute() -> void:
	var g := 1.0; var j := 1.0; var s := 1.0; var grip := 1.0
	fog = false
	for id: String in active + timed.keys():
		match id:
			"low_gravity": g *= GRAVITY_LOW
			"no_jumping": j = 0.0
			"double_speed": s *= 2.0 if id in active else 1.6
			"slippery": grip *= GRIP_ICE
			"fog": fog = true
	mods = [g, j, s, grip]
	PMsg.set_mods(mods)
	if world != null and world.props != null:
		for pr: Prop in world.props.props.values(): if is_instance_valid(pr): pr.gravity_scale = g

## A Game Master effect for `seconds` (real time, so slow motion does not stretch it).
func add_timed(id: String, seconds: float) -> void:
	timed[id] = Time.get_ticks_msec() + int(seconds * 1000.0)
	recompute(); push()

func _expire() -> void:
	var now := Time.get_ticks_msec()
	var gone := timed.keys().filter(func(k): return now >= int(timed[k]))
	if gone.is_empty(): return
	for k in gone: timed.erase(k)
	recompute(); push()

func tick(dt: float) -> void:
	if not Net.is_server() or world == null: return
	_expire()
	gm.tick(dt); awards.tick(dt)
	if mode.phase != GameMode.Phase.PLAY: return
	ballot.tick(dt)
	if "one_hit" in active:
		for p: PlayerInfo in mode.living(): if p.health > 1: _one_hp(p)
	if "barrel_rain" in active:
		_rain_t -= dt
		if _rain_t <= 0.0: _rain_t = mode.sc(RAIN_EVERY); rain(3, Vector3.INF)
	if "swap_places" in active:
		_swap_t -= dt
		if _swap_t <= 0.0: _swap_t = mode.sc(SWAP_EVERY); swap_places(null)

# --- rule filters (RoundMode calls these with the answer of the mode's own rule_*) ----------------------------
func can_edit_block(p: PlayerInfo, res: bool) -> bool: return res and not (gm.is_gm(p) and mode.has_rounds())
func can_spawn_prop(p: PlayerInfo, res: bool) -> bool: return res and not (gm.is_gm(p) and mode.has_rounds())
func can_use_weapon(p: PlayerInfo, res: bool) -> bool:
	if gm.is_gm(p) or "physgun_only" in active: return false
	return res
func can_use_tool(p: PlayerInfo, tool: String, res: bool) -> bool:
	if gm.is_gm(p): return false
	if "physgun_only" in active and mode.phase == GameMode.Phase.PLAY: return tool == "physgun"
	return res
func can_damage(att: PlayerInfo, vic: PlayerInfo, res: bool) -> bool:
	if gm.is_gm(att) or gm.is_gm(vic): return false
	return res
func can_noclip(p: PlayerInfo, res: bool) -> bool: return true if gm.is_gm(p) else res
func respawn_delay(p: PlayerInfo, d: float) -> float: return 1.0 if gm.is_gm(p) else d
func loadout(p: PlayerInfo, items: Array) -> Array:
	if gm.is_gm(p): return []
	if "physgun_only" in active: return ["tool:physgun"]
	return items

func spawned(p: PlayerInfo) -> void:
	if not Net.is_server(): return
	if gm.is_gm(p): gm.make_director(p); return
	if mode.phase == GameMode.Phase.PLAY or mode.phase == GameMode.Phase.WARMUP:
		if "one_hit" in active and mode.phase == GameMode.Phase.PLAY: _one_hp(p)
		if "barrel_people" in active: _barrel(p)

func _one_hp(p: PlayerInfo) -> void:
	if p.health <= 1: return
	p.health = 1; Game.push_info(p)

func _barrel(p: PlayerInfo) -> void:
	if p.disguise != BARREL and world.players != null: world.players.set_disguise(p, BARREL)

# --- effects shared by mutators and the Game Master ---------------------------------------------------------------
## `count` explosive barrels fall out of the sky around `at` (or above random living players when at is INF).
func rain(count: int, at: Vector3) -> void:
	var live: Array = mode.living()
	if at == Vector3.INF and live.is_empty(): return
	for i in count:
		var c: Vector3 = at if at != Vector3.INF else (live.pick_random() as PlayerInfo).position
		var a := randf() * TAU
		var pos := c + Vector3(cos(a), 0.0, sin(a)) * randf_range(1.5, 6.0)
		pos.y = minf(c.y + 16.0, 44.0)
		var pr := world.props.spawn(BARREL, Transform3D(Basis(Vector3.UP, randf() * TAU), pos), 0, false)
		if pr != null: _barrels.append(pr.pid)
	while _barrels.size() > 9:
		world.props.remove(int(_barrels.pop_front()))
	mode._sfx("spawn")

## Two living players on foot trade places. With `first` the player is swapped with a random other one.
func swap_places(first: PlayerInfo) -> bool:
	var pool: Array = mode.living().filter(func(p: PlayerInfo): return p.vehicle == 0 and not gm.is_gm(p))
	if pool.size() < 2: return false
	pool.shuffle()
	var a: PlayerInfo = first if first != null and first in pool else pool[0]
	pool.erase(a)
	var b: PlayerInfo = pool[0]
	var pa := a.position; var pb := b.position
	world.players.teleport(a, Transform3D(Basis(Vector3.UP, a.yaw), pb))
	world.players.teleport(b, Transform3D(Basis(Vector3.UP, b.yaw), pa))
	Game.announce("Swap with %s!" % b.name, Color(0.6, 0.85, 1.0), 2.0, a.id)
	Game.announce("Swap with %s!" % a.name, Color(0.6, 0.85, 1.0), 2.0, b.id)
	mode._sfx("rotate", a.id); mode._sfx("rotate", b.id)
	return true

func _grow(pr: Prop) -> void:
	if not is_instance_valid(pr) or pr.has_meta("mx_scale"): return
	MxProps.scale_prop(pr, GIANT, true)

func _prop_added(pr: Prop) -> void:
	if "giant_props" in active: _grow(pr)
	if world != null and mods[0] != 1.0: pr.gravity_scale = mods[0]

func _shrink_pads() -> void:
	var cells := []
	for pad: Vector3 in world.map.points("pads"):
		var y := floori(pad.y) - 1
		var n := SkyStack.PAD_CELLS
		for i in n:
			for k in n:
				if i in [0, n - 1] or k in [0, n - 1]: cells.append(Vector3i(floori(pad.x) + i, y, floori(pad.z) + k))
	if not cells.is_empty(): world.voxels.set_blocks(cells, 0, 0)

## Physics-only rounds need things to throw.
func _scatter_props() -> void:
	var pts: Array = world.map.points("pickups")
	var ids := ["kitchen_crate", "proto_barrel_a", "city_box_a", "dungeon_barrel_small"]
	for i in mini(pts.size() * 2, 14):
		var base: Vector3 = pts[i % pts.size()] + Vector3(randf_range(-3, 3), 1.0 + (i / pts.size()) * 0.9, randf_range(-3, 3))
		world.props.spawn(ids[i % ids.size()], Transform3D(Basis(Vector3.UP, randf() * TAU), base), 0, false)

# --- state for the clients ---------------------------------------------------------------------------------------------
func state() -> Dictionary:
	var s := {"mut": active.duplicate(), "timed": timed.keys(), "mods": mods.duplicate(), "fog": fog, "opts": ModeOptions.snapshot(mode.id)}
	var g := gm.state()
	if not g.is_empty(): s["gm"] = g
	var b := ballot.state()
	if not b.is_empty(): s["ballot"] = b
	var a := awards.state()
	if not a.is_empty(): s["awards"] = a
	var n := MxNight.state(mode)
	if not n.is_empty(): s["night"] = n
	return s

## The round ended: the ballot closes, a night scores it. Returns how long the end screen stays (the podium needs longer).
func round_ended(res: Dictionary, seconds: float) -> float:
	ballot.open = false
	if MxNight.active:
		MxNight.round_ended(self, res)
		if MxNight.index + 1 >= MxNight.ROUNDS: seconds = maxf(seconds, MxNight.FINAL_SECONDS)
	return seconds
