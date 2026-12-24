extends Node
## State siblings (items 203, 209, 220, 233, 281): every row of data/states.json names two existing props and applies
## through PropMatter.event; a swap keeps pid, owner, tint and a weld; use switches fixtures; breaking leaves wreckage
## that is not a new prop; delayed rows count while the condition holds and drain when it stops.
## ./gd run -- --host --map=void --port=27212 --no-ui --no-save --test=res://tests/t_states.gd
const T := preload("res://tests/b_util.gd")
var w: World
var me: PlayerInfo

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "t_states"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	me = T.player(1, Vector3(0, 0.05, 0))
	me.admin = true
	_table()
	await _every_row()
	await _identity()
	await _toggles()
	await _wreckage()
	await _delays()
	T.finish(get_tree(), "t_states")

func wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _spawn(id: String, pos := Vector3(0, 6.0, 0)) -> Prop:
	return w.props.spawn(id, Transform3D(Basis(), pos), 1, true)

func _table() -> void:
	T.ok(PropState.problems().is_empty(), "the table has no problems %s" % [PropState.problems()])
	var bad := []
	for r in PropState.rows():
		if not Registry.has_prop(r.from) or not Registry.has_prop(r.to): bad.append(r.from)
	T.ok(bad.is_empty() and PropState.rows().size() > 55, "every row names two existing definitions (%d rows)" % PropState.rows().size())
	var fx := PropState.fixture_ids()
	T.ok(fx.size() >= 20 and fx.all(func(id): return Registry.has_prop(id)), "%d fixtures, all existing" % fx.size())
	T.ok(PropState.toggles("furniture_lamp_standing") and not PropState.toggles("dungeon_torch_lit") and PropState.fixture("kitchen_stove_single").kind == "burner", "toggles and kinds")
	T.ok(PropMatter.usable("dungeon_candle") and PropMatter.usable("furniture_lamp_table") and PropMatter.usable("kitchen_wall_window_closed") and not PropMatter.usable("proto_box_a"), "usable() for the prompt")

func _every_row() -> void:
	var failed := []
	var n := 0
	for r in PropState.rows():
		var p := _spawn(r.from)
		if p == null: failed.append("spawn " + r.from); continue
		var guard := 0
		while p.def_id == r.from and guard < 80:
			w.matter.event(p, r.on, 1)
			w.matter._clock += 0.5
			guard += 1
		if p.def_id != r.to: failed.append("%s %s -> %s (got %s)" % [r.from, r.on, r.to, p.def_id])
		elif r.after == 0.0 and guard != 1: failed.append("%s took %d events for an immediate row" % [r.from, guard])
		elif r.after > 0.0 and (guard * 0.5 < r.after or guard * 0.5 > r.after + 1.5): failed.append("%s after %.0f s took %.1f s" % [r.from, r.after, guard * 0.5])
		w.props.remove(p.pid)
		n += 1
		if n % 20 == 0: await get_tree().physics_frame
	T.ok(failed.is_empty(), "every row applies through PropMatter.event, at its delay: %s" % [failed])

func _identity() -> void:
	var c := w.props.spawn("dungeon_candle", Transform3D(Basis(), Vector3(2, 0.5, -3)), 1)
	var other := w.props.spawn("proto_box_c", Transform3D(Basis(), Vector3(2.6, 0.4, -3)), 1)
	await wait(0.4)
	w.props.set_tint(c, 4)
	var cid := w.constraints.add("weld", c.pid, other.pid, {"pos": c.global_position.lerp(other.global_position, 0.5)}, 1)
	var pid := c.pid
	var count := w.props.props.size()
	var owned := w.props.count_for(1)
	T.ok(w.matter.event(c, "use", 1) and c.def_id == "dungeon_candle_lit", "use lights a candle")
	T.ok(c.pid == pid and c.owner_peer == 1 and c.tint == 4 and w.constraints.has(cid), "pid, owner, tint and the weld survive")
	T.ok(w.props.props.size() == count and w.props.count_for(1) == owned, "counts unchanged")
	T.ok(w.matter.is_lit(c), "a lit sibling is lit without a flag")
	T.ok(w.matter.event(c, "use", 1) and c.def_id == "dungeon_candle" and not w.matter.is_lit(c), "use puts it out again")
	w.matter.event(c, "use", 1)
	T.ok(w.matter.event(c, "wash", 1) and c.def_id == "dungeon_candle" and w.matter.is_wet(c), "water puts a lit candle out and wets it")
	T.ok(w.matter.event(c, "use", 1) and c.def_id == "dungeon_candle" and w.matter.is_wet(c), "a wet candle does not light on use: it fizzles")
	w.props.remove(c.pid); w.props.remove(other.pid)

