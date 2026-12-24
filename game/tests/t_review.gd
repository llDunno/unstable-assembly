extends Node
## Regression tests for the review of the matter layer: the fire tick stays inside its budget with a full world of
## props and lit candles; E reaches lamps, candles, stoves and windows (rights, fire rule, rate); a flame obeys the fire
## rule and the owners' rights; an instigator who left, or never existed, carries no rights; stale props are refused;
## switched-on lamps survive a save; wreckage of a burning prop burns with its own fuel; burning blocks light props for
## the instigator who lit them.
## ./gd run -- --host --map=void --port=27214 --no-ui --no-save --test=res://tests/t_review.gd
const T := preload("res://tests/b_util.gd")
const TICK_BUDGET_US := 1500
var w: World
var m: PropMatter
var other: PlayerInfo

## A simulation that keeps its burning cells like the real CellSim does (`fire.cells`: cell -> [fuel, instigator, origin]).
func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "t_review"))
	await get_tree().process_frame
	w = Game.world
	m = w.matter
	m.set_physics_process(false)
	T.add_floor(w)
	T.player(1, Vector3(0, 0.05, 0)).admin = true
	other = PlayerInfo.new(); other.id = 2; other.name = "Other"; other.ready = true; other.alive = true
	Game.players[2] = other
	_use()
	_flame_rules()
	_instigators()
	_stale()
	await _save()
	_wreck()
	_block_fire()
	_budget()
	Game.players.erase(2)
	T.finish(get_tree(), "t_review")

func step(n: int) -> void:
	for i in n:
		m._clock += PropMatter.SLOW
		m.fire.tick(PropMatter.SLOW)
		m._decay(PropMatter.SLOW)

func spawn(id: String, pos: Vector3, owner := 1) -> Prop:
	return w.props.spawn(id, Transform3D(Basis(), pos), owner, true)

func hit(p: Prop) -> Dictionary:
	return {"kind": "prop", "ref": p.pid, "pos": p.global_position, "dist": 2.0}

func gone(p: Prop) -> bool: return not is_instance_valid(p) or not w.props.props.has(p.pid)

func clear(list: Array) -> void:
	for p: Prop in list: if is_instance_valid(p) and w.props.props.has(p.pid): w.props.remove(p.pid)
	m.fire.extinguish_all()

# --- E reaches the fixtures ---------------------------------------------------------------------------------------------

func _use() -> void:
	var me: PlayerInfo = Game.players[1]
	var lamp := spawn("furniture_lamp_standing", Vector3(0, 0.3, 20))
	T.ok(not m.is_lit(lamp), "a standing lamp starts off")
	T.ok(m.on_use(me, hit(lamp)) and m.is_lit(lamp), "E switches the lamp on")
	T.ok(m.on_use(me, hit(lamp)) and not m.is_lit(lamp), "and off again")
	var candle := spawn("dungeon_candle", Vector3(2, 0.3, 20))
	T.ok(m.on_use(me, hit(candle)) and candle.def_id == "dungeon_candle_lit", "E lights a candle")
	T.ok(m.on_use(me, hit(candle)) and candle.def_id == "dungeon_candle", "and snuffs it")
	var window := spawn("kitchen_wall_window_closed", Vector3(4, 1.0, 20))
	T.ok(m.on_use(me, hit(window)) and window.def_id == "kitchen_wall_window_open", "E opens a window")
	var stove := spawn("kitchen_stove_single", Vector3(6, 0.4, 20))
	T.ok(m.on_use(me, hit(stove)) and m.is_lit(stove), "E switches a stove on")
	T.ok(not m.on_use(me, {"kind": "block", "ref": 0}) and not m.on_use(me, hit(spawn("proto_box_a", Vector3(8, 0.3, 20)))), "a block or a plain box does nothing")
	var dead := PlayerInfo.new(); dead.id = 9; dead.alive = false
	T.ok(not m.on_use(dead, hit(lamp)) and not m.is_lit(lamp), "a dead player cannot switch anything")
	m._buckets.clear()
	# rights: somebody else's lamp, in a mode without shared props
	other.admin = false
	var theirs := spawn("furniture_lamp_standing", Vector3(0, 0.3, 24), 1)
	T.ok(not m.on_use(other, hit(theirs)) and not m.is_lit(theirs), "a stranger cannot switch my lamp")
	me.admin = false
	var plain := spawn("furniture_lamp_standing", Vector3(0, 0.3, 26), 0)
	T.ok(m.on_use(me, hit(plain)) and m.is_lit(plain), "an ownerless lamp is anybody's")
	me.admin = true
	# the fire rule: flames and burners refuse, lamps and windows do not
	m.set_lit(stove, false, 1)
	m._buckets.clear()
	Config.set_rule("fire", "off")
	T.ok(not m.on_use(me, hit(stove)) and not m.is_lit(stove), "with fire off a stove stays off")
	T.ok(not m.on_use(me, hit(candle)) and candle.def_id == "dungeon_candle", "and a candle stays unlit")
	T.ok(m.on_use(me, hit(lamp)) and m.is_lit(lamp), "but a lamp still works")
	Config.reset_rule("fire")
	# rate: a player cannot flood the switch
	var flips := 0
	var was := m.is_lit(lamp)
	for i in 30:
		m.on_use(me, hit(lamp))
		if m.is_lit(lamp) != was: flips += 1; was = m.is_lit(lamp)
	T.ok(flips <= int(PropMatter.USE_RATE) + 2, "uses are rate limited (%d of 30 went through)" % flips)
	clear([lamp, candle, window, stove, theirs, plain])
	m._buckets.clear()

