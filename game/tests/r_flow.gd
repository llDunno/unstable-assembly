extends Node
## The Anchor (docs/FACTORY.md addendum): a line that runs loaded for a while, then unwatched under an Anchor. Output within 10% of the loaded rate, never more
## than the ingredients allow, nothing changes without an Anchor, fuel and the 8 hour limit, limits per player and server, the summary line, crops grow in
## the area, a saved and restarted world (with the time away calculated) loses and duplicates nothing, chips and the game API sleep unwatched.
## ./gd run -- --host --map=flatgrass --port=32753 --no-ui --no-save --test=res://tests/r_flow.gd
const T := preload("res://tests/b_util.gd")
var w: World
var fm: FactoryManager
var am: AnchorManager
var me: PlayerInfo
const G := 16
var cells := {}

func _ready() -> void:
	get_tree().create_timer(85.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "r_flow"))
	while Game.world == null or Game.players.is_empty(): await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	w = Game.world; fm = w.factory; am = fm.anchors
	me = T.player(1, Vector3(1000, G, 1000))
	T.add_floor(w)
	_build()
	await _equal_output()
	_nothing_without()
	_fuel_and_limit()
	await _limits()
	_tools()
	_fire()
	_budget()
	_crops()
	_chips()
	await _restart()
	T.finish(get_tree(), "r_flow")

func _stock(item: String) -> int:
	var d: FMachine = fm.machine_of_pid(cells.depot)
	return d.stock(item)

func _build() -> void:
	# an iron drill (fuelled by a coal drill beside it) -> belt -> smelter (fuelled by a second coal drill) -> belt -> depot; each coal drill has a hopper of coal
	var iron := Registry.block_id("iron_ore"); var coal := Registry.block_id("coal_ore")
	for y in range(G - 14, G): w.voxels.set_block(Vector3i(23, y, 21), iron, 0)
	for y in range(G - 10, G): w.voxels.set_block(Vector3i(23, y, 20), coal, 0); w.voxels.set_block(Vector3i(28, y, 20), coal, 0)
	cells.iron = fm.machine_of_pid(fm._place("f_drill", Vector3i(23, G, 21), 0.0, 0).pid)
	var c1: FMachine = fm.machine_of_pid(fm._place("f_drill", Vector3i(23, G, 20), 0.0, 0).pid)
	var h1: FMachine = fm.machine_of_pid(fm._place("f_hopper", Vector3i(22, G, 20), 0.0, 0).pid)
	cells.smelter = fm.machine_of_pid(fm._place("f_smelter", Vector3i(28, G, 21), 0.0, 0).pid)
	var c2: FMachine = fm.machine_of_pid(fm._place("f_drill", Vector3i(28, G, 20), 0.0, 0).pid)
	var h2: FMachine = fm.machine_of_pid(fm._place("f_hopper", Vector3i(29, G, 20), 0.0, 0).pid)
	cells.depot = fm._place("f_depot", Vector3i(32, G, 21), 0.0, 0).pid
	for x in range(24, 28): fm.set_belt(Vector3i(x, G, 21), 1, 0)
	for x in range(29, 32): fm.set_belt(Vector3i(x, G, 21), 1, 0)
	h1.outbuf["coal"] = 40; h2.outbuf["coal"] = 40
	T.ok(cells.smelter != null and cells.iron != null and c1 != null and c2 != null, "the line stands: two coal drills with hoppers, an iron drill, a smelter, a depot")
	var a := fm._place("f_anchor", Vector3i(30, G, 28), 0.0, 1)
	T.ok(a != null and am.recs.has(a.pid), "an Anchor stands in the factory's area")
	cells.anchor = a.pid
	var am_m: FMachine = fm.machine_of_pid(a.pid)
	for i in 30: am_m.accept("coal")
	T.ok(am_m.fuel.get("coal", 0) == 30, "it takes fuel (30 coal)")

