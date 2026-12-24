extends Node
## Pictures of the depth stories on a real map, all layers running: ./gd shot 100 -- --host --no-ui --no-save --port=27530 --map=flatgrass --test=res://tests/int_depth_shot.gd
## Writes shot_depth_int_<story>.png next to game/ (library fire, raft, burning bridge, glass floor, dune blast, melting ice bridge, burgers).
const G := 16   ## flatgrass: you stand on the block layer y = 15, its top is at y = 16
var w: World
var v: VoxelWorld
var sim: CellSim
var m: PropMatter
var cam: Camera3D
var avatars: Array[Avatar] = []

func _ready() -> void:
	get_tree().create_timer(95.0).timeout.connect(func() -> void: print("[int_depth_shot] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_depth_int_%s.png" % name_)
	print("[int_depth_shot] ", name_)

func _look(from: Vector3, at: Vector3, fov := 62.0) -> void:
	cam.fov = fov; cam.global_position = from; cam.look_at(at, Vector3.UP)

func _b(key: String) -> int: return Registry.block_id(key)

func _box(lo: Vector3i, hi: Vector3i, id: int) -> void:
	for x in range(lo.x, hi.x + 1): for y in range(lo.y, hi.y + 1): for z in range(lo.z, hi.z + 1): v.set_block(Vector3i(x, y, z), id)

func _prop(id: String, pos: Vector3, frozen := true) -> Prop:
	return w.props.spawn(id, Transform3D(Basis(), pos), 1, frozen)

func _tick_matter(n: int) -> void:
	for i in n:
		m._clock += PropMatter.SLOW
		m.fire.tick(PropMatter.SLOW)
		m._decay(PropMatter.SLOW)

func _dusk(on: bool) -> void:
	var g := w.get_node("Gfx") as GfxEnv
	g.sun.light_energy = 0.12 if on else 1.0
	g.sun.light_color = Color(0.55, 0.62, 1.0) if on else Color(1, 0.97, 0.9)

func _seat_avatar(prop: Prop, seat: int, skin: int) -> void:
	var a := Avatar.new()
	a.show_tag = false
	w.add_child(a)
	a.set_skin(skin)
	var xf := w.vehicles.seat_transform(prop, seat)
	a.global_position = xf.origin
	var f := xf.basis * Vector3.FORWARD
	a.set_meta("yaw", atan2(-f.x, -f.z))
	a.set_meta("flags", PMsg.F_ALIVE | PMsg.F_SEATED | PMsg.F_GROUND)
	avatars.append(a)

func _run() -> void:
	while Game.world == null: await get_tree().process_frame
	w = Game.world; v = w.voxels; sim = w.sim; m = w.matter
	var t0 := Time.get_ticks_msec()
	while not v.is_idle() or Time.get_ticks_msec() - t0 < 2500: await get_tree().process_frame
	cam = Camera3D.new(); cam.far = 400; cam.current = true
	w.add_child(cam)
	var me: PlayerInfo = Game.players.get(1)
	if me != null: me.admin = true
	sim.rng.seed = 3; m.fire.rng.seed = 3
	await _library()
	await _raft()
	await _bridge()
	await _glass()
	await _dune()
	await _ice()
	await _burgers()
	print("[int_depth_shot] PASS")
	get_tree().quit(0)

## 1. The candle, the wooden shelves, the stone stairwell.
func _library() -> void:
	_dusk(true)
	var o := Vector3(40, G, 40)
	_box(Vector3i(46, G, 38), Vector3i(47, G + 2, 42), _b("stone"))
	var shelves: Array[Prop] = []
	for i in 3: shelves.append(_prop("dungeon_shelf_large", o + Vector3(1.5 + i * 1.55, 0.2, 2.0)))
	for i in 3: _prop("furniture_chair_a", o + Vector3(1.5 + i * 1.55, 0.5, 3.4), true)
	var candle := _prop("dungeon_candle", o + Vector3(1.5, 0.55, 2.0))
	_prop("dungeon_shelf_large", o + Vector3(9.0, 0.2, 2.0))
	await _wait(0.5)
	m.on_use(Game.players[1], {"kind": "prop", "ref": candle.pid})
	_tick_matter(26)
	await _wait(0.8)
	_look(o + Vector3(5.0, 2.4, 8.5), o + Vector3(5.5, 0.6, 2.0))
	await _snap("library_fire")
	_tick_matter(30)
	await _wait(0.6)
	await _snap("library_fire_later")
	m.fire.extinguish_all()
	_dusk(false)

## 4. A barrel raft with two seated friends.
func _raft() -> void:
	var o := Vector3i(60, G, 60)
	var stone := _b("stone"); var water := _b("water")
	_box(o + Vector3i(0, -3, 0), o + Vector3i(9, -1, 9), stone)
	_box(o + Vector3i(1, -2, 1), o + Vector3i(8, -1, 8), 0)
	_box(o + Vector3i(1, -2, 1), o + Vector3i(8, -2, 8), stone)
	_box(o + Vector3i(1, -1, 1), o + Vector3i(8, -1, 8), water)
	await _wait(1.0)
	var base := Vector3(o) + Vector3(5.0, 0.0, 5.0)
	var barrels: Array[Prop] = []
	for x in [-0.9, 0.9]: for z in [-0.9, 0.9]: barrels.append(_prop("dungeon_barrel_small", base + Vector3(x, 0.4, z), false))
	var pallet := _prop("proto_pallet_large", base + Vector3(0, 1.0, 0), false)
	var couch := _prop("furniture_couch", base + Vector3(0, 1.6, 0), false)
	await _wait(2.0)
	for b in barrels: w.constraints.add("weld", pallet.pid, b.pid, {"pos": (pallet.global_position + b.global_position) * 0.5}, 1)
	w.constraints.add("weld", pallet.pid, couch.pid, {"pos": (pallet.global_position + couch.global_position) * 0.5}, 1)
	await _wait(3.0)
	_seat_avatar(couch, 0, 1)
	_seat_avatar(couch, 2, 3)
	for k in 40:
		for a in avatars:
			var prop_pos := w.vehicles.seat_transform(couch, 0 if a == avatars[0] else 2)
			a.global_position = prop_pos.origin
			a.update_motion(0.016, Vector3.ZERO, a.get_meta("yaw"), 0.0, a.get_meta("flags"))
		await get_tree().process_frame
	_look(Vector3(o) + Vector3(-3.5, 3.4, 12.0), couch.global_position + Vector3(0, 0.2, 0))
	await _snap("raft")
	for a in avatars: a.queue_free()
	avatars.clear()

## 7. The plank bridge burns.
func _bridge() -> void:
	_dusk(true)
	var o := Vector3i(90, G, 40)
	_box(o + Vector3i(0, 0, 0), o + Vector3i(1, 3, 3), _b("stone")); _box(o + Vector3i(10, 0, 0), o + Vector3i(11, 3, 3), _b("stone"))
	_box(o + Vector3i(2, 3, 1), o + Vector3i(9, 3, 2), _b("planks"))
	_box(o + Vector3i(1, -3, -1), o + Vector3i(10, -1, 4), 0)
	await _wait(0.5)
	sim.ignite(o + Vector3i(3, 3, 1), 0)
	sim.advance(7.0)
	await _wait(1.0)
	_look(Vector3(o) + Vector3(5.5, 4.0, 9.0), Vector3(o) + Vector3(5.5, 3.5, 1.5), 66.0)
	await _snap("bridge_burning")
	sim.advance(40.0)
	await _wait(1.0)
	sim.fire.extinguish_all()
	_dusk(false)

## 18. A glass floor over a pit, one pane shot out.
func _glass() -> void:
	var o := Vector3i(40, G, 70)
	_box(o, o + Vector3i(6, 4, 6), _b("stone"))
	_box(o + Vector3i(1, 0, 1), o + Vector3i(5, 4, 5), 0)
	_box(o + Vector3i(1, 4, 1), o + Vector3i(5, 4, 5), _b("glass"))
	await _wait(0.6)
	var cell := o + Vector3i(3, 4, 3)
	v.set_block(cell, 0)
	sim.hit_block(o + Vector3i(2, 4, 3), 25.0, 0, "shot")
	await _wait(0.5)
	_prop("kitchen_crate", Vector3(o) + Vector3(3.5, 1.2, 3.5), false)
	await _wait(0.6)
	_look(Vector3(o) + Vector3(-2.0, 6.5, -2.5), Vector3(o) + Vector3(3.5, 3.5, 3.5), 64.0)
	await _snap("glass_floor")

## 15. A blast beside a dune: the sand slumps into the crater.
func _dune() -> void:
	var o := Vector3i(70, G, 75)
	for layer in 5:
		var r := 4 - layer
		_box(o + Vector3i(6 - r, layer, 6 - r), o + Vector3i(6 + r, layer, 6 + r), _b("sand"))
	_prop("kitchen_crate", Vector3(o) + Vector3(-1.5, 0.3, 6.0), false)
	await _wait(1.0)
	_look(Vector3(o) + Vector3(-5.0, 4.0, 14.0), Vector3(o) + Vector3(6.0, 1.5, 6.0), 66.0)
	await _snap("dune_before")
	w.combat.explode(Vector3(o) + Vector3(2.0, 1.0, 6.0), 3.5, 60.0, 1)
	await _wait(0.25)
	await _snap("dune_blast")
	await _wait(3.0)
	await _snap("dune_after")

## 19. The ice bridge melts under a torch.
func _ice() -> void:
	var o := Vector3i(100, G, 70)
	_box(o, o + Vector3i(1, 3, 3), _b("stone")); _box(o + Vector3i(10, 0, 0), o + Vector3i(11, 3, 3), _b("stone"))
	_box(o + Vector3i(2, 3, 1), o + Vector3i(9, 3, 2), _b("ice"))
	await _wait(0.5)
	_prop("dungeon_torch_lit", Vector3(o) + Vector3(4.5, 4.45, 1.5))
	m.fire.rng.seed = 5; sim.rng.seed = 5
	_tick_matter(70)
	await _wait(2.5)
	_look(Vector3(o) + Vector3(5.5, 5.0, 8.0), Vector3(o) + Vector3(5.0, 2.8, 1.5), 62.0)
	await _snap("ice_bridge_melting")

## 14. Burgers on the burning shed floor.
func _burgers() -> void:
	var o := Vector3i(40, G, 95)
	_box(o + Vector3i(0, 0, 0), o + Vector3i(5, 0, 5), _b("planks"))
	var a := _prop("kitchen_food_ingredient_burger_uncooked", Vector3(o) + Vector3(1.5, 1.1, 1.5))
	var b := _prop("kitchen_food_ingredient_burger_uncooked", Vector3(o) + Vector3(3.5, 1.1, 3.5))
	var raw := _prop("kitchen_food_ingredient_burger_uncooked", Vector3(o) + Vector3(8.0, 0.1, 3.5))
	await _wait(0.5)
	sim.ignite(o + Vector3i(1, 0, 1), 0); sim.ignite(o + Vector3i(3, 0, 3), 0)
	sim.advance(3.0)
	_tick_matter(22)
	await _wait(0.8)
	print("[int_depth_shot] burgers: ", a.def_id, " ", b.def_id, " ", raw.def_id)
	_look(Vector3(o) + Vector3(3.0, 2.8, 7.5), Vector3(o) + Vector3(3.0, 0.5, 2.5), 62.0)
	await _snap("burgers")
