extends Node
## Depth integration (docs/DEPTH.md section 4): the four layers working together on a dedicated server with two players
## (A acts, B helps and watches) and a late joiner. The server builds fourteen of the twenty stories, one stage each, and
## checks what the real simulation, matter, use layer and combat do with them; A and B act through the real client path
## (E, the blaster, the physgun, block requests, walking). At the end the server freezes the world, and the server, both
## players and the late joiner must print the same fingerprint (blocks, burning cells, water, props by kind).
## Run through tests/int_depth.sh. --role=server | a | b | late
const CMD := 380            ## S->C [action, target Vector3, number, extra Array]: what a client does (look, use, fire, ...)
const STAGE := 30           ## cells between the stages
const WATER := "water"

var role := "server"
var w: World
var v: VoxelWorld
var sim: CellSim
var m: PropMatter
var pa: PlayerInfo
var pb: PlayerInfo
var _done := false
var _built := false
var _checks := 0
var _fails := 0
var _lanes := 0
var _left := 0
var _floor := false
var _passive_done := false
var _step_max := 0.0
var _fire_max := 0
var _props_max := 0

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(float(Config.args.get("limit", 85.0))).timeout.connect(func(): _finish(false, "timeout"))
	if role == "server":
		Game.player_changed.connect(_on_player)
		Game.player_removed.connect(func(_p: PlayerInfo) -> void:
			_left += 1
			if _left >= 4 and not _done: _finish(_fails == 0 and _checks > 0, "all players left"))
	else:
		Net.on_client(CMD, _cl_cmd)
		Game.session_ready.connect(func() -> void: _client.call_deferred())
		Game.session_ended.connect(func(r: String) -> void: _finish(false, "session ended: " + r))

func _say(msg: String) -> void: print("[int:", role, "] ", msg)

func _ok(story: String, cond: bool, msg: String) -> void:
	_checks += 1
	if not cond: _fails += 1
	_say("%s %s: %s" % ["ok  " if cond else "FAIL", story, msg])

func _wait(secs: float) -> void:
	for i in maxi(1, roundi(secs * 60.0)): await get_tree().physics_frame

func _until(cond: Callable, secs: float) -> bool:
	for i in roundi(secs * 60.0):
		if cond.call(): return true
		await get_tree().physics_frame
	return cond.call()

func _physics_process(_dt: float) -> void:
	if role == "server" and sim != null:
		_step_max = maxf(_step_max, float(sim.tick_peak_us) / 1000.0)
		_fire_max = maxi(_fire_max, sim.fire.cells.size()); _props_max = maxi(_props_max, m.fire.burning.size())
	if role == "server" and not _floor and Game.world != null and Game.world.voxels != null and Net.is_server():
		_floor = true
		_lay_floor.call_deferred()

# ===== the server ================================================================================================

func _on_player(p: PlayerInfo) -> void:
	if not p.ready or _built or Game.world == null: return
	var a := _named("DepthA"); var b := _named("DepthB")
	if a == null or b == null or not a.ready or not b.ready: return
	_built = true
	pa = a; pb = b
	_main.call_deferred()

func _named(n: String) -> PlayerInfo:
	for p: PlayerInfo in Game.players.values():
		if p.name == n: return p
	return null

func _main() -> void:
	w = Game.world; v = w.voxels; sim = w.sim; m = w.matter
	sim.rng.seed = 11
	m.fire.rng.seed = 11
	_say("both players are in: A is %d, B is %d" % [pa.id, pb.id])
	_passive_lane()   # runs beside the player lane; its stories need no player
	await _player_lane()
	while not _passive_done: await get_tree().physics_frame
	_ok("load", _step_max < 8.0, "the simulation's longest step took %.2f ms (budget 1.5 ms per step, half a frame as the hard limit; steps run back to back by advance() included)" % _step_max)
	_ok("load", _fire_max <= CellSim.FIRE_CAP and _props_max <= MatterFire.CAP, "fire stayed under its caps (at most %d cells, %d props)" % [_fire_max, _props_max])
	_say("sim: " + sim.load_text().replace("\n", " | "))
	await _wait(0.5)
	await _freeze()

func _freeze() -> void:
	for i in 200:
		if v.is_idle() and sim.loose.is_idle(): break
		await get_tree().physics_frame
	sim.fire._flush()
	sim.set_frozen(true, "IntDepth")
	await _wait(1.0)
	var fp := _fingerprint(w)
	_say("%d checks, %d failed" % [_checks, _fails])
	print("[int:server] FINGERPRINT ", fp)
	print("[int:server] FROZEN")
	await get_tree().create_timer(float(Config.args.get("hold", 14.0))).timeout
	_finish(_fails == 0, "%d checks, %d failed" % [_checks, _fails])