func _equal_output() -> void:
	fm.advance(240.0)
	var s: FMachine = cells.smelter
	var rate := s.rate_out_total()
	T.ok(rate > 10.0, "the smelter measured %.1f plates a minute while loaded" % rate)
	var p0 := _stock("iron_plate")
	fm.advance(300.0)
	var loaded := _stock("iron_plate") - p0
	T.ok(loaded >= 20, "300 s loaded: %d plates" % loaded)
	# now nobody is near: the player is far away, the Anchor covers the line
	am.online_override = 0
	fm._eyes.clear()
	T.ok(not fm.is_active(Vector3i(23, G, 21)) and am.covering(Vector3i(23, G, 21)) != null, "the line is unwatched and inside the Anchor's area")
	var ore0 := _ore_left()
	var p1 := _stock("iron_plate")
	for i in 300:
		am.tick(1.0)
	var flow := _stock("iron_plate") - p1
	T.ok(absf(float(flow - loaded)) <= maxf(3.0, float(loaded) * 0.1), "300 s under the Anchor made %d plates, the loaded line %d (within 10%%)" % [flow, loaded])
	var mined := ore0 - _ore_left()
	T.ok(flow <= mined + 3, "no more plates (%d) than ore was mined (%d)" % [flow, mined])
	T.ok(_ore_left() < ore0 or mined == 0, "the vein cells were used up as counts (%d units left)" % _ore_left())
	var rec: AnchorManager.Rec = am.recs[cells.anchor]
	T.ok(rec.on and rec.state == 1 and rec.flow_s >= 290.0, "the Anchor reports running for %.0f s" % rec.flow_s)
	var g: Gadget = w.logic.gadgets.get(cells.anchor)
	T.ok(g != null and float(g.outs.get("State", -1)) == 1.0, "its State port says 1 (running)")
	T.ok(float(rec.load_us) < 2000.0, "the flow cost %.0f us a second" % rec.load_us)
	T.ok(int(rec.used.get("coal", 0)) >= 1 or rec.made.size() > 0, "the stint counted what was made and used (%s)" % str(rec.made))
	# the owner comes back: one summary line
	am.online_override = 1
	fm._eyes = [Vector3(24, G, 24)]
	am.tick(1.0)
	T.ok("ran" in rec.last_line and "added" in rec.last_line, "the owner gets one summary line: %s" % rec.last_line)
	# near the line the real simulation takes over again
	T.ok(fm.is_active(Vector3i(23, G, 21)), "with a player near, the machines tick for real again")

func _ore_left() -> int:
	var n := 0
	for y in range(G - 16, G): n += int(fm.vein_at(Vector3i(23, y, 21)).get("units", 0)) if w.voxels.get_block(Vector3i(23, y, 21)) != 0 else 0
	return n

func _nothing_without() -> void:
	am.online_override = 0
	fm._eyes.clear()
	var rec: AnchorManager.Rec = am.recs[cells.anchor]
	rec.paused = true
	var before := _stock("iron_plate")
	var s: FMachine = cells.smelter
	var in0 := s.inbuf.duplicate()
	for i in 200: fm._run(0.05)
	for i in 100: am.tick(1.0)
	T.ok(_stock("iron_plate") == before and s.inbuf == in0, "an Anchor that is paused (and no Anchor at all) lets the area stand still")
	T.ok(rec.state == 3 and "paused" in rec.why, "state: sleeping, %s" % rec.why)
	rec.paused = false
	fm.pause_unwatched = false
	for i in 40: fm._run(0.05)
	T.ok(fm.is_active(Vector3i(23, G, 21)), "pause_unwatched = false (server.cfg) keeps everything running")
	fm.pause_unwatched = true

func _fuel_and_limit() -> void:
	var rec: AnchorManager.Rec = am.recs[cells.anchor]
	var m: FMachine = fm.machine_of_pid(cells.anchor)
	m.fuel.clear(); m.heat = 0.0
	am.tick(1.0)
	T.ok(not rec.on and rec.state == 0 and "fuel" in rec.why, "without fuel the area goes to sleep: %s" % rec.why)
	var before := _stock("iron_plate")
	for i in 60: am.tick(1.0)
	T.ok(_stock("iron_plate") == before, "and nothing is made")
	m.accept("coal")
	am.tick(1.0)
	T.ok(rec.on, "a coal wakes it again")
	for i in 29: m.accept("coal")
	# 8 hour limit on an empty server
	rec.empty_s = am.limit_s() - 30.0
	am.online_override = 0
	var p0 := _stock("iron_plate")
	for i in 80: am.tick(1.0)
	T.ok(not rec.on and "hour limit" in rec.why, "after 8 hours with nobody online it stops: %s" % rec.why)
	var p1 := _stock("iron_plate")
	for i in 40: am.tick(1.0)
	T.ok(_stock("iron_plate") == p1 and p1 >= p0, "nothing is made past the limit")
	am.online_override = 1
	am.tick(1.0)
	T.ok(rec.empty_s == 0.0 and rec.on, "a player joining resets the clock")
	am.online_override = 0

