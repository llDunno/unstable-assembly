extends Node
## Falling debris on one listen host: a tower whose base is cut falls and turns back into blocks, a floating build stays,
## a piece that was always floating is left alone, a too large piece crumbles, rules off / contained / on, rights and
## protected blocks, limits. ./gd run -- --host --map=void --port=32651 --no-ui --no-save --test=res://tests/p4_basic.gd
const T := preload("res://tests/b_util.gd")
var w: World
var v: VoxelWorld
var d: DebrisSim
var stone: int

func _ready() -> void:
	get_tree().create_timer(58.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "p4_basic"))
	await get_tree().process_frame
	w = Game.world; v = w.voxels; d = w.debris
	stone = Registry.block_id("stone")
	T.add_floor(w)
	for x in range(0, 60): for z in range(0, 60): v.set_block(Vector3i(x, 0, z), stone)
	await wait(0.3)
	Config.set_rule("debris", "on")
	T.ok(d.level() == "on", "rule debris on")
	await _tower()
	await _floating_stays()
	await _crumble()
	await _rules()
	await _rights()
	T.finish(get_tree(), "p4_basic")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func count_blocks(lo: Vector3i, hi: Vector3i) -> int:
	var n := 0
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1): if v.get_block(Vector3i(x, y, z)) != 0: n += 1
	return n

func fill(lo: Vector3i, hi: Vector3i, id: int) -> void:
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1): v.set_block(Vector3i(x, y, z), id)

func settle_all(max_s := 14.0) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < max_s * 1000.0 and not d.is_idle(): await wait(0.25)

## A 3x3 column 10 high stands on one foot block row; cutting the foot drops it.
func _tower() -> void:
	fill(Vector3i(10, 1, 10), Vector3i(12, 10, 12), stone)
	await wait(0.2)
	var before: int = count_blocks(Vector3i(5, 1, 5), Vector3i(20, 40, 20))
	T.ok(before == 90, "tower of 90 blocks built (%d)" % before)
	var base: int = d.stats.spawned
	fill(Vector3i(10, 1, 10), Vector3i(12, 1, 12), 0)   # the whole foot row: the rest floats
	await wait(0.2)
	T.ok(d.stats.pieces == 1, "one piece found (%d)" % d.stats.pieces)
	T.ok(count_blocks(Vector3i(10, 2, 10), Vector3i(12, 10, 12)) == 81, "it waits before it comes loose")
	await wait(0.8)
	T.ok(d.stats.spawned == base + 1 and d.bodies.size() == 1, "one body (%d)" % d.bodies.size())
	T.ok(count_blocks(Vector3i(10, 2, 10), Vector3i(12, 10, 12)) == 0, "its blocks left the world")
	var b: DebrisBody = d.bodies.values()[0]
	T.ok(b.cells == 81 and b.mass > 1000.0, "81 cells, mass %.0f kg" % b.mass)
	await settle_all()
	var after: int = count_blocks(Vector3i(0, 1, 0), Vector3i(40, 40, 40))
	T.ok(d.bodies.is_empty() and after == 81, "it landed as 81 blocks again (%d, landed %d broke %d)" % [after, d.stats.landed, d.stats.broke])
	var lowest := 99
	for y in range(1, 20): if count_blocks(Vector3i(0, y, 0), Vector3i(40, y, 40)) > 0: lowest = mini(lowest, y)
	T.ok(lowest == 1, "on the floor, not in the air (lowest layer %d)" % lowest)
	fill(Vector3i(0, 1, 0), Vector3i(40, 40, 40), 0)
	await wait(0.3)
	d.stats.spawned = 0

## A build that floated before the cut stays; a cut that leaves a grounded part and a floating part drops only the second.
func _floating_stays() -> void:
	fill(Vector3i(30, 20, 30), Vector3i(33, 22, 33), stone)    # an island in the air
	await wait(0.1)
	v.set_block(Vector3i(30, 20, 30), 0)
	await wait(1.0)
	T.ok(d.bodies.is_empty() and count_blocks(Vector3i(30, 20, 30), Vector3i(33, 22, 33)) == 47, "a floating build stays floating when it is cut")
	# a pillar with an arm: cut the pillar below the arm, only the arm part falls
	fill(Vector3i(40, 1, 40), Vector3i(40, 6, 40), stone)
	fill(Vector3i(41, 6, 40), Vector3i(45, 6, 40), stone)
	await wait(0.1)
	v.set_block(Vector3i(40, 6, 40), 0)    # the arm is now cut off
	await wait(1.2)
	T.ok(d.bodies.size() == 1 and (d.bodies.values()[0] as DebrisBody).cells == 5, "the arm falls alone (%d bodies)" % d.bodies.size())
	T.ok(v.get_block(Vector3i(40, 5, 40)) == stone, "the pillar stays")
	await settle_all()
	T.ok(d.bodies.is_empty() and count_blocks(Vector3i(38, 1, 38), Vector3i(50, 12, 42)) == 5 + 5, "arm landed, pillar kept (%d)" % count_blocks(Vector3i(38, 1, 38), Vector3i(50, 12, 42)))
	fill(Vector3i(30, 20, 30), Vector3i(33, 22, 33), 0)
	fill(Vector3i(36, 1, 36), Vector3i(60, 12, 59), 0)
	await wait(0.3)