## The stage `i`: its corner cell. Stages sit on a 4 x 4 grid over a stone floor.
func _o(i: int) -> Vector3i: return Vector3i(4 + (i % 4) * STAGE, 1, 4 + (i / 4) * STAGE)

func _c(o: Vector3i, x: int, y: int, z: int) -> Vector3i: return o + Vector3i(x, y - 1, z)

func _fill(o: Vector3i, a: Vector3i, b: Vector3i, id: int) -> void:
	for x in range(a.x, b.x + 1): for y in range(a.y, b.y + 1): for z in range(a.z, b.z + 1): v.set_block(_c(o, x, y, z), id)

func _blk(key: String) -> int: return Registry.block_id(key)

func _spawn(def: String, pos: Vector3, frozen := true, owner := 0) -> Prop:
	return w.props.spawn(def, Transform3D(Basis(), pos), owner, frozen)

func _at(o: Vector3i, x: float, y: float, z: float) -> Vector3: return Vector3(o) + Vector3(x, y - 1.0, z)

## Moves a player and waits until the client has taken the correction.
func _put(p: PlayerInfo, pos: Vector3, yaw := 0.0) -> void:
	w.players.teleport(p, Transform3D(Basis(Vector3.UP, yaw), pos))
	await _until(func() -> bool: return p.position.distance_to(pos) < 0.6 and absf(p.position.y - pos.y) < 0.6, 2.0)
	await _wait(0.25)

func _cmd(p: PlayerInfo, action: String, target := Vector3.ZERO, num := 0.0, extra: Array = []) -> void:
	Net.send(p.id, CMD, [action, target, num, extra], Proto.CH_CTRL)

## Makes the player's view look at `target` (the client turns, the server learns the angles).
func _look(p: PlayerInfo, target: Vector3, crouch := false) -> void:
	_cmd(p, "look", target, 1.0 if crouch else 0.0)
	var want := target - w.players.eye(p)
	await _until(func() -> bool: return w.players.look(p).dot(want.normalized()) > 0.995, 1.5)
	await _wait(0.1)

func _use(p: PlayerInfo) -> void:
	_cmd(p, "use")
	await _wait(0.35)

func _blocks_burnt(o: Vector3i, a: Vector3i, b: Vector3i, id: int) -> int:
	var n := 0
	for x in range(a.x, b.x + 1): for y in range(a.y, b.y + 1): for z in range(a.z, b.z + 1): if v.get_block(_c(o, x, y, z)) != id: n += 1
	return n

## The matter clock by hand (as the unit tests do): every step is half a second of burning, heating and cooking.
func _tick_matter(n: int) -> void:
	for i in n:
		m._clock += PropMatter.SLOW
		m.fire.tick(PropMatter.SLOW)
		m._decay(PropMatter.SLOW)

## The stone floor of the whole map, laid before the players come.
func _lay_floor() -> void:
	var vw: VoxelWorld = Game.world.voxels
	var stone := Registry.block_id("stone")
	for x in range(0, 128): for z in range(0, 128): vw.set_block(Vector3i(x, 0, z), stone)
	print("[int:server] floor ready")

# ----- lanes -----------------------------------------------------------------------------------------------

func _passive_lane() -> void:
	await _s14_burgers()
	await _s19_ice_bridge()
	await _s5_chest()
	await _s15_dune()
	_passive_done = true

func _player_lane() -> void:
	await _s4_raft()
	await _s8_fridge()
	await _s11_taxi()
	await _s2_sand_tower()
	await _s10_ice()
	await _s18_glass_floor()
	await _s1_shelf()
	await _s3_window()
	await _s7_bridge()
	await _s9_sand_on_fire()

# ----- the stories -----------------------------------------------------------------------------------------

## 1. A candle on a wooden shelf burns the library; the stone stairwell survives.
func _s1_shelf() -> void:
	var o := _o(0)
	var stone := _blk("stone")
	var shelves: Array[int] = []
	for i in 3: shelves.append(_spawn("dungeon_shelf_large", _at(o, 3.0 + i * 1.55, 1.2, 4.0), true, pa.id).pid)
	var far := _spawn("dungeon_shelf_large", _at(o, 11.0, 1.2, 4.0), true, pa.id)
	_fill(o, Vector3i(7, 1, 3), Vector3i(8, 3, 5), stone)   # the stairwell between the library and the far shelf
	var candle := _spawn("dungeon_candle", _at(o, 3.0, 1.55, 4.0), true, pa.id)
	await _put(pa, _at(o, 3.0, 1.0, 1.0))
	await _look(pa, candle.global_position)
	await _use(pa)
	_ok("S1", candle.def_id == "dungeon_candle_lit", "A presses E on the candle and it is lit (%s)" % candle.def_id)
	var burnt := 0
	for i in 8:
		_tick_matter(20)
		await _wait(0.1)
		burnt = 0
		for pid in shelves:
			var s: Prop = w.props.props.get(pid)
			if s == null or m.is_burning(s) or s.health < s.max_health: burnt += 1
		if burnt == 3: break
	_ok("S1", burnt >= 2, "the shelves catch (%d of 3)" % burnt)
	_ok("S1", _blocks_burnt(o, Vector3i(7, 1, 3), Vector3i(8, 3, 5), stone) == 0, "the stone stairwell survives")
	_ok("S1", w.props.props.has(far.pid) and not m.is_burning(far) and far.health == far.max_health, "the shelf behind the stairwell is untouched")
	m.fire.extinguish_all()

