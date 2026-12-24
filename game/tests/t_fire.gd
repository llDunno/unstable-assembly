extends Node
## Fire, heat and cooking on props (items 220, 221, 223): wood burns, spreads next door, burns out; stone and metal do
## not; wet props never catch; contained fire stops 32 cells from where it started; at most 24 props burn; a lit candle
## sets cloth alight and lights its neighbour; a lit stove cooks food on it; explosives fuse and blast; burning blocks
## (the real CellSim) light props and burning props light blocks. The matter clock is stepped by hand.
## ./gd run -- --host --map=void --port=27213 --no-ui --no-save --test=res://tests/t_fire.gd
const T := preload("res://tests/b_util.gd")
var w: World
var m: PropMatter

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "t_fire"))
	await get_tree().process_frame
	w = Game.world
	m = w.matter
	m.set_physics_process(false)
	T.add_floor(w)
	T.player(1, Vector3(0, 0.05, 40)).admin = true
	await _rules()
	await _spread()
	await _caps()
	await _heat()
	await _explosive()
	await _water()
	await _blocks()
	T.finish(get_tree(), "t_fire")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func step(n: int) -> void:
	for i in n:
		m._clock += PropMatter.SLOW
		m.fire.tick(PropMatter.SLOW)
		m._decay(PropMatter.SLOW)

func crate(pos: Vector3, id := "kitchen_crate") -> Prop:
	return w.props.spawn(id, Transform3D(Basis(), pos), 1, true)

func burning_count() -> int: return m.fire.burning.size()

func _rules() -> void:
	var a := crate(Vector3(0, 0.3, 0))
	var metal := crate(Vector3(3, 0.3, 0), "kitchen_fridge_a")
	var stone := crate(Vector3(6, 0.3, 0), "kitchen_plate")
	T.ok(not m.ignite(metal, 1) and not m.ignite(stone, 1), "metal and stone do not burn")
	m.douse(a)
	T.ok(not m.ignite(a, 1) and not m.is_burning(a), "a wet crate does not catch")
	m._wet.clear()
	Config.set_rule("fire", "off")
	T.ok(not m.ignite(a, 1), "with the fire rule off nothing ignites")
	Config.set_rule("fire", "contained")
	T.ok(m.ignite(a, 1) and m.is_burning(a) and m.flags.get(a.pid, 0) == PropMatter.BURN, "a dry crate catches and carries the burn flag")
	T.ok(not m.ignite(a, 1), "and cannot be lit twice")
	Config.set_rule("fire", "off")
	T.ok(not m.is_burning(a) and m.fire.burning.is_empty(), "switching the rule off puts everything out")
	Config.reset_rule("fire")
	# contained: the origin of the fire limits it to 32 cells
	var far := crate(Vector3(50, 0.3, 0))
	T.ok(not m.fire.ignite(far, 1, Vector3i(0, 0, 0)), "contained fire does not cross 32 cells from where it started")
	Config.set_rule("fire", "on")
	T.ok(m.fire.ignite(far, 1, Vector3i(0, 0, 0)), "with the rule on it does")
	Config.reset_rule("fire")
	for p in [a, metal, stone, far]: w.props.remove(p.pid)

func _spread() -> void:
	m.fire.rng.seed = 5
	var row: Array[Prop] = []
	for i in 6: row.append(crate(Vector3(i * 1.4, 0.3, 10)))
	var wall := crate(Vector3(-1.4, 0.3, 10), "kitchen_plate")
	T.ok(m.ignite(row[0], 1), "first crate lit")
	var first := -1
	var peak := 0
	var gone_at := -1
	for i in 140:
		step(1)
		peak = maxi(peak, burning_count())
		if first < 0 and row[2] != null and is_instance_valid(row[2]) and m.is_burning(row[2]): first = i
		if burning_count() == 0 and row.all(func(p): return not w.props.props.has(p.pid) or not m.is_burning(p)):
			gone_at = i; break
	T.ok(first >= 0, "the fire reached the third crate (after %.1f s)" % (first * 0.5))
	var survivors := row.filter(func(p): return w.props.props.has(p.pid)).size()
	T.ok(gone_at >= 0 and burning_count() == 0, "all fires burn out (%.0f s)" % (gone_at * 0.5))
	T.ok(survivors <= 2, "most crates are gone (%d left)" % survivors)
	T.ok(w.props.props.has(wall.pid) and not m.is_burning(wall), "the stone plate beside the row is untouched")
	for p in row: if w.props.props.has(p.pid): w.props.remove(p.pid)
	w.props.remove(wall.pid)

