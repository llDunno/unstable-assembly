extends Node
## Depth foundation: materials, block solidity and collision, PropManager.swap, seats, the E order, host rules, state rows.
## ./gd run -- --host --map=void --port=26001 --no-ui --no-save --test=res://tests/k_foundation.gd
const T := preload("res://tests/b_util.gd")
var w: World
var me: PlayerInfo

class RecVerbs extends UseVerbs:
	var calls := 0
	var take := false
	func on_use(_p: PlayerInfo, _hit: Dictionary) -> bool:
		calls += 1
		return take

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "k_foundation"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	me = T.player(1, Vector3(0, 0.05, 0))
	me.admin = true
	await _materials()
	await _solidity()
	await _swap()
	await _impact()
	await _seats_and_use()
	_rules()
	_states()
	_members()
	T.finish(get_tree(), "k_foundation")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _idle() -> void:
	for i in 300:
		if w.voxels.is_idle(): break
		await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame

func _down(x: float, z: float, mask := Layers.WORLD) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 40, z), Vector3(x, -5, z), mask)
	var h := w.get_world_3d().direct_space_state.intersect_ray(q)
	return h.position.y if not h.is_empty() else -999.0

# --- materials -------------------------------------------------------------------------------------

func _materials() -> void:
	Materials.ensure()
	T.ok(Materials.names.size() == 19 and Materials.index.has("gravel") and Materials.index.has("charcoal"), "19 materials: the 17 of the table, gravel and charcoal")
	var wd := Materials.id_of("wood")
	T.ok(is_equal_approx(Materials.friction[wd], 0.7) and Materials.flam[wd] == 2 and Materials.fuel[wd] == 20.0, "wood row: friction 0.7, burns, 20 s of fuel")
	T.ok(Materials.fuel[Materials.id_of("explosive")] == Materials.FUSE and Materials.loose[Materials.id_of("sand")] == Materials.LOOSE_FALLS
		and Materials.loose[Materials.water] == Materials.LOOSE_FLOWS and Materials.melts[Materials.id_of("sand")] == Materials.id_of("glass"), "fuse, loose, flows and melts columns")
	T.ok(Materials.hard[Materials.flesh] == Materials.NA and Materials.conducts[Materials.metal] == 1, "n/a hardness for flesh, metal conducts")
	var bad := 0
	for b in Registry.blocks: if Materials.id_of(str(b.mat)) < 0: bad += 1
	T.ok(bad == 0 and BlockTable.mat.size() == BlockTable.MAX_IDS, "every block names a material")
	T.ok(Materials.of_block(Registry.block_id("glass")) == Materials.id_of("glass") and Materials.of_block(Registry.block_id("bounce")) == Materials.id_of("rubber")
		and Materials.of_block(Registry.block_id("tnt")) == Materials.id_of("explosive") and Materials.of_block(Registry.block_id("water")) == Materials.water, "block materials: glass, bounce, tnt, water")
	var expect := {"furniture_rug_oval_a": "cloth", "dungeon_banner_blue": "cloth", "dungeon_bottle_a_brown": "glass", "kitchen_fridge_a": "metal", "vehicle_car_sedan": "metal",
		"proto_barrel_c": "explosive", "dungeon_keg": "explosive", "dungeon_barrel_small": "wood", "dungeon_wall": "stone", "dungeon_floor_wood_small": "wood",
		"dungeon_floor_dirt_small_a": "dirt", "kitchen_food_burger": "food", "kitchen_plate": "stone", "kitchen_crate_buns": "wood", "city_bush": "plant",
		"gadget_lamp": "metal", "space_cargo_a": "metal", "furniture_chair_a_wood": "wood", "dungeon_candle_lit": "plastic", "halloween_tree_dead_large": "plant"}
	var wrong := []
	for id: String in expect: if Materials.name_of(Materials.of_prop(id)) != expect[id]: wrong.append("%s=%s" % [id, Materials.name_of(Materials.of_prop(id))])
	T.ok(wrong.is_empty(), "prop name rules and overrides %s" % [wrong])
	var unresolved := 0
	for id: String in Registry.prop_ids: if Materials.of_prop(id) < 0 or Materials.of_prop(id) >= Materials.names.size(): unresolved += 1
	T.ok(unresolved == 0, "all %d props resolve to a material" % Registry.prop_ids.size())
	T.ok(is_equal_approx(Materials.break_dv(0), 9.0) and absf(Materials.break_dv(3) - 4.0) < 0.1 and absf(Materials.hp_scale(3) - 0.2) < 0.01 and Materials.grip(Materials.id_of("ice")) < 0.2, "brittle thresholds and ice grip")
	var barrel := Registry.prop("proto_barrel_a")
	var vol := Registry.prop_size("proto_barrel_a")
	T.ok(Materials.floats("proto_barrel_a") == (float(barrel.mass) / (vol.x * vol.y * vol.z * 0.5) < 1000.0), "floats() follows mass over half the box volume")
	var ids := Registry.block_ids
	T.ok(ids.water == 32 and ids.gravel == 33 and ids.charcoal == 34 and ids.ladder == 35 and ids.core_blue == 31, "new blocks appended at the end, old ids stable")