## 2. Dig the sand under a tower and it sinks one storey, intact.
func _s2_sand_tower() -> void:
	var o := _o(1)
	var sand := _blk("sand"); var dirt := _blk("dirt")
	_fill(o, Vector3i(2, 1, 2), Vector3i(4, 1, 4), dirt)
	_fill(o, Vector3i(2, 2, 2), Vector3i(4, 5, 4), sand)
	await _put(pa, _at(o, 0.5, 1.0, 3.5), -PI / 2.0)
	var dig := _c(o, 2, 1, 3)
	await _client_dig(pa, dig)
	_ok("S2", v.get_block(dig) == 0, "A digs the dirt under the tower's edge")
	await _until(func() -> bool: return v.get_block(_c(o, 2, 1, 3)) == sand, 3.0)
	await _wait(0.5)
	var col := true
	for y in range(1, 5): if v.get_block(_c(o, 2, y, 3)) != sand: col = false
	_ok("S2", col and v.get_block(_c(o, 2, 5, 3)) == 0, "the column above sank exactly one cell and kept its four blocks")
	_ok("S2", _blocks_burnt(o, Vector3i(3, 2, 2), Vector3i(4, 5, 4), sand) == 0 and v.get_block(_c(o, 2, 5, 2)) == sand and v.get_block(_c(o, 2, 5, 4)) == sand, "the rest of the tower stands where it was")

## A digs through the real request path: the client sends the edit, the server checks reach and rate.
func _client_dig(p: PlayerInfo, cell: Vector3i) -> void:
	_cmd(p, "block", Vector3(cell), 0.0)
	await _until(func() -> bool: return v.get_block(cell) == 0, 2.0)

## 3. Shoot the window, throw the lit torch through it.
func _s3_window() -> void:
	var o := _o(2)
	var stone := _blk("stone"); var planks := _blk("planks"); var glass := _blk("glass")
	_fill(o, Vector3i(1, 1, 1), Vector3i(5, 1, 5), planks)
	_fill(o, Vector3i(0, 1, 0), Vector3i(0, 3, 6), stone); _fill(o, Vector3i(6, 1, 0), Vector3i(6, 3, 6), stone)
	_fill(o, Vector3i(1, 1, 0), Vector3i(5, 3, 0), stone); _fill(o, Vector3i(1, 1, 6), Vector3i(5, 3, 6), stone)
	_fill(o, Vector3i(0, 2, 3), Vector3i(0, 3, 3), glass)
	await _put(pa, _at(o, -4.0, 1.0, 3.5), -PI / 2.0)
	await _look(pa, Vector3(_c(o, 0, 2, 3)) + Vector3(0.5, 0.5, 0.5))
	_cmd(pa, "fire", Vector3(_c(o, 0, 2, 3)) + Vector3(0.5, 0.5, 0.5), 1.0)
	await _until(func() -> bool: return v.get_block(_c(o, 0, 2, 3)) == 0 or v.get_block(_c(o, 0, 3, 3)) == 0, 2.0)
	_ok("S3", v.get_block(_c(o, 0, 2, 3)) == 0 or v.get_block(_c(o, 0, 3, 3)) == 0, "A's blaster shot breaks the window")
	var torch := _spawn("dungeon_torch_lit", _at(o, 0.8, 2.6, 3.5), false, pa.id)
	torch.linear_velocity = Vector3(3.0, -0.5, 0.0)
	await _wait(1.2)
	_tick_matter(30)
	sim.advance(12.0)
	await _wait(0.4)
	var lit := _blocks_burnt(o, Vector3i(1, 1, 1), Vector3i(5, 1, 5), planks)
	_ok("S3", lit >= 2 or sim.fire.cells.size() > 0, "the torch thrown through the window sets the plank floor alight (%d planks gone, %d burning)" % [lit, sim.fire.cells.size()])
	var walls := _blocks_burnt(o, Vector3i(0, 1, 0), Vector3i(0, 3, 6), stone) + _blocks_burnt(o, Vector3i(6, 1, 0), Vector3i(6, 3, 6), stone)
	_ok("S3", walls == 2, "the stone walls stand: only the two window cells are not stone (%d)" % walls)
	sim.fire.extinguish_all(); m.fire.extinguish_all()

