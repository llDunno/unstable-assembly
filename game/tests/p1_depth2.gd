extends Node
## Depth wave 2 items that run on the matter layer: wet props drip and cloth weighs double (228), a knife chops food on a cutting board
## (240), a bullet or flame cuts a rope (211), a cactus pricks (245), a crashing vehicle hurts its occupants (251).
## ./gd run -- --host --map=void --port=32540 --no-ui --no-save --test=res://tests/p1_depth2.gd
const T := preload("res://tests/b_util.gd")
var w: World
var m: PropMatter
var me: PlayerInfo

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "p1_depth2"))
	await get_tree().process_frame
	w = Game.world; m = w.matter
	T.add_floor(w)
	me = T.player(1, Vector3(60, 0, 60))
	me.ready = true
	me.meta["loadout_w"] = ["knife", "blaster"]
	Config.args["sandbox_damage"] = true
	await _wet()
	await _knife()
	await _rope()
	await _cactus()
	await _crash()
	await _bed()
	T.finish(get_tree(), "p1_depth2")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _wet() -> void:
	var rug := w.props.spawn("furniture_pillow_a", Transform3D(Basis(), Vector3(0, 0.3, 0)), 1, true)
	var base := rug.mass
	T.ok(Materials.name_of(rug.mat) == "cloth", "a pillow is cloth")
	m.douse(rug)
	await wait(0.8)
	T.ok(m.is_wet(rug) and m.flags.get(rug.pid, 0) & PropMatter.WET != 0, "a doused prop carries the WET flag (clients draw drips)")
	T.ok(is_equal_approx(rug.mass, base * 2.0), "and wet cloth weighs double (%.1f kg, dry %.1f)" % [rug.mass, base])
	m._wet[rug.pid] = m._clock - 1.0
	await wait(0.8)
	T.ok(m.flags.get(rug.pid, 0) & PropMatter.WET == 0 and is_equal_approx(rug.mass, base), "when it dries the flag goes and the weight comes back")

## Puts the player at `pos` the way the server does for a teleport (the host's own controller would otherwise walk back).
func _at(pos: Vector3) -> void:
	w.players.teleport(me, Transform3D(Basis(), pos))

func _swing(weapon: int, at: Vector3, from: Vector3) -> void:
	_at(from)
	var eye := w.players.eye(me)
	w.combat.weapons.fire(1, eye, (at - eye).normalized(), weapon)

func _knife() -> void:
	w.props.spawn("kitchen_cuttingboard", Transform3D(Basis(), Vector3(10, 0.045, 0)), 1, true)
	var on := w.props.spawn("kitchen_food_ingredient_carrot", Transform3D(Basis(), Vector3(10, 0.15, 0)), 1, true)
	var off := w.props.spawn("kitchen_food_ingredient_carrot", Transform3D(Basis(), Vector3(14, 0.15, 0)), 1, true)
	await wait(0.2)
	_swing(9, on.global_position, Vector3(10, 0, -1.6))
	await wait(0.2)
	T.ok(on.def_id == "kitchen_food_ingredient_carrot_chopped", "a knife swing chops a carrot on a cutting board (%s)" % on.def_id)
	var sp := w.players.server_player(1)
	sp.fire_ready = 0.0
	_swing(9, on.global_position, Vector3(10, 0, -1.6))
	await wait(0.2)
	T.ok(on.def_id == "kitchen_food_ingredient_carrot_pieces", "and again: pieces (%s)" % on.def_id)
	sp.fire_ready = 0.0
	_swing(9, off.global_position, Vector3(14, 0, -1.6))
	await wait(0.2)
	T.ok(off.def_id == "kitchen_food_ingredient_carrot", "a carrot that is not on a board is only knocked about")

