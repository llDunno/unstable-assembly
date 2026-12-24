extends Node
## V2: signal blocks, a plan and Overnight rules on a streamed world (the Frontier): the circuit is found when its column loads, works, leaves with its column and comes back.
## ./gd run -- --host --map=frontier --world-size=512x128x512 --world-dir=<abs dir> --seed=4242 --port=33644 --no-ui --no-save --test=res://tests/v2_stream.gd
const T := preload("res://tests/b_util.gd")
var w: World
var v: VoxelWorld
var me: PlayerInfo

func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "v2_stream"))
	for i in 10: await get_tree().process_frame
	w = Game.world; v = w.voxels
	me = Game.players.get(1)
	await _run()
	T.finish(get_tree(), "v2_stream")

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready_at(p: Vector3) -> void:
	var t0 := Time.get_ticks_msec()
	while not v.streamer.collision_ready(p) and Time.get_ticks_msec() - t0 < 40000: await get_tree().process_frame
	await _wait(1.0)

func put(c: Vector3i, kind: int, f := 0, on := false) -> void: v.set_block(c, LbDefs.id_for(kind, f, on), 0)

func _run() -> void:
	me.position = (w.map.spawns(0)[0] as Transform3D).origin
	await _ready_at(me.position)
	T.ok(v.streaming, "a streamed world")
	var base := Vector3i(me.position.floor()) + Vector3i(3, 0, 3)
	base.y = v.height_at(base.x, base.z) + 1
	var lb := w.lblocks
	var o := base
	put(o, LbDefs.SWITCH)
	for x in range(1, 4): put(o + Vector3i(x, 0, 0), LbDefs.WIRE)
	put(o + Vector3i(4, 0, 0), LbDefs.LAMP)
	await _wait(0.6)
	T.ok(lb.cell_count() >= 5, "the blocks are registered (%d)" % lb.cell_count())
	lb.on_use(me, {"kind": "block", "cell": o})
	await _wait(1.0)
	T.ok(LbDefs.is_on(v.get_block(o + Vector3i(4, 0, 0))), "the lamp is lit on a streamed world")
	# the player goes far away: the column leaves memory, the blocks leave the simulation
	me.position += Vector3(300, 0, 0)
	var t0 := Time.get_ticks_msec()
	while v.is_loaded(o) and Time.get_ticks_msec() - t0 < 40000: await get_tree().create_timer(0.5).timeout
	T.ok(not v.is_loaded(o), "the column left memory")
	T.ok(lb.cell_count() == 0, "and its blocks left the simulation (%d)" % lb.cell_count())
	me.position = Vector3(o) + Vector3(1, 1, 3)
	await _ready_at(me.position)
	await _wait(1.5)
	T.ok(lb.cell_count() >= 5 and v.get_block(o) == LbDefs.id_for(LbDefs.SWITCH, 0, true), "back: the blocks are found again with the switch still on (%d)" % lb.cell_count())
	T.ok(LbDefs.is_on(v.get_block(o + Vector3i(4, 0, 0))), "and the lamp still shows it")
	T.ok(lb.on_use(me, {"kind": "block", "cell": o}), "E reaches the switch again")
	await _wait(1.0)
	T.ok(not LbDefs.is_on(v.get_block(o + Vector3i(4, 0, 0))), "it still switches off")
