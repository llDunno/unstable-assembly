extends Node
## Ice is slippery: a prop pushed along ice goes farther than along stone, and gets its grip back off the ice. The player's
## grip on ice comes from BlockTable.grip (k_adv). ./gd run -- --host --map=void --port=27107 --no-ui --no-save --test=res://tests/s_ice.gd
const T := preload("res://tests/b_util.gd")
var w: World
var v: VoxelWorld
var sim: CellSim

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "s_ice"))
	await get_tree().process_frame
	w = Game.world; v = w.voxels; sim = w.sim
	var stone := Registry.block_id("stone"); var ice := Registry.block_id("ice")
	for x in range(0, 60): for z in range(0, 20): v.set_block(Vector3i(x, 0, z), stone)
	for x in range(0, 60): for z in range(10, 20): v.set_block(Vector3i(x, 0, z), ice)
	for i in 300:
		if v.is_idle(): break
		await get_tree().process_frame
	await get_tree().physics_frame
	T.ok(BlockTable.grip[ice] < 0.2 and BlockTable.grip[stone] > 0.7, "the player's grip: ice %.2f, stone %.2f" % [BlockTable.grip[ice], BlockTable.grip[stone]])
	var a := w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(5.5, 1.7, 5.5)), 1, false)
	var b := w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(5.5, 1.7, 15.5)), 1, false)
	await get_tree().create_timer(0.8).timeout
	a.linear_velocity = Vector3(5.0, 0.0, 0.0); b.linear_velocity = Vector3(5.0, 0.0, 0.0)
	var ax := a.global_position.x; var bx := b.global_position.x
	await get_tree().create_timer(2.5).timeout
	var da := a.global_position.x - ax
	var db := b.global_position.x - bx
	T.ok(da > 0.2 and db > da * 1.8, "a box pushed at 5 m/s slides %.1f m on stone and %.1f m on ice" % [da, db])
	T.ok(b.physics_material_override != a.physics_material_override, "the prop on ice has the slick material")
	b.global_position = Vector3(5.5, 1.7, 5.5); b.linear_velocity = Vector3.ZERO
	await get_tree().create_timer(1.0).timeout
	T.ok(b.physics_material_override == a.physics_material_override, "moved to stone it has its own material again")
	await _materials(ice)
	_melting(ice)
	T.finish(get_tree(), "s_ice")

## The slick material keeps the bounce of the prop's own material and follows a swap.
func _materials(ice: int) -> void:
	var rubber := Materials.id_of("rubber")
	var slick := sim.ice.slick_for(rubber)
	T.ok(is_equal_approx(slick.bounce, Materials.bounce[rubber]) and slick.friction < Materials.friction[rubber] * 0.5, "slick rubber still bounces (%.1f) with less friction (%.2f)" % [slick.bounce, slick.friction])
	var a := ""; var b := ""
	for id: String in Registry.prop_ids:
		var d := Registry.prop(id)
		if d.get("vehicle", false) or d.get("gadget", "") != "": continue
		var m := Materials.of_prop(id)
		if a == "": a = id
		elif b == "" and m != Materials.of_prop(a) and Materials.friction[m] != Materials.friction[Materials.of_prop(a)]: b = id
	if a == "" or b == "":
		T.ok(true, "one material in the catalogue: swap test skipped"); return
	var p := w.props.spawn(b, Transform3D(Basis(), Vector3(30.5, 2.0, 15.5)), 1, false)
	await get_tree().create_timer(0.6).timeout
	p.sleeping = false
	p.linear_velocity = Vector3(0.5, 0.0, 0.0)
	await get_tree().create_timer(0.5).timeout
	T.ok(p.physics_material_override == sim.ice.slick_for(p.mat), "the prop on ice is slick")
	w.props.swap(p.pid, a)
	p.sleeping = false; p.linear_velocity = Vector3(0.5, 0.0, 0.0)
	await get_tree().create_timer(0.5).timeout
	var ma := Materials.of_prop(a)
	T.ok(p.mat == ma and p.physics_material_override == sim.ice.slick_for(ma), "swapped on the ice it gets the slick version of its new material")
	p.global_position = Vector3(30.5, 2.0, 5.5); p.linear_velocity = Vector3.ZERO; p.sleeping = false
	await get_tree().create_timer(1.0).timeout
	T.ok(p.physics_material_override == Prop._material_for(ma), "off the ice it has the new definition's own material, not the old one")

## Heat melts ice: a burning plank beside it, a lit torch on it. The host rule off and /freeze stop it; the instigator's
## rights apply.
func _melting(ice: int) -> void:
	var water := Registry.block_id("water")
	var planks := Registry.block_id("planks")
	sim.rng.seed = 4
	v.set_block(Vector3i(40, 1, 5), planks)
	for x in range(41, 45): v.set_block(Vector3i(x, 1, 5), ice)
	T.ok(sim.ignite(Vector3i(40, 1, 5), 0), "a plank beside an ice bar is set alight")
	sim.advance(8.0)
	T.ok(v.get_block(Vector3i(41, 1, 5)) == water, "the burning plank melted the ice next to it into water")
	T.ok(v.get_block(Vector3i(44, 1, 5)) == ice, "the far end of the bar is still ice")
	Config.set_rule("fire", "off")
	var before := v.get_block(Vector3i(43, 1, 5))
	sim.advance(8.0)
	T.ok(v.get_block(Vector3i(43, 1, 5)) == before, "with the fire rule off nothing melts")
	Config.reset_rule("fire")
	v.set_block(Vector3i(50, 1, 5), planks); v.set_block(Vector3i(51, 1, 5), ice)
	T.ok(sim.ignite(Vector3i(50, 1, 5), 0), "a second plank burns")
	sim.set_frozen(true)
	sim.advance(5.0)
	sim.set_frozen(false)
	T.ok(v.get_block(Vector3i(51, 1, 5)) == ice, "while frozen nothing melts either")