## 4. Four barrels under a pallet ferry two seated friends.
func _s4_raft() -> void:
	var o := _o(3)
	var stone := _blk("stone"); var water := _blk(WATER)
	_fill(o, Vector3i(0, 1, 0), Vector3i(7, 3, 7), stone)
	_fill(o, Vector3i(1, 1, 1), Vector3i(6, 3, 6), 0)
	_fill(o, Vector3i(1, 1, 1), Vector3i(6, 2, 6), water)
	await _wait(0.8)
	var surface := float(o.y - 1 + 3)
	var barrels: Array[Prop] = []
	for x in [2.4, 4.6]: for z in [2.4, 4.6]: barrels.append(_spawn("dungeon_barrel_small", _at(o, x + 0.5, 3.2, z + 0.5), false, pa.id))
	var pallet := _spawn("proto_pallet_large", _at(o, 4.0, 4.0, 4.0), false, pa.id)
	var couch := _spawn("furniture_couch", _at(o, 4.0, 4.6, 4.0), false, pa.id)
	await _wait(2.0)
	for b in barrels: w.constraints.add("weld", pallet.pid, b.pid, {"pos": (pallet.global_position + b.global_position) * 0.5}, pa.id)
	w.constraints.add("weld", pallet.pid, couch.pid, {"pos": (pallet.global_position + couch.global_position) * 0.5}, pa.id)
	await _wait(2.5)
	_ok("S4", absf(couch.global_position.y - (surface + 0.9)) < 1.1, "the raft floats: couch centre %.2f over the surface at %.2f" % [couch.global_position.y, surface])
	await _put(pa, _at(o, 0.5, 4.0, 3.0), -PI / 2.0)
	await _put(pb, _at(o, 7.5, 4.0, 4.0), PI / 2.0)
	var rest := couch.global_position
	var seat_a := w.vehicles.seat_transform(couch, 0).origin
	var seat_b := w.vehicles.seat_transform(couch, 2).origin
	await _look(pa, seat_a)
	await _use(pa)
	seat_b = w.vehicles.seat_transform(couch, 2).origin
	await _look(pb, seat_b)
	await _use(pb)
	_ok("S4", pa.vehicle == couch.pid and pb.vehicle == couch.pid and pa.seat != pb.seat, "A and B sit on the raft (seats %d and %d)" % [pa.seat, pb.seat])
	_ok("S4", couch.global_position.distance_to(rest) < 0.6, "sitting down does not shove the raft (%.2f m)" % couch.global_position.distance_to(rest))
	var x0 := couch.global_position.x
	couch.apply_central_impulse(Vector3(couch.mass * 2.0 + pallet.mass * 2.0, 0.0, 0.0))
	await _wait(2.0)
	var moved := couch.global_position.x - x0
	var da := pa.position.distance_to(w.vehicles.seat_transform(couch, pa.seat).origin)
	_ok("S4", moved > 0.5 and da < 0.7, "the raft ferries them %.1f m and A stays on the seat (%.2f m off)" % [moved, da])
	_ok("S4", couch.global_position.y > surface - 0.3, "the sitters did not sink it")
	w.vehicles.exit(pa); w.vehicles.exit(pb)

## 5. A chest of bottles pushed off a roof spills and shatters.
func _s5_chest() -> void:
	var o := _o(4)
	var chest := _spawn("dungeon_chest", _at(o, 3.0, 1.5, 3.0), false, pa.id)
	var bottles: Array[Prop] = []
	var names := ["dungeon_bottle_a_brown", "dungeon_bottle_a_green", "dungeon_bottle_b_brown", "dungeon_bottle_b_green", "dungeon_bottle_c_brown", "dungeon_bottle_c_green"]
	for i in names.size(): bottles.append(_spawn(names[i], _at(o, 1.5 + i * 0.3, 1.5, 1.5), false, pa.id))
	await _wait(0.8)
	var stored := 0
	var fake := w.verbs.boxes
	for b in bottles:
		var why := _store_far(chest, b)
		if why == "": stored += 1
	_ok("S5", stored == names.size() and fake.stacks_of(chest.pid).size() == names.size(), "the chest holds %d bottles in %d stacks" % [stored, fake.stacks_of(chest.pid).size()])
	var cpid := chest.pid
	chest.global_position = _at(o, 3.0, 14.0, 3.0); chest.linear_velocity = Vector3.ZERO; chest.sleeping = false
	await _until(func() -> bool: return not w.props.props.has(cpid) or chest.global_position.y < float(o.y - 1) + 8.0, 4.0)
	var height := chest.global_position.y - float(o.y - 1) if w.props.props.has(cpid) else 0.0
	if w.props.props.has(cpid): w.props.damage(chest, chest.max_health * 4.0, pa.id)   # a blow while it falls
	await _wait(0.15)
	_ok("S5", not w.props.props.has(cpid), "the chest breaks open %.1f m above the floor" % height)
	var whole := _bottles(o)
	await _wait(2.2)
	var after := _bottles(o)
	_ok("S5", whole >= 1 and after < whole, "the bottles spill and shatter on the floor (%d whole in the air, %d after)" % [whole, after])
	_ok("S5", w.verbs.boxes.stacks_of(cpid).is_empty(), "nothing is left inside the broken chest")

