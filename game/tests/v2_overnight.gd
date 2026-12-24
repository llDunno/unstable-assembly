extends Node
## V2: Overnight Machines (93) and the TODO "an Anchor never runs unwatched": flowing water, falling sand, walkers, vehicles' engines, thrusters and explosions only run
## where a player is near (FactoryManager.runs_here / runs_at); inside an active Anchor area they run at a low speed only while the server is empty AND the host allowed `overnight`.
## ./gd run -- --host --map=flatgrass --port=33633 --no-ui --no-save --test=res://tests/v2_overnight.gd
const T := preload("res://tests/b_util.gd")
var w: World
var fm: FactoryManager
var am: AnchorManager
var me: PlayerInfo
const G := 16

func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "v2_overnight"))
	while Game.world == null or Game.players.is_empty(): await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	w = Game.world; fm = w.factory; am = fm.anchors
	me = T.player(1, Vector3(30, G, 30))
	fm.watch_radius = 30.0
	T.add_floor(w)
	await _run()
	T.finish(get_tree(), "v2_overnight")

func _water_cells(c0: Vector3i) -> int:
	var n := 0
	for x in range(c0.x - 6, c0.x + 7): for z in range(c0.z - 6, c0.z + 7):
		if w.voxels.get_block(Vector3i(x, G, z)) == Registry.block_id("water"): n += 1
	return n

func _run() -> void:
	await get_tree().create_timer(0.6).timeout
	T.ok(fm.runs_here(Vector3i(31, G, 31)), "near the player the rules run")
	var far := Vector3i(110, G, 110)
	me.position = Vector3(30, G, 30)
	# stone patch so water and sand have somewhere to sit
	var stone := Registry.block_id("stone")
	for x in range(100, 121): for z in range(100, 121): w.voxels.set_block(Vector3i(x, G - 1, z), stone, 0)
	T.ok(not fm.runs_here(far) and not fm.runs_at(Vector3(110.5, G, 110.5)), "far from every player nothing runs (%s)" % str(far))
	# water
	am.online_override = 1
	T.ok(w.sim.pour(far, 1), "a water source far away")
	w.sim.advance(5.0)
	T.ok(_water_cells(far) <= 1, "unwatched: the water stays a source (%d cells)" % _water_cells(far))
	# sand
	var sand := Registry.block_id("sand")
	w.voxels.set_block(Vector3i(115, G + 3, 115), sand, 0)
	w.sim.advance(3.0)
	T.ok(w.voxels.get_block(Vector3i(115, G + 3, 115)) == sand, "unwatched: sand hangs in the air")
	# walker
	for x in range(100, 121): for z in range(100, 121): pass
	var z1 := w.npcs.spawn("walker", Vector3(105.5, G, 105.5), {"target": "point", "point": Vector3(115.5, G, 105.5), "breaks": false})
	await get_tree().create_timer(2.0).timeout
	T.ok(z1 != null and z1.pos.distance_to(Vector3(105.5, G, 105.5)) < 0.2, "unwatched: the walker stands still (moved %.2f m)" % (z1.pos.distance_to(Vector3(105.5, G, 105.5)) if z1 else -1.0))
	# explosion
	var tnt_cell := Vector3i(110, G, 110)
	var near_block := Vector3i(111, G - 1, 110)
	T.ok(w.voxels.get_block(near_block) == stone, "a block beside the blast")
	w.combat.explode(Vector3(110.5, G + 0.5, 110.5), 3.0, 40.0, 1)
	T.ok(fm._blasts.size() == 1 and w.voxels.get_block(near_block) == stone, "unwatched: an explosion waits (%d waiting)" % fm._blasts.size())
	# an Anchor covers the far patch, the server is empty, but the host did not allow Overnight
	var a := fm._place("f_anchor", Vector3i(110, G, 100), 0.0, 1)
	var am_m: FMachine = fm.machine_of_pid(a.pid)
	for i in 30: am_m.accept("coal")
	am.online_override = 0
	am.tick(1.0)
	var rec: AnchorManager.Rec = am.recs[a.pid]
	T.ok(rec.on, "the Anchor works (%s)" % rec.why)
	var hits := 0
	for i in 60:
		await get_tree().physics_frame
		if fm.runs_here(far): hits += 1
	T.ok(hits == 0, "no Overnight permission: the Anchor area still runs nothing while the server is empty (%d of 60 frames)" % hits)
	var g_chip := w.props.spawn("gadget_chip", Transform3D(Basis(), Vector3(110.5, G + 0.5, 105.5)), 1, true)
	var g: Gadget = w.logic.gadgets.get(g_chip.pid)
	var runs := 0
	for i in 20:
		fm.clock += 0.1
		if am.chip_may_run(g): runs += 1
	T.ok(runs == 0, "and its chips sleep (%d of 20)" % runs)
	# now the host allows it
	Config.args["overnight"] = "true"
	hits = 0
	for i in 120:
		await get_tree().physics_frame
		if fm.runs_here(far): hits += 1
	T.ok(hits >= 5 and hits <= 45, "Overnight on, server empty: the area runs on one frame in %d (%d of 120)" % [AnchorManager.NIGHT_DIV, hits])
	T.ok(not fm.runs_here(Vector3i(10, G, 120)), "outside the Anchor area still nothing")
	runs = 0
	for i in 20:
		fm.clock += 0.1
		if am.chip_may_run(g): runs += 1
	T.ok(runs >= 3 and runs <= 5, "its chips run at 2 Hz (%d of 20 ticks over 2 s)" % runs)
	# the same water, sand, walker, blast now move slowly
	await get_tree().create_timer(6.0).timeout
	T.ok(_water_cells(far) > 1, "overnight the water flows (%d cells)" % _water_cells(far))
	T.ok(fm._blasts.is_empty() and w.voxels.get_block(near_block) != stone, "overnight the waiting explosion goes off")
	var moved := z1.pos.distance_to(Vector3(105.5, G, 105.5))
	T.ok(moved > 0.3, "overnight the walker walks, slowly (%.2f m in 6 s)" % moved)
	# players online elsewhere: Overnight does not apply
	am.online_override = 1
	hits = 0
	for i in 60:
		await get_tree().physics_frame
		if fm.runs_here(far): hits += 1
	T.ok(hits == 0, "with players online elsewhere the Anchor area runs no world rules")
	# ModeOptions
	T.ok(not ModeOptions.find("sandbox", "overnight").is_empty() and not ModeOptions.find("millrace", "overnight").is_empty() and ModeOptions.find("brawl", "overnight").is_empty(), "the host option is in the Sandbox and Millrace lists")
	T.ok(not bool(ModeOptions.find("sandbox", "overnight").default), "off by default")
	# a player coming near gets things going again
	am.online_override = -1
	Config.args["overnight"] = "false"
	me.position = Vector3(106, G, 106)
	await get_tree().create_timer(0.8).timeout
	T.ok(fm.runs_here(far), "a player near the place: everything runs")
