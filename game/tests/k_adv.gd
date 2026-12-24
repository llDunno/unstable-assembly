extends Node
## Adversarial probes of the depth foundation (found by review): server.cfg [rules] from a real file, brittle only for
## glass and ice, no traction penalty off solid blocks, no stale wake boxes after water writes, seats that vanish on a swap.
## ./gd run -- --host --map=void --port=26102 --no-ui --no-save --test=res://tests/k_adv.gd
const T := preload("res://tests/b_util.gd")
var w: World

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "k_adv"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	T.player(1, Vector3(0, 0.05, 0))
	_cfg()
	_materials()
	await _wake()
	await _swap_seats()
	T.finish(get_tree(), "k_adv")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _cfg() -> void:
	var f := FileAccess.open("user://k_rules.cfg", FileAccess.WRITE)
	f.store_string("[server]\nmax_props_per_player=60\n\n; c\n[rules]\nfire=\"on\"\nsandbox.water=\"off\"\nthrown_damage=true\nsandbox.thrown_damage=\"yes\"\n")
	f.close()
	var c := ConfigFile.new()
	T.ok(c.load("user://k_rules.cfg") == OK, "a server.cfg with [rules] parses")
	var old := Config.server
	Config.server = c
	T.ok(Config.rule("fire", "sandbox") == "on" and Config.rule("water", "sandbox") == "off" and Config.rule("water", "brawl") == "on", "rules read from a real file: global and mode keys")
	T.ok(Config.rule("thrown_damage", "sandbox") == true and Config.rule("thrown_damage", "brawl") == true, "bool rules as true or a word")
	Config.server = old

func _materials() -> void:
	T.ok(Materials.hp_scale(0) == 1.0 and Materials.hp_scale(1) == 1.0 and Materials.break_dv(1) == Materials.break_dv(0), "stone (brittle 1) keeps ordinary hit points and break speed")
	T.ok(absf(Materials.hp_scale(3) - 0.2) < 0.001 and absf(Materials.break_dv(3) - 4.0) < 0.001 and Materials.hp_scale(2) < 1.0 and Materials.hp_scale(2) > 0.2, "ice and glass are fragile")
	var wall := w.props.spawn("kitchen_wall", Transform3D(Basis(), Vector3(5, 1, 5)), 1)
	var m := float(wall.def.mass)
	T.ok(wall.brittle == 1 and is_equal_approx(wall.max_health, clampf(25.0 + m * 0.7, 30.0, 400.0)), "a stone wall prop has its old hit points")
	w.props.remove(wall.pid)
	T.ok(BlockTable.grip[Registry.block_id("water")] == 1.0 and BlockTable.grip[Registry.block_id("ladder")] == 1.0 and BlockTable.grip[Registry.block_id("ice")] < 0.2, "traction: water and ladders do not slow walking, ice does")

func _wake() -> void:
	var v := w.voxels
	var water := Registry.block_id("water")
	var c := Vector3i(40, 3, 40)
	v.set_block(c, water); v.set_block(c + Vector3i.UP, water); v.set_block(c, 0)
	T.ok(not v._chunks[VoxelWorld.chunk_index(c)].has_wake, "water writes leave no wake box behind")
	v.set_block(c, Registry.block_id("stone"))
	T.ok(v._chunks[VoxelWorld.chunk_index(c)].has_wake, "a stone write does")
	v.set_block(c, 0)
	await wait(0.3)

func _swap_seats() -> void:
	var a: Dictionary = Registry.props["furniture_chair_a_wood"]; var b: Dictionary = Registry.props["furniture_chair_b_wood"]
	var had_a = a.get("seats"); var had_b = b.get("seats")
	a["seats"] = [[-0.3, 0.0, 0.0, 0.0], [0.3, 0.0, 0.0, 0.0]]
	b["seats"] = [[0.0, 0.0, 0.0, 0.0]]
	var chair := w.props.spawn("furniture_chair_a_wood", Transform3D(Basis(), Vector3(8, 0.5, 8)), 1, true)
	await wait(0.2)
	var p2 := PlayerInfo.new(); p2.id = 3102; p2.ready = true; p2.alive = true; p2.position = Vector3(8, 0, 8.5)
	var p3 := PlayerInfo.new(); p3.id = 3103; p3.ready = true; p3.alive = true; p3.position = Vector3(8, 0, 8.5)
	Game.players[p2.id] = p2; Game.players[p3.id] = p3
	var vm := w.vehicles
	T.ok(vm.enter(p2, chair) and vm.enter(p3, chair) and p3.seat == 1, "two players sit on a two seat chair")
	w.props.swap(chair.pid, "furniture_chair_b_wood")
	await wait(0.2)
	T.ok(p2.vehicle == chair.pid and p2.seat == 0 and vm.occupant(chair, 0) == p2.id, "after a swap to a one seat chair the first sitter stays")
	T.ok(p3.vehicle == 0 and p3.seat == 0, "the second sitter is stood up, not left in a seat that no longer exists")
	vm.exit(p2)
	w.props.remove(chair.pid)
	Game.players.erase(p2.id); Game.players.erase(p3.id)
	if had_a == null: a.erase("seats")
	else: a["seats"] = had_a
	if had_b == null: b.erase("seats")
	else: b["seats"] = had_b