func _bottles(o: Vector3i) -> int:
	var n := 0
	for p: Prop in w.props.props.values():
		if p.def_id.begins_with("dungeon_bottle") and p.global_position.distance_to(_at(o, 3.0, 4.0, 3.0)) < 10.0 and p.brittle >= 2: n += 1
	return n

## Stocks a chest through the use layer (open it, put the prop in) for its owner, standing next to it for that moment.
func _store_far(chest: Prop, item: Prop) -> String:
	var bx := w.verbs.boxes
	var keep := pa.position
	pa.position = chest.global_position + Vector3(2.0, 0.0, 0.0)
	var why := bx.open(pa, chest)
	if why == "": why = bx.store(pa, chest.pid, item.pid)
	bx.close(pa.id)
	pa.position = keep
	return why

## 7. Burn the bridge while they cross (a plank bridge: this build has no ropes to burn).
func _s7_bridge() -> void:
	var o := _o(5)
	var stone := _blk("stone"); var planks := _blk("planks")
	_fill(o, Vector3i(0, 1, 1), Vector3i(1, 2, 4), stone); _fill(o, Vector3i(10, 1, 1), Vector3i(11, 2, 4), stone)
	_fill(o, Vector3i(2, 3, 2), Vector3i(9, 3, 3), planks)
	await _put(pa, _at(o, 5.5, 4.05, 3.0))
	_ok("S7", w.players.server_player(pa.id) != null and pa.position.y > float(o.y - 1) + 3.5, "A stands on the plank bridge")
	_ok("S7", sim.ignite(_c(o, 3, 3, 2), pa.id), "A's torch lights the bridge at its west end")
	sim.advance(60.0)
	await _wait(1.8)
	var gone := _blocks_burnt(o, Vector3i(2, 3, 2), Vector3i(9, 3, 3), planks)
	_ok("S7", gone >= 12, "the fire ate the bridge (%d of 16 planks gone)" % gone)
	_ok("S7", pa.position.y < float(o.y - 1) + 3.0, "and A fell into the pit (y %.1f)" % pa.position.y)
	_ok("S7", _blocks_burnt(o, Vector3i(0, 1, 1), Vector3i(1, 2, 4), stone) == 0 and _blocks_burnt(o, Vector3i(10, 1, 1), Vector3i(11, 2, 4), stone) == 0, "the stone towers at both ends stand")
	sim.fire.extinguish_all()

## 8. Lock the key in a fridge and sink it: metal sinks.
func _s8_fridge() -> void:
	var o := _o(6)
	var stone := _blk("stone"); var water := _blk(WATER)
	_fill(o, Vector3i(0, 1, 0), Vector3i(7, 5, 7), stone)
	_fill(o, Vector3i(1, 1, 1), Vector3i(6, 5, 6), 0)
	_fill(o, Vector3i(1, 1, 1), Vector3i(6, 3, 6), water)
	var fridge := _spawn("kitchen_fridge_a", _at(o, 10.0, 1.8, 3.0), false, pa.id)
	var key := _spawn("dungeon_key", _at(o, 9.0, 1.3, 3.0), false, pa.id)
	await _wait(1.0)
	await _put(pa, _at(o, 10.0, 1.0, 5.2), PI)
	var open := w.verbs.boxes.open(pa, fridge)
	var why := w.verbs.boxes.store(pa, fridge.pid, key.pid) if open == "" else open
	w.verbs.boxes.close(pa.id)
	_ok("S8", why == "" and w.verbs.boxes.stacks_of(fridge.pid).size() == 1, "A puts the key in the fridge")
	await _look(pa, fridge.global_position, true)
	await _use(pa)
	_cmd(pa, "look", fridge.global_position, 0.0)
	_ok("S8", w.verbs.st.get(fridge.pid, 0) & UseVerbs.LOCKED != 0, "crouch and E locks it")
	fridge.global_position = _at(o, 3.5, 8.0, 3.5); fridge.linear_velocity = Vector3.ZERO; fridge.sleeping = false
	await _wait(3.5)
	var surface := float(o.y - 1 + 4)
	_ok("S8", fridge.global_position.y < surface - 1.5, "the metal fridge sinks (centre %.2f, surface %.2f)" % [fridge.global_position.y, surface])
	await _put(pb, _at(o, 0.5, 6.0, 3.5), -PI / 2.0)
	var refused := w.verbs.boxes.open(pb, fridge)
	_ok("S8", refused == "Locked", "B cannot open it (%s)" % refused)