func _rope() -> void:
	var a := w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(20, 1.0, 0)), 1, true)
	var b := w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(24, 1.0, 0)), 1, true)
	var cid := w.constraints.add("rope", a.pid, b.pid, {"la": Vector3.ZERO, "lb": Vector3.ZERO, "len": 4.5}, 1)
	T.ok(cid > 0 and w.constraints.has(cid), "a rope between two boxes")
	var sp := w.players.server_player(1)
	sp.fire_ready = 0.0
	_swing(1, Vector3(22, 1.0, 0), Vector3(22, 0, -6))
	await wait(0.2)
	T.ok(not w.constraints.has(cid), "a blaster shot through it cuts the rope")
	# a shot that misses it by a metre leaves it alone
	var cid2 := w.constraints.add("rope", a.pid, b.pid, {"la": Vector3.ZERO, "lb": Vector3.ZERO, "len": 4.5}, 1)
	sp.fire_ready = 0.0
	_swing(1, Vector3(22, 3.0, 0), Vector3(22, 0, -6))
	await wait(0.2)
	T.ok(w.constraints.has(cid2), "a shot a metre above it does not")
	# fire: planks burning where the rope passes
	w.voxels.set_block(Vector3i(22, 0, 0), Registry.block_id("planks"))
	var cid3 := w.constraints.add("rope", a.pid, b.pid, {"la": Vector3.ZERO, "lb": Vector3.ZERO, "len": 4.5}, 1)
	T.ok(w.sim.ignite(Vector3i(22, 0, 0), 0), "a plank under the rope catches fire")
	await wait(1.2)
	T.ok(not w.constraints.has(cid3) and not w.constraints.has(cid2), "the flame burns through the ropes")
	w.props.remove(a.pid); w.props.remove(b.pid)

func _cactus() -> void:
	var c := w.props.spawn("furniture_cactus_medium_a", Transform3D(Basis(), Vector3(30, 0.31, 0)), 1, true)
	_at(Vector3(40, 0, 40)); me.health = 100
	await wait(1.1)
	T.ok(me.health == 100, "away from a cactus nothing happens")
	_at(Vector3(30.3, 0, 0))
	await wait(1.1)
	T.ok(me.health <= 98 and me.health >= 96, "touching it pricks for 2 (%d)" % me.health)
	T.ok(c != null, "(cactus stays)")

func _crash() -> void:
	var car := w.props.spawn("vehicle_car_sedan", Transform3D(Basis(), Vector3(50, 1.0, 0)), 1, false)
	_at(Vector3(50.0, 0, 0)); me.health = 100
	w.vehicles.enter(me, car)
	T.ok(me.vehicle == car.pid, "the player sits in the car")
	m._on_impact(car, 6.0, null)
	T.ok(me.health == 100, "a bump of 6 m/s hurts nobody")
	m._on_impact(car, 14.0, null)
	T.ok(me.health == 82, "losing 14 m/s costs (14 - 8) x 3 = 18 hit points (%d left)" % me.health)
	m._on_impact(car, 40.0, null)
	T.ok(me.health == 82, "a second crash within half a second counts once")

func _bed() -> void:
	w.vehicles.exit(me)
	var bed := w.props.spawn("furniture_bed_single_a", Transform3D(Basis(), Vector3(70, 0.4, 0)), 1, true)
	_at(Vector3(70, 0.5, 1.6))
	me.health = 100
	T.ok(w.verbs._sit(me, bed, {"pos": bed.global_position}), "E on a bed sits on it")
	T.ok(me.meta.get("bed", 0) == bed.pid, "and makes it the respawn point")
	w.vehicles.exit(me)
	var xf := w.mode.pick_spawn(me)
	T.ok(xf.origin.distance_to(Vector3(70, 0.4 + 0.375 + 0.25, 0)) < 0.5, "a respawn lands on the bed (%s)" % str(xf.origin))
	w.props.remove(bed.pid)
	T.ok(w.mode.pick_spawn(me).origin.distance_to(Vector3(70, 1, 0)) > 3.0, "without the bed the player spawns at the map's spawn again")
