extends Node
## Interface layer (docs/DEPTH.md items 249-280 of the interface programmer) in one process: limits, sounds, footsteps,
## block undo, refusal reasons, pings, pick, inspect, hold and toggle, horns, flashlights, chat bubbles.
##   ./gd run -- --host --map=void --port=27410 --no-ui --no-save --test=res://tests/v_unit.gd
const T := preload("res://tests/b_util.gd")
var w: World
var me: PlayerInfo
var notes: Array[String] = []
const O := Vector3(64, 0, 64)   ## the player stands in the middle of the 128 m world
const OI := Vector3i(64, 0, 64)

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "v_unit"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	me = T.player(1, O + Vector3(0, 0.05, 0))
	me.admin = true
	w.ping.noticed.connect(func(t: String, _k: int, _p: Vector3): notes.append(t))
	_limits()
	_synth()
	await _footsteps()
	await _undo()
	await _refusals()
	await _pings()
	_pick_and_inspect()
	_hold_toggle()
	await _grab_and_settings()
	await _speakers()
	await _horn_and_light()
	await _chat_heads()
	await _review_fixes()
	await _horn_vehicle_removed()
	T.finish(get_tree(), "v_unit")

## Waits in real time: the code under test measures with Time.get_ticks_msec, and a headless run's timers can go faster.
func wait(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(s * 1000.0): await get_tree().process_frame

func _idle() -> void:
	for i in 300:
		if w.voxels.is_idle(): break
		await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame

func _last() -> String: return notes.back() if not notes.is_empty() else ""

# --- limits ----------------------------------------------------------------------------------------------------------
func _limits() -> void:
	var l := SourceLimits.new()
	var ok1 := l.take("ping", 5, 100.0)
	var ok2 := l.take("ping", 5, 100.2)
	T.ok(ok1 and not ok2, "ping: one per second per source, the second one right after is refused")
	T.ok(l.take("ping", 5, 101.3) and l.take("ping", 6, 100.2), "ping: the budget refills, and another source has its own")
	var n := 0
	for i in 10: if l.take("horn", 9, 200.0): n += 1
	T.ok(n == 3, "horn: a burst of 3 from one vehicle, then silence (got %d)" % n)
	T.ok(not l.take("horn", 9, 200.1) and l.take("horn", 9, 200.3) and not l.take("horn", 9, 200.3), "horn: refills 4 per second")
	T.ok(l.in_range("horn", Vector3.ZERO, Vector3(80, 0, 0)) and not l.in_range("horn", Vector3.ZERO, Vector3(95, 0, 0)), "horn: distance cap of 90 m")
	T.ok(not l.take("nonsense", 1), "an unknown kind is never allowed")
	l.forget(9)
	T.ok(l.take("horn", 9, 200.6), "forgetting a source gives it a fresh budget")

# --- sounds ------------------------------------------------------------------------------------------------------------
func _synth() -> void:
	var bad := 0
	for fam: String in Synth.FAMILIES:
		for v in Synth.VARIANTS:
			var s := Synth.step(fam, v)
			if s.data.size() < 2000 or s.data.size() > 20000: bad += 1
	T.ok(bad == 0, "every family has a footstep of sensible length")
	var covered := true
	for m in Materials.names.size(): if Materials.sound[m] not in Synth.FAMILIES: covered = false
	T.ok(covered, "every material's sound family has a code-made footstep")
	var h := Synth.horn()
	T.ok(h.loop_mode == AudioStreamWAV.LOOP_FORWARD and h.loop_end * 2 == h.data.size(), "the horn loops over its whole length")
	var first := h.data.decode_s16(0); var last := h.data.decode_s16(h.data.size() - 2)
	T.ok(absi(first) < 3000 and absi(last) < 6000, "the horn loop has no click at the seam (%d, %d)" % [first, last])
	T.ok(Synth.step("wood", 0) != Synth.step("metal", 0) and Synth.step("wood", 0).data != Synth.step("wood", 1).data, "families and variants differ")
	T.ok(Footsteps.stream_for("wood", 0) is AudioStream and Footsteps.stream_for("nonsense", 0) is AudioStream, "stream_for always returns a sound")

# --- footsteps ---------------------------------------------------------------------------------------------------------
func _footsteps() -> void:
	var cells := {"stone": OI + Vector3i(6, 0, 6), "planks": OI + Vector3i(8, 0, 6), "glass": OI + Vector3i(10, 0, 6), "grass": OI + Vector3i(12, 0, 6), "water": OI + Vector3i(14, 0, 6)}
	for k: String in cells: w.voxels.set_block(cells[k], Registry.block_id(k))
	await _idle()
	var want := {"stone": "stone", "planks": "wood", "glass": "glass", "grass": "dirt", "water": "liquid"}
	for k: String in cells:
		var c: Vector3i = cells[k]
		var feet := Vector3(c.x + 0.5, 1.0 if k != "water" else 0.0, c.z + 0.5)
		var fam := Footsteps.family_at(w, feet)
		T.ok(fam == want[k], "ground under %s is the %s family (got %s)" % [k, want[k], fam])
	T.ok(Footsteps.family_at(w, O + Vector3(-9, 0, -9)) == "stone", "the map floor (decor) steps like stone")
	var barrel := w.props.spawn("proto_barrel_c", Transform3D(Basis(), O + Vector3(-6, 1, 0)), 1, true)
	await _idle()
	T.ok(Footsteps.family_at(w, O + Vector3(-6, 1.0 + barrel.size.y * 0.5 + 0.02, 0)) == Materials.sound[barrel.mat], "standing on a prop uses the prop's material")
	await wait(0.8)
	var pm := w.players
	var fs := pm.local.get_node_or_null("Footsteps") as Footsteps if pm.local != null else null
	T.ok(fs != null, "the local controller got a Footsteps node")
	if fs != null:
		fs.step(O + Vector3(7, 1, 7))
		T.ok(fs.steps_played == 1 and fs.last_family != "", "a step plays (%s)" % fs.last_family)
	var st: Dictionary = fs._state(pm.local) if fs != null else {}
	T.ok(st.has("crouch") and st.crouch == pm.local.crouching, "the footstep state reads the body")
	var rp := RemotePlayer.new(77); pm.add_child(rp)
	rp.position = O + Vector3(5, 0, 5)
	rp.flags = PMsg.F_GROUND | PMsg.F_ALIVE | PMsg.F_CROUCH
	var f2 := Footsteps.new(); f2.world = w; f2.voices = w.ping.client.voices; rp.add_child(f2)
	rp.vel = Vector3(0, 0, 4)
	for i in 120: await get_tree().physics_frame
	T.ok(f2.steps_played == 0, "a crouching remote player is silent")
	rp.flags = PMsg.F_GROUND | PMsg.F_ALIVE
	for i in 120: await get_tree().physics_frame
	T.ok(f2.steps_played >= 2, "a walking remote player steps by distance (%d steps in 2 s at 4 m/s)" % f2.steps_played)
	var before := f2.steps_played
	rp.flags = PMsg.F_ALIVE
	for i in 60: await get_tree().physics_frame
	T.ok(f2.steps_played == before, "no steps in the air")
	rp.queue_free()
	w.props.remove(barrel.pid)

# --- undo ----------------------------------------------------------------------------------------------------------------
func _cell(i: int) -> Vector3i: return OI + Vector3i(-3 + i % 7, 1 + (i / 21) % 4, 2 + (i / 7) % 3)

func _undo() -> void:
	var stone := Registry.block_id("stone")
	for i in 70: w.voxels.request_block(_cell(i), stone)
	T.ok(w.ping.edits.count(1) == 64, "the history keeps the last 64 edits (kept %d of 70)" % w.ping.edits.count(1))
	T.ok(w.voxels.get_block(_cell(69)) == stone, "the 70 placements were accepted")
	var ok := w.ping.edits.undo(1)
	T.ok(ok and w.voxels.get_block(_cell(69)) == 0 and w.ping.edits.count(1) == 63, "undo removes the newest block")
	w.voxels.set_block(_cell(68), Registry.block_id("glass"), 0)
	ok = w.ping.edits.undo(1)
	T.ok(ok and w.voxels.get_block(_cell(68)) == Registry.block_id("glass") and w.voxels.get_block(_cell(67)) == 0, "a cell changed since is left alone, the one before is undone")
	w.voxels.request_block(_cell(10), 0)
	T.ok(w.voxels.get_block(_cell(10)) == 0, "a break is accepted")
	T.ok(w.ping.edits.undo(1) and w.voxels.get_block(_cell(10)) == stone, "undo of a break puts the block back")
	T.ok(_last().begins_with("Undid:"), "the player is told what was undone (%s)" % _last())
	# blocks and props in the order they were made
	var before := w.props.props.size()
	Net.to_server(PropNet.SPAWN_REQ, ["proto_box_a", O + Vector3(0, 0.6, 7), 0.0, false])
	await wait(0.2)
	T.ok(w.props.props.size() == before + 1, "a box was spawned")
	w.voxels.request_block(_cell(80), stone)
	await wait(0.2)
	Net.to_server(PropNet.UNDO_REQ)
	await wait(0.1)
	T.ok(w.voxels.get_block(_cell(80)) == 0 and w.props.props.size() == before + 1, "undo takes the block first: it was placed after the box")
	Net.to_server(PropNet.UNDO_REQ)
	await wait(0.1)
	T.ok(w.props.props.size() == before, "the next undo takes the box")
	w.ping.edits.forget(1)
	for k in 3: Net.to_server(PropNet.UNDO_REQ)
	await wait(0.2)
	T.ok(notes.has("Nothing to undo"), "with nothing left to undo it says so instead of beeping")
	me.alive = false
	T.ok(not w.ping.edits.undo(1), "a dead player cannot undo")
	me.alive = true

# --- refusals ----------------------------------------------------------------------------------------------------------------
func _refusals() -> void:
	var stone := Registry.block_id("stone")
	notes.clear()
	w.voxels.request_block(OI + Vector3i(40, 1, 40), stone)
	await wait(0.1)
	T.ok(_last() == "Too far away", "a block out of reach says why (%s)" % _last())
	w.voxels.request_block(_cell(0), stone)
	await wait(0.1)
	T.ok(w.voxels.get_block(_cell(0)) == stone, "the first cell holds stone")
	w.voxels.request_block(_cell(0), Registry.block_id("glass"))
	await wait(0.1)
	T.ok(_last() == "Something is already there", "placing on a taken cell says why (%s)" % _last())
	var prot := 0
	for id in range(1, BlockTable.count): if BlockTable.protected_[id] == 1: prot = id; break
	if prot != 0:
		var pc := OI + Vector3i(0, 2, 3)
		w.voxels.set_block(pc, prot)
		w.voxels.request_block(pc, 0)
		await wait(0.1)
		T.ok(_last() == "%s cannot be broken" % Registry.block(prot).name, "a protected block says so (%s)" % _last())
	w.voxels.request_block(OI + Vector3i(0, 1, 0), stone)   # inside the player
	await wait(0.1)
	T.ok(_last() == "A player is in the way", "a block inside you says so (%s)" % _last())
	T.ok(Refusals.spawn(w, me, "limit") == "Your prop limit is full (%d of %d)" % [w.props.count_for(1), w.mode.max_props()], "the prop limit reason names the numbers")
	var old: Variant = Config.args.get("max_props_per_player")
	Config.args["max_props_per_player"] = str(w.props.count_for(1))
	notes.clear()
	Net.to_server(PropNet.SPAWN_REQ, ["proto_box_a", O + Vector3(0, 0.6, 7), 0.0, false])
	await wait(0.1)
	T.ok(_last().begins_with("Your prop limit is full"), "spawning over the limit says so (%s)" % _last())
	if old == null: Config.args.erase("max_props_per_player")
	else: Config.args["max_props_per_player"] = old
	Net.to_server(PropNet.SPAWN_REQ, ["proto_box_a", O + Vector3(0, 0.6, 200), 0.0, false])
	await wait(0.1)
	T.ok(_last() == "Too far away to place that", "spawning far away says so (%s)" % _last())
	var nv := w.ping.client.notices.texts()
	T.ok(not nv.is_empty() and nv.back() == "Too far away to place that", "the notice view shows the text")
	w.ping.local_notice("Again")
	w.ping.local_notice("Again")
	T.ok(w.ping.client.notices.texts().count("Again") == 1, "the same notice twice shows once (it restarts)")
	for c in w.ping.client.notices._stack.get_children(): if c.get_meta("text") == "Again": c.queue_free()
	await get_tree().process_frame
	w.ping.local_notice("Again")
	T.ok(w.ping.client.notices.texts().count("Again") == 1, "and shows again after it was gone")

# --- pings ----------------------------------------------------------------------------------------------------------------------
func _pings() -> void:
	var l := w.ping
	l.limits.forget(1); l.marks.clear()
	var got: Array = []
	l.ping_added.connect(func(peer: int, pos: Vector3, label: String): got.append([peer, pos, label]))
	Net.to_server(IMsg.PING_REQ, [O + Vector3(0, 0, -9)])
	await wait(0.1)
	T.ok(l.marks.size() == 1 and got.size() == 1 and got[0][2] == "Here", "a ping at the floor makes a marker named Here (%s, %s, pos %s)" % [str(notes.slice(-2)), str(l.marks.size()), str(me.position)])
	T.ok(l.marks[0].pos.distance_to(O + Vector3(0, 0, -9)) < 0.2, "the marker sits where it was pointed")
	Net.to_server(IMsg.PING_REQ, [O + Vector3(0, 0, -8)])
	await wait(0.1)
	T.ok(l.marks.size() == 1 and _last() == "Wait a moment before pinging again", "a second ping within a second is refused with a reason (%s)" % _last())
	l.limits.forget(1)
	Net.to_server(IMsg.PING_REQ, [O + Vector3(0, 40, 9)])
	await wait(0.1)
	T.ok(l.marks.size() == 1 and _last() == "Nothing to point at there", "a ping in mid air is refused: the server checks what the player could see")
	l.limits.forget(1)
	Net.to_server(IMsg.PING_REQ, [O + Vector3(0, 0, 400)])
	await wait(0.1)
	T.ok(l.marks.size() == 1, "a ping beyond the range is dropped")
	var box := w.props.spawn("proto_box_a", Transform3D(Basis(), O + Vector3(2, 0.6, -7)), 1, true)
	await _idle()
	l.limits.forget(1)
	Net.to_server(IMsg.PING_REQ, [O + Vector3(2, 0.6, -6.4)])
	await wait(0.1)
	T.ok(l.marks.size() == 2 and l.marks[1].label == str(box.def.get("name", "")), "a ping on a prop carries the prop's name (%s)" % str(l.marks.back().label))
	for i in 3:
		l.limits.forget(1)
		l.add(1, O + Vector3(0, 0, 5 + i), "Spot %d" % i)
	var mine := l.marks.filter(func(m: Dictionary) -> bool: return int(m.peer) == 1)
	T.ok(mine.size() == IMsg.PING_MAX and mine.back().label == "Spot 2" and not mine.any(func(m: Dictionary) -> bool: return m.label == "Here"), "three markers live at most: the oldest goes")
	l.limits.forget(1)
	l.add(1, O + Vector3(1, 0, 5), "[b]Hi<x>\n")
	T.ok(l.marks.back().label == "bHix", "the label is cleaned (%s)" % l.marks.back().label)
	var m0: Dictionary = l.marks[0]
	m0.end = Time.get_ticks_msec() / 1000.0 - 1.0
	await wait(0.4)
	T.ok(not l.marks.has(m0), "a marker expires")
	l.player_left(1)
	T.ok(l.marks.is_empty(), "a player leaving takes their markers")
	l.limits.forget(1)
	me.alive = false
	T.ok(not l.add(1, O + Vector3(0, 0, 5), "x"), "a dead player cannot ping")
	me.alive = true
	w.props.remove(box.pid)

# --- pick and inspect ----------------------------------------------------------------------------------------------------------
func _pick_and_inspect() -> void:
	var hit_block := {"kind": "block", "cell": _cell(0)}
	T.ok(PickItem.item_for(w, hit_block) == "block:stone", "pick: the aimed block")
	var box := w.props.spawn("proto_box_a", Transform3D(Basis(), O + Vector3(-3, 0.6, 7)), 1, true)
	T.ok(PickItem.item_for(w, {"kind": "prop", "ref": box.pid}) == "prop:proto_box_a", "pick: the aimed prop")
	var truck := w.props.spawn("vehicle_truck_red", Transform3D(Basis(), O + Vector3(-8, 1.5, 12)), 1, false)
	T.ok(truck != null and PickItem.item_for(w, {"kind": "prop", "ref": truck.pid}) == "vehicle:vehicle_truck_red", "pick: a vehicle")
	T.ok(PickItem.item_for(w, {"kind": "decor"}) == "" and PickItem.item_for(w, {}) == "", "pick: scenery and nothing give nothing")
	Game.hotbar = ["block:grass", "block:stone", "", "", "", "", "", "", ""]
	Game.select(0)
	PickItem.to_hotbar("block:stone")
	T.ok(Game.selected == 1, "pick: an item already in the hotbar selects its slot")
	PickItem.to_hotbar("prop:proto_box_a")
	T.ok(Game.hotbar[1] == "prop:proto_box_a", "pick: a new item replaces the selected slot")
	var d := InspectView.describe(w, {"kind": "prop", "ref": box.pid})
	var rows := {}
	for r: Array in d.rows: rows[r[0]] = r[1]
	T.ok(d.kind == "Prop" and d.title == str(box.def.name), "inspect: prop title")
	T.ok(rows.Owner == "%s (you)" % me.name and rows.Material == Materials.name_of(box.mat).capitalize() and rows.State in ["At rest", "Frozen"], "inspect: owner, material, state (%s)" % str(rows))
	T.ok(str(rows.Mass).ends_with(" kg") and rows.has("In water"), "inspect: mass and buoyancy")
	box.owner_peer = 0
	T.ok(InspectView.owner_name(0) == "The map" and InspectView.owner_name(999) == "Left the game", "inspect: map and absent owners")
	var db := InspectView.describe(w, {"kind": "block", "cell": _cell(0)})
	T.ok(db.title == "Stone" and db.rows[0][1] == "Stone" and db.rows[1][0] == "Hardness", "inspect: block")
	var dp := InspectView.describe(w, {"kind": "player", "ref": 1})
	T.ok(dp.kind == "Player" and dp.title == me.name, "inspect: player")
	T.ok(InspectView.describe(w, {}).is_empty(), "inspect: nothing")
	box.set("user_frozen", true)
	T.ok(InspectView.state_text(w, box) == "Frozen", "inspect: state names frozen")
	w.ping.client.inspect.show_for({"kind": "prop", "ref": box.pid})
	T.ok(w.ping.client.inspect._panel.visible, "inspect: the panel shows")
	w.ping.client.inspect.show_for({})
	T.ok(not w.ping.client.inspect._panel.visible, "inspect: and hides")
	w.props.remove(box.pid); w.props.remove(truck.pid)

# --- hold or toggle --------------------------------------------------------------------------------------------------------------
func _hold_toggle() -> void:
	HoldToggle.reset()
	Config.set_setting("toggle_crouch", false)
	T.ok(HoldToggle.apply("crouch", true) and not HoldToggle.apply("crouch", false), "hold: the state follows the button")
	Config.set_setting("toggle_crouch", true)
	var seq := [HoldToggle.apply("crouch", true), HoldToggle.apply("crouch", false), HoldToggle.apply("crouch", false), HoldToggle.apply("crouch", true), HoldToggle.apply("crouch", false)]
	T.ok(seq == [true, true, true, false, false], "toggle: press on, press off (%s)" % str(seq))
	Config.set_setting("toggle_sprint", true)
	var a := HoldToggle.apply("sprint", true, true, 0.2)
	var b := HoldToggle.apply("sprint", false, true, 0.2)
	var c := HoldToggle.apply("sprint", false, false, 0.2)
	T.ok(a and b and c, "toggle sprint: stays on for a moment after you stop moving forward")
	await wait(0.3)
	T.ok(not HoldToggle.apply("sprint", false, false, 0.2), "toggle sprint: and ends once you stood still for the grace time")
	Config.set_setting("toggle_crouch", false); Config.set_setting("toggle_sprint", false)
	HoldToggle.reset()
	var ok_binds := true
	for a2: String in ExtraInput.KEYS: if not InputMap.has_action(a2) or InputMap.action_get_events(a2).is_empty(): ok_binds = false
	T.ok(ok_binds and InputMap.has_action("pick") and InputMap.action_get_events("pick")[0] is InputEventMouseButton, "ping, flashlight, horn, inspect and pick are InputMap actions")

func _grab_and_settings() -> void:
	var l := w.players.local
	Game.hotbar = ["tool:physgun", "block:stone", "", "", "", "", "", "", ""]
	Game.select(0)
	Config.set_setting("toggle_grab", false)
	T.ok(l._grab_input(true) and not l._grab_input(false), "grab: with the option off the Physgun button is held")
	Config.set_setting("toggle_grab", true)
	HoldToggle.reset()
	w.tools.local_hold = 5
	var seq := [l._grab_input(true), l._grab_input(false), l._grab_input(false), l._grab_input(true), l._grab_input(false)]
	T.ok(seq == [true, true, true, false, false], "grab toggle: click to hold, click to let go (%s)" % str(seq))
	HoldToggle.reset()
	w.tools.local_hold = 0
	var first: bool = l._grab_input(true)
	l._grab_input(false)
	for i in 50: await get_tree().physics_frame; l._grab_input(false)
	T.ok(first and not l._grab_input(false), "grab toggle: lets go by itself when the server never granted the grab")
	Game.select(1)
	T.ok(l._grab_input(true) and not HoldToggle.latched("grab"), "grab toggle: other items keep the plain button")
	Config.set_setting("toggle_grab", false)
	HoldToggle.reset()
	var sp := SettingsPanel.new()
	add_child(sp)
	T.ok(sp._buttons.has("ping") and sp._buttons.has("flashlight") and sp._buttons.has("horn") and sp._buttons.has("inspect"), "settings: the new actions can be rebound")
	T.ok(sp._buttons["ping"].text == OS.get_keycode_string(ExtraInput.KEYS.ping) and sp._buttons["inspect"].text == OS.get_keycode_string(KEY_ALT), "settings: they show their default keys (%s, %s)" % [sp._buttons["ping"].text, sp._buttons["inspect"].text])
	var toggles := sp.find_children("*", "CheckButton", true, false).filter(func(c: Node): return str((c as CheckButton).text).contains("press to switch") or str((c as CheckButton).text).contains("click to hold") or str((c as CheckButton).text).contains("key opens"))
	T.ok(toggles.size() == ExtraInput.TOGGLES.size(), "settings: a toggle option each for crouch, sprint, grab and the spawn menu (%d)" % toggles.size())
	sp.queue_free()

func _speakers() -> void:
	var heard := [0]
	Net.on_client(LogicManager.SFX, func(_d: Array): heard[0] += 1)
	var near := w.props.spawn("gadget_speaker", Transform3D(Basis(), O + Vector3(3, 0.5, 3)), 1, true)
	var far := w.props.spawn("gadget_speaker", Transform3D(Basis(), O + Vector3(150, 0.5, 3)), 1, true)
	await wait(0.3)
	var gn: Gadget = w.logic.gadgets[near.pid]
	var gf: Gadget = w.logic.gadgets[far.pid]
	gn.ins["Play"] = 1.0; gf.ins["Play"] = 1.0
	for i in 12: w.logic._gadget_input(gn, "Play", 0)
	T.ok(heard[0] >= 1 and heard[0] <= 7, "speaker: a burst of 12 Play inputs plays at most the budget (%d)" % heard[0])
	var before: int = heard[0]
	for i in 12: w.logic._gadget_input(gf, "Play", 0)
	T.ok(heard[0] == before, "speaker: nobody within 80 m of a far speaker hears it")
	await wait(1.2)
	w.logic._gadget_input(gn, "Play", 0)
	T.ok(heard[0] == before + 1, "speaker: and the budget refills")
	w.props.remove(near.pid); w.props.remove(far.pid)

# --- horns and flashlights ------------------------------------------------------------------------------------------------------
func _horn_and_light() -> void:
	var h := w.ping.horns
	var truck := w.props.spawn("vehicle_truck_red", Transform3D(Basis(), O + Vector3(0, 1.2, 6)), 0, false)
	await _idle()
	Net.to_server(IMsg.HORN, [true])
	await wait(0.1)
	T.ok(h.active.is_empty(), "a player on foot cannot honk")
	var entered := w.vehicles.enter(me, truck)
	await wait(0.2)
	T.ok(entered and w.vehicles.driver_of(truck) == 1, "the player drives the truck")
	Net.to_server(IMsg.HORN, [true])
	await wait(0.1)
	T.ok(h.active.has(truck.pid) and h.playing.has(truck.pid), "the driver's horn sounds, the server and the host's client know")
	await wait(0.2)
	T.ok(w.ping.client._horns.has(truck.pid), "a looping voice plays on the vehicle")
	Net.to_server(IMsg.HORN, [false])
	await wait(0.1)
	T.ok(h.active.is_empty() and h.playing.is_empty(), "releasing the key ends it")
	var starts := 0
	for i in 8:
		Net.to_server(IMsg.HORN, [true])
		if h.active.has(truck.pid): starts += 1
		Net.to_server(IMsg.HORN, [false])
	T.ok(starts >= 1 and starts <= 4, "mashing the key is limited per vehicle (%d starts of 8)" % starts)
	await wait(0.3)
	Net.to_server(IMsg.HORN, [true])
	T.ok(h.active.has(truck.pid), "the horn works again after a pause (%s)" % str(h.active))
	h.active[truck.pid].end = Time.get_ticks_msec() / 1000.0 - 0.1
	h.tick()
	T.ok(h.active.is_empty(), "a horn held too long is cut off")
	Net.to_server(IMsg.HORN, [true])
	w.vehicles.exit(me)
	h.tick()
	T.ok(h.active.is_empty(), "leaving the seat ends the horn")
	w.props.remove(truck.pid)
	await wait(0.2)
	# flashlight
	var fl := w.ping.lights
	Net.to_server(IMsg.FLASH, [true])
	await wait(0.1)
	T.ok(fl.is_on(1), "the flashlight goes on")
	await wait(0.3)
	T.ok(w.ping.client.flash._rigs.has(1), "its light and beam exist in the world")
	var lights := w.ping.client.flash.find_children("*", "SpotLight3D", true, false)
	T.ok(lights.size() == 1 and (lights[0] as SpotLight3D).visible, "exactly one spotlight, switched on")
	Net.to_server(IMsg.FLASH, [false])
	await wait(0.1)
	T.ok(not fl.is_on(1), "the flashlight goes off")
	await wait(0.2)
	T.ok(not w.ping.client.flash._rigs.has(1), "and its light is gone")
	Net.to_server(IMsg.FLASH, [true])
	await wait(0.1)
	w.players.kill(me, null, "test")
	await wait(0.5)
	T.ok(not fl.is_on(1), "a death switches the flashlight off")
	me.alive = true

# --- chat over heads ---------------------------------------------------------------------------------------------------------------
func _chat_heads() -> void:
	var ch := w.ping.client.chat_heads
	Game.services.chat_received.emit(me.name, "Hello there", Color.WHITE)
	T.ok(ch.live().get(1, "") == "Hello there", "a chat line is attached to its speaker")
	Game.services.chat_received.emit("", "System line", Color.WHITE)
	Game.services.chat_received.emit(me.name, "/help", Color.WHITE)
	T.ok(ch.live().get(1, "") == "Hello there", "system lines and commands do not float")
	await wait(IMsg.CHAT_LIFE + 0.4)
	T.ok(ch.live().is_empty(), "the line ends after 4 seconds")

# --- fixes after review ----------------------------------------------------------------------------------------------------------
class TeamMode extends GameMode:
	func uses_teams() -> bool: return true

func _review_fixes() -> void:
	# block undo must not remove the work of another player who put the same block in the same cell
	var stone := Registry.block_id("stone")
	var c := _cell(90)
	w.ping.edits.forget(1)
	w.voxels.request_block(c, stone)
	w.voxels.set_block(c, 0, 2)
	w.voxels.set_block(c, stone, 2)
	T.ok(not w.ping.edits.undo(1) and w.voxels.get_block(c) == stone, "undo leaves a cell alone that another player broke and built again")
	T.ok(w.ping.edits._stamp.is_empty() and w.ping.edits._refs.is_empty(), "the undo bookkeeping is released with the entries")
	w.voxels.set_block(c, 0, 0)
	# team markers: the listen host in the other team sees and hears nothing of them
	var other := PlayerInfo.new(); other.id = 2; other.name = "Rival"; other.team = 2; other.alive = true; other.ready = true
	Game.players[2] = other
	var old_mode := w.mode
	w.mode = TeamMode.new()
	me.team = 1
	w.ping.marks.clear(); w.ping.limits.forget(2)
	var heard := [0]
	var cb := func(_p: int, _pos: Vector3, _l: String): heard[0] += 1
	w.ping.ping_added.connect(cb)
	other.position = O + Vector3(3, 0, 0)
	T.ok(w.ping.add(2, O + Vector3(3, 0, -4), "Flank"), "an enemy marker is created on the server")
	T.ok(heard[0] == 0, "the host does not hear an enemy callout")
	T.ok(w.ping.visible_marks().is_empty() and w.ping.marks.size() == 1, "the host's view filters the enemy marker out")
	w.ping.limits.forget(2)
	other.team = 1
	T.ok(w.ping.add(2, O + Vector3(3, 0, -5), "Mate") and heard[0] == 1 and w.ping.visible_marks().size() == 1, "a marker of the host's own team is heard and shown")
	w.ping.ping_added.disconnect(cb)
	w.ping.marks.clear()
	# a hider reads as the prop: inspect, pings, bubbles
	other.team = 2; other.disguise = "proto_box_a"; other.health = 37
	var d := InspectView.describe(w, {"kind": "player", "ref": 2})
	var rows := {}
	for r: Array in d.rows: rows[r[0]] = r[1]
	T.ok(d.kind == "Prop" and d.title == str(Registry.props["proto_box_a"].name) and rows.Owner == "The map" and not rows.has("Health") and not rows.has("Team"), "inspect: a disguised hider reads as a map prop (%s)" % str(d))
	T.ok(w.ping.label_of({"kind": "player", "ref": 2}) == str(Registry.props["proto_box_a"].name), "ping: a disguised hider is named as the prop")
	Game.services.chat_received.emit("Rival", "psst", Color.WHITE)
	T.ok(not w.ping.client.chat_heads.live().has(2), "chat: no bubble over a disguised hider")
	other.disguise = ""
	T.ok(InspectView.describe(w, {"kind": "player", "ref": 2}).title == "Rival", "inspect: an undisguised player is named")
	w.mode = old_mode
	me.team = 0
	Game.players.erase(2)
	# remote jumps do not thud, real falls do
	var rp := RemotePlayer.new(78); w.players.add_child(rp)
	rp.position = O + Vector3(-5, 0, 5)
	var f := Footsteps.new(); f.world = w; f.voices = w.ping.client.voices; rp.add_child(f)
	rp.flags = PMsg.F_ALIVE
	rp.vel = Vector3(0, -7.0, 0)
	for i in 50: await get_tree().physics_frame
	rp.flags = PMsg.F_GROUND | PMsg.F_ALIVE; rp.vel = Vector3.ZERO
	for i in 4: await get_tree().physics_frame
	T.ok(f.lands == 0, "a remote jump (peak 7 m/s) makes no landing thud")
	rp.flags = PMsg.F_ALIVE; rp.vel = Vector3(0, -13.0, 0)
	for i in 50: await get_tree().physics_frame
	rp.flags = PMsg.F_GROUND | PMsg.F_ALIVE; rp.vel = Vector3.ZERO
	for i in 4: await get_tree().physics_frame
	T.ok(f.lands == 1, "a remote fall at 13 m/s thuds once (%d)" % f.lands)
	rp.queue_free()

func _horn_vehicle_removed() -> void:
	# a repeated "on" does not stretch the honk past the cap that counts from the press
	var truck := w.props.spawn("vehicle_truck_red", Transform3D(Basis(), O + Vector3(0, 1.2, 6)), 0, false)
	var h := w.ping.horns
	await _idle()
	me.alive = true; me.vehicle = 0; me.position = O + Vector3(0, 0.05, 4)
	T.ok(w.vehicles.enter(me, truck), "the driver gets in")
	await wait(0.2)
	w.ping.limits.forget(truck.pid)
	Net.to_server(IMsg.HORN, [true])
	await wait(0.1)
	T.ok(h.active.has(truck.pid), "the horn of a fresh vehicle sounds")
	var due: float = h.active[truck.pid].end
	h.active[truck.pid].end = due - 2.0
	Net.to_server(IMsg.HORN, [true])
	await wait(0.1)
	T.ok(h.active.has(truck.pid) and absf(float(h.active[truck.pid].end) - (due - 2.0)) < 0.001, "a repeated on does not extend the honk")
	# removing a honking vehicle must leave no stale voice and no error (the log scan catches a SCRIPT ERROR)
	await wait(0.2)
	T.ok(w.ping.client._horns.has(truck.pid), "the horn voice exists before the vehicle goes")
	w.props.remove(truck.pid)
	await wait(1.2)
	T.ok(h.active.is_empty() and h.playing.is_empty() and w.ping.client._horns.is_empty(), "a vehicle removed mid-honk takes its horn voice with it")
	w.vehicles.exit(me)
	me.alive = true
	await wait(0.3)