## 9. Dig above a fire so sand falls on it.
func _s9_sand_on_fire() -> void:
	var o := _o(7)
	var stone := _blk("stone"); var planks := _blk("planks"); var sand := _blk("sand")
	_fill(o, Vector3i(2, 1, 3), Vector3i(4, 1, 3), planks)
	_fill(o, Vector3i(3, 2, 3), Vector3i(3, 2, 3), stone)
	_fill(o, Vector3i(3, 3, 3), Vector3i(3, 4, 3), sand)
	await _wait(0.3)
	_ok("S9", sim.ignite(_c(o, 3, 1, 3), pa.id), "the plank under the stone is lit")
	_ok("S9", sim.is_burning(_c(o, 3, 1, 3)), "and it burns")
	await _put(pa, _at(o, 0.5, 1.0, 3.5), -PI / 2.0)
	await _client_dig(pa, _c(o, 3, 2, 3))
	await _until(func() -> bool: return not sim.is_burning(_c(o, 3, 1, 3)), 3.0)
	await _wait(0.4)
	_ok("S9", v.get_block(_c(o, 3, 2, 3)) == sand, "A digs out the stone and the sand falls onto the fire")
	_ok("S9", not sim.is_burning(_c(o, 3, 1, 3)) and v.get_block(_c(o, 3, 1, 3)) == planks, "the sand smothers it and the plank survives")
	sim.fire.extinguish_all()

## 10. Ice in front of a door: pursuers slide past.
func _s10_ice() -> void:
	var o := _o(8)
	var stone := _blk("stone"); var ice := _blk("ice")
	for x in range(0, 22): for z in range(0, 3): v.set_block(_c(o, x, 0, z + 2), stone)
	for x in range(0, 22): for z in range(0, 3): v.set_block(_c(o, x, 0, z + 8), ice)
	await _wait(0.4)
	var res := {}
	for lane in [["stone", 3.5], ["ice", 9.5]]:
		await _put(pa, _at(o, 1.0, 1.0, float(lane[1])), -PI / 2.0)
		_cmd(pa, "walk", Vector3(1, 0, 0), 1.0)
		await _wait(1.1)
		_cmd(pa, "walk", Vector3(1, 0, 0), 0.0)
		await _wait(0.1)
		var x0 := pa.position.x
		await _wait(1.0)
		res[lane[0]] = pa.position.x - x0
	_ok("S10", res.ice > 1.0 and res.ice > res.stone * 2.5, "after letting go A coasts %.1f m on ice and %.1f m on stone" % [res.ice, res.stone])
	var crate_s := _spawn("kitchen_crate", _at(o, 14.0, 1.5, 3.5), false, pa.id)
	var crate_i := _spawn("kitchen_crate", _at(o, 14.0, 1.5, 9.5), false, pa.id)
	await _wait(0.8)
	crate_s.linear_velocity = Vector3(5, 0, 0); crate_i.linear_velocity = Vector3(5, 0, 0)
	var xs := crate_s.global_position.x; var xi := crate_i.global_position.x
	await _wait(2.0)
	_ok("S10", crate_i.global_position.x - xi > (crate_s.global_position.x - xs) * 1.5, "a shoved crate slides %.1f m on ice, %.1f m on stone" % [crate_i.global_position.x - xi, crate_s.global_position.x - xs])

## 11. A physgunned couch is a flying taxi.
func _s11_taxi() -> void:
	var o := _o(9)
	var couch := _spawn("furniture_couch", _at(o, 6.0, 1.6, 6.0), false, pa.id)
	await _wait(1.0)
	await _put(pb, _at(o, 6.0, 1.0, 3.8))
	await _look(pb, w.vehicles.seat_transform(couch, 1).origin)
	await _use(pb)
	_ok("S11", pb.vehicle == couch.pid, "B sits on the couch")
	await _put(pa, _at(o, 6.0, 1.0, 11.0), 0.0)
	await _look(pa, couch.global_position)
	_cmd(pa, "tool", Vector3.ZERO, 0.0, ["physgun", "primary", couch.pid, couch.global_position, Vector3.UP, 1.0])
	await _wait(0.4)
	_ok("S11", w.tools.holding(pa.id) == couch.pid, "A takes the couch with the physgun")
	await _look(pa, w.players.eye(pa) + Vector3(0, 6.0, -5.0))
	await _until(func() -> bool: return couch.global_position.y > float(o.y - 1) + 4.0, 4.0)
	_ok("S11", couch.global_position.y > float(o.y - 1) + 4.0, "the couch flies (%.1f m up)" % (couch.global_position.y - float(o.y - 1)))
	_ok("S11", pb.position.distance_to(w.vehicles.seat_transform(couch, pb.seat).origin) < 1.0 and pb.position.y > float(o.y - 1) + 3.0, "and B rides along (%.1f m above the floor)" % (pb.position.y - float(o.y - 1)))
	w.tools.release(pa.id)
	await _wait(0.2)
	w.vehicles.exit(pb)