func _caps() -> void:
	var list: Array[Prop] = []
	for i in 40: list.append(crate(Vector3((i % 8) * 0.9, 0.3, 20 + (i / 8) * 0.9), "proto_box_a"))
	var lit := 0
	for p in list: if m.ignite(p, 0): lit += 1
	T.ok(lit == MatterFire.CAP and burning_count() == MatterFire.CAP, "at most %d props burn at once (%d lit)" % [MatterFire.CAP, lit])
	var peak := 0
	for i in 60:
		step(1); peak = maxi(peak, burning_count())
	T.ok(peak <= MatterFire.CAP, "and it stays so while it spreads (peak %d)" % peak)
	for p in list: if w.props.props.has(p.pid): w.props.remove(p.pid)
	m.fire.extinguish_all()

func _heat() -> void:
	# a lit candle sets a rug alight, a lit torch lights a candle, a stove cooks a burger on it and leaves one beside it raw
	m.fire.rng.seed = 11
	var candle := crate(Vector3(30, 0.3, 0), "dungeon_candle_lit")
	var rug := crate(Vector3(30.3, 0.1, 0), "furniture_rug_oval_a")
	var rug_caught := false
	for i in 120:
		step(1)
		if m.is_burning(rug): rug_caught = true; break
	T.ok(rug_caught, "a lit candle sets the rug it stands on alight (after %.1f s)" % (m._clock))
	m.fire.extinguish_all()
	for p in [candle, rug]: if is_instance_valid(p) and w.props.props.has(p.pid): w.props.remove(p.pid)
	var torch := crate(Vector3(36, 0.3, 0), "dungeon_torch_lit")
	var unlit := crate(Vector3(36.35, 0.3, 0), "dungeon_candle")
	step(4)
	T.ok(unlit.def_id == "dungeon_candle_lit", "a lit torch lights the candle beside it after a second (%s)" % unlit.def_id)
	var far := crate(Vector3(40, 0.3, 0), "dungeon_candle")
	step(10)
	T.ok(far.def_id == "dungeon_candle", "a candle across the room stays dark")
	var stove := crate(Vector3(30, 0.36, 8), "kitchen_stove_single")
	var burger := crate(Vector3(30, 0.36 + 0.36 + 0.07, 8), "kitchen_food_ingredient_burger_uncooked")
	var beside := crate(Vector3(31.8, 0.07, 8), "kitchen_food_ingredient_burger_uncooked")
	step(30)
	T.ok(burger.def_id == "kitchen_food_ingredient_burger_uncooked" and beside.def_id == "kitchen_food_ingredient_burger_uncooked", "a cold stove cooks nothing")
	m.set_lit(stove, true, 1)
	step(15)
	T.ok(burger.def_id == "kitchen_food_ingredient_burger_uncooked", "seven seconds on the stove: still raw")
	step(3)
	T.ok(burger.def_id == "kitchen_food_ingredient_burger_cooked", "eight seconds: cooked (%s)" % burger.def_id)
	T.ok(beside.def_id == "kitchen_food_ingredient_burger_uncooked", "the one beside the stove stays raw")
	step(41)
	T.ok(burger.def_id == "kitchen_food_ingredient_burger_trash" or not w.props.props.has(burger.pid), "twenty seconds more: trash or burnt away")
	m.set_lit(stove, false, 1)
	T.ok(not w.props.props.has(burger.pid) or not m.heat_at(burger.global_position, 0.2), "heat_at agrees that the stove is off")
	m.set_lit(stove, true, 1)
	var probe := Vector3(30, 0.36 + 0.36 + 0.2, 8)
	T.ok(m.heat_at(probe, 0.2) and not m.heat_at(probe + Vector3(4, 0, 0), 0.2), "heat_at finds the lit stove and nothing else")
	for p in [torch, unlit, far, stove, burger, beside]: if is_instance_valid(p) and w.props.props.has(p.pid): w.props.remove(p.pid)
	m.fire.extinguish_all()