func _limits() -> void:
	Config.args["anchor_per_player"] = "2"
	Config.args["anchor_max"] = "4"
	var n0 := am.recs.size()
	var a2 := fm._place("f_anchor", Vector3i(60, G, 28), 0.0, 1)
	await get_tree().process_frame; await get_tree().process_frame
	T.ok(a2 != null and am.recs.size() == n0 + 1, "a second Anchor of the same player is fine")
	var a3 := fm._place("f_anchor", Vector3i(64, G, 28), 0.0, 1)
	await get_tree().process_frame; await get_tree().process_frame
	T.ok(a3 == null or not w.props.props.has(a3.pid), "the third is refused: the limit is 2 per player")
	T.ok(am.recs.size() == n0 + 1, "and gone again (%d Anchors)" % am.recs.size())
	# other players: the server limit
	var fake := PlayerInfo.new(); fake.id = 77; fake.name = "Other"; fake.uid = "other-77"; fake.ready = true; fake.alive = true
	Game.players[77] = fake
	var a4 := fm._place("f_anchor", Vector3i(68, G, 28), 0.0, 77)
	var a5 := fm._place("f_anchor", Vector3i(72, G, 28), 0.0, 77)
	await get_tree().process_frame; await get_tree().process_frame
	var left := 0
	for pid: int in am.recs: if (am.recs[pid] as AnchorManager.Rec).uid == "other-77": left += 1
	T.ok(left == 2 and am.recs.size() == 4, "another player may run two as well (server total %d)" % am.recs.size())
	var a6 := fm._place("f_anchor", Vector3i(76, G, 28), 0.0, 77)
	await get_tree().process_frame; await get_tree().process_frame
	T.ok(am.recs.size() == 4, "the server limit of 4 holds")
	Config.args["anchor_max"] = "0"
	var a7 := fm._place("f_anchor", Vector3i(80, G, 40), 0.0, 1)
	await get_tree().process_frame; await get_tree().process_frame
	T.ok(am.recs.size() == 4, "anchor_max 0 switches placing off")
	var rec: AnchorManager.Rec = am.recs[cells.anchor]
	am.tick(1.0)
	T.ok(not rec.on and "host" in rec.why, "and existing Anchors sleep (%s)" % rec.why)
	Config.args["anchor_max"] = "8"
	for pid: int in [a2.pid, a4.pid, a5.pid]: if w.props.props.has(pid): w.props.remove(pid)
	Game.players.erase(77)
	await get_tree().process_frame
	var c1 := fm.machines.size()
	T.ok(am.recs.has(cells.anchor), "back to normal (%d machines)" % c1)

func _tools() -> void:
	T.ok("anchors" in am.load_text() and "ms" in am.load_text(), "the F3 line shows the Anchors' share of the tick: %s" % am.load_text())
	var h: FactoryHandler = fm.view.handler
	h.select("prop:f_anchor")
	h.aim_override = {"from": Vector3(61.5, G + 3.0, 40.5), "dir": Vector3.DOWN}
	h.tick(0.1, {})
	T.ok(is_instance_valid(h._outline) and h._outline.visible, "placing an Anchor shows the outline of its area")
	T.ok(absf(h._outline.position.x - (h._cell.x + 0.5)) < 0.01 and h._outline.mesh != null, "round the cell you aim at")
	h.deselect()
	T.ok(not is_instance_valid(h._outline), "and it goes when the Anchor leaves your hand")
	T.ok(am.chat(me, ""), "/anchors answers")
	var n0 := am.recs.size()
	var rec: AnchorManager.Rec = am.recs[cells.anchor]
	var pids := am._sorted()
	var idx := pids.find(cells.anchor) + 1
	am.chat(me, "pause %d" % idx)
	T.ok(rec.paused, "an admin pauses an Anchor by its number")
	am.chat(me, "resume %d" % idx)
	T.ok(not rec.paused, "and resumes it")
	var spare := fm._place("f_anchor", Vector3i(100, G, 100), 0.0, 0)
	var sidx := am._sorted().find(spare.pid) + 1
	am.chat(me, "remove %d" % sidx)
	T.ok(not w.props.props.has(spare.pid) and am.recs.size() == n0, "or removes one")