# --- solidity ---------------------------------------------------------------------------------------

func _solidity() -> void:
	Config.set_rule("water", "off")   # this test places still water; the simulation would let it flow
	var v := w.voxels
	var stone := Registry.block_id("stone"); var water := Registry.block_id("water"); var ladder := Registry.block_id("ladder")
	var glass := Registry.block_id("glass"); var gravel := Registry.block_id("gravel")
	T.ok(BlockTable.solid[stone] == 1 and BlockTable.solid[glass] == 1 and BlockTable.solid[gravel] == 1 and BlockTable.solid[0] == 0 and BlockTable.solid[water] == 0 and BlockTable.solid[ladder] == 0, "solid table")
	T.ok(BlockTable.fluid[water] == 1 and BlockTable.hidden[water] == 1 and BlockTable.coll[ladder] == BlockTable.COL_PICK and BlockTable.kind[water] == BlockTable.BLEND, "water is a hidden fluid, ladders are pick-only")
	for x in range(10, 14): for z in range(10, 14): v.set_block(Vector3i(x, 0, z), stone)
	v.set_block(Vector3i(10, 1, 10), stone)
	v.set_block(Vector3i(11, 1, 10), water)
	v.set_block(Vector3i(12, 1, 10), ladder)
	await _idle()
	T.ok(v.is_solid(Vector3i(10, 1, 10)) and not v.is_solid(Vector3i(11, 1, 10)) and not v.is_solid(Vector3i(12, 1, 10)) and v.is_fluid(Vector3i(11, 1, 10)), "is_solid and is_fluid")
	T.ok(v.height_at(10, 10) == 2 and v.height_at(11, 10) == 1 and v.height_at(12, 10) == 1, "height_at counts solid blocks only")
	T.ok(absf(_down(10.5, 10.5) - 2.0) < 0.01 and absf(_down(11.5, 10.5) - 1.0) < 0.01 and absf(_down(12.5, 10.5) - 1.0) < 0.01, "bodies collide with stone, walk through water and ladders (floor at y=1 under them)")
	var ladder_ray := w.aim(Vector3(12.5, 5, 10.5), Vector3.DOWN, 10.0, Layers.ALL_SOLID)
	T.ok(ladder_ray.get("kind", "") == "block" and ladder_ray.cell == Vector3i(12, 1, 10), "aim() hits the ladder as a block")
	T.ok(w.aim(Vector3(11.5, 5, 10.5), Vector3.DOWN, 10.0, Layers.ALL_SOLID).get("cell", Vector3i.ZERO) == Vector3i(11, 0, 10), "aim() passes through water")
	# water writes rebuild no collision, stone writes do
	var ci := VoxelWorld.chunk_index(Vector3i(10, 1, 10))
	var body: StaticBody3D = v._chunks[ci].body
	var shape_before = (body.get_child(0) as CollisionShape3D).shape
	v.set_block(Vector3i(13, 1, 10), water); v.set_block(Vector3i(13, 2, 10), water); v.set_block(Vector3i(13, 1, 10), 0)
	await _idle()
	T.ok(v._chunks[ci].body == body and (body.get_child(0) as CollisionShape3D).shape == shape_before, "air to water to air rebuilds no collision")
	v.set_block(Vector3i(13, 1, 11), stone)
	await _idle()
	T.ok((v._chunks[ci].body.get_child(0) as CollisionShape3D).shape != shape_before and absf(_down(13.5, 11.5) - 2.0) < 0.01, "a stone write rebuilds it")
	v.set_block(Vector3i(10, 1, 10), 0)
	await _idle()
	T.ok(absf(_down(10.5, 10.5) - 1.0) < 0.01, "removing the stone block opens the column")
	# player rules: a body may stand in water and ladders, not in stone
	T.ok(w.players._free_spot(Vector3(11.5, 1.0, 10.5)) == Vector3(11.5, 1.0, 10.5) and w.players._free_spot(Vector3(12.5, 1.0, 10.5)) == Vector3(12.5, 1.0, 10.5), "free spot accepts water and ladder cells")
	T.ok(w.players._free_spot(Vector3(13.5, 1.2, 11.5)).y >= 2.0, "free spot lifts out of stone")
	# edit rules through the server path
	me.position = Vector3(11.5, 1.0, 12.5)
	var edits := {Vector3i(11, 1, 11): water, Vector3i(12, 1, 11): ladder, Vector3i(11, 1, 12): stone}
	for c: Vector3i in edits: v.request_block(c, edits[c])
	await wait(0.2)
	T.ok(v.get_block(Vector3i(11, 1, 11)) == 0, "water cannot be placed by hand")
	T.ok(v.get_block(Vector3i(12, 1, 11)) == ladder, "a ladder can be placed by hand")
	T.ok(v.get_block(Vector3i(11, 1, 12)) == 0, "a solid block cannot be placed inside the player")
	Config.reset_rule("water")
	v.request_block(Vector3i(12, 1, 12), stone)
	await wait(0.2)
	T.ok(v.get_block(Vector3i(12, 1, 12)) == stone, "stone beside the player is placed")
	v.set_block(Vector3i(11, 1, 10), water)
	v.request_block(Vector3i(11, 1, 10), stone)
	await wait(0.2)
	T.ok(v.get_block(Vector3i(11, 1, 10)) == stone, "a block replaces water")
	v.request_block(Vector3i(12, 1, 11), 0)
	await wait(0.2)
	T.ok(v.get_block(Vector3i(12, 1, 11)) == 0, "a ladder can be broken by hand")
	# the save table keeps working with the new blocks
	T.ok(v.save_to("user://k_test.blocks") == OK, "world with water saves")