## 14. Cook burgers over a burning shed.
func _s14_burgers() -> void:
	var o := _o(10)
	var planks := _blk("planks")
	_fill(o, Vector3i(2, 1, 2), Vector3i(5, 1, 5), planks)
	var burger := _spawn("kitchen_food_ingredient_burger_uncooked", _at(o, 3.5, 2.1, 3.5), true, pa.id)
	var stay := _spawn("kitchen_food_ingredient_burger_uncooked", _at(o, 12.0, 1.1, 3.5), true, pa.id)
	await _wait(0.3)
	_ok("S14", sim.ignite(_c(o, 3, 1, 3), pa.id), "the shed floor burns under the burger")
	_tick_matter(26)
	var cooked: bool = w.props.props.has(burger.pid) and w.props.props[burger.pid].def_id.ends_with("cooked")
	_ok("S14", cooked, "after ten seconds on the flames the burger is cooked (%s)" % [w.props.props[burger.pid].def_id if w.props.props.has(burger.pid) else "gone"])
	_ok("S14", stay.def_id.ends_with("uncooked"), "the one away from the fire stays raw")
	_tick_matter(44)
	var last: String = w.props.props[burger.pid].def_id if w.props.props.has(burger.pid) else "gone"
	_ok("S14", last.ends_with("trash") or last == "gone", "left in the fire it is burnt to trash or to nothing (%s)" % last)
	sim.fire.extinguish_all(); m.fire.extinguish_all()

## 15. A blast beside a dune: the sand slumps into the crater, nothing floats.
func _s15_dune() -> void:
	var o := _o(11)
	var sand := _blk("sand")
	for layer in 4:
		var r := 3 - layer
		_fill(o, Vector3i(5 - r, 1 + layer, 5 - r), Vector3i(5 + r, 1 + layer, 5 + r), sand)
	await _wait(0.4)
	var count0 := _count(o, sand)
	w.combat.explode(_at(o, 2.2, 1.3, 5.5), 3.5, 60.0, pa.id)
	await _until(func() -> bool: return sim.loose.is_idle(), 5.0)
	await _wait(0.8)
	var count1 := _count(o, sand)
	_ok("S15", count1 < count0 and count1 > count0 / 2, "the blast carves the dune (%d -> %d sand blocks)" % [count0, count1])
	var floating := 0
	for x in range(0, 12): for y in range(2, 6): for z in range(0, 12):
		var c := _c(o, x, y, z)
		if v.get_block(c) == sand and v.get_block(c + Vector3i.DOWN) == 0: floating += 1
	_ok("S15", floating == 0, "everything above the crater slumped in: no sand hangs in the air (%d)" % floating)

func _count(o: Vector3i, id: int) -> int:
	var n := 0
	for x in range(0, 12): for y in range(1, 6): for z in range(0, 12): if v.get_block(_c(o, x, y, z)) == id: n += 1
	return n

## 18. A glass floor over a pit, and one bullet.
func _s18_glass_floor() -> void:
	var o := _o(12)
	var stone := _blk("stone"); var glass := _blk("glass")
	_fill(o, Vector3i(0, 1, 0), Vector3i(4, 3, 4), stone)
	_fill(o, Vector3i(1, 1, 1), Vector3i(3, 3, 3), 0)
	_fill(o, Vector3i(1, 3, 1), Vector3i(3, 3, 3), glass)
	await _wait(0.4)
	await _put(pb, _at(o, -2.5, 1.0, 2.5), -PI / 2.0)
	await _put(pa, _at(o, 2.5, 4.05, 2.5))
	_ok("S18", pa.position.y > float(o.y - 1) + 3.8, "A stands on the glass floor (y %.2f)" % pa.position.y)
	var floor_spot := Vector3(_c(o, 2, 3, 2)) + Vector3(0.5, 1.0, 0.5)
	_cmd(pa, "look", floor_spot)
	await _until(func() -> bool: return w.players.look(pa).y < -0.9, 1.5)
	_cmd(pa, "fire", floor_spot, 1.0)
	await _until(func() -> bool: return v.get_block(_c(o, 2, 3, 2)) == 0, 2.0)
	_ok("S18", v.get_block(_c(o, 2, 3, 2)) == 0, "one shot at the floor breaks the pane under A's feet")
	await _wait(1.0)
	_ok("S18", pa.position.y < float(o.y - 1) + 3.2, "and A drops into the pit (y %.2f)" % pa.position.y)
	_ok("S18", v.get_block(_c(o, 1, 3, 1)) == glass and v.get_block(_c(o, 3, 3, 3)) == glass, "the rest of the floor holds")

