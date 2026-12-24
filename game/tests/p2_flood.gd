extends Node
## Team P2: the flood mode in one process (listen host, solo): the sea as a level, buoyancy of wood against metal, swimming depth,
## drowning, weapons under water, crews and raft points, building zones, the stages and the solo ending.
## ./gd run -- --host --map=tidewater --mode=flood --port=32552 --no-ui --no-save --rule-scale=0.2 --test=res://tests/p2_flood.gd
const T := preload("res://tests/b_util.gd")
var w: World
var m: FloodMode
var me: PlayerInfo

func _ready() -> void:
	get_tree().create_timer(58.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "p2_flood"))
	await get_tree().process_frame
	w = Game.world; m = w.mode as FloodMode; me = Game.players[1]
	T.ok(m != null and m.id == "flood", "the mode is the flood")
	T.ok(m.pads.size() == 4 and w.voxels.sea == FloodMode.START_LEVEL, "four boatyards, the sea starts at %d" % w.voxels.sea)
	await _sea()
	await _rules()
	await _floats()
	await _swimmer()
	await _nature()
	await _crews()
	await _storm()
	await _round()
	T.finish(get_tree(), "p2_flood")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _sea() -> void:
	var v := w.voxels
	var pad := m.pads[0]
	T.ok(not v.is_fluid(Vector3i(int(pad.x), 8, int(pad.z))), "the boatyard is dry at the start")
	m.sea.snap(10)
	T.ok(v.is_fluid(Vector3i(int(pad.x), 8, int(pad.z))) and v.is_fluid(Vector3i(int(pad.x), 9, int(pad.z))) and not v.is_fluid(Vector3i(int(pad.x), 10, int(pad.z))), "sea level 10 floods the open cells below y 10 and nothing above")
	T.ok(not v.is_fluid(Vector3i(int(pad.x), 3, int(pad.z))), "a solid block under the sea is not water")
	T.ok(not v.is_fluid(Vector3i(-3, 2, 5)), "outside the world there is none")
	m.sea.snap(FloodMode.START_LEVEL)

func _rules() -> void:
	m.force_phase(GameMode.Phase.BUILD)
	await wait(0.3)
	var c := m.crew_of(me)
	T.ok(c >= 0 and m.budget_of(c) == FloodCrews.POINTS_PER_PLAYER, "the player sails with crew %d and has %d raft points" % [c, m.budget_of(c)])
	var pad := m.pads[c]
	T.ok(m.rule_can_spawn_prop(me, "proto_pallet_small", pad + Vector3(1, 1, 1)), "a pallet may be spawned on the own boatyard")
	T.ok(not m.rule_can_spawn_prop(me, "proto_pallet_small", m.pads[(c + 1) % 4] + Vector3(1, 1, 1)), "but not on another boatyard")
	T.ok(not m.rule_can_spawn_prop(me, "vehicle_car_taxi", pad + Vector3(1, 1, 1)), "a vehicle may not be spawned")
	T.ok(FloodCrews.cost("proto_pallet_small") >= 2 and FloodCrews.cost("proto_barrel_c") > FloodCrews.cost("proto_barrel_a"), "an explosive barrel costs more than a plain one")
	var made := 0
	for i in 40:
		if not m.rule_can_spawn_prop(me, "proto_pallet_large", pad + Vector3(0, 1, 0)): break
		var pr := w.props.spawn("proto_pallet_large", Transform3D(Basis(), pad + Vector3(i * 0.1, 1.0 + i, 0)), 1)
		if pr == null: break
		made += 1
	T.ok(made >= 3 and made < 40 and m.spent_of(c) <= m.budget_of(c), "the raft points run out after %d large pallets (spent %d of %d)" % [made, m.spent_of(c), m.budget_of(c)])
	T.ok(not m.rule_can_edit_block(me, Vector3i(int(pad.x) + 30, 9, int(pad.z)), Registry.block_id("planks")), "blocks only inside the own zone")
	T.ok(m.rule_can_edit_block(me, Vector3i(int(pad.x), 9, int(pad.z)), Registry.block_id("planks")), "and inside it")
	T.ok(not m.rule_can_edit_block(me, Vector3i(int(pad.x), 3, int(pad.z)), 0), "the floor of the boatyard cannot be dug out")
	T.ok(not m.rule_can_use_weapon(me) and not m.rule_can_damage(me, me), "no shooting while building")
	for pr: Prop in w.props.props.values(): if pr.owner_peer == 1 and not m._free.has(pr.pid): w.props.remove(pr.pid)
	var starters := 0
	for pr: Prop in w.props.props.values(): if pr.owner_peer == 1 and m._free.has(pr.pid): starters += 1
	T.ok(starters >= 10, "the starter materials of the boatyard belong to the crew and cost nothing (%d)" % starters)