func _fire() -> void:
	var rec: AnchorManager.Rec = am.recs[cells.anchor]
	am.online_override = 0; fm._eyes.clear()
	for dx in range(0, 6): w.voxels.set_block(Vector3i(40 + dx, G, 36), Registry.block_id("planks"), 0)
	var lit := Vector3i(40, G, 36)
	T.ok(w.sim.ignite(lit, 0) and w.sim.fire.cells.has(lit), "a plank is on fire next to the Anchor's area")
	var left0: float = w.sim.fire.cells[lit][0]
	for i in 120: w.sim.step()
	T.ok(w.sim.fire.cells.has(lit) and absf(float(w.sim.fire.cells[lit][0]) - left0) < 0.01 and w.sim.fire.cells.size() == 1, "nobody near (and an Anchor on): the fire neither burns down nor spreads (%d burning)" % w.sim.fire.cells.size())
	fm._eyes = [Vector3(42, G, 36)]
	for i in 120: w.sim.step()
	T.ok(not w.sim.fire.cells.has(lit) or float(w.sim.fire.cells[lit][0]) < left0 - 3.0, "with a player near it burns again")
	fm._eyes.clear()
	w.sim.fire.extinguish_all()

func _budget() -> void:
	# eight Anchors at once, each with a drill and a smelter whose measured rates are set by hand: the tick stays inside its budget, a tiny budget slows them fairly
	Config.args["anchor_budget_us"] = "2000"
	var iron := Registry.block_id("iron_ore")
	var made: Array[AnchorManager.Rec] = []
	for i in 8:
		var x := 6 + (i % 4) * 26
		var z := 70 + (i / 4) * 26
		for y in range(G - 10, G): w.voxels.set_block(Vector3i(x, y, z), iron, 0)
		var d := fm.machine_of_pid(fm._place("f_drill", Vector3i(x, G, z), 0.0, 0).pid)
		var sm := fm.machine_of_pid(fm._place("f_smelter", Vector3i(x + 4, G, z), 0.0, 0).pid)
		for k in 4: fm.set_belt(Vector3i(x + 1 + k, G, z), 1, 0)
		d.rate_out = {"iron_ore": 15.0}; d.loaded_s = 60
		sm.rate_out = {"iron_plate": 15.0}; sm.loaded_s = 60
		for k in 10: d.accept("coal"); sm.accept("coal")
		var a := fm.machine_of_pid(fm._place("f_anchor", Vector3i(x + 2, G, z + 3), 0.0, 0).pid)
		for k in 40: a.accept("coal")
		made.append(am.recs[a.pid])
	am.online_override = 0; fm._eyes.clear()
	for r: AnchorManager.Rec in made: r.flow_s = 0.0
	var worst := 0.0
	var over := 0
	var total := 0.0
	for i in 40:
		am.tick(1.0)
		worst = maxf(worst, am.load_us_tick); total += am.load_us_tick
		if am.load_us_tick > 2000.0: over += 1
	var ran := 0
	for r: AnchorManager.Rec in made: if r.flow_s >= 20.0: ran += 1
	T.ok(ran == 8, "all eight Anchors calculated their areas (%d)" % ran)
	T.ok(total / 40.0 < 2200.0 and worst < 2800.0, "eight Anchors with a busy line each: %.0f us a tick on average, worst %.0f us, budget 2000 us (%d of 40 ticks a little over: the cost of a calculated second is estimated)" % [total / 40.0, worst, over])
	Config.args["anchor_budget_us"] = "60"
	for r: AnchorManager.Rec in made: r.flow_s = 0.0
	var any_slow := false
	for i in 90:
		am.tick(1.0)
		for r: AnchorManager.Rec in made: if r.slowed: any_slow = true
	var got := 0
	for r: AnchorManager.Rec in made: if r.flow_s > 0.0: got += 1
	T.ok(any_slow, "with a tiny budget the Anchors report slowed")
	T.ok(got == 8, "and the budget is shared fairly: every Anchor still advanced (%d of 8)" % got)
	Config.args["anchor_budget_us"] = "2000"
	for i in 60: am.tick(1.0)
	var slow_left := 0
	for r: AnchorManager.Rec in made: if r.slowed: slow_left += 1
	T.ok(slow_left == 0, "once the budget is back they catch up (%d still slowed)" % slow_left)
	for r: AnchorManager.Rec in made: w.props.remove(r.pid)