# --- swap -------------------------------------------------------------------------------------------

func _swap() -> void:
	me.position = Vector3(0, 0.05, 0)
	me.yaw = 0.0; me.pitch = 0.0
	var swapped := []
	w.props.prop_swapped.connect(func(p: Prop, old: String): swapped.append([p.pid, old]))
	w.props.request_spawn("dungeon_candle", Vector3(2, 0.4, -3), 0.0)
	var c: Prop = null
	for p: Prop in w.props.props.values(): c = p
	T.ok(c != null and c.def_id == "dungeon_candle", "spawned a candle through the request path")
	var other := w.props.spawn("proto_box_c", Transform3D(Basis(), Vector3(3.2, 0.4, -3)), 1)
	await wait(0.5)
	w.props.set_tint(c, 4)
	var cid := w.constraints.add("weld", c.pid, other.pid, {"pos": c.global_position.lerp(other.global_position, 0.5)}, 1)
	T.ok(cid > 0, "welded the candle to a box")
	c.linear_velocity = Vector3(0.3, 0, 0); c.sleeping = false
	var pid := c.pid
	var xf := c.global_transform
	var count := w.props.props.size()
	var owned := w.props.count_for(1)
	var mass_before := c.mass
	var r := w.props.swap(pid, "dungeon_candle_lit")
	T.ok(r == c and c.pid == pid and c.def_id == "dungeon_candle_lit" and c.def.name == Registry.prop("dungeon_candle_lit").name, "swap reshapes the same node to the new definition")
	T.ok(c.global_transform.is_equal_approx(xf) or c.global_position.distance_to(xf.origin) < 0.02, "pose kept")
	T.ok(c.linear_velocity.x > 0.1 and c.owner_peer == 1 and c.tint == 4 and not c.user_frozen, "velocity, owner and tint kept")
	T.ok(w.props.props.size() == count and w.props.count_for(1) == owned, "prop counts unchanged")
	T.ok(w.constraints.has(cid) and w.constraints.cons[cid].joint != null and is_instance_valid(w.constraints.cons[cid].joint), "weld survives the swap")
	T.ok(swapped.size() == 1 and swapped[0][1] == "dungeon_candle", "prop_swapped signal")
	T.ok(c.get_children().filter(func(n): return n is CollisionShape3D).size() == Registry.prop_shapes("dungeon_candle_lit").size(), "collision shapes replaced, not stacked")
	T.ok(c.mass != mass_before or Registry.prop("dungeon_candle_lit").mass == Registry.prop("dungeon_candle").mass, "mass follows the definition")
	T.ok(w.props.swap(pid, "dungeon_candle_lit") == null and w.props.swap(pid, "no_such_prop") == null and w.props.swap(9999, "dungeon_candle") == null, "same, unknown and missing are refused")
	T.ok(w.props.swap(pid, "vehicle_car_sedan") == null and w.props.swap(pid, "gadget_lamp") == null, "vehicles and gadgets are refused")
	# frozen state survives
	w.props.set_user_frozen(c, true)
	T.ok(w.props.swap(pid, "dungeon_candle") == c and c.user_frozen and c.freeze, "frozen state kept")
	w.props.set_user_frozen(c, false)
	# undo history survives: the spawn of the candle is still the last undo entry of the player
	w.props.request_undo()
	T.ok(not w.props.props.has(pid), "undo after a swap removes the swapped prop")
	# a mirror (client side body) reshapes the same way; the message path is covered by k_net.sh
	var m := Prop.new(); m.setup(777, "dungeon_candle", true)
	w.props.add_child(m); w.props.props[777] = m
	m.reshape("dungeon_candle_lit")
	T.ok(m.def_id == "dungeon_candle_lit" and m.get_children().filter(func(n): return n is CollisionShape3D).size() == Registry.prop_shapes("dungeon_candle_lit").size(), "a mirror reshapes too")
	w.props.props.erase(777); m.queue_free()
	w.props.remove(other.pid)