func _floats() -> void:
	m.solo = true
	m.force_phase(GameMode.Phase.PLAY)
	await wait(0.3)
	m.round_stage_t = 1e9
	var pad := m.pads[m.crew_of(me)]
	for pr: Prop in w.props.props.values(): pr.freeze = true
	var wood := w.props.spawn("proto_pallet_small", Transform3D(Basis(), pad + Vector3(-4, 0.3, -4)), 1)
	var metal := w.props.spawn("kitchen_fridge_a", Transform3D(Basis(), pad + Vector3(-4, 0.9, 0)), 1)
	var barrel := w.props.spawn("proto_barrel_a", Transform3D(Basis(), pad + Vector3(-4, 0.4, 4)), 1)
	await wait(1.0)
	var y0 := wood.global_position.y
	m.sea.snap(12)
	await wait(9.0)
	T.ok(wood.global_position.y > y0 + 2.5 and wood.global_position.y > 10.5, "the sea lifts a wooden pallet from y %.1f to %.1f" % [y0, wood.global_position.y])
	T.ok(barrel.global_position.y > 10.5, "and a barrel (y %.1f)" % barrel.global_position.y)
	T.ok(metal.global_position.y < 9.5, "while a metal fridge stays on the floor (y %.1f)" % metal.global_position.y)
	T.ok(w.matter.is_wet(wood), "what floats is wet")
	for p in [wood, metal, barrel]: w.props.remove(p.pid)
	m.sea.snap(FloodMode.START_LEVEL)

func _swimmer() -> void:
	var pad := m.pads[m.crew_of(me)]
	T.player(1, pad + Vector3(0, 0.1, 0))
	me.health = 100; me.alive = true
	m.sea.snap(14)
	T.ok(Swim.deep(w, me.position) and m._under(me), "at sea level 14 the shoulders and the eyes are under water")
	T.ok(not m.rule_can_use_weapon(me), "no weapon under water")
	m._air[1] = FloodMode.AIR_SECONDS + 1.0
	m._hurt(0.25)
	T.ok(me.health < 100, "a drowning player takes damage (%d)" % me.health)
	m.sea.snap(FloodMode.START_LEVEL)
	m._air.clear(); m._cold.clear()
	me.health = 100; me.alive = true

