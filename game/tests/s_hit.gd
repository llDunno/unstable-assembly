extends Node
## Hits on blocks: glass and ice break from shots of 10 and more damage (through the real Combat path too) and from prop
## impacts above their break speed, with shards for the clients; stone and bedrock do not; rights and the 12-per-second
## budget apply; blasts only add shards and light some neighbours; /freeze stops falls and props and releases them.
## ./gd run -- --host --map=void --port=27106 --no-ui --no-save --test=res://tests/s_hit.gd
const T := preload("res://tests/b_util.gd")
var w: World
var v: VoxelWorld
var sim: CellSim
var me: PlayerInfo

class Strict extends GameMode:
	func can_edit_block(_p: PlayerInfo, _cell: Vector3i, _id: int) -> bool: return false

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "s_hit"))
	await get_tree().process_frame
	w = Game.world; v = w.voxels; sim = w.sim
	T.add_floor(w)
	var stone := Registry.block_id("stone")
	for x in range(0, 40): for z in range(0, 40): v.set_block(Vector3i(x, 0, z), stone)
	me = T.player(1, Vector3(5.5, 1.0, 5.5))
	me.alive = true; me.ready = true
	await _shots()
	await _combat()
	_rights()
	_blast()
	await _freeze()
	T.finish(get_tree(), "s_hit")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _shard_events() -> int:
	sim.flush_shards()
	var n := 0
	for e: Array in sim.view.queue: if e[0] == "shards": n += 1
	return n

func _shots() -> void:
	var glass := Registry.block_id("glass"); var ice := Registry.block_id("ice")
	var c := Vector3i(10, 1, 10)
	v.set_block(c, glass)
	sim.view.queue.clear()
	sim.hit_block(c, 9.0, 1, "shot")
	T.ok(v.get_block(c) == glass, "9 damage does not break glass")
	sim.hit_block(c, 10.0, 1, "shot")
	T.ok(v.get_block(c) == 0 and _shard_events() == 1, "10 damage breaks it, with shards for the clients")
	v.set_block(c, ice)
	sim.hit_block(c, 12.0, 1, "shot")
	T.ok(v.get_block(c) == 0, "ice breaks too")
	v.set_block(c, Registry.block_id("stone"))
	sim.hit_block(c, 200.0, 1, "shot")
	T.ok(v.get_block(c) == Registry.block_id("stone"), "stone does not shatter")
	v.set_block(c, Registry.block_id("planks"))
	sim.hit_block(c, 200.0, 1, "shot")
	T.ok(v.get_block(c) == Registry.block_id("planks"), "planks neither")
	v.set_block(c, glass)
	sim.hit_block(c, 3.0, 1, "impact")
	T.ok(v.get_block(c) == glass, "a prop hit at 3 m/s does not break glass")
	sim.hit_block(c, 4.5, 1, "impact")
	T.ok(v.get_block(c) == 0, "above 4 m/s it does")
	v.set_block(c, ice)
	sim.hit_block(c, 4.5, 1, "impact")
	T.ok(v.get_block(c) == ice, "ice needs a harder hit (%.1f m/s)" % Materials.break_dv(2))
	sim.hit_block(c, Materials.break_dv(2) + 0.1, 1, "impact")
	T.ok(v.get_block(c) == 0, "and breaks above it")
	# 40 panes shot at once: the player's budget lets 36 go and the rest wait
	for i in 40: v.set_block(Vector3i(i, 1, 20), glass)
	sim._tokens.clear()
	var broke := 0
	for i in 40:
		sim.hit_block(Vector3i(i, 1, 20), 25.0, 1, "shot")
		if v.get_block(Vector3i(i, 1, 20)) == 0: broke += 1
	T.ok(broke == int(CellSim.EFFECT_BURST), "an instigator breaks at most %d blocks at once (%d)" % [int(CellSim.EFFECT_BURST), broke])
	for i in 40: v.set_block(Vector3i(i, 1, 20), 0)

func _combat() -> void:
	# the real path: a blaster shot from the player's eye at a glass pane
	var glass := Registry.block_id("glass")
	for y in range(1, 4): v.set_block(Vector3i(10, y, 14), glass)
	await wait(0.3)
	me.position = Vector3(10.5, 1.0, 10.5)
	w.players.server_player(1).fire_ready = 0.0
	var eye := w.players.eye(me)
	Net.to_server(PMsg.FIRE, [eye, (Vector3(10.5, 1.62, 14.5) - eye).normalized(), 1], Proto.CH_CTRL)
	await wait(0.3)
	T.ok(v.get_block(Vector3i(10, 1, 14)) == 0 or v.get_block(Vector3i(10, 2, 14)) == 0, "a blaster shot through Combat breaks the pane")