# --- impacts, ext_force -----------------------------------------------------------------------------

func _impact() -> void:
	var hits := []
	var cb := func(p: Prop, dv: float, other: Node): hits.append([p.pid, dv, other])
	w.props.prop_impact.connect(cb)
	var b := w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(-6, 4.0, -6)), 1)
	await wait(1.6)
	T.ok(hits.any(func(h): return h[0] == b.pid and h[1] > Prop.IMPACT_MIN), "prop_impact fires when a prop lands (%d events)" % hits.size())
	T.ok(hits.any(func(h): return h[0] == b.pid and h[2] != null), "prop_impact names what was hit")
	w.props.prop_impact.disconnect(cb)
	b.sleeping = true
	b.ext_force = Vector3(0, b.mass * 9.81 * 2.0, 0)
	b.sleeping = false
	var y0 := b.global_position.y
	await wait(0.6)
	T.ok(b.global_position.y > y0 + 0.5, "ext_force lifts a prop (%.2f -> %.2f)" % [y0, b.global_position.y])
	b.ext_force = Vector3.ZERO
	var glass := w.props.spawn("dungeon_bottle_a_brown", Transform3D(Basis(), Vector3(1, 1, 1)), 1)
	T.ok(glass.brittle == 3 and glass.max_health < 12.0 and is_equal_approx(glass.physics_material_override.friction, 0.4), "glass props: brittle 3, fifth of the hit points, friction 0.4")
	w.props.remove(glass.pid); w.props.remove(b.pid)