## A piece over the body limit crumbles into several bodies; one over the search cap is ground.
func _crumble() -> void:
	d.stats.spawned = 0
	fill(Vector3i(5, 1, 20), Vector3i(14, 1, 29), stone)    # a slab 10x10 holds the wall
	fill(Vector3i(5, 2, 20), Vector3i(14, 5, 22), stone)    # wall 10 x 4 x 3 = 120 cells
	await wait(0.2)
	fill(Vector3i(5, 1, 20), Vector3i(14, 1, 22), 0)        # cut the foot under the wall (slab rest stays)
	await wait(1.3)
	T.ok(d.stats.spawned >= 2 and d.stats.spawned <= 4, "a 120 block piece crumbles into %d bodies" % d.stats.spawned)
	var total := 0
	for b: DebrisBody in d.bodies.values(): total += b.cells
	T.ok(total == 120, "no block lost in the split (%d)" % total)
	await settle_all()
	T.ok(d.bodies.is_empty(), "all landed")
	fill(Vector3i(0, 1, 0), Vector3i(60, 40, 60), 0)
	# over the search cap (4096 under on): too big to bring down, it stays and creaks
	var big0: int = d.stats.too_big
	fill(Vector3i(5, 1, 5), Vector3i(44, 6, 44), stone)    # 40 x 6 x 40 = 9600 cells
	fill(Vector3i(5, 1, 5), Vector3i(44, 1, 44), 0)
	await wait(0.5)
	var tw := Time.get_ticks_msec()
	while d._cuts.size() > 0 and Time.get_ticks_msec() - tw < 10000: await wait(0.2)
	T.ok(d.bodies.is_empty() and d.stats.too_big > big0, "a piece over the search cap stays and creaks %s" % str(d.stats))
	fill(Vector3i(0, 1, 0), Vector3i(60, 40, 60), 0)

func _rules() -> void:
	Config.set_rule("debris", "off")
	fill(Vector3i(10, 1, 10), Vector3i(10, 6, 10), stone)
	await wait(0.1)
	v.set_block(Vector3i(10, 1, 10), 0)
	await wait(1.2)
	T.ok(d.bodies.is_empty() and d.stats.pieces == d.stats.pieces and v.get_block(Vector3i(10, 3, 10)) == stone, "rule off: nothing falls")
	Config.set_rule("debris", "contained")
	T.ok(d.level() == "contained", "contained")
	fill(Vector3i(10, 1, 10), Vector3i(10, 6, 10), 0)
	fill(Vector3i(20, 1, 20), Vector3i(20, 6, 20), stone)
	await wait(0.1)
	v.set_block(Vector3i(20, 1, 20), 0)    # by the map: counts as a blast, fire or the simulation
	await wait(1.2)
	T.ok(d.bodies.size() == 1, "contained: a cut by the map brings a piece down (%d)" % d.bodies.size())
	await settle_all()
	fill(Vector3i(0, 1, 0), Vector3i(60, 40, 60), 0)
	Config.set_rule("debris", "on")

func hand_break(c: Vector3i) -> void:
	var old := v.get_block(c)
	v.set_block(c, 0, 1)
	v.hand_edited.emit(1, c, old, 0)

func _rights() -> void:
	# a protected block anchors what hangs on it: the arm falls, the column under it does not
	var core := Registry.block_id("bedrock")
	v.set_block(Vector3i(25, 4, 25), core)
	fill(Vector3i(25, 5, 25), Vector3i(25, 8, 25), stone)
	v.set_block(Vector3i(26, 8, 25), stone)
	await wait(0.2)
	v.set_block(Vector3i(25, 8, 25), 0)
	await wait(1.2)
	T.ok(d.bodies.size() == 1 and (d.bodies.values()[0] as DebrisBody).cells == 1, "bedrock is ground: the cut-off block falls (%d bodies)" % d.bodies.size())
	T.ok(v.get_block(Vector3i(25, 6, 25)) == stone and v.get_block(Vector3i(25, 4, 25)) == core, "the column on the bedrock stays")
	await settle_all()
	fill(Vector3i(0, 1, 0), Vector3i(60, 40, 60), 0)
	v.set_block(Vector3i(25, 4, 25), 0)
	# the player's own click: contained ignores it, on does not
	Config.set_rule("debris", "contained")
	fill(Vector3i(12, 1, 12), Vector3i(12, 6, 12), stone)
	await wait(0.2)
	hand_break(Vector3i(12, 1, 12))
	await wait(1.2)
	T.ok(d.bodies.is_empty() and v.get_block(Vector3i(12, 4, 12)) == stone, "contained: a hand cut leaves the build floating")
	Config.set_rule("debris", "on")
	fill(Vector3i(14, 1, 14), Vector3i(14, 6, 14), stone)
	await wait(0.2)
	hand_break(Vector3i(14, 1, 14))
	await wait(1.2)
	T.ok(d.bodies.size() == 1, "on: a hand cut brings it down (%d)" % d.bodies.size())
	await settle_all()
	T.ok(d.stats.landed >= 1 and d.stats.broke == 0, "nothing broke (%s)" % str(d.stats))
	# a player stands where the piece wants to land: it waits, then lands when they leave
	fill(Vector3i(0, 1, 0), Vector3i(60, 40, 60), 0)