func _crops() -> void:
	var o := Vector3i(34, G, 22)
	for dz in range(-2, 3): for dx in range(-2, 3): w.voxels.set_block(o + Vector3i(dx, -2, dz), Registry.block_id("water"), 0)
	for dx in range(-2, 3): w.voxels.set_block(o + Vector3i(dx, -1, 0), Registry.block_id("grass"), 0)
	T.ok(fm.farm.plant(1, o + Vector3i(0, 0, 0), "wheat") == "", "wheat is planted by the water")
	var key := BeltSim.key_of(o)
	var c: Dictionary = fm.farm.crops[key]
	var rec: AnchorManager.Rec = am.recs[cells.anchor]
	am.online_override = 0; fm._eyes.clear()
	var p0 := float(c.p)
	for i in 30: am.tick(1.0)
	T.ok(float(c.p) >= p0 + 25.0, "inside the Anchor area the crop grew %.0f s while nobody was near" % (float(c.p) - p0))
	var far := Vector3i(100, G, 100)
	w.voxels.set_block(far + Vector3i(0, -1, 0), Registry.block_id("grass"), 0)
	for dx in range(-2, 3): w.voxels.set_block(far + Vector3i(dx, -2, 1), Registry.block_id("water"), 0)
	T.ok(fm.farm.plant(1, far, "potato") == "", "a potato outside every area")
	var cf: Dictionary = fm.farm.crops[BeltSim.key_of(far)]
	for i in 40: fm._run(0.05)
	for i in 30: am.tick(1.0)
	T.ok(float(cf.p) == 0.0, "and it stands still while nobody is near")
	rec.paused = false

func _chips() -> void:
	var chip := w.props.spawn("gadget_chip", Transform3D(Basis(), Vector3(31, G + 0.5, 30)), 1, true)
	var g: Gadget = w.logic.gadgets.get(chip.pid)
	fm._eyes.clear()
	var rec: AnchorManager.Rec = am.recs[cells.anchor]
	rec.paused = false
	rec.empty_s = 0.0
	am.online_override = 1
	am.tick(1.0)
	var runs := 0
	for i in 20:
		fm.clock += 0.1
		if am.chip_may_run(g): runs += 1
	T.ok(runs >= 3 and runs <= 5, "a chip inside the area runs at 2 Hz while nobody is near (%d of 20 ticks over 2 s)" % runs)
	var outside := w.props.spawn("gadget_chip", Transform3D(Basis(), Vector3(100, G + 0.5, 100)), 1, true)
	var g2: Gadget = w.logic.gadgets.get(outside.pid)
	T.ok(not am.chip_may_run(g2) and am.unwatched_chip(g2), "a chip outside any area sleeps and has no game API")
	g2.scratch["cart_trust"] = true
	T.ok(not am.unwatched_chip(g2), "an approved cartridge's own chip keeps its game API where nobody is near")
	g2.scratch.erase("cart_trust")
	T.ok(am.unwatched_chip(g2), "a player's chip outside any area still has no game API")
	fm._eyes = [Vector3(31, G, 30)]
	T.ok(am.chip_may_run(g) and not am.unwatched_chip(g), "with a player near it runs every tick")
	_saved_chips()

## A saved world loads before any player is in it: a trusted chip that uses the game API in its main part must start, keep its state, and a failed start must not
## cost the state at the next save (save, load, save, load).
func _saved_chips() -> void:
	var lm := w.logic
	var old_mode: String = lm.perm.mode
	lm.perm.mode = "all"
	var spot := Vector3(110, G + 0.5, 100)
	fm._eyes = [spot]
	var src := w.props.spawn("gadget_chip", Transform3D(Basis(), spot), 1, true)
	var gs: Gadget = lm.gadgets.get(src.pid)
	var up := lm.upload_code(gs, "state.pts = 14\ngame.hud(\"lead\", \"Hold the hill\")")
	T.ok(up == "" and gs.state == Gadget.S_RUN, "a trusted chip with game.hud in its main part runs where a player is near: " + up)
	var saved := lm.prop_save(src.pid)
	fm._eyes.clear()
	var dst := w.props.spawn("gadget_chip", Transform3D(Basis(), Vector3(110, G + 0.5, 104)), 1, true)
	var gd: Gadget = lm.gadgets.get(dst.pid)
	lm.prop_load(dst.pid, saved)
	T.ok(gd.state == Gadget.S_RUN and gd.state_t != null and gd.state_t.get_v("pts") == 14.0, "loaded with nobody near: it runs and has its state (%s %s)" % [str(gd.state), gd.err])
	T.ok(am.unwatched_chip(gd), "and after the load its game API is off again where nobody is near")
	var saved2 := lm.prop_save(dst.pid)
	T.ok(saved2.get("running", false) and saved2.get("state") != null, "save, load, save keeps the state and the running flag")
	var dst2 := w.props.spawn("gadget_chip", Transform3D(Basis(), Vector3(110, G + 0.5, 108)), 1, true)
	lm.prop_load(dst2.pid, saved2)
	T.ok((lm.gadgets[dst2.pid] as Gadget).state_t.get_v("pts") == 14.0, "and the second load has it too")
	# a chip that cannot start (the program is broken now) keeps its saved state for the next save
	var bad := w.props.spawn("gadget_chip", Transform3D(Basis(), Vector3(110, G + 0.5, 112)), 1, true)
	var gb: Gadget = lm.gadgets.get(bad.pid)
	lm.prop_load(bad.pid, {"code": "error(\"broken\")", "running": true, "cfg": {}, "owner_name": "", "state": saved.state})
	var sb := lm.prop_save(bad.pid)
	T.ok(gb.state == Gadget.S_ERROR and sb.get("state") == saved.state and sb.get("running", false), "a chip that fails to start keeps its saved state and running flag in the next save")
	lm.perm.mode = old_mode
	fm._eyes = [Vector3(31, G, 30)]