# --- seats and the E order ---------------------------------------------------------------------------

func _seats_and_use() -> void:
	var def: Dictionary = Registry.props["vehicle_car_sedan"]
	var had = def.get("seats")
	def["seats"] = [def.seat.duplicate(), [-0.4, 0.2, -0.6, 0.0], [0.4, 0.2, -0.6, 0.0], [0.0, 0.2, -1.2, 180.0]]
	me.position = Vector3(0, 0.05, 0); me.yaw = 0.0; me.pitch = 0.0
	var car := w.props.spawn("vehicle_car_sedan", Transform3D(Basis(Vector3.UP, PI), Vector3(0, 1.3, -3.2)), 1, true)   # floats so that the eye level ray hits it
	await wait(0.3)
	var vm := w.vehicles
	T.ok(vm.seats_of(car).size() == 4 and vm.free_seat(car) == 0, "a seat list of four, all free")
	var p2 := PlayerInfo.new(); p2.id = 3002; p2.ready = true; p2.alive = true; p2.position = Vector3(1, 0, -2)
	var p3 := PlayerInfo.new(); p3.id = 3003; p3.ready = true; p3.alive = true; p3.position = Vector3(-1, 0, -2)
	Game.players[p2.id] = p2; Game.players[p3.id] = p3
	T.ok(vm.enter(p2, car) and p2.seat == 0 and vm.driver_of(car) == 3002, "first rider takes the driver's seat")
	T.ok(vm.enter(p3, car) and p3.seat == 1 and vm.occupant(car, 1) == 3003 and vm.driver_of(car) == 3002, "second rider takes seat 1, the driver stays")
	T.ok(not vm.enter(me, car, 1) and vm.occupant(car, 1) == 3003, "a taken seat is refused")
	T.ok(vm.seat_transform(car, 1).origin.distance_to(vm.seat_transform(car, 0).origin) > 0.5, "seats are in different places")
	vm.exit(p3)
	T.ok(p3.vehicle == 0 and vm.occupant(car, 1) == 0 and vm.driver_of(car) == 3002, "leaving a passenger seat keeps the driver")
	vm.exit(p2)
	T.ok(vm.driver_of(car) == 0 and vm.free_seat(car) == 0, "leaving the driver seat frees it")
	# the E order through the real message
	var rec := RecVerbs.new(); rec.name = "RecVerbs"
	var old := w.verbs
	w.add_child(rec); w.verbs = rec; rec.setup(w)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Net.to_server(PMsg.USE)
	T.ok(rec.calls == 1 and me.vehicle == car.pid, "E on a car: verbs asked once, then the car is entered")
	Net.to_server(PMsg.USE)
	T.ok(rec.calls == 1 and me.vehicle == 0, "E in a seat leaves it before verbs are asked")
	rec.take = true
	Net.to_server(PMsg.USE)
	T.ok(rec.calls == 2 and me.vehicle == 0, "a verb that takes E stops the vehicle from being entered")
	w.verbs = old; rec.queue_free()
	if had == null: def.erase("seats")
	else: def["seats"] = had
	Game.players.erase(p2.id); Game.players.erase(p3.id)
	w.props.remove(car.pid)

# --- rules ---------------------------------------------------------------------------------------------

