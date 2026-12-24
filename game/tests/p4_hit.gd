extends Node
## What falling debris does by material: it hurts a player under it (cause "falling debris"), shatters glass it lands on,
## breaks up itself when it is glass, and a blast pushes a body. Sandbox with damage on.
## ./gd run -- --host --map=void --sandbox_damage=true --port=32657 --no-ui --no-save --test=res://tests/p4_hit.gd
const T := preload("res://tests/b_util.gd")
var w: World
var v: VoxelWorld
var d: DebrisSim
var stone: int
var glass: int

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "p4_hit"))
	await get_tree().process_frame
	w = Game.world; v = w.voxels; d = w.debris
	stone = Registry.block_id("stone"); glass = Registry.block_id("glass")
	T.add_floor(w)
	for x in range(0, 40): for z in range(0, 40): v.set_block(Vector3i(x, 0, z), stone)
	Config.set_rule("debris", "on")
	await wait(0.3)
	await _player()
	await _glass_floor()
	await _glass_piece()
	await _blast()
	T.finish(get_tree(), "p4_hit")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func fill(lo: Vector3i, hi: Vector3i, id: int) -> void:
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1): v.set_block(Vector3i(x, y, z), id)

func idle() -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 12000 and not d.is_idle(): await wait(0.25)

func _player() -> void:
	var me := T.player(1, Vector3(10.5, 1.0, 10.5))
	me.alive = true; me.ready = true; me.health = 100
	# a pillar with an arm carries a 3 x 3 x 3 block 13 m up; the player stands under the block
	fill(Vector3i(5, 1, 10), Vector3i(5, 16, 10), stone)
	fill(Vector3i(6, 16, 10), Vector3i(8, 16, 10), stone)
	fill(Vector3i(9, 14, 9), Vector3i(11, 16, 11), stone)
	w.players.teleport(me, Transform3D(Basis(), Vector3(10.5, 1.0, 10.5)))
	await wait(0.5)
	v.set_block(Vector3i(6, 16, 10), 0, 0)    # the arm is cut off the pillar
	await wait(3.0)
	T.ok(me.health < 100, "the player under the falling block was hurt (health %d)" % me.health)
	await idle()
	fill(Vector3i(0, 1, 0), Vector3i(39, 20, 39), 0)
	w.players.teleport(me, Transform3D(Basis(), Vector3(30.5, 1.0, 30.5)))
	await wait(0.4)

func _glass_floor() -> void:
	# a stem 9 m high carries a plate and a block; glass paves the floor around it
	fill(Vector3i(17, 1, 17), Vector3i(23, 1, 23), glass)
	fill(Vector3i(20, 1, 20), Vector3i(20, 9, 20), stone)
	fill(Vector3i(18, 10, 18), Vector3i(22, 10, 22), stone)
	fill(Vector3i(19, 11, 19), Vector3i(21, 13, 21), stone)
	await wait(0.2)
	fill(Vector3i(20, 1, 20), Vector3i(20, 9, 20), 0)
	await wait(2.5)
	var left := 0
	for x in range(17, 24): for z in range(17, 24): if v.get_block(Vector3i(x, 1, z)) == glass: left += 1
	T.ok(left < 48, "glass under a falling piece broke (%d of 48 panes left)" % left)
	await idle()
	fill(Vector3i(0, 1, 0), Vector3i(39, 20, 39), 0)
	await wait(0.2)

func _glass_piece() -> void:
	d.stats.broke = 0
	fill(Vector3i(15, 1, 15), Vector3i(15, 3, 15), stone)
	fill(Vector3i(14, 14, 14), Vector3i(16, 15, 16), glass)
	fill(Vector3i(15, 4, 15), Vector3i(15, 13, 15), stone)     # a stone mast carries a glass block 10 m up
	await wait(0.2)
	fill(Vector3i(15, 4, 15), Vector3i(15, 13, 15), 0)
	await wait(2.5)
	T.ok(d.stats.broke >= 1 and d.bodies.is_empty(), "a glass piece breaks up when it hits the ground (broke %d)" % d.stats.broke)
	T.ok(v.get_block(Vector3i(15, 1, 15)) == 0 or v.get_block(Vector3i(15, 1, 15)) == stone, "no glass blocks were left behind")
	fill(Vector3i(0, 1, 0), Vector3i(39, 20, 39), 0)
	await wait(0.2)

func _blast() -> void:
	fill(Vector3i(30, 1, 30), Vector3i(30, 1, 30), stone)
	fill(Vector3i(29, 2, 29), Vector3i(31, 3, 31), stone)
	await wait(0.2)
	fill(Vector3i(30, 1, 30), Vector3i(30, 1, 30), 0)
	await wait(0.7)
	T.ok(d.bodies.size() == 1, "a body to push (%d)" % d.bodies.size())
	var b: DebrisBody = d.bodies.values()[0]
	var p0 := b.global_position
	w.combat.explode(p0 + Vector3(-3, 0, 0), 6.0, 10.0, 0)
	await wait(0.4)
	T.ok(b.linear_velocity.x > 1.0 or b.global_position.x - p0.x > 0.3, "a blast pushes it away (vx %.1f)" % b.linear_velocity.x)
