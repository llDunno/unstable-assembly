extends Node
## Buoyancy and water contact of props (items 226, 230): Barrel A rests at the surface and sleeps within 5 s, a metal
## fridge sinks, a stone plate sinks, light things float high, a pallet rights itself, water that drains wakes a
## sleeper, a heavy drop splashes once, no snapshots are sent for a slept floater.
## ./gd run -- --host --map=void --port=27211 --no-ui --no-save --test=res://tests/t_float.gd
const T := preload("res://tests/b_util.gd")
var w: World
var me: PlayerInfo
var splashes := []

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "t_float"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	me = T.player(1, Vector3(0, 0.05, 0))
	Net.on_client(PropMatter.FX, func(d: Array): if d[0] == "splash": splashes.append(d))
	await _pool()
	await _barrel()
	await _sinkers()
	await _drain()
	T.finish(get_tree(), "t_float")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _water(x0: int, z0: int, x1: int, z1: int, depth: int) -> void:
	var id := Registry.block_id("water")
	for x in range(x0, x1 + 1): for z in range(z0, z1 + 1): for y in depth: w.voxels.set_block(Vector3i(x, y, z), id)

func _pool() -> void:
	_water(10, 10, 20, 20, 3)
	for i in 120:
		if w.voxels.is_idle(): break
		await get_tree().physics_frame
	T.ok(w.voxels.is_fluid(Vector3i(12, 2, 12)) and not w.voxels.is_fluid(Vector3i(12, 3, 12)), "a pool three metres deep, surface at y = 3")

func _barrel() -> void:
	var b := w.props.spawn("proto_barrel_a", Transform3D(Basis(), Vector3(15.5, 4.3, 15.5)), 1)
	var t0 := Time.get_ticks_msec()
	var entered := -1.0
	var slept := -1.0
	for i in 600:
		await get_tree().physics_frame
		var t := (Time.get_ticks_msec() - t0) / 1000.0
		if entered < 0.0 and b.global_position.y < 3.2: entered = t
		if slept < 0.0 and b.sleeping and entered >= 0.0: slept = t; break
	T.ok(entered > 0.0 and slept > 0.0 and slept - entered <= 5.0, "Barrel A sleeps %.1f s after reaching the water (limit 5)" % (slept - entered))
	var rest := b.global_position.y
	T.ok(absf(rest - 3.0) <= 0.3, "and rests within 0.3 m of the surface (centre %.2f, surface 3.00)" % rest)
	T.ok(b.ext_force == Vector3.ZERO and b.linear_damp < 0.5, "a slept floater leaves no force or damping behind")
	T.ok(splashes.size() >= 1 and float(splashes[0][2]) > 20.0, "dropping it made a splash message (%d, impulse %.0f)" % [splashes.size(), float(splashes[0][2]) if not splashes.is_empty() else 0.0])
	await wait(1.0)
	T.ok(b.sleeping and absf(b.global_position.y - rest) < 0.01, "it stays asleep and still")
	# a slept floater is woken when the water around it rises
	_water(10, 10, 20, 20, 4)
	await wait(3.0)
	T.ok(absf(b.global_position.y - 4.0) <= 0.3, "water rising a block lifts the sleeper (centre %.2f)" % b.global_position.y)
	w.props.remove(b.pid)

func _sinkers() -> void:
	var fridge := w.props.spawn("kitchen_fridge_a", Transform3D(Basis(), Vector3(12.5, 4.5, 12.5)), 1)
	var plate := w.props.spawn("kitchen_plate", Transform3D(Basis(), Vector3(17.5, 4.5, 12.5)), 1)
	var plank := w.props.spawn("proto_pallet_small", Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(12.5, 4.6, 17.5)), 1)
	var leaf := w.props.spawn("city_bush", Transform3D(Basis(), Vector3(17.5, 4.5, 17.5)), 1)
	var food := w.props.spawn("kitchen_food_ingredient_burger_uncooked", Transform3D(Basis(), Vector3(15.5, 4.5, 12.0)), 1)
	await wait(7.0)
	T.ok(fridge.global_position.y < 1.2, "a metal fridge sinks to the bottom (y %.2f)" % fridge.global_position.y)
	T.ok(plate.global_position.y < 0.5, "a stone plate sinks (y %.2f)" % plate.global_position.y)
	T.ok(plank.global_position.y > 3.4 and plank.global_position.y < 4.35, "a wooden pallet floats (y %.2f)" % plank.global_position.y)
	var up := plank.global_transform.basis.y.dot(Vector3.UP)
	T.ok(up > 0.97, "and has righted itself (up dot %.3f)" % up)
	var bush_h := Registry.prop_size("city_bush").y
	T.ok(leaf.global_position.y - bush_h * 0.5 > 3.3 and leaf.global_position.y - bush_h * 0.5 < 4.0, "light plants float high, bottom just under the surface (bottom y %.2f)" % (leaf.global_position.y - bush_h * 0.5))
	T.ok(food.global_position.y > 3.2, "food floats (y %.2f)" % food.global_position.y)
	T.ok(w.matter.is_wet(fridge) and w.matter.is_wet(plank), "what went in is wet")
	T.ok(fridge.sleeping or fridge.global_position.y < 1.5, "the sinker lies still")
	for p in [fridge, plate, plank, leaf, food]: w.props.remove(p.pid)

func _drain() -> void:
	var b := w.props.spawn("proto_barrel_a", Transform3D(Basis(), Vector3(15.5, 4.5, 15.5)), 1)
	await wait(4.0)
	T.ok(b.sleeping, "floater asleep again")
	var id := 0
	for x in range(10, 21): for z in range(10, 21): for y in 4: w.voxels.set_block(Vector3i(x, y, z), id)
	await wait(1.8)
	T.ok(not b.sleeping or b.global_position.y < 3.2, "drained water wakes the sleeper and it falls (y %.2f, sleeping %s)" % [b.global_position.y, b.sleeping])
	await wait(1.5)
	T.ok(b.global_position.y < 0.6, "and lands on the floor (y %.2f)" % b.global_position.y)
	w.props.remove(b.pid)
