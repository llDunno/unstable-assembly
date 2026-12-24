extends Node
## V2: Ghost Plans (61): a plan made from a blueprint, blocks and props counted as they are set, the nearest pieces placed for a player, the limits, saved and loaded, and the ghost drawn by the client.
## ./gd run -- --host --map=void --port=33637 --no-ui --no-save --test=res://tests/v2_plans.gd
const T := preload("res://tests/b_util.gd")
var w: World
var pm: PlanManager
var me: PlayerInfo

func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "v2_plans"))
	await get_tree().process_frame
	w = Game.world; pm = w.plans
	T.add_floor(w)
	me = T.player(1, Vector3(40, 0.05, 36))
	await get_tree().create_timer(0.8).timeout
	await _run()
	T.finish(get_tree(), "v2_plans")

func b(key: String) -> int: return Registry.block_id(key)

func _run() -> void:
	# a small design: a plank wall 5 x 3 with a stone post and a NOT gate facing east, and a crate
	var o := Vector3i(40, 1, 40)
	var cells := {}
	for x in 5: for y in 3: cells[o + Vector3i(x, y, 0)] = b("planks")
	cells[o + Vector3i(5, 0, 0)] = b("stone")
	cells[o + Vector3i(5, 1, 0)] = LbDefs.id_for(LbDefs.NOT, 1)
	for c: Vector3i in cells: w.voxels.set_block(c, cells[c], 0)
	var crate := w.props.spawn("city_box_a", Transform3D(Basis(), Vector3(43.5, 1.35, 42.5)), 1, true)
	var r := Blueprint.capture(w, [crate.pid], o, o + Vector3i(5, 2, 0), 1)
	T.ok(r.ok, "a blueprint of the design is captured: %s" % str(r.get("text", "")))
	var bp: Dictionary = Blueprint.parse(Blueprint.encode(r.bp)).bp
	# clear it
	for c: Vector3i in cells: w.voxels.set_block(c, 0, 0)
	w.props.remove(crate.pid)
	await get_tree().create_timer(0.3).timeout
	# lay the plan at the same place, not turned
	var origin := Vector3(40.5, 1.0, 40.5)
	T.ok(pm.create(1, bp, origin, 0.0, "Wall") == "", "the plan is laid")
	var pl: PlanManager.Plan = pm.plans.values()[0]
	var lo := Vector3i(100000, 100000, 100000)
	for c: Array in pl.cells: lo = lo.min(c[0])
	o = lo   # where the plan put its blocks (the blueprint anchors them on the middle of its base)
	var spot: Vector3 = (pl.pieces[0].xf as Transform3D).origin
	T.ok(pl.want.size() == 17 and pl.pieces.size() == 1, "17 block pieces and one prop (%d, %d)" % [pl.want.size(), pl.pieces.size()])
	T.ok(pl.finished() == 0 and pl.percent() == 0, "nothing stands yet")
	# set blocks by hand
	for x in 5: w.voxels.set_block(o + Vector3i(x, 0, 0), b("planks"), 1)
	T.ok(pl.blocks_done() == 5 and pl.contrib.get(me.name, 0) == 5, "five planks stand and are credited (%d, %s)" % [pl.blocks_done(), str(pl.contrib)])
	w.voxels.set_block(o + Vector3i(2, 0, 0), b("stone"), 1)
	T.ok(pl.blocks_done() == 4, "a wrong block does not count")
	w.voxels.set_block(o + Vector3i(2, 0, 0), b("planks"), 1)
	T.ok(pl.blocks_done() == 5, "and the right one does again")
	w.voxels.set_block(o + Vector3i(0, 0, 0), 0, 1)
	T.ok(pl.blocks_done() == 4, "taking a piece away takes it off the count")
	# a lit variant of a signal block counts as its base
	w.voxels.set_block(o + Vector3i(5, 1, 0), LbDefs.id_for(LbDefs.NOT, 0), 1)
	T.ok(not pl.done.has(BeltSim.key_of(o + Vector3i(5, 1, 0))), "a gate turned the wrong way does not count")
	w.voxels.set_block(o + Vector3i(5, 1, 0), LbDefs.id_for(LbDefs.NOT, 1), 1)
	T.ok(pl.done.has(BeltSim.key_of(o + Vector3i(5, 1, 0))), "the right way does")
	# the nearest pieces are set for a player
	me.position = Vector3(o) + Vector3(2.5, 0.0, -2.0)
	var n := pm.fill_near(me, pl, 8)
	T.ok(n > 0 and n <= 8, "place nearby set %d blocks" % n)
	var before := pl.blocks_done()
	n = pm.fill_near(me, pl, 8)
	n += pm.fill_near(me, pl, 8)
	T.ok(pl.blocks_done() >= before + 1 and pl.blocks_done() == pl.want.size(), "and again until the blocks are all there (%d of %d)" % [pl.blocks_done(), pl.want.size()])
	# a far player cannot fill
	var cell := o + Vector3i(1, 2, 0)
	w.voxels.set_block(cell, 0, 0)
	me.position = Vector3(5, 1.0, 5)
	T.ok(pm.fill_block(me, pl, cell) != "", "too far to place")
	me.position = Vector3(o) + Vector3(2.5, 0.0, -2.0)
	T.ok(pm.fill_block(me, pl, cell) == "" and pl.done.has(BeltSim.key_of(cell)), "near enough: placed")
	# a cell of the plan with something else in it is blocked: counted, said so, and place nearby tells why
	var cell2 := o + Vector3i(3, 2, 0)
	w.voxels.set_block(cell2, b("stone"), 0)
	T.ok(pl.done.has(BeltSim.key_of(cell2)) == false and pm.blocked_count(pl) == 1, "stone where the plan wants planks: one blocked cell (%d)" % pm.blocked_count(pl))
	T.ok(pm.blocked_count(pl, Vector3(o) + Vector3(3.5, 2.5, 0.5), true) == 1 and pm.blocked_count(pl, Vector3(500, 5, 500), true) == 0, "blocked cells are counted within reach")
	T.ok(pm.fill_block(me, pl, cell2) != "", "and cannot be filled")
	w.voxels.set_block(cell2, 0, 0)
	T.ok(pm.blocked_count(pl) == 0, "dug out: not blocked any more")
	w.voxels.set_block(cell2, b("planks"), 1)
	# the prop
	T.ok(pl.props_done() == 0, "the crate is missing")
	var near := w.props.spawn("city_box_a", Transform3D(Basis(Vector3.UP, 0.2), spot), 1, true)
	await get_tree().create_timer(1.4).timeout
	T.ok(pl.props_done() == 1 and pl.percent() == 100, "a crate where the plan wants one completes it (%d%%)" % pl.percent())
	w.props.set_user_frozen(near, false)
	near.global_position = spot + Vector3(4, 0, 0)
	await get_tree().create_timer(1.4).timeout
	T.ok(pl.props_done() == 0, "moved away, it stops counting")
	w.props.remove(near.pid)
	await get_tree().create_timer(0.3).timeout
	T.ok(pm.fill_prop(me, pl) == "" and pl.props_done() == 1, "place a prop makes the missing one")
	# the client's ghost
	var v := pm.view
	T.ok(v != null and v.ghosts.has(pl.id), "the client has the ghost")
	await get_tree().create_timer(1.0).timeout
	var g: PlanView.Ghost = v.ghosts[pl.id]
	T.ok(g.blocks_total == 17 and g.blocks_done == 17 and g.percent() == 100, "its progress follows: %s" % g.text())
	var shown := 0
	for i in g.cells.size(): shown += int(g.shown[i])
	T.ok(shown == 0, "every ghost block is hidden where the real one stands (%d drawn)" % shown)
	w.voxels.set_block(o + Vector3i(3, 1, 0), 0, 0)
	await get_tree().create_timer(0.8).timeout
	shown = 0
	for i in g.cells.size(): shown += int(g.shown[i])
	T.ok(shown == 1 and pl.blocks_done() == 16, "break one and its ghost comes back (%d drawn)" % shown)
	T.ok(pm.list_for_ui().size() == 1 and str(pm.list_for_ui()[0].name) == "Wall", "the workshop lists it")
	# saving and loading
	var part := pm.save_part()
	T.ok((part.plans as Array).size() == 1, "the plan is saved with the world")
	pm.remove_plan(pl.id)
	await get_tree().create_timer(0.3).timeout
	T.ok(pm.plans.is_empty() and v.ghosts.is_empty(), "removing it removes the ghost too")
	pm.load_part(part)
	await get_tree().create_timer(1.0).timeout
	T.ok(pm.plans.size() == 1 and (pm.plans.values()[0] as PlanManager.Plan).blocks_done() == 16, "loaded: the progress is counted again from the world (%d)" % (pm.plans.values()[0] as PlanManager.Plan).blocks_done())
	T.ok(v.ghosts.size() == 1, "and the client draws it again")
	# turned by a quarter: the gate keeps its meaning
	var pl2_why := pm.create(1, bp, Vector3(60.5, 1.0, 60.5), PI / 2.0, "Turned")
	T.ok(pl2_why == "", "a turned copy: %s" % pl2_why)
	var pl2: PlanManager.Plan = pm.plans[pm.plans.keys()[1]]
	var gate_id := -1
	for c: Array in pl2.cells: if LbDefs.kind(int(c[1])) == LbDefs.NOT: gate_id = int(c[1])
	T.ok(gate_id > 0 and LbDefs.facing(gate_id) == 0, "turned a quarter, the gate that faced east faces north (%d)" % LbDefs.facing(gate_id))
	# limits
	var made := 0
	for i in 6: if pm.create(1, bp, Vector3(70.5 + i * 8, 1.0, 60.5), 0.0, "More %d" % i) == "": made += 1
	T.ok(pm.plans.size() <= 3, "three plans a player at most (%d)" % pm.plans.size())
	T.ok(pm.create(1, bp, Vector3(70.5, 1.0, 60.5), 0.0, "x") != "", "the fourth is refused")
	# removal rights
	var other := PlayerInfo.new(); other.id = 77; other.name = "Visitor"; other.alive = true; other.ready = true
	Game.players[77] = other
	var id2: int = pl2.id
	pm._sv_act(77, [id2, "remove", Vector3i.ZERO])
	T.ok(pm.plans.has(id2), "somebody else cannot remove it")
	pm._sv_act(1, [id2, "remove", Vector3i.ZERO])
	T.ok(not pm.plans.has(id2), "its owner can")
	Game.players.erase(77)
