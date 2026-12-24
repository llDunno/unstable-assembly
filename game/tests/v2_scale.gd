extends Node
## V2 review fixes: cutting or joining a wire of a big wire net costs a bounded time per step (the cut walks only the small side), switches next to a big net are cheap,
## and idle water far from every player does not starve the water near a player (it is parked).
## ./gd run -- --host --map=flatgrass --port=33639 --no-ui --no-save --test=res://tests/v2_scale.gd
const T := preload("res://tests/b_util.gd")
var w: World
var lb: LbManager
const G := 16

func _ready() -> void:
	get_tree().create_timer(150.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "v2_scale"))
	while Game.world == null or Game.players.is_empty(): await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	w = Game.world; lb = w.lblocks
	T.add_floor(w)
	T.player(1, Vector3(30, G, 30))
	await _wires()
	await _delay()
	await _water()
	T.finish(get_tree(), "v2_scale")

func put(c: Vector3i, kind: int, on := false) -> void: w.voxels.set_block(c, LbDefs.id_for(kind, 0, on), 0)

## Steps until the manager has nothing queued; returns the slowest step in us.
func settle(limit := 400) -> int:
	var worst := 0
	for i in limit:
		var t0 := Time.get_ticks_usec()
		lb.advance(1)
		worst = maxi(worst, Time.get_ticks_usec() - t0)
		if lb._ops.is_empty() and lb._job.is_empty() and lb._dirty_nets.is_empty(): break
	return worst

func _wires() -> void:
	var o := Vector3i(4, G + 6, 4)
	var N := 120
	for x in N: for z in N: put(o + Vector3i(x, 0, z), LbDefs.WIRE)
	var w0 := settle()
	T.ok(lb.net_count() == 1 and lb.dropped == 0, "a %d block plate is one net (nets %d, dropped %d), slowest step %d us" % [N * N, lb.net_count(), lb.dropped, w0])
	T.ok(w0 < 16000, "building the plate stays under a tick (%d us)" % w0)
	# one cut in the middle: the plate stays one net
	w.voxels.set_block(o + Vector3i(60, 0, 60), 0, 0)
	var w1 := settle()
	T.ok(lb.net_count() == 1 and lb.net_of.size() == N * N - 1, "one hole in the plate: still one net (%d), %d wires" % [lb.net_count(), lb.net_of.size()])
	T.ok(w1 < 8000, "cutting one wire of the big net costs %d us at most (was 244000)" % w1)
	# switches next to the plate: no full rebuild
	var w2 := 0
	for i in 3:
		put(o + Vector3i(-1, 0, 10 + i * 4), LbDefs.SWITCH)
		w2 = maxi(w2, settle())
	T.ok(w2 < 8000, "three switches next to the big net cost %d us at most (was 146000)" % w2)
	var net: LbManager.Line = lb.nets[lb.net_of[LbManager.key_of(o)]]
	T.ok(net.drv.size() == 3, "the net knows its 3 drivers (%d)" % net.drv.size())
	w.voxels.set_block(o + Vector3i(-1, 0, 14), LbDefs.id_for(LbDefs.SWITCH, 0, true), 0)
	var w3 := settle()
	T.ok(lb.level_at(o) and w3 < 8000, "a switch turned on lights the whole net (%d us)" % w3)
	# ten cuts near the edge
	for i in 10: w.voxels.set_block(o + Vector3i(5 + i * 3, 0, 5), 0, 0)
	var w4 := settle()
	T.ok(lb.net_count() == 1 and w4 < 12000, "ten cuts: one net, slowest step %d us (was 232000)" % w4)
	# a real split: cut a whole row across the plate; two nets, the work spread over steps
	for x in N: w.voxels.set_block(o + Vector3i(x, 0, 80), 0, 0)
	var w5 := settle(600)
	T.ok(lb.net_count() == 2 and lb.net_of.size() == N * (N - 1) - 1 - 10, "a row cut across makes two nets (nets %d, wires %d)" % [lb.net_count(), lb.net_of.size()])
	T.ok(w5 < 30000, "the split of two halves costs %d us at most in one step" % w5)
	var total := 0
	for id: int in lb.nets: total += (lb.nets[id] as LbManager.Line).cells.size()
	T.ok(total == lb.net_of.size(), "every wire is in exactly one net (%d = %d)" % [total, lb.net_of.size()])
	var lit_side := lb.level_at(o + Vector3i(0, 0, 0))
	var dark_side := lb.level_at(o + Vector3i(60, 0, 100))
	T.ok(lit_side and not dark_side, "the half with the switch stays on, the other half goes dark")
	# mending the row joins them again
	for x in N: put(o + Vector3i(x, 0, 80), LbDefs.WIRE)
	var w6 := settle(600)
	T.ok(lb.net_count() == 1 and lb.level_at(o + Vector3i(60, 0, 100)), "mended: one net and lit again (nets %d), join cost %d us" % [lb.net_count(), w6])
	# clean up
	for x in N: for z in N: w.voxels.set_block(o + Vector3i(x, 0, z), 0, 0)
	for i in 3: w.voxels.set_block(o + Vector3i(-1, 0, 10 + i * 4), 0, 0)
	settle(900)
	T.ok(lb.net_count() == 0 and lb.cell_count() == 0, "all removed: nothing left (nets %d, cells %d)" % [lb.net_count(), lb.cell_count()])