# --- flames obey the rule and the owners --------------------------------------------------------------------------------

func _flame_rules() -> void:
	var torch := spawn("dungeon_torch_lit", Vector3(30, 0.3, 0))
	var near := spawn("dungeon_candle", Vector3(30.35, 0.3, 0))
	Config.set_rule("fire", "off")
	step(8)
	T.ok(near.def_id == "dungeon_candle", "with fire off a lit torch does not light its neighbour")
	Config.reset_rule("fire")
	step(4)
	T.ok(near.def_id == "dungeon_candle_lit", "with fire on it does (%s)" % near.def_id)
	clear([torch, near])
	# a stranger's candle: lit by player 2's torch only when player 2 may change it
	var mine := spawn("dungeon_candle", Vector3(36.35, 0.3, 0), 1)
	var theirs := spawn("dungeon_torch_lit", Vector3(36, 0.3, 0), 2)
	theirs.last_toucher = 2
	step(8)
	T.ok(mine.def_id == "dungeon_candle", "a flame of player 2 does not light the candle of player 1 where props are not shared")
	var ownerless := spawn("dungeon_candle", Vector3(35.65, 0.3, 0), 0)
	step(4)
	T.ok(ownerless.def_id == "dungeon_candle_lit", "but it lights an ownerless one")
	clear([mine, theirs, ownerless])

# --- who started it -----------------------------------------------------------------------------------------------------

func _instigators() -> void:
	var crate := spawn("kitchen_crate", Vector3(40, 0.3, 0))
	T.ok(m.ignite(crate, 77) and m.is_burning(crate), "an instigator nobody knows is the map: it can light within the contained radius")
	m.fire.extinguish_all()
	Config.set_rule("fire", "off")
	T.ok(not m.ignite(crate, 77), "and never when the rule is off")
	Config.reset_rule("fire")
	var far := spawn("kitchen_crate", Vector3(80, 0.3, 0))
	T.ok(not m.fire.ignite(far, 77, Vector3i(0, 0, 0)), "nor beyond the contained radius")
	# a player leaves: their fire goes on as the map's, their candles stop carrying their rights
	var candle := spawn("dungeon_candle_lit", Vector3(44, 0.3, 0), 2)
	candle.last_toucher = 2
	var burner := spawn("kitchen_crate", Vector3(46, 0.3, 0), 2)
	other.admin = true
	m.ignite(burner, 2)
	T.ok(m.fire.burning[burner.pid].by == 2, "the fire remembers who lit it")
	m.player_left(2)
	T.ok(m.fire.burning[burner.pid].by == 0 and candle.last_toucher == 0, "after they leave, the fire is the map's and the candle carries no instigator")
	other.admin = false
	clear([crate, far, candle, burner])

# --- stale props --------------------------------------------------------------------------------------------------------

func _stale() -> void:
	var lamp := spawn("furniture_lamp_standing", Vector3(50, 0.3, 0))
	var crate := spawn("kitchen_crate", Vector3(52, 0.3, 0))
	var pid := lamp.pid
	w.props.remove(pid)
	w.props.remove(crate.pid)
	T.ok(not m.set_lit(lamp, true, 1) and not m.flags.has(pid), "a removed lamp cannot be switched on and leaves no flag")
	T.ok(not m.event(lamp, "use", 1) and not m.ignite(crate, 1) and not m.fire.burning.has(crate.pid), "a removed prop takes no event and no fire")
	m.douse(crate)
	T.ok(not m._wet.has(crate.pid), "and is not made wet")
	var again := spawn("kitchen_crate", Vector3(52, 0.3, 0))
	T.ok(not m.is_wet(again) and m.flags.get(again.pid, 0) == 0, "a new prop that reuses the number starts clean")
	clear([again])

# --- saving -------------------------------------------------------------------------------------------------------------

func _save() -> void:
	var lamp := spawn("furniture_lamp_standing", Vector3(56, 0.3, 0))
	var stove := spawn("kitchen_stove_single", Vector3(58, 0.3, 0))
	var off := spawn("furniture_lamp_table", Vector3(60, 0.3, 0))
	m.set_lit(lamp, true, 1); m.set_lit(stove, true, 1)
	var data: Array = w.props.save_data()
	var saved := data.filter(func(e: Dictionary) -> bool: return e.get("t", "") == "prop" and e.get("lit", false))
	T.ok(saved.size() == 2, "the save marks the two switched-on fixtures (%d)" % saved.size())
	for p in [lamp, stove, off]: w.props.remove(p.pid)
	w.props.load_data(data)
	var back := {}
	for p: Prop in w.props.props.values(): back[p.def_id] = p
	T.ok(back.has("furniture_lamp_standing") and m.is_lit(back["furniture_lamp_standing"]), "the lamp is on again after loading")
	T.ok(back.has("kitchen_stove_single") and m.is_lit(back["kitchen_stove_single"]), "and so is the stove")
	T.ok(back.has("furniture_lamp_table") and not m.is_lit(back["furniture_lamp_table"]), "a lamp that was off stays off")
	clear(back.values())
	await get_tree().process_frame