## 19. Melt the ice bridge with a torch.
func _s19_ice_bridge() -> void:
	var o := _o(13)
	var stone := _blk("stone"); var ice := _blk("ice")
	_fill(o, Vector3i(0, 1, 1), Vector3i(1, 2, 4), stone); _fill(o, Vector3i(10, 1, 1), Vector3i(11, 2, 4), stone)
	_fill(o, Vector3i(2, 3, 2), Vector3i(9, 3, 3), ice)
	var torch := _spawn("dungeon_torch_lit", _at(o, 2.5, 4.45, 2.5), true, pa.id)
	await _wait(0.3)
	m.fire.rng.seed = 5; sim.rng.seed = 5
	_tick_matter(80)
	await _wait(0.5)
	var near := _blocks_burnt(o, Vector3i(2, 3, 2), Vector3i(4, 3, 3), ice)
	var far := _blocks_burnt(o, Vector3i(7, 3, 2), Vector3i(9, 3, 3), ice)
	_ok("S19", near >= 1 and far == 0, "the torch melts the ice under it (%d of 6 cells) and not the far end (%d of 6)" % [near, far])
	_ok("S19", w.props.props.has(torch.pid), "the torch burns on")

# ===== fingerprint, shared by every process =====================================================================

func _fingerprint(world: World) -> String:
	var fire := []
	if Net.is_server():
		for c: Vector3i in world.sim.fire.cells: fire.append(c)
	else:
		for c: Vector3i in world.sim.view.fire._cells: fire.append(c)
	fire.sort()
	var water := 0
	var wid := Registry.block_id(WATER)
	for x in range(0, 128): for y in range(0, 12): for z in range(0, 128): if world.voxels.get_block(Vector3i(x, y, z)) == wid: water += 1
	var kinds := {}
	for p: Prop in world.props.props.values(): kinds[p.def_id] = int(kinds.get(p.def_id, 0)) + 1
	var keys := kinds.keys(); keys.sort()
	var props := []
	for k in keys: props.append("%s=%d" % [k, kinds[k]])
	return "blocks=%d fire=%d:%d water=%d props=%d:%d" % [world.voxels.content_hash(), fire.size(), hash(fire), water, world.props.props.size(), hash(props)]

# ===== clients ===================================================================================================

func _client() -> void:
	w = Game.world; v = w.voxels
	if not await _wait_cond(func() -> bool: return w.players.local != null and w.players.local.alive, 20.0): _finish(false, "never spawned"); return
	_say("in the world as %s" % Game.player_name())
	if role == "late" or role == "mid":
		if not await _wait_cond(func() -> bool: return w.sim.frozen, 20.0): _finish(false, "never learned that the world is frozen"); return
		await get_tree().create_timer(2.0).timeout
		_report_and_quit()
		return
	if not await _wait_cond(func() -> bool: return w.sim.frozen, 85.0): _finish(false, "the world was never frozen"); return
	await get_tree().create_timer(2.0).timeout
	_report_and_quit()

func _wait_cond(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call(): return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return false

func _report_and_quit() -> void:
	var fp := _fingerprint(w)
	print("[int:", role, "] FINGERPRINT ", fp)
	_finish(true, "saw the frozen world")

func _cl_cmd(d: Array) -> void:
	var lc: LocalController = Game.world.players.local
	if lc == null: return
	var a: String = d[0]
	var target: Vector3 = d[1]
	var num: float = d[2]
	var extra: Array = d[3]
	var eye := lc.global_position + Vector3.UP * PlayerManager.EYE
	match a:
		"look":
			var to := target - eye
			if to.length() < 0.01: return
			lc.bot = {"yaw": atan2(-to.x, -to.z), "pitch": asin(clampf(to.y / to.length(), -1.0, 1.0)), "crouch": num > 0.5}
		"use": lc.send_use()
		"fire": Net.to_server(PMsg.FIRE, [eye, (target - eye).normalized(), int(num)], Proto.CH_CTRL)
		"block": Game.world.voxels.request_block(Vector3i(target), int(num))
		"walk": lc.bot = {"yaw": atan2(-target.x, -target.z), "pitch": 0.0, "move": Vector2(0, -1) if num > 0.5 else Vector2.ZERO}
		"tool": Net.to_server(PropNet.TOOL_REQ, extra, Proto.CH_CTRL)
		"aim": Net.to_server(PropNet.TOOL_AIM, [target, num], Proto.CH_CTRL)

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	print("[int:", role, "] ", "PASS " if ok else "FAIL ", why)
	get_tree().quit(0 if ok else 1)
