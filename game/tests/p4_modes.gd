extends Node
## Falling debris and the rules of a mode: Fort Wars (default `on`) keeps every piece that reaches into the other team's
## half or holds a core where it is when a player of the wrong half cuts; the map's own cut brings it down; defaults per mode.
## ./gd run -- --host --map=void --mode=fortwars --port=32656 --no-ui --no-save --test=res://tests/p4_modes.gd
const T := preload("res://tests/b_util.gd")
var w: World
var v: VoxelWorld
var d: DebrisSim
var stone: int

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "p4_modes"))
	await get_tree().process_frame
	w = Game.world; v = w.voxels; d = w.debris
	stone = Registry.block_id("stone")
	T.ok(w.mode.id == "fortwars", "the mode is Fort Wars")
	T.ok(d.level() == "on", "Fort Wars defaults to debris on")
	T.ok(Config.rule("debris", "sandbox") == "contained" and Config.rule("debris", "brawl") == "off" and Config.rule("debris", "skystack") == "off" and Config.rule("debris", "koth") == "contained", "defaults: sandbox contained, brawl and skystack off, others contained")
	var me := T.player(1, Vector3(30, 1, 30))
	me.alive = true; me.ready = true; me.team = 1
	for x in range(0, 128): for z in range(50, 70): v.set_block(Vector3i(x, 0, z), stone)
	await wait(0.3)
	await _bounds(me)
	await _own_half()
	await _core()
	T.finish(get_tree(), "p4_modes")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func fill(lo: Vector3i, hi: Vector3i, id: int) -> void:
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1): v.set_block(Vector3i(x, y, z), id)

func idle() -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 12000 and not d.is_idle(): await wait(0.25)

## A platform from x 58 to 70 on one pillar at x 60: the part from x 64 is the other team's half.
func _bounds(me: PlayerInfo) -> void:
	T.ok(w.mode.can_edit_block(me, Vector3i(60, 5, 60), 0) and not w.mode.can_edit_block(me, Vector3i(66, 5, 60), 0), "team 1 may edit x < 64 only")
	fill(Vector3i(60, 1, 60), Vector3i(60, 4, 60), stone)
	fill(Vector3i(58, 5, 60), Vector3i(70, 5, 60), stone)
	await wait(0.2)
	v.set_block(Vector3i(60, 4, 60), 0, 1)     # a player of team 1 cuts the pillar
	await wait(1.3)
	T.ok(d.bodies.is_empty() and v.get_block(Vector3i(66, 5, 60)) == stone, "a platform that reaches into the other half stays when team 1 cuts its pillar")
	v.set_block(Vector3i(60, 4, 60), stone, 0)
	await wait(0.2)
	v.set_block(Vector3i(60, 4, 60), 0, 0)    # the same cut by the map (fire, a drone)
	await wait(1.3)
	T.ok(d.bodies.size() == 1, "the map's own cut brings it down (%d bodies)" % d.bodies.size())
	await idle()
	T.ok(d.bodies.is_empty() and d.stats.landed >= 1, "it landed")
	fill(Vector3i(0, 1, 0), Vector3i(127, 10, 70), 0)
	await wait(0.2)

func _own_half() -> void:
	fill(Vector3i(41, 1, 60), Vector3i(41, 4, 60), stone)
	fill(Vector3i(38, 5, 60), Vector3i(44, 5, 60), stone)
	await wait(0.2)
	var old := v.get_block(Vector3i(41, 4, 60))
	v.set_block(Vector3i(41, 4, 60), 0, 1)
	v.hand_edited.emit(1, Vector3i(41, 4, 60), old, 0)
	await wait(1.3)
	T.ok(d.bodies.size() == 1, "inside their own half team 1's hand cut brings a platform down (%d)" % d.bodies.size())
	await idle()
	fill(Vector3i(0, 1, 0), Vector3i(127, 10, 70), 0)
	await wait(0.2)

## A core block is ground, even in the air: what stands on it never falls.
func _core() -> void:
	var core := Registry.block_id("core_red")
	T.ok(BlockTable.protected_[core] == 1, "core blocks are protected")
	v.set_block(Vector3i(30, 1, 60), core)
	fill(Vector3i(30, 2, 60), Vector3i(30, 6, 60), stone)
	await wait(0.2)
	v.set_block(Vector3i(30, 0, 60), 0, 0)      # the floor under the core goes
	await wait(1.3)
	T.ok(d.bodies.is_empty() and v.get_block(Vector3i(30, 6, 60)) == stone, "a core is never cut loose, and what stands on it stays (%d bodies %s)" % [d.bodies.size(), str(d.bodies.values().map(func(b): return [b.cells, b.global_position.snappedf(0.1)]))])