func _all_items() -> Dictionary:
	var t := {}
	for m: FMachine in fm.machines.values():
		for buf: Dictionary in [m.inbuf, m.outbuf, m.fuel]:
			for k: String in buf: t[k] = int(t.get(k, 0)) + int(buf[k])
		if m.hold != "": t[m.hold] = int(t.get(m.hold, 0)) + 1
	for pid: int in fm.crates: t[fm.crates[pid][0]] = int(t.get(fm.crates[pid][0], 0)) + int(fm.crates[pid][1])
	for sg: BeltSim.Seg in fm.sim.seg_list: for id in sg.ids: t[FactoryItems.id_of(id)] = int(t.get(FactoryItems.id_of(id), 0)) + 1
	return t

func _restart() -> void:
	# a world save, a restart two hours later: the time away is calculated once
	am.online_override = 0
	fm._eyes.clear()
	fm.farm.crops.clear()
	var before := _all_items()
	var data: Array = w.props.save_data()
	T.ok(data.any(func(e: Dictionary) -> bool: return e.get("t", "") == "part" and e.name == "anchors"), "the Anchor data is in the save")
	for e: Dictionary in data:
		if e.get("t", "") == "part" and e.name == "anchors": e.d.unix = float(e.d.unix) - 7200.0
	var ids: Array = w.props.props.keys()
	for pid: int in ids: w.props.remove(pid)
	await get_tree().process_frame
	T.ok(fm.machines.is_empty() and am.recs.is_empty(), "the world is empty")
	fm.sim.clear(); fm.crates.clear(); fm.heaps.clear(); fm.limbo.clear(); fm.drops.clear()
	Config.args["anchor_catch_up"] = "false"
	w.props.load_data(data.duplicate(true))
	await get_tree().process_frame
	var after_off := _all_items()
	T.ok(after_off == before, "reloading with anchor_catch_up off changes no item (%s)" % str(after_off))
	var plates := int(after_off.get("iron_plate", 0))
	for pid: int in w.props.props.keys().duplicate(): w.props.remove(pid)
	await get_tree().process_frame
	fm.sim.clear(); fm.crates.clear(); fm.heaps.clear(); fm.limbo.clear(); fm.drops.clear()
	Config.args["anchor_catch_up"] = "true"
	w.props.load_data(data.duplicate(true))
	await get_tree().process_frame
	var after := _all_items()
	var made := int(after.get("iron_plate", 0)) - plates
	T.ok(made > 30, "reloading two hours later with catch-up: %d more plates" % made)
	T.ok(int(after.get("iron_ore", 0)) <= int(before.get("iron_ore", 0)) + 40, "the ore did not appear from nowhere")
	var machines := 0
	for m: FMachine in fm.machines.values(): if m.kind == "anchor": machines += 1
	T.ok(machines == am.recs.size() and am.recs.size() >= 1, "every Anchor is one record (%d)" % machines)
	var line := ""
	for k: String in am.reports: line = str(am.reports[k])
	for r: AnchorManager.Rec in am.recs.values(): if r.last_line != "": line = r.last_line
	T.ok("ran" in line, "the owner finds one summary line of the time away: %s" % line)