func _explosive() -> void:
	var barrel := crate(Vector3(0, 0.4, 30), "proto_barrel_c")
	var near := crate(Vector3(1.0, 0.3, 30), "proto_box_a")
	T.ok(m.ignite(barrel, 1), "an explosive barrel can be lit")
	var gone := false
	for i in 12:
		step(1)
		if not w.props.props.has(barrel.pid): gone = true; break
	T.ok(gone, "and goes off after its fuse")
	T.ok(not w.props.props.has(near.pid) or near.health < near.max_health, "the blast hurt the box next to it")
	m.fire.extinguish_all()
	if w.props.props.has(near.pid): w.props.remove(near.pid)

func _water() -> void:
	var id := Registry.block_id("water")
	for x in range(-3, 3): for z in range(-3, 3): w.voxels.set_block(Vector3i(60 + x, 0, 60 + z), id)
	var p := crate(Vector3(60.5, 0.5, 60.5))
	m.fire.ignite(p, 0, Vector3i(60, 0, 60))
	step(2)
	T.ok(not m.is_burning(p) and m.is_wet(p), "a burning prop in water is put out and wet")
	w.props.remove(p.pid)

func _blocks() -> void:
	var sim := w.sim
	m.fire.rng.seed = 3
	var wood := Registry.block_id("planks")
	T.ok(wood != 0 and Materials.flam[BlockTable.mat[wood]] > 0, "a flammable block id exists to test with")
	w.voxels.set_block(Vector3i(80, 0, 80), wood)
	var c := crate(Vector3(80.5, 1.3, 80.5))
	T.ok(sim.ignite(Vector3i(80, 0, 80), 0), "a plank under a crate is set alight")
	step(60)
	T.ok(m.is_burning(c) or not w.props.props.has(c.pid), "a burning block next to a crate lights it")
	sim.fire.extinguish_all()
	# a burning prop lights the flammable block touching it
	var burners: Array[Prop] = []
	for i in 4:
		w.voxels.set_block(Vector3i(90 + i * 3, 0, 90), wood)
		var bc := crate(Vector3(90.5 + i * 3, 1.3, 90.5))
		m.ignite(bc, 0)
		burners.append(bc)
	var b: Prop = burners[0]
	step(40)
	var lit := 0
	for i in 4: if sim.is_burning(Vector3i(90 + i * 3, 0, 90)): lit += 1
	T.ok(lit >= 1, "crates burning on wooden blocks light them (%d blocks)" % lit)
	sim.fire.extinguish_all()
	if w.props.props.has(c.pid): w.props.remove(c.pid)
	for p in burners: if w.props.props.has(p.pid): w.props.remove(p.pid)
	# a lit torch on ice melts it
	var ice := Registry.block_id("ice")
	for i in 3: w.voxels.set_block(Vector3i(100 + i, 0, 100), ice)
	var torch := crate(Vector3(100.5, 0.9, 100.5), "dungeon_torch_lit")
	m.fire.rng.seed = 5
	sim.rng.seed = 5
	step(80)
	T.ok(w.voxels.get_block(Vector3i(100, 0, 100)) == Registry.block_id("water"), "a lit torch melts the ice under it")
	w.props.remove(torch.pid)
	if b == null: return
