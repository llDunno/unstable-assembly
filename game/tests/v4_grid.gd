extends Node
## Last Stand variant "Keep The Lights On" (idea 128) on the Bunker with fake players: the circuit is built from the electricity system, the
## switch starts the generator, every lamp comes on, a cut cable darkens what lies behind it, E mends it, a cable chewer cuts a cable by itself,
## the machines of a dark room refuse to work. Exit code 0 = pass.
## ./gd run -- --server --port=33693 --no-save --rule-scale=0.12 --map=bunker --mode=laststand --laststand_variant=1 --bots=2 --test=res://tests/v4_grid.gd
var mode: Node
var world: World
var el: SimElectric
var bots: ZBots
var failures := 0

func _check(ok: bool, msg: String) -> void:
	print("[v4_grid] ", "ok   " if ok else "FAIL ", msg)
	if not ok: failures += 1

func _until(cond: Callable, seconds: float) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 100))).timeout.connect(func(): _check(false, "timeout (sub %s round %s)" % [str(mode.sub), str(mode.round_no)]); _end())
	_run.call_deferred()

func _end() -> void:
	print("[v4_grid] ", "PASS" if failures == 0 else "FAIL")
	get_tree().quit(0 if failures == 0 else 1)

func _lit() -> int:
	var n := 0
	for l: Dictionary in mode.grid.lamps: if el.is_live(l.pid): n += 1
	return n

func _live_lamps_in(room: String) -> int:
	var n := 0
	for l: Dictionary in mode.grid.lamps: if l.room == room and el.is_live(l.pid): n += 1
	return n

func _settle(seconds := 1.0) -> void:
	world.sim.advance(seconds)
	await get_tree().create_timer(0.4).timeout