## Seats, fire and burning props respect the sea level.
func _nature() -> void:
	var pad := m.pads[m.crew_of(me)]
	m.sea.snap(FloodMode.START_LEVEL)
	# a flame on a plank block goes out when the sea closes over it
	var cell := Vector3i(int(pad.x) + 8, 8, int(pad.z))
	w.voxels.set_block(cell, Registry.block_id("planks"))
	T.ok(w.sim.fire.ignite(cell, 0, cell) and w.sim.fire.cells.has(cell), "a plank block burns on dry land")
	m.sea.snap(11)
	T.ok(not w.sim.fire.cells.has(cell), "and the flame is out once the sea level is above it")
	T.ok(not w.sim.fire.ignite(cell, 0, cell), "it cannot be lit again under water")
	m.sea.snap(FloodMode.START_LEVEL)
	# a burning wooden prop is put out by the water
	var pallet := w.props.spawn("proto_pallet_small", Transform3D(Basis(), pad + Vector3(-6, 0.4, 2)), 1)
	await wait(0.6)
	T.ok(w.matter.ignite(pallet, 0) and w.matter.is_burning(pallet), "a wooden pallet catches fire")
	m.sea.snap(12)
	await wait(4.0)
	T.ok(not w.matter.is_burning(pallet), "and stops burning when the sea lifts it")
	w.props.remove(pallet.pid)
	m.sea.snap(FloodMode.START_LEVEL)
	# a sitter is stood up when the water reaches the head
	var chair := w.props.spawn("furniture_chair_a", Transform3D(Basis(), pad + Vector3(-6, 0.6, -3)), 1)
	await wait(0.8)
	T.player(1, chair.global_position + Vector3(0, 0.1, 0))
	me.alive = true
	T.ok(w.vehicles.enter(me, chair) and me.vehicle == chair.pid, "the player sits on a chair")
	m.sea.snap(14)
	m._hurt(0.25)
	T.ok(me.vehicle == 0, "the sea stands the sitter up")
	w.props.remove(chair.pid)
	m.sea.snap(FloodMode.START_LEVEL)
	m._air.clear(); m._cold.clear()
	me.health = 100; me.alive = true

## Players are shared out over the boatyards: opposite yards first, the least crowded next; two teams on the option.
func _crews() -> void:
	var guests: Array[PlayerInfo] = []
	for i in 3:
		var g := PlayerInfo.new(); g.id = 20 + i; g.name = "Guest%d" % i; g.ready = true; g.alive = true
		Game.players[g.id] = g; guests.append(g)
		m.joined(g)
	var got := [m.crew_of(me)] + guests.map(func(g: PlayerInfo): return m.crew_of(g))
	T.ok(got.size() == 4 and got.slice(0, 4).duplicate().filter(func(c: int): return got.count(c) == 1).size() == 4, "four players sit on four different boatyards: %s" % str(got))
	var fifth := PlayerInfo.new(); fifth.id = 30; fifth.ready = true; Game.players[30] = fifth
	m.joined(fifth)
	T.ok(m.crew_members(m.crew_of(fifth)).size() == 2, "the fifth joins a crew of one")
	T.ok(m.budget_of(m.crew_of(fifth)) == 2 * FloodCrews.POINTS_PER_PLAYER, "and the crew's raft points are pooled")
	Config.args["flood_crews"] = "2"
	var sixth := PlayerInfo.new(); sixth.id = 31; sixth.ready = true; Game.players[31] = sixth
	m.joined(sixth)
	T.ok(m.crew_of(sixth) in [0, 2] and sixth.team in [1, 2], "with the teams option only the opposite yards are used (crew %d, team %d)" % [m.crew_of(sixth), sixth.team])
	Config.args.erase("flood_crews")
	var mate: PlayerInfo = m.crew_members(m.crew_of(fifth)).filter(func(o: PlayerInfo): return o != fifth)[0]
	T.ok(m.phase == GameMode.Phase.PLAY and not m.rule_can_damage(fifth, mate) and m.rule_can_damage(guests[0], me) or m.crew_of(guests[0]) == m.crew_of(me), "crew mates are safe from each other, other crews are not")
	for p: PlayerInfo in guests + [fifth, sixth]: Game.players.erase(p.id)