func _rules() -> void:
	var seen := []
	var cb := func(k: String): seen.append(k)
	Config.rule_changed.connect(cb)
	T.ok(Config.rule("fire", "sandbox") == "contained" and Config.rule("water", "sandbox") == "contained" and Config.rule("thrown_damage", "sandbox") == false, "sandbox defaults: fire and water contained, thrown props harmless")
	T.ok(Config.rule("fire", "fortwars") == "on" and Config.rule("thrown_damage", "brawl") == true and Config.rule("fire", "barricade") == "off", "round modes on, barricade fire off")
	T.ok(Config.rule("fire") == "contained", "the running mode (sandbox) is the default for rule()")
	T.ok(not Config.set_rule("fire", "banana") and not Config.set_rule("nothing", "on") and Config.rule("fire") == "contained", "invalid values and keys refused")
	T.ok(Config.set_rule("fire", "ON") and Config.rule("fire") == "on" and seen == ["fire"], "set_rule is live and case-insensitive")
	Config.reset_rule("fire")
	T.ok(Config.rule("fire") == "contained", "reset_rule restores the default")
	Config.server.set_value("rules", "water", "off"); Config.server.set_value("rules", "sandbox.loose", "contained")
	T.ok(Config.rule("water") == "off" and Config.rule("loose") == "contained" and Config.rule("loose", "fortwars") == "on" and Config.rule("water", "fortwars") == "off", "server.cfg [rules]: global key and mode prefix")
	Config.server.erase_section("rules")
	Config.args["rule_electric"] = "off"
	T.ok(Config.rule("electric") == "off", "command line --rule_electric")
	Config.args.erase("rule_electric")
	T.ok(w.sim.level("fire") == "contained" and w.sim.may_act("fire", 0, Vector3i(10, 1, 10), Vector3i(10, 1, 10)) and not w.sim.may_act("fire", 0, Vector3i(100, 1, 10), Vector3i(10, 1, 10)), "CellSim.may_act obeys the contained radius")
	Config.set_rule("water", "off")
	T.ok(not w.sim.may_act("water", 0, Vector3i(10, 1, 10), Vector3i(10, 1, 10)), "and the off level")
	Config.reset_rule("water")
	# the /rule command
	var lines := []
	var cb2 := func(_from: String, text: String, _c: Color): lines.append(text)
	Game.services.chat_received.connect(cb2)
	Game.services._sv_chat(1, ["/rule fire on"])
	T.ok(Config.rule("fire") == "on" and lines.any(func(l): return "fire to on" in l), "/rule fire on")
	Game.services._sv_chat(1, ["/rule fire"])
	T.ok(lines.any(func(l): return l == "fire = on"), "/rule fire shows it")
	Game.services._sv_chat(1, ["/rule fire default"])
	T.ok(Config.rule("fire") == "contained", "/rule fire default")
	lines.clear()
	Game.services._sv_chat(1, ["/rule fire maybe"])
	T.ok(Config.rule("fire") == "contained" and lines.any(func(l): return "Usage" in l), "/rule rejects a bad value")
	me.admin = false
	lines.clear()
	Game.services._sv_chat(1, ["/rule fire off"])
	T.ok(Config.rule("fire") == "contained", "only admins may /rule")
	me.admin = true
	Game.services.chat_received.disconnect(cb2)
	Config.rule_changed.disconnect(cb)

# --- states and members -----------------------------------------------------------------------------------

func _states() -> void:
	T.ok(PropState.rows().size() > 20, "state rows loaded (%d)" % PropState.rows().size())
	var problems := PropState.problems()
	T.ok(problems.is_empty(), "every state row names existing props %s" % [problems.slice(0, 3)])
	T.ok(PropState.next("dungeon_candle", "use").to == "dungeon_candle_lit" and PropState.next("dungeon_candle", "nothing").is_empty(), "lookup by definition and event")
	T.ok(PropState.next("kitchen_food_ingredient_burger_uncooked", "heat").after == 8.0 and "heat" in PropState.events_of("dungeon_candle"), "delays and events")

func _members() -> void:
	T.ok(w.sim is CellSim and w.verbs is UseVerbs and w.matter is PropMatter and w.ping is Pings, "world has sim, verbs, matter and ping")
	for m: Node in [w.sim, w.verbs, w.matter, w.ping]:
		m.sync_to(2); m.player_left(2)
	T.ok(true, "sync_to and player_left exist on all four")
	w.sim.set_frozen(true)
	T.ok(w.sim.frozen, "/freeze flag")
	w.sim.set_frozen(false)