func _rights() -> void:
	var glass := Registry.block_id("glass")
	var c := Vector3i(30, 1, 30)
	v.set_block(c, glass)
	var orig := w.mode
	w.mode = Strict.new(); w.mode.world = w
	sim._tokens.clear()
	sim.hit_block(c, 50.0, 1, "shot")
	T.ok(v.get_block(c) == glass, "a player who may not edit the block cannot shoot it away")
	sim.hit_block(c, 50.0, 0, "shot")
	T.ok(v.get_block(c) == 0, "the map (instigator 0) can")
	w.mode = orig

func _blast() -> void:
	var planks := Registry.block_id("planks"); var glass := Registry.block_id("glass")
	sim.fire.extinguish_all()
	for i in 60:
		var c := Vector3i(2 + (i % 12) * 3, 1, 25 + (i / 12) * 2)
		v.set_block(c, planks)
		v.set_block(c + Vector3i.RIGHT, planks)
	sim.view.queue.clear()
	sim.rng.seed = 7
	for i in 60: sim.hit_block(Vector3i(2 + (i % 12) * 3, 1, 25 + (i / 12) * 2), 30.0, 0, "blast")
	sim.advance(0.2)
	var lit := sim.fire.cells.size()
	T.ok(lit >= 8 and lit <= 36, "about 30%% of the wood a blast hit lights its neighbours (%d of 60)" % lit)
	sim.fire.extinguish_all()
	v.set_block(Vector3i(30, 1, 5), glass)
	sim.view.queue.clear()
	sim.hit_block(Vector3i(30, 1, 5), 30.0, 0, "blast")
	T.ok(v.get_block(Vector3i(30, 1, 5)) == glass and _shard_events() == 1, "a blast leaves breaking glass to Combat but sends the shards")
	# a big blast through a glass wall: a few batched messages and a capped number of emitters, never one per cell
	var cells := PackedInt32Array()
	for x in 16: for y in 8: for z in 16:
		var c := Vector3i(40 + x, 1 + y, 60 + z)
		v.set_block(c, glass)
		sim.hit_block(c, 30.0, 0, "blast")
	sim.view.queue.clear()
	sim.flush_shards()
	var msgs := 0; var total := 0
	for e: Array in sim.view.queue:
		if e[0] != "shards": continue
		msgs += 1; total += (e[1][0] as PackedInt32Array).size() / 4
		cells.append_array(e[1][0])
	T.ok(msgs == 4 and total == 2048, "2048 broken glass cells travel in %d batched messages (%d cells), not one message each" % [msgs, total])
	var before := sim.view.fx.get_child_count()
	sim.view.fx.shards(cells)
	var made := sim.view.fx.get_child_count() - before
	T.ok(made > 0 and made <= SimFx.SHARD_EMITTERS + 4, "the client starts %d emitters for the whole batch (cap %d)" % [made, SimFx.SHARD_EMITTERS])

func _freeze() -> void:
	var sand := Registry.block_id("sand")
	var stone := Registry.block_id("stone")
	v.set_block(Vector3i(35, 1, 35), stone)
	for y in range(2, 6): v.set_block(Vector3i(35, y, 35), sand)
	var prop := w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(8.5, 6.0, 35.5)), 1, false)
	var events := []
	sim.frozen_changed.connect(func(on: bool) -> void: events.append(on))
	sim.set_frozen(true, "Tester")
	v.set_block(Vector3i(35, 1, 35), 0)
	var y0 := prop.global_position.y
	await wait(1.2)
	T.ok(v.get_block(Vector3i(35, 2, 35)) == sand and v.get_block(Vector3i(35, 1, 35)) == 0, "frozen: the sand column hangs")
	T.ok(absf(prop.global_position.y - y0) < 0.05 and prop.freeze, "frozen: the prop is asleep in the air (moved %.2f)" % (prop.global_position.y - y0))
	sim.hit_block(Vector3i(35, 2, 35), 100.0, 0, "shot")
	T.ok(events == [true], "frozen_changed was emitted once")
	var late := w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(12.5, 6.0, 35.5)), 1, false)
	T.ok(late.freeze, "a prop spawned while frozen is frozen too")
	sim.set_frozen(false)
	await wait(2.0)
	T.ok(v.get_block(Vector3i(35, 1, 35)) == sand and v.get_block(Vector3i(35, 5, 35)) == 0, "released: the column falls one cell")
	T.ok(prop.global_position.y < y0 - 1.0 and not prop.freeze, "released: the prop falls (y %.2f)" % prop.global_position.y)
	T.ok(events == [true, false], "and the signal fired again")