func _water_n(c0: Vector3i) -> int:
	var n := 0
	for x in range(c0.x - 7, c0.x + 8): for z in range(c0.z - 7, c0.z + 8):
		if w.voxels.get_block(Vector3i(x, G, z)) == Registry.block_id("water"): n += 1
	return n

func _water() -> void:
	var fm := w.factory
	fm.watch_radius = 30.0
	var me := T.player(1, Vector3(15, G, 15))
	var stone := Registry.block_id("stone")
	for x in range(5, 40): for z in range(5, 40): w.voxels.set_block(Vector3i(x, G - 1, z), stone, 0)
	for x in range(70, 111): for z in range(70, 111): w.voxels.set_block(Vector3i(x, G - 1, z), stone, 0)
	await get_tree().create_timer(0.6).timeout
	# a far lake with sides, already full: every cell wants a look
	var water := Registry.block_id("water")
	for x in range(70, 111): for z in range(70, 111):
		if x == 70 or x == 110 or z == 70 or z == 110: for y in range(G, G + 4): w.voxels.set_block(Vector3i(x, y, z), stone, 0)
		else: for y in range(G, G + 3): w.voxels.set_block(Vector3i(x, y, z), water, 0)
	T.ok(not fm.runs_here(Vector3i(90, G, 90)) and fm.runs_here(Vector3i(20, G, 20)), "the lake is far from the player, the pour is near")
	for i in 40:   # the lake is looked at once and then parked
		w.sim.advance(1.0)
		if w.sim.water._queue.is_empty(): break
	T.ok(w.sim.water.parked_count() > 2000 and w.sim.water._queue.is_empty(), "the idle lake is parked (%d cells), queue %d" % [w.sim.water.parked_count(), w.sim.water._queue.size()])
	T.ok(w.sim.pour(Vector3i(20, G, 20), 1), "a pour near the player")
	w.sim.advance(4.0)
	var n := _water_n(Vector3i(20, G, 20))
	T.ok(n >= 40, "the water near the player spreads in 4 s although a lake waits far away (%d cells)" % n)
	# a player walks to the lake: it wakes up
	me.position = Vector3(90, G, 90)
	await get_tree().create_timer(0.6).timeout
	w.sim.advance(6.0)
	T.ok(w.sim.water.parked_count() < 500, "a player near the lake: it is released (%d parked)" % w.sim.water.parked_count())

func _delay() -> void:
	var me := T.player(1, Vector3(30, G, 30))
	var c := Vector3i(30, G + 1, 40)
	w.voxels.set_block(c, LbDefs.id_for(LbDefs.DELAY, 0), 0)
	me.position = Vector3(c) + Vector3(0.5, 0, 3.5)
	T.ok(lb.on_use(me, {"kind": "block", "cell": c}) and int(lb.delay_i.get(LbManager.key_of(c), 1)) == 2, "E on a delay sets its time (2 s)")
	var sp: ServerPlayer = w.players.server_player(1)
	T.ok(sp != null, "the player has a server record")
	sp.crouch = true
	T.ok(lb.on_use(me, {"kind": "block", "cell": c}), "crouch + E on a delay")
	sp.crouch = false
	T.ok(LbDefs.kind(w.voxels.get_block(c)) == LbDefs.DELAY and LbDefs.facing(w.voxels.get_block(c)) == 1, "it turned a quarter")
	T.ok(int(lb.delay_i.get(LbManager.key_of(c), 1)) == 2, "and kept its time")
	w.voxels.set_block(c, 0, 0)