func _toggles() -> void:
	var lamp := _spawn("furniture_lamp_standing")
	var seen := []
	Net.on_client(PropMatter.FLAGS, func(d: Array): seen.append(d))
	T.ok(not w.matter.is_lit(lamp), "a lamp starts off")
	T.ok(w.matter.event(lamp, "use", 1) and w.matter.is_lit(lamp) and w.matter.flags.get(lamp.pid, 0) == PropMatter.LIT, "E switches a lamp on")
	T.ok(w.matter.event(lamp, "use", 1) and not w.matter.is_lit(lamp) and not w.matter.flags.has(lamp.pid), "and off")
	T.ok(not w.matter.event(_spawn("proto_box_a", Vector3(4, 6, 4)), "use", 1), "use does nothing on a plain box")
	var stove := _spawn("kitchen_stove_single", Vector3(5, 6, 0))
	w.matter.set_lit(stove, true, 1)
	T.ok(w.matter.is_lit(stove) and PropState.fixture(stove.def_id).heat > 0.0, "a stove switches on and heats")
	var candle := _spawn("halloween_candle", Vector3(7, 6, 0))
	w.matter.event(candle, "use", 1)
	T.ok(w.matter.is_lit(candle), "a candle without a lit sibling lights by flag")
	w.matter.douse(candle)
	T.ok(not w.matter.is_lit(candle) and w.matter.is_wet(candle), "water puts the flag out")
	w.matter.event(candle, "use", 1)
	T.ok(not w.matter.is_lit(candle), "a wet candle does not light (fizzles)")
	T.ok(seen.size() >= 4, "flag changes were broadcast (%d)" % seen.size())
	# swapping away drops the flag
	w.matter.event(lamp, "use", 1)
	w.props.swap(lamp.pid, "furniture_chair_a")
	T.ok(not w.matter.flags.has(lamp.pid), "a swap to something that is not a fixture drops the lit flag")
	for p in [lamp, stove, candle]: w.props.remove(p.pid)

func _wreckage() -> void:
	var t := _spawn("dungeon_table_long", Vector3(0, 1.0, -6))
	var pid := t.pid
	var count := w.props.props.size()
	var owned := w.props.count_for(1)
	var fxs := []
	Net.on_client(PropMatter.FX, func(d: Array): fxs.append(d[0]))
	w.props.damage(t, 5000.0, 1)
	T.ok(w.props.props.has(pid) and t.def_id == "dungeon_table_long_broken", "a table breaks into the broken table (%s)" % t.def_id)
	T.ok(w.props.props.size() == count and w.props.count_for(1) == owned and t.owner_peer == 1, "wreckage keeps owner and count")
	T.ok(t.health == t.max_health and not t.broken, "hit points start full again")
	T.ok("break" in fxs, "clients are told to smash it (%s)" % [fxs])
	w.props.damage(t, 5000.0, 1)
	T.ok(not w.props.props.has(pid) and w.props.props.size() == count - 1, "the wreck breaks for good")
	# at the prop limit wreckage still happens: it does not need a free slot
	var t2 := _spawn("dungeon_table_medium", Vector3(3, 1.0, -6))
	Config.server.set_value("server", "max_props_total", w.props.props.size())
	T.ok(_spawn("proto_box_a", Vector3(8, 6, 8)) == null, "the limit is reached")
	w.props.damage(t2, 5000.0, 1)
	T.ok(t2.def_id == "dungeon_table_medium_broken", "at the prop limit a table still breaks into wreckage")
	Config.server.set_value("server", "max_props_total", 400)
	w.props.remove(t2.pid)
	# a bottle has no wreckage: it is gone, as glass with a message
	var bottle := _spawn("dungeon_bottle_a_green", Vector3(-3, 1, -6))
	fxs.clear()
	w.props.damage(bottle, 50.0, 1)
	T.ok(not w.props.props.has(bottle.pid) and "break" in fxs, "a bottle without a sibling smashes and is removed")
	# a fence post: hit rows would not apply, break does
	var wall := _spawn("dungeon_wall", Vector3(0, 8, 8))
	T.ok(w.matter.event(wall, "break", 1) and wall.def_id == "dungeon_wall_cracked" and w.matter.event(wall, "break", 1) and wall.def_id == "dungeon_wall_broken", "a wall cracks, then breaks")
	w.props.remove(wall.pid)

func _delays() -> void:
	var b := _spawn("kitchen_food_ingredient_burger_uncooked", Vector3(-6, 3, 0))
	var matter := w.matter
	for i in 10: matter.event(b, "heat", 0); matter._clock += 0.5
	T.ok(b.def_id == "kitchen_food_ingredient_burger_uncooked", "five seconds of heat is not enough")
	for i in 6: matter.event(b, "heat", 0); matter._clock += 0.5
	T.ok(b.def_id == "kitchen_food_ingredient_burger_cooked", "eight seconds cooks it")
	# the progress drains when the heat is taken away
	for i in 8: matter.event(b, "heat", 0); matter._clock += 0.5
	matter._clock += 2.0
	for i in 12: matter._decay(0.5); matter._clock += 0.5
	T.ok(matter._cond.is_empty(), "taking the burger off the heat drains the progress")
	for i in 10: matter.event(b, "heat", 0); matter._clock += 0.5
	T.ok(b.def_id == "kitchen_food_ingredient_burger_cooked", "so five more seconds do not burn it")
	for i in 40: matter.event(b, "heat", 0); matter._clock += 0.5
	T.ok(b.def_id == "kitchen_food_ingredient_burger_trash", "twenty seconds later it is trash")
	w.props.remove(b.pid)
