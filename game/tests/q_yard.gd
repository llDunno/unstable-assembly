extends Node
## Q 0.4: the Yard loads with zero errors, its five machines work and its three goals complete by doing.
## ./gd run -- --server --map=yard --port=26020 --no-save --rule-scale=0.02 --test=res://tests/q_yard.gd
var _fails := 0
var w: World
var lm: LogicManager
var tags := {}

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _g(tag: String) -> Gadget: return lm.gadgets.get(tags.get(tag, 0))
func _prop(tag: String) -> Prop: return w.props.get_prop(tags.get(tag, 0))

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func(): print("[test] FAIL timeout"); get_tree().quit(1))
	await _wait(2.0)
	w = Game.world; lm = w.logic
	_check(w != null and Game.map_id == "yard", "yard loaded")
	var map: MapDef = w.map
	for d in map.initial_props(): pass
	# tags: rebuild from the map's initial props order (pids were allocated in that order)
	var guide: YardGuide = w.get_node("YardGuide")
	tags = guide.tags
	print("[test] tags ", tags.keys())
	_check(tags.size() >= 16, "tagged machines present (%d)" % tags.size())
	var props_n := w.props.props.size()
	_check(props_n > 30 and props_n < 160, "prop count sane (%d)" % props_n)
	_check(lm.wires.size() >= 9, "machines are wired (%d wires)" % lm.wires.size())
	await _wait(1.5)
	# --- lamp counter
	var chip := _g("chip")
	_check(chip != null and chip.state == Gadget.S_RUN, "counter chip runs: " + (chip.err if chip else "none"))
	for i in 3: lm.press(_g("add_button"), 0.2); await _wait(0.5)
	_check(float(_g("lamp0").ins.On) == 1.0 and float(_g("lamp1").ins.On) == 1.0 and float(_g("lamp2").ins.On) == 0.0, "three presses light lamps 1 and 2 (binary 3)")
	_check(str(_g("screen").ins.Text) == "Count: 3", "screen reads Count: 3 (%s)" % str(_g("screen").ins.Text))
	lm.press(_g("reset_button"), 0.2); await _wait(0.5)
	_check(str(_g("screen").ins.Text) == "Count: 0" and float(_g("lamp0").ins.On) == 0.0, "reset clears it")
	# --- catapult
	var pump := _prop("pumpkin"); var p0 := pump.global_position
	_check(p0.y > 16.0, "pumpkin sits on the piston (y %.2f)" % p0.y)
	await _wait(1.5)
	var rest := pump.global_position
	_check(rest.distance_to(p0) < 0.6, "pumpkin stays put before the button (moved %.2f m)" % rest.distance_to(p0))
	lm.press(_g("cat_button"), 1.6)
	var best := 0.0
	for i in 40: await _wait(0.1); best = maxf(best, pump.global_position.distance_to(rest)) if is_instance_valid(pump) else best
	_check(best >= 10.0, "the pumpkin flies %.1f m" % best)
	await _wait(3.0)
	var ram := _prop("piston")
	_check(ram.global_position.distance_to(Vector3(Yard.CAT_AT.x + 1.0, Yard.CAT_RAIL_TOP + 0.33, Yard.CAT_AT.z + 0.5)) < 0.8, "the ram is back at the start (%s)" % str(ram.global_position))
	# --- door: miswired first
	var door := _g("door"); var dp := _prop("door"); var d0 := dp.global_position
	lm.press(_g("keypad"), 0.8); await _wait(0.3)
	_check(float(door.ins.Open) == 0.0 and float(_g("door_lamp").ins.On) == 1.0, "keypad lights the lamp but the door stays shut (door %s lamp %s)" % [str(door.ins.Open), str(_g("door_lamp").ins.On)])
	_check(dp.global_position.distance_to(d0) < 0.2, "door has not moved")
	await _wait(0.6)
	var e := lm.add_wire(tags.keypad, "Out", tags.door, "Open")
	_check(e == "", "fixing the wire works: " + e)
	lm.press(_g("keypad"), 2.5)
	var far := 0.0
	for i in 20: await _wait(0.1); far = maxf(far, dp.global_position.distance_to(d0))
	_check(float(door.ins.Open) == 1.0 and far > 1.4, "door slides open after the fix (%.2f m)" % far)
	# --- car and ramp
	var car := _prop("car")
	_check(car != null and car.global_position.y > 18.5 and car.global_position.x < 81.0, "car waits on the platform (%s)" % str(car.global_position))
	# --- goals
	var gd: Array = guide.done
	_check(gd[0] and not gd[1] and not gd[2], "goal 1 is done, the shed (2) and the weld and drive (3) are not")
	var few := []
	for z in range(40, 44): few.append(Vector3i(Yard.SHED.end.x - 1, Yard.G + 1, z))
	w.voxels.set_blocks(few, 0, 0)   # four wall blocks are not a hole yet (a server with nobody near does not run a blast, so the real grenade is in tests/rf_yard_wreck.gd)
	await _wait(0.6)
	_check(not guide.done[1], "four blocks gone is not a hole")
	w.voxels.set_blocks([Vector3i(Yard.SHED.end.x - 1, Yard.G + 2, 40), Vector3i(Yard.SHED.end.x - 1, Yard.G + 2, 41)], 0, 0)
	await _wait(0.6)
	_check(guide.done[1], "six blocks gone ticks goal 2 (%d wall blocks left of %d)" % [Yard.shed_wall_cells(w.voxels), Yard.SHED_WALL_FULL])
	var crate := w.props.spawn("kitchen_crate", Transform3D(Basis(), car.global_position + Vector3(0, 2, 0)), 1, false)
	w.constraints.add("weld", car.pid, crate.pid, {}, 1)
	await _wait(0.5)
	car.global_position = Vector3(90, 17, 74); crate.global_position = Vector3(90, 19, 74)
	await _wait(0.8)
	_check(guide.done[2], "weld plus car beyond the ramp completes goal 3")
	# --- the minute 6 and 9 offers (rule scale 0.02: 7.2 s and 10.8 s)
	await _wait(8.5)
	_check(guide._tip == 2 and guide._board_screen != 0, "both offers were made")
	var scr: Gadget = lm.gadgets.get(guide._board_screen)
	_check(scr != null and "reach you" in str(scr.ins.Text), "the host offer is on the screen")
	guide._tip = 1; guide._pressed()
	await _wait(2.0)
	_check(Game.map_id == "stackpads" and Game.mode_id == "skystack", "the button starts the solo Sky Stack run (%s/%s)" % [Game.map_id, Game.mode_id])
	print("[test] ", "PASS" if _fails == 0 else "FAIL", " q_yard")
	get_tree().quit(1 if _fails else 0)