func _run() -> void:
	await get_tree().create_timer(0.5).timeout
	world = Game.world; mode = world.mode; el = world.sim.electric
	_check(mode.variant_on and mode.grid != null, "the variant is on and the grid exists")
	bots = ZBots.new(mode); add_child(bots)
	bots.shop = false; bots.accuracy = 0.0
	bots.add(2)
	_check(await _until(func(): return mode.phase == GameMode.Phase.PLAY and mode.sub == "intro", 25.0), "play begins with the intro")
	mode.sub_t = 9999.0   # no zombies until the circuit has been tried

	var g: V4Grid = mode.grid
	_check(g.slots.size() == 27 and g.lamps.size() == 16, "27 cables and 16 lamps (%d, %d)" % [g.slots.size(), g.lamps.size()])
	_check(g.spark_pid != 0 and world.props.get_prop(g.spark_pid) != null, "a generator prop stands in the generator room")
	for s: Dictionary in g.slots: if world.props.get_prop(s.pid) == null: _check(false, "cable %d exists" % s.idx)
	await _settle()
	_check(el.live.is_empty() and _lit() == 0, "before the switch nothing is live and no lamp burns")
	_check(g._lit.size() > 40, "the glowing blocks of the base were found (%d lamp and neon blocks)" % g._lit.size())
	await _until(func(): return g._age > 1.8, 6.0)
	await get_tree().create_timer(0.4).timeout
	var off_ok := true
	for l: Dictionary in g._lit: if world.voxels.get_block(l.c) != l.off: off_ok = false
	_check(off_ok and g.dark_blocks() == g._lit.size(), "without current every glowing block of the base is its dark twin (%d of %d)" % [g.dark_blocks(), g._lit.size()])
	# the switch
	var sw: Gadget = world.logic.gadgets[mode._switch]
	world.logic.press(sw, 0.0); world.logic.set_out(sw, "Out", 1.0)
	await _settle(2.0)
	await _until(func(): return g.generator_on() and _lit() == 16, 4.0)
	_check(mode._power_now() and g.generator_on(), "the Power switch starts the generator")
	_check(_lit() == 16, "all 16 lamps are on the circuit and live (%d)" % _lit())
	_check(el.live.is_empty(), "no block carries current: nobody is shocked by the walls (%d live cells)" % el.live.size())
	await get_tree().create_timer(0.6).timeout
	var on_ok := await _until(func(): return g.dark_blocks() == 0, 4.0)
	var on_n := 0
	for l: Dictionary in g._lit: if world.voxels.get_block(l.c) == l.on: on_n += 1
	_check(on_ok and on_n == g._lit.size(), "with current the lamp and neon blocks glow again (%d of %d)" % [on_n, g._lit.size()])
	_check(mode.power and g.room_live("hall") and g.room_live("mess") and g.room_live("barracks"), "every room has current (power %s)" % str(mode.power))
	# a cut
	var first_mess := -1
	for s: Dictionary in g.slots: if s.room == "mess" and s.up >= 0 and g.slots[s.up].room == "hall": first_mess = s.idx
	_check(first_mess >= 0, "the first cable of the mess hall is hung on the hall trunk")
	var pid: int = g.slots[first_mess].pid
	var cuts0: int = g.cuts
	world.props.damage(world.props.get_prop(pid), 9999.0, 0)
	await _settle(1.0)
	await get_tree().create_timer(0.5).timeout
	_check(g.cuts == cuts0 + 1 and not g._alive(first_mess), "a destroyed cable is a gap")
	var dark_rooms := ["mess", "dorm", "store"]
	var ok_dark := true
	for r: String in dark_rooms: if _live_lamps_in(r) > 0: ok_dark = false
	_check(ok_dark and _live_lamps_in("hall") == 4 and _live_lamps_in("barracks") == 2, "the lamps behind the cut are dark, the hall and the barracks still burn")
	await _until(func(): return g.dark_blocks() > 0, 3.0)
	var mess_off := true; var hall_on := true
	for l: Dictionary in g._lit:
		if l.room == "mess" and world.voxels.get_block(l.c) != l.off: mess_off = false
		if l.room == "hall" and world.voxels.get_block(l.c) != l.on: hall_on = false
	_check(mess_off and hall_on and g.dark_blocks() < g._lit.size(), "the glowing blocks of the cut-off rooms are dark, those of the hall still glow (%d dark)" % g.dark_blocks())
	_check(not g.room_live("mess") and not g.room_live("dorm") and g.room_live("hall"), "the mess hall, dorm and storage have no current, the hall has")
	_check(mode._powered("hall") and not mode._powered("mess"), "the machines ask the grid: the hall is powered, the mess hall is not")
	var st: Dictionary = g.state()
	_check(st.gaps.size() == 1 and st.lamps == 10 and st.cables == 26, "the summary for the clients says so (%d gap, %d lamps, %d cables)" % [st.gaps.size(), st.lamps, st.cables])
	# mending
	var p: PlayerInfo = bots.bots[0]
	await get_tree().create_timer(0.3).timeout
	p.position = (g.slots[first_mess].pos as Vector3) - Vector3(0, 2.4, 0)
	var pts0: float = mode.points.get(p.id, 0.0)
	_check(g.gap_near(p) == first_mess, "a player under the gap finds it")
	for i in 30:
		g.hold(p, 0.1)
		if g._alive(first_mess): break
	_check(g._alive(first_mess), "holding E at the gap mends the cable")
	await _settle(1.0)
	await get_tree().create_timer(0.5).timeout
	_check(_lit() == 16 and g.room_live("mess"), "all lamps burn again")
	_check(mode.points.get(p.id, 0.0) >= pts0 + V4Grid.REPAIR_POINTS - 0.1, "mending pays points")
	# a machine in a dark room refuses
	var barracks_first := -1
	for s: Dictionary in g.slots: if s.room == "barracks" and g.slots[s.up].room == "hall": barracks_first = s.idx
	world.props.damage(world.props.get_prop(g.slots[barracks_first].pid), 9999.0, 0)
	await _settle(1.0)
	await get_tree().create_timer(0.5).timeout
	mode.points[p.id] = 5000.0
	p.position = (mode.lay.machines[0].pos as Vector3)
	var err: String = mode._buy_boost(p, "tonic")
	_check(err.begins_with("No current"), "the Tonic machine in the dark barracks refuses (%s)" % err)
	g._mend(barracks_first, p)
	await _settle(1.0)
	await get_tree().create_timer(0.5).timeout
	_check(mode._buy_boost(p, "tonic") == "", "after mending the machine works")
	# the chewer
	mode.sub_t = 0.1
	_check(await _until(func(): return mode.sub == "round" and mode.round_no == 1, 20.0), "round 1 starts")
	_check(await _until(func(): return g.chewers.size() >= 1, 10.0), "round 1 has a cable chewer (%d)" % g.chewers.size())
	var before: int = g.cuts
	_check(await _until(func(): return g.cuts > before, 60.0), "the chewer bites a cable through (%d cuts)" % (g.cuts - before))
	_end()