## The island and the cliffs must not be a way to win: from stage LAND_STAGE dry ground hurts, a raft over the water does not.
func _storm() -> void:
	var spot := w.map.board_spot()
	var hi := 0
	for z in range(0, 128, 3):
		for x in range(0, 128, 3): hi = maxi(hi, int(w.map.surface_y(x, z)))
	T.ok(hi > m.final_level(), "the map has dry ground above the final level (%d > %d), so the storm rule is what stops a land camp" % [hi, m.final_level()])
	m.stage = FloodMode.LAND_STAGE - 1
	m.sea.snap(FloodMode.START_LEVEL + 2 * (FloodMode.LAND_STAGE - 1))
	spot.y = float(w.voxels.height_at(int(spot.x), int(spot.z)))
	T.player(1, spot + Vector3(0, 0.05, 0))
	me.health = 100; me.alive = true
	m._air.clear(); m._cold.clear(); m._land.clear()   # what the swimmer section left over (air above the limit, cold) is not part of this check
	await wait(0.3)
	T.ok(m._on_dry_land(me), "the lighthouse island counts as dry land")
	m._land[1] = FloodMode.LAND_GRACE + 1.0
	for i in 12: m._hurt(0.25); await wait(0.1)
	T.ok(me.health == 100, "before the storm stage standing on land is safe (stage %d, health %d, phase %d, next rise in %.1f s)" % [m.stage, me.health, m.phase, m.round_stage_t])
	m.stage = FloodMode.LAND_STAGE
	m._land[1] = FloodMode.LAND_GRACE + 1.0
	var i := 0
	while me.health == 100 and i < 14: m._hurt(0.25); await wait(0.1); i += 1
	T.ok(me.health < 100, "from the storm stage a player who stays on dry land is hurt (%d)" % me.health)
	me.health = 100; me.alive = true
	T.player(1, m.pads[0] + Vector3(0, 12.0, 0))
	m._land[1] = FloodMode.LAND_GRACE + 1.0
	T.ok(not m._on_dry_land(me), "in the air above the water is not dry land")
	m.stage = 0
	m._land.clear()
	m.sea.snap(FloodMode.START_LEVEL)
	me.health = 100; me.alive = true

func _round() -> void:
	T.ok(m.phase == GameMode.Phase.PLAY and m.solo, "the solo flood is running")
	m.stage = 0; m.round_stage_t = 0.0
	await wait(0.4)
	T.ok(m.stage == 1 and m.sea.target == FloodMode.START_LEVEL + FloodMode.RISE, "the first stage orders the sea %d m higher" % FloodMode.RISE)
	await wait(1.5)
	T.ok(m.sea.level == FloodMode.START_LEVEL + FloodMode.RISE, "the sea reached level %d" % m.sea.level)
	m._wave_t = 0.0
	await wait(0.3)
	T.ok(m.drones.count() >= 3, "solo practice: a wave of %d drones comes for the raft" % m.drones.count())
	Game.services.submit_record("flood_afloat", [me], 95.0)
	T.ok(Game.services.records.server.has(Records.key("tidewater", "flood", "flood_afloat")), "a time afloat is a server record")
	var s := m.state()
	T.ok(s.has("flood") and s.flood.crews.size() == 4 and int(s.flood.sea) == m.sea.level, "the state carries the sea and four crews")
	w.players.kill(me, null, "test")
	await wait(1.2)
	T.ok(m.phase == GameMode.Phase.END and not m.result.is_empty() and m.result.title == "Swept away", "with nobody alive the solo flood ends: %s" % str(m.result.get("title")))
	var opts := m.vote_options
	T.ok(opts.size() >= 2 and opts[0][1] == "flood" and opts[0][0] == "tidewater", "the end screen offers the rematch first (%d options)" % opts.size())
	T.ok(opts.all(func(o: Array): return Registry.MAPS.has(o[0]) and (Registry.MODES.has(o[1]) or o[1] in CartLibrary.vote_modes())), "every option names a real map and a built-in or installed cartridge mode")
	T.ok(not m.mutator_options.is_empty() and m.mutator_options.all(func(id: String): return Mutators.is_allowed("flood", id)), "the twist vote offers declared twists: %s" % str(m.mutator_options))
	T.ok(Registry.maps_for("flood") == ["tidewater"] and "flood" in Registry.modes_for("tidewater"), "the registry pairs the flood with Tidewater")