# --- wreckage -----------------------------------------------------------------------------------------------------------

func _wreck() -> void:
	var table := spawn("dungeon_table_long", Vector3(64, 0.4, 0))
	var pid := table.pid
	T.ok(m.ignite(table, 1), "a long table is lit")
	var fuel_before: float = m.fire.burning[pid].fuel
	w.props.damage(table, 9999.0, 1)
	var wreck: Prop = w.props.get_prop(pid)
	T.ok(wreck != null and wreck.def_id == "dungeon_table_long_broken" and m.is_burning(wreck), "the broken table burns on")
	var fuel: float = m.fire.burning[pid].fuel
	T.ok(fuel <= m.fire.fuel_of(wreck) + 0.001 and fuel <= fuel_before, "with the fuel its own size gives (%.1f s, was %.1f)" % [fuel, fuel_before])
	step(int(fuel / PropMatter.SLOW) + 4)
	T.ok(not m.fire.burning.has(pid), "and burns out in time")
	clear([wreck])

# --- burning blocks -----------------------------------------------------------------------------------------------------

func _block_fire() -> void:
	var sim := w.sim
	m.fire.rng.seed = 9
	other.admin = false
	var planks := Registry.block_id("planks")
	var mine := spawn("kitchen_crate", Vector3(70.5, 1.5, 70.5), 1)
	var theirs := spawn("kitchen_crate", Vector3(74.5, 1.5, 70.5), 2)
	for c: Vector3i in [Vector3i(70, 0, 70), Vector3i(74, 0, 70)]:
		w.voxels.set_block(c, planks)
		T.ok(sim.ignite(c, 2), "player 2 lights the plank at %s" % c)
	step(80)
	T.ok(sim.fire.cells.has(Vector3i(70, 0, 70)) or sim.fire.cells.has(Vector3i(74, 0, 70)), "the simulation's cell list is what the props read")
	T.ok(not w.props.props.has(theirs.pid) or m.is_burning(theirs) or theirs.health < theirs.max_health, "a block lit by player 2 lights player 2's crate")
	T.ok(w.props.props.has(mine.pid) and not m.is_burning(mine) and mine.health == mine.max_health, "but not the crate of player 1 beside it (rights travel with the fire)")
	sim.fire.extinguish_all()
	for c: Vector3i in [Vector3i(70, 0, 70), Vector3i(74, 0, 70)]: w.voxels.set_block(c, 0)
	clear([mine, theirs])

# --- the tick budget ----------------------------------------------------------------------------------------------------

func _budget() -> void:
	var list: Array[Prop] = []
	var n := 0
	var lit := 0
	for j in 19:
		for i in 20:
			if w.props.props.size() >= 395: break
			var id := "kitchen_crate"
			if n % 7 == 0: id = "dungeon_candle_lit"; lit += 1
			elif n % 5 == 0: id = "proto_barrel_c"
			var p := spawn(id, Vector3(100 + i * 1.3, 0.3, 100 + j * 1.3))
			if p != null: list.append(p)
			n += 1
	var best_begin := 1 << 30
	var worst_work := 0
	var total := 0
	for i in 6:
		m._clock += PropMatter.SLOW
		var t := Time.get_ticks_usec()
		m.fire.begin(PropMatter.SLOW)
		best_begin = mini(best_begin, Time.get_ticks_usec() - t)
		var frames := 0
		var spent := 0
		while m.fire.busy():
			t = Time.get_ticks_usec()
			m.fire.work(PropMatter.WORK_US)
			var d := Time.get_ticks_usec() - t
			spent += d; frames += 1
			if i > 0: worst_work = maxi(worst_work, d)
		total = maxi(total, frames)
	print("[t_review] %d props, %d lit candles: begin %d us, worst work step %d us, up to %d steps per round" % [w.props.props.size(), lit, best_begin, worst_work, total])
	T.ok(w.props.props.size() >= 300 and lit >= 40, "a full world: %d props, %d lit candles" % [w.props.props.size(), lit])
	T.ok(best_begin <= TICK_BUDGET_US, "gathering costs %d us (budget %d)" % [best_begin, TICK_BUDGET_US])
	T.ok(worst_work <= TICK_BUDGET_US, "no work step costs more than %d us (budget %d)" % [worst_work, TICK_BUDGET_US])
	T.ok(total <= int(PropMatter.SLOW * 60.0) - 2, "and a round fits in the half second (%d physics steps at 60 Hz)" % total)
	clear(list)
