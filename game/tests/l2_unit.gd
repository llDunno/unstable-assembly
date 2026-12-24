extends Node
## L2 unit checks on a dedicated server world: blueprints (copy, text code, parsing hostile input, paste with rotation, limits,
## ownership, undo, chips stopped and untrusted), handing files to a player, cartridges (files, approval, vote and host lists),
## world copies, HUD text and the x-ray stream.
## ./gd run -- --server --map=void --port=31101 --no-save --max_props_per_player=14 --test=res://tests/l2_unit.gd
const T := preload("res://tests/b_util.gd")
const CODE := "--@inputs Press\n--@outputs Light\nstate.n = state.n or 0\nfunction on_input(name, value)\n  if value > 0 then state.n = state.n + 1 outputs.Light = state.n % 2 end\nend\n"
var w: World
var lm: LogicManager
var sm: ShareManager
var made_files: Array[String] = []

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): T.ok(false, "timeout"); _end())
	await get_tree().create_timer(1.0).timeout
	w = Game.world; lm = w.logic; sm = w.share
	T.add_floor(w)
	for id in [2, 3]:
		var p := PlayerInfo.new(); p.id = id; p.name = "Tester%d" % id; p.ready = true; p.alive = true; p.position = Vector3(64, 1, 56); p.uid = "u%d" % id
		Game.players[id] = p
	await _blueprints()
	await _hostile()
	await _paste()
	_limits_and_ownership()
	_more_rules()
	_regressions()
	_offers()
	_cartridges()
	_world_home()
	await _hud_xray()
	for f in made_files: DirAccess.remove_absolute(f)
	_end()

func _end() -> void: T.finish(get_tree(), "l2_unit")

func _spawn(def: String, pos: Vector3, owner := 2) -> Prop:
	return w.props.spawn(def, Transform3D(Basis(), pos), owner, def.begins_with("gadget"))

## A contraption: three boxes (weld, rope, hinge), a thruster, a button, a chip and a lamp wired together, and a block box.
var pids: Array = []
func _build() -> void:
	var a := _spawn("proto_box_a", Vector3(60, 1.0, 64)); var b := _spawn("proto_box_a", Vector3(61, 1.0, 64)); var c := _spawn("proto_box_a", Vector3(62.5, 1.0, 64))
	var btn := _spawn("gadget_button", Vector3(60, 2.2, 65)); var chip := _spawn("gadget_chip", Vector3(61, 2.2, 65)); var lamp := _spawn("gadget_lamp", Vector3(62, 2.2, 65))
	pids = [a.pid, b.pid, c.pid, btn.pid, chip.pid, lamp.pid]
	T.ok(w.constraints.add("weld", a.pid, b.pid, {}, 2) != 0, "weld")
	T.ok(w.constraints.add("rope", b.pid, c.pid, {"la": Vector3(0.3, 0, 0), "lb": Vector3(-0.3, 0, 0)}, 2) != 0, "rope")
	T.ok(w.constraints.add("axis", a.pid, c.pid, {"axis": Vector3.UP}, 2) != 0, "hinge")
	T.ok(w.constraints.add("thruster", a.pid, 0, {"pos": Vector3(0, 0.4, 0), "dir": Vector3.UP}, 2) != 0, "thruster")
	T.ok(lm.upload_code(lm.gadgets[chip.pid], CODE) == "", "chip code compiles")
	T.ok(lm.add_wire(btn.pid, "Out", chip.pid, "Press", -1) == "" and lm.add_wire(chip.pid, "Light", lamp.pid, "On", -1) == "", "wires")
	for x in 3:
		for z in 2: w.voxels.set_block(Vector3i(70 + x, 1, 60 + z), Registry.block_id("stone"), 0)
	w.voxels.set_block(Vector3i(70, 2, 60), Registry.block_id("planks"), 0)

func _blueprints() -> void:
	_build()
	var r := Blueprint.capture(w, pids, Vector3i(70, 1, 60), Vector3i(72, 2, 61), 2)
	T.ok(r.ok, "capture: " + str(r.get("text")))
	var bp: Dictionary = r.bp
	T.ok(bp.props.size() == 6 and bp.cons.size() == 4 and bp.wires.size() == 2 and bp.box.n == 7, "capture holds 6 props, 4 joints, 2 wires, 7 blocks: " + Blueprint.summary(bp))
	var bytes := Blueprint.encode(bp)
	T.ok(bytes.size() < 4000, "a small contraption is %d bytes" % bytes.size())
	var back := Blueprint.parse(bytes)
	T.ok(back.ok and Blueprint.summary(back.bp) == Blueprint.summary(bp), "parse gives the same blueprint")
	T.ok(back.bp.props[4].l.code == CODE, "chip code survives")
	var code := Blueprint.to_code(bytes)
	T.ok(code.begins_with("BYB1:") and Blueprint.from_code("hello " + code + " thanks") == bytes, "text code round trip, even inside other text")
	T.ok(Blueprint.from_code("no code here").is_empty(), "text without a code is refused")
	var nothing := Blueprint.capture(w, [], Blueprint.NO_BOX[0], Blueprint.NO_BOX[1], 2)
	T.ok(not nothing.ok, "an empty selection copies nothing")
	var big := Blueprint.capture(w, [], Vector3i(0, 0, 0), Vector3i(60, 5, 5), 2)
	T.ok(not big.ok, "a box over %d blocks on a side is refused: %s" % [Blueprint.MAX_BOX, big.get("text")])
	var th: Image = await BlueprintThumb.render(self, bp)
	T.ok(th == null, "no thumbnail is drawn without a renderer")

func _json_bytes(d: Dictionary) -> PackedByteArray: return Blueprint.pack(JSON.stringify(d).to_utf8_buffer())

func _hostile() -> void:
	var good := Blueprint.encode(Blueprint.capture(w, pids, Vector3i(70, 1, 60), Vector3i(72, 2, 61), 2).bp)
	T.ok(not Blueprint.parse(PackedByteArray()).ok and not Blueprint.parse(PackedByteArray([1, 2, 3, 4, 5, 6])).ok, "garbage is refused")
	T.ok(not Blueprint.parse(good.slice(0, good.size() / 2)).ok, "a cut-off file is refused")
	var d: Dictionary = Blueprint.unpack(good)
	var unknown: Dictionary = d.duplicate(true); unknown.props[0].d = "nope_not_a_prop"
	T.ok(not Blueprint.parse(_json_bytes(unknown)).ok, "an unknown prop is refused")
	var nan: Dictionary = d.duplicate(true); nan.props[0].x[0] = 1.0e30
	T.ok(Blueprint.parse(_json_bytes(nan)).ok == false, "a position out of range is refused")
	var many: Dictionary = d.duplicate(true)
	for i in Blueprint.MAX_PROPS + 1: many.props.append(many.props[0].duplicate(true))
	T.ok(not Blueprint.parse(_json_bytes(many)).ok, "too many props is refused")
	var badcon: Dictionary = d.duplicate(true); badcon.cons[0].a = 99
	T.ok(not Blueprint.parse(_json_bytes(badcon)).ok, "a joint to a missing prop is refused")
	var badcon2: Dictionary = d.duplicate(true); badcon2.cons[0].k = "teleport"
	T.ok(not Blueprint.parse(_json_bytes(badcon2)).ok, "an unknown joint kind is refused")
	var badwire: Dictionary = d.duplicate(true); badwire.wires[0][0] = 40
	T.ok(not Blueprint.parse(_json_bytes(badwire)).ok, "a wire to a missing prop is refused")
	var longcode: Dictionary = d.duplicate(true); longcode.props[4].l.code = "x".repeat(Blueprint.MAX_CODE + 1)
	T.ok(not Blueprint.parse(_json_bytes(longcode)).ok, "a chip over the length limit is refused")
	var badbox: Dictionary = d.duplicate(true); badbox.box.pal = ["stone", "no_such_block"]
	T.ok(not Blueprint.parse(_json_bytes(badbox)).ok, "an unknown block is refused")
	var boxsize: Dictionary = d.duplicate(true); boxsize.box.s = [1000, 1000, 1000]
	T.ok(not Blueprint.parse(_json_bytes(boxsize)).ok, "a huge box is refused")
	var wrongver: Dictionary = d.duplicate(true); wrongver.v = 9
	T.ok(not Blueprint.parse(_json_bytes(wrongver)).ok, "another version is refused")
	var extra: Dictionary = d.duplicate(true); extra.props[0]["evil"] = "x"; extra["rm_rf"] = true
	var ex := Blueprint.parse(_json_bytes(extra))
	T.ok(ex.ok and not ex.bp.props[0].has("evil") and not ex.bp.has("rm_rf"), "unknown fields are dropped, not passed on")
	var seed := 1234
	var rng := RandomNumberGenerator.new(); rng.seed = seed
	var survived := 0
	for i in 60:   # flip random bytes of the packed file: must never crash, and parse() must always answer
		var m := good.duplicate()
		for k in 3: m[rng.randi() % m.size()] = rng.randi() % 256
		var pr := Blueprint.parse(m)
		if pr.has("ok"): survived += 1
	T.ok(survived == 60, "60 damaged files all gave an answer")

func _chunks(bytes: PackedByteArray) -> Array:
	var out := []
	for i in range(0, bytes.size(), ShareManager.CHUNK): out.append(bytes.slice(i, i + ShareManager.CHUNK))
	return out

func _upload(peer: int, kind: String, token: int, bytes: PackedByteArray) -> void:
	var parts := _chunks(bytes)
	for i in parts.size(): sm._sv_up(peer, [kind, token, i, parts.size(), parts[i]])

func _paste() -> void:
	var bp: Dictionary = Blueprint.capture(w, pids, Vector3i(70, 1, 60), Vector3i(72, 2, 61), 2).bp
	var bytes := Blueprint.encode(bp)
	# remove the originals so only the paste is left to count
	for pid in pids: w.props.remove(pid)
	for x in 3:
		for z in 2:
			for y in 2: w.voxels.set_block(Vector3i(70 + x, 1 + y, 60 + z), 0, 0)
	T.ok(w.props.props.is_empty() and w.constraints.cons.is_empty() and lm.wires.is_empty(), "the originals are gone")
	_upload(2, "bp", 11, bytes)
	T.ok(sm._kept.get(2, {}).has(11), "the server kept the upload")
	var at := Vector3(64, 1.0, 60)
	sm._sv_paste(2, [11, at, 0.0, false])
	await get_tree().create_timer(0.3).timeout
	T.ok(w.props.props.size() == 6 and w.props.count_for(2) == 6, "paste made 6 props owned by the sender (%d)" % w.props.props.size())
	T.ok(w.constraints.cons.size() == 4 and lm.wires.size() == 2, "paste made the joints and wires (%d, %d)" % [w.constraints.cons.size(), lm.wires.size()])
	var placed := Blueprint.block_cells(bp, at, 0.0)
	var good := not placed.is_empty()
	for c: Array in placed: if w.voxels.get_block(c[0]) != Registry.block_id(str(c[1])): good = false
	T.ok(good and placed.size() == 7, "paste placed its 7 blocks")
	var chip: Gadget = null
	for g: Gadget in lm.gadgets.values(): if g.kind == "chip": chip = g
	T.ok(chip != null and chip.state == Gadget.S_STOPPED and chip.pending_approval and not chip.trusted and chip.author_uid == "", "chip is stopped, waiting, untrusted")
	T.ok(chip.out_ports.size() == 1 and lm.wires.size() == 2, "its ports are known so the wires hold")
	sm._sv_chip_ok(3, [sm._pack([chip.pid]), true])
	T.ok(chip.state == Gadget.S_STOPPED, "somebody else cannot start the chip")
	sm._sv_chip_ok(2, [sm._pack([chip.pid]), true])
	T.ok(chip.state == Gadget.S_RUN and not chip.trusted and not chip.vm.globals.has("game"), "its owner starts it: runs without the game API")
	# a second paste, turned 90 degrees, must land where the rotation says
	var before := w.props.props.size()
	sm._sv_paste(2, [11, Vector3(64, 1.0, 50), PI / 2.0, false])
	await get_tree().create_timer(0.2).timeout
	T.ok(w.props.props.size() == before + 6, "paste again, rotated")
	var cells := Blueprint.block_cells(bp, Vector3(64, 1.0, 50), PI / 2.0)
	var all_there := not cells.is_empty()
	for c: Array in cells: if w.voxels.get_block(c[0]) != Registry.block_id(str(c[1])): all_there = false
	T.ok(all_there, "rotated blocks are where block_cells says (%d cells)" % cells.size())
	var planks: Vector3i = Vector3i.ZERO
	for c: Array in cells: if c[1] == "planks": planks = c[0]
	T.ok(w.voxels.get_block(planks) == Registry.block_id("planks") and planks.y == 1 + int(bp.box.o[1]) + 1, "the planks block kept its height (%s)" % planks)
	# undo takes the second paste away again
	w.props._sv_undo(2, [])
	await get_tree().create_timer(0.2).timeout
	T.ok(w.props.props.size() == before, "undo removes the last paste (%d)" % w.props.props.size())
	T.ok(w.voxels.get_block(planks) == 0, "undo removes its blocks too")
	# pasting over an occupied spot skips blocks but not props
	var r := Blueprint.paste(w, bp, 2, at, 0.0)
	T.ok(r.ok and r.blocks == 0 and r.pids.size() == 6, "blocks are not placed over blocks that are there, the props still are")
	sm.undo_paste({"pids": r.pids, "cells": r.cells}); w.props._sv_undo(2, [])   # r was a direct call (no undo entry); the first paste is still on the stack
	var first: Vector3i = Blueprint.block_cells(bp, at, 0.0)[0][0]
	for c: Array in Blueprint.block_cells(bp, at, 0.0): w.voxels.set_block(c[0], 0, 0)
	w.voxels.set_block(first, Registry.block_id("sand"), 0)   # something else in the way of one cell
	var r3 := Blueprint.paste(w, bp, 2, at, 0.0)
	T.ok(r3.ok and "skipped" in r3.text and r3.blocks == 6, "a block of another kind in the way is left alone and reported: " + r3.text)
	sm.undo_paste({"pids": r3.pids, "cells": r3.cells}); w.voxels.set_block(first, 0, 0)
	# server refuses a token it does not have, and absurd distances
	sm._sv_paste(2, [999, at, 0.0, false])
	var far := w.props.props.size()
	sm._sv_paste(2, [11, Vector3(64, 1, 160), 0.0, false])
	T.ok(w.props.props.size() == far, "a paste far from the player is refused")

func _limits_and_ownership() -> void:
	var bp: Dictionary = Blueprint.parse(sm._kept[2][11].bytes).bp
	var fit := Blueprint.paste(w, bp, 2, Vector3(80, 1.0, 80), 0.0)
	T.ok(fit.ok, "a paste that fits works: " + fit.text)
	T.ok(Blueprint.paste(w, bp, 2, Vector3(85, 1.0, 85), 0.0).ok, "and a second one (12 of 14 props used)")
	var left := w.mode.max_props() - w.props.count_for(2)
	var r := Blueprint.paste(w, bp, 2, Vector3(90, 1.0, 90), 0.0)
	T.ok(not r.ok and "Not enough room" in r.text, "the prop cap is respected (%d left): %s" % [left, r.text])
	T.ok(Blueprint.paste(w, bp, 99, Vector3(80, 1.0, 80), 0.0).ok == false, "a player who is not in the game cannot paste")
	var other := Blueprint.capture(w, w.props.props.keys(), Blueprint.NO_BOX[0], Blueprint.NO_BOX[1], 3)
	T.ok(not other.ok, "a player cannot copy other players' props")
	w.props.clear_owned_by(2)
	T.ok(w.props.props.is_empty() and lm.wires.is_empty() and w.constraints.cons.is_empty(), "clean up")

func _more_rules() -> void:
	var koth := CartLibrary.find("koth")
	T.ok(not Blueprint.paste(w, koth.bp, 2, Vector3(64, 1, 60), 0.0).ok, "a player cannot paste cartridge data (fixed positions)")
	# the game itself may rebuild ground: a stone block over grass, but never bedrock
	w.voxels.set_block(Vector3i(100, 5, 100), Registry.block_id("grass"), 0)
	var bp := {"v": 1, "name": "", "author": "", "abs": true, "props": [], "cons": [], "wires": [], "box": {"o": [100, 5, 100], "s": [2, 1, 1], "pal": ["stone", "bedrock"], "d": ""}}
	var raw := PackedByteArray([1, 2]); bp.box["d"] = Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_GZIP)); bp.box["n"] = 2
	var r := Blueprint.paste(w, bp, 0, Vector3.ZERO, 0.0)
	T.ok(r.ok and w.voxels.get_block(Vector3i(100, 5, 100)) == Registry.block_id("stone"), "a cartridge can replace ground blocks: " + r.text)
	w.voxels.set_block(Vector3i(101, 5, 100), Registry.block_id("bedrock"), 0)
	var r2 := Blueprint.paste(w, bp, 0, Vector3.ZERO, 0.0)
	T.ok(r2.ok and w.voxels.get_block(Vector3i(101, 5, 100)) == Registry.block_id("bedrock"), "but never bedrock")
	for x in 2: w.voxels.set_block(Vector3i(100 + x, 5, 100), 0, 0)
	# a block blueprint turned by a strange angle snaps to a quarter turn
	var small := Blueprint.capture(w, [], Vector3i(70, 1, 60), Vector3i(71, 1, 60), 2)
	for x in 2: w.voxels.set_block(Vector3i(70 + x, 1, 60), Registry.block_id("stone"), 0)
	small = Blueprint.capture(w, [], Vector3i(70, 1, 60), Vector3i(71, 1, 60), 2)
	var pr := Blueprint.paste(w, small.bp, 2, Vector3(64.5, 1.0, 40.5), 0.7)
	var cells := Blueprint.block_cells(small.bp, Vector3(64.5, 1.0, 40.5), roundf(0.7 / (PI / 2.0)) * (PI / 2.0))
	T.ok(pr.ok and w.voxels.get_block(cells[0][0]) != 0 and w.voxels.get_block(cells[1][0]) != 0, "block pastes snap to quarter turns")
	w.props._sv_undo(2, []); for x in 2: w.voxels.set_block(Vector3i(70 + x, 1, 60), 0, 0)

func _regressions() -> void:
	# a hand-made blueprint with a vehicle is refused when read and when pasted
	var xs := [64.0, 1.0, 60.0, 0.0, 0.0, 0.0, 1.0]
	var veh := {"v": 1, "props": [{"d": "vehicle_car_hatchback", "x": xs, "f": 0, "t": 0}], "cons": [], "wires": []}
	T.ok(not Blueprint.normalize(veh).ok, "a blueprint with a vehicle is refused")
	var vbp := {"v": 1, "name": "", "author": "", "abs": false, "props": [{"d": "vehicle_car_hatchback", "x": xs, "f": 0, "t": 0}], "cons": [], "wires": []}
	T.ok(not Blueprint.paste(w, vbp, 2, Vector3(64, 1, 60), 0.0).ok and w.props.props.is_empty(), "pasting a vehicle is refused too")
	# frozen welded props keep their weld and the message tells the truth
	var a := _spawn("proto_box_a", Vector3(60, 1.0, 64)); var b := _spawn("proto_box_a", Vector3(61, 1.0, 64))
	w.constraints.add("weld", a.pid, b.pid, {}, 2)
	w.props.set_user_frozen(a, true); w.props.set_user_frozen(b, true)
	var cap := Blueprint.capture(w, [a.pid, b.pid], Blueprint.NO_BOX[0], Blueprint.NO_BOX[1], 2)
	w.props.clear_owned_by(2)
	var r := Blueprint.paste(w, cap.bp, 2, Vector3(64, 1, 60), 0.0)
	T.ok(r.ok and r.cids.size() == 1 and "1 joint" in r.text, "a frozen welded paste keeps its weld: " + r.text)
	var allfrozen := true
	for pid: int in r.pids: allfrozen = allfrozen and w.props.get_prop(pid).user_frozen
	T.ok(allfrozen, "and the props are frozen")
	w.props.clear_owned_by(2)
	# a huge block paste is refused for players
	var n := Blueprint.MAX_PEER_CELLS + 100
	var side := 20
	var data := PackedByteArray(); data.resize(side * side * 20); data.fill(1)
	var big := {"v": 1, "name": "", "author": "", "abs": false, "props": [], "cons": [], "wires": [], "box": {"o": [-10, 0, -10], "s": [side, 20, side], "pal": ["stone"], "d": Marshalls.raw_to_base64(data.compress(FileAccess.COMPRESSION_GZIP)), "n": data.size()}}
	T.ok(n > 0 and not Blueprint.paste(w, big, 2, Vector3(64.5, 1, 60.5), 0.0).ok, "a paste of 8000 blocks is refused for a player")

func _offers() -> void:
	var bp := Blueprint.capture(w, [], Vector3i(70, 1, 60), Vector3i(71, 1, 60), 2)
	for x in 2: w.voxels.set_block(Vector3i(70 + x, 1, 60), Registry.block_id("stone"), 0)
	bp = Blueprint.capture(w, [], Vector3i(70, 1, 60), Vector3i(71, 1, 60), 2)
	var bytes := Blueprint.encode(bp.bp)
	_upload(2, "bp", 21, bytes)
	sm._sv_share(2, [21, 3, "bp", "Two blocks"])
	T.ok(sm._offers.size() == 1, "an offer is waiting for player 3")
	var id: int = sm._offers.keys()[0]
	sm._sv_answer(2, [id, true])
	T.ok(sm._offers.size() == 1 and sm._sendq.is_empty(), "the sender cannot accept their own offer")
	sm._sv_answer(3, [id, true])
	T.ok(sm._offers.is_empty() and sm._sendq.size() == 1 and sm._sendq[0].peer == 3 and sm._sendq[0].kind == "offer", "player 3 accepts: the file is queued for them")
	var got := PackedByteArray()
	for part: PackedByteArray in sm._sendq[0].parts: got.append_array(part)
	T.ok(got == bytes and Blueprint.parse(got).ok, "the bytes that arrive are the bytes that were offered")
	sm._sendq.clear()
	sm._sv_share(2, [21, 2, "bp", "Self"])
	T.ok(sm._offers.is_empty(), "no offers to yourself")
	sm._sv_share(2, [21, 3, "bp", "Again"])
	var id2: int = sm._offers.keys()[0]
	sm._sv_answer(3, [id2, false])
	T.ok(sm._offers.is_empty() and sm._sendq.is_empty(), "declined: nothing is sent")
	for k in 4:   # a player cannot be flooded: at most 3 offers wait for them, one per sender
		var q := PlayerInfo.new(); q.id = 10 + k; q.name = "S%d" % k; q.ready = true; q.alive = true; Game.players[q.id] = q
		_upload(q.id, "bp", 5, bytes)
		sm._sv_share(q.id, [5, 3, "bp", "Spam"])
	T.ok(sm._offers.size() == 3, "only 3 offers wait for one player (%d)" % sm._offers.size())
	sm._offers.clear()
	for k in 4: Game.players.erase(10 + k)
	for x in 2: w.voxels.set_block(Vector3i(70 + x, 1, 60), 0, 0)

func _cartridges() -> void:
	var all := CartLibrary.all(true)
	var slugs := all.map(func(c: Cartridge): return c.slug)
	T.ok("koth" in slugs and "hot_potato" in slugs, "both example cartridges are found: %s" % [slugs])
	var in_vote := {}
	var real_map := Game.map_id
	Game.map_id = "flatgrass"   # the vote labels need a map that is listed (the test world is the empty "void")
	for i in 60:
		w.mode._make_vote()
		for o: Array in w.mode.vote_options: in_vote[o[1]] = o[2]
	Game.map_id = real_map
	T.ok(not in_vote.keys().any(func(k: String) -> bool: return k.begins_with("cart:")), "cartridges are not in the end-of-round vote (front and second row only): %s" % [in_vote.keys()])
	var koth := CartLibrary.find("koth")
	T.ok(koth != null and koth.builtin and CartLibrary.approved(koth) and koth.map == "flatgrass" and koth.bp.abs, "King of the Hill is built in and approved")
	T.ok(Blueprint.chip_lines(koth.bp).size() == 1 and koth.chip_report().contains("game API"), "the approval text names the chip and the game API")
	T.ok("cart:koth" in Registry.modes_for("flatgrass") and "cart:koth" not in Registry.modes_for("arena"), "the host dialog list gets cartridges for their map only")
	T.ok(Registry.maps_for("cart:hot_potato") == ["flatgrass"], "maps_for a cartridge is its map")
	var m := Registry.new_mode("cart:hot_potato")
	T.ok(m is CartMode and m.title() == "Hot Potato" and m.min_players() == 2 and not m.uses_teams(), "the mode object reads the cartridge")
	m.free()
	# a cartridge from outside: kept, not approved, never in the vote
	var doc := Cartridge.document({"title": "Outside Game", "desc": "from a friend", "author": "Friend", "map": "arena", "min": 1, "max": 4, "loadout": ["weapon:blaster", "tool:nonsense"]}, koth.bp)
	var recv := CartLibrary.save_received(Cartridge.encode(doc), "outside")
	T.ok(recv.ok, "a received cartridge is stored")
	var outside: Cartridge = recv.cart
	made_files.append(outside.path)
	T.ok(outside.loadout == ["weapon:blaster"] and not CartLibrary.approved(outside), "unknown loadout items are dropped, and it is not approved")
	T.ok("cart:outside" not in CartLibrary.vote_modes() and "cart:koth" in CartLibrary.vote_modes(), "only approved cartridges can be voted for")
	T.ok("cart:outside" in Registry.modes_for("arena"), "but it is listed on the host screen so the host can approve it")
	Game.players[2].admin = true
	var msg := CartCommands.run(sm, Game.players[2], PackedStringArray(["play", "outside"]))
	Game.players[2].admin = false
	T.ok("needs approval" in msg, "playing an unapproved cartridge is refused: " + msg.substr(0, 40))
	CartLibrary.approve(outside)
	T.ok(CartLibrary.approved(outside) and "cart:outside" in CartLibrary.vote_modes(), "after approval it is in the vote")
	CartLibrary.revoke(outside)
	T.ok(not CartLibrary.approved(outside), "approval can be taken back")
	var tweaked := doc.duplicate(true); tweaked.title = "Outside Game"; tweaked.desc = "changed"
	var recv2 := CartLibrary.save_received(Cartridge.encode(tweaked), "outside")
	made_files.append((recv2.cart as Cartridge).path)
	CartLibrary.approve(outside)
	T.ok(not CartLibrary.approved(recv2.cart), "approval belongs to the exact file: an edited copy is not approved")
	CartLibrary.revoke(outside)
	T.ok(not Cartridge.parse(PackedByteArray([0x7b, 0x7d, 0x7d])).ok and not Cartridge.parse(Blueprint.encode(koth.bp)).ok, "a blueprint or junk is not a cartridge")
	var own := CartLibrary.save_own(Cartridge.document({"title": "Made Here", "map": "flatgrass"}, koth.bp), "Made Here")
	T.ok(own.ok and CartLibrary.approved(own.cart), "a cartridge made on this computer is approved at once")
	made_files.append(own.path)
	var listing := sm.chat_command(Game.players[2], "/cartridges")
	T.ok(listing and CartCommands.list_text().contains("hot_potato"), "/cartridges lists them")
	T.ok(sm.chat_command(Game.players[2], "/share") and sm.chat_command(Game.players[2], "/xray"), "/share and /xray are ours")
	T.ok(not sm.chat_command(Game.players[2], "/kick"), "other commands pass through")

func _world_home() -> void:
	w.props.spawn("proto_box_a", Transform3D(Basis(), Vector3(50, 2, 50)), 0, true)
	var chipp := _spawn("gadget_chip", Vector3(52, 2, 50), 2)
	lm.upload_code(lm.gadgets[chipp.pid], CODE)
	var pkg := sm.world_package()
	T.ok(pkg.size() > 100, "the world packs to %d KB" % (pkg.size() / 1024))
	var raw := Blueprint.unpack_raw(pkg, WorldHome.MAX_BYTES * 2)
	var v: Dictionary = bytes_to_var(raw)
	var props: Array = bytes_to_var(v.props)
	var leaked := false
	for e: Variant in props: if e is Dictionary and e.get("logic") is Dictionary and (e.logic as Dictionary).has("author"): leaked = true
	T.ok(not leaked, "no author id leaves the server inside the copy")
	var r := WorldHome.store(pkg, "Test server")
	T.ok(r.ok, "the guest side stores it: " + str(r.get("error")))
	var dir: String = Game.services.save_dir()
	for ext in [".blocks", ".props", ".meta"]: made_files.append(dir.path_join(r.slug + ext))
	T.ok(FileAccess.file_exists(dir.path_join(r.slug + ".props")) and not FileAccess.file_exists(dir.path_join(r.slug + ".sig")), "saved without a signature, so its chips are foreign")
	T.ok(WorldHome.copies().any(func(c: Dictionary): return c.slug == r.slug), "the host screen can list it")
	T.ok(not WorldHome.store(PackedByteArray([1, 2, 3]), "x").ok, "a damaged world file is refused")
	var base := dir.path_join(r.slug)
	T.ok(not Game.services.save_is_ours(base, FileAccess.get_file_as_bytes(base + ".props")), "the game treats the copy as made elsewhere")
	# ask-and-approve: the host answer path
	sm._wh[3] = Time.get_ticks_msec()
	sm._sv_wh_answer(3, [3, true])   # player 3 is not a host: ignored
	T.ok(sm._sendq.is_empty() and sm._wh.has(3), "a guest cannot approve their own copy")
	Game.players[2].admin = true
	sm._sv_wh_answer(2, [3, true])
	T.ok(sm._sendq.size() == 1 and sm._sendq[0].kind == "world" and not sm._wh.has(3), "an admin approves: the world is queued for the guest")
	sm._sendq.clear()
	Game.players[2].admin = false

func _hud_xray() -> void:
	# the HUD text and timer of a chip are panels of that chip now (scriptui/): a line for all, a line for one player, the timer in the score slot
	var hc := _spawn("gadget_chip", Vector3(39, 2, 40))
	var hg: Gadget = lm.gadgets[hc.pid]
	var hub := lm.sui
	hub.hud_line(hg, "a", "Hello")
	hub.hud_line(hg, "b", "Only for 3", 3)
	hub.hud_timer(hg, 30.0, "Fuse")
	var hp := hub.panel_of(hg, "_hud")
	var tp := hub.panel_of(hg, "_timer")
	T.ok(hub.value_for(hp, "a", 2) == "Hello" and hub.value_for(hp, "a", 3) == "Hello" and hub.value_for(hp, "b", 2) == "" and hub.value_for(hp, "b", 3) == "Only for 3", "HUD lines, per player")
	T.ok(tp.slot == "score" and hub.value_for(tp, "t", 2)[0] == 30.0 and hub.opts_for(tp, "t", 2).label == "Fuse" and hub.opts_for(tp, "t", 2).visible, "the timer, in the score slot")
	hub.hud_line(hg, "a", "")
	T.ok(hub.value_for(hp, "a", 2) == "", "empty text removes a line")
	for i in 12: hub.hud_line(hg, "k%d" % i, "x")
	T.ok(hp.elems.size() <= 8, "at most 8 HUD lines (%d)" % hp.elems.size())
	hub.hud_timer(hg, -1.0, "")
	T.ok(not hub.opts_for(tp, "t", 2).visible, "timer cleared")
	lm.sui.drop_chip(hg.pid)
	T.ok(not hub.panels.has(hg.pid), "and a chip that goes takes its lines with it")
	var a := _spawn("gadget_button", Vector3(40, 2, 40)); var c := _spawn("gadget_chip", Vector3(41, 2, 40)); var l := _spawn("gadget_lamp", Vector3(42, 2, 40))
	lm.upload_code(lm.gadgets[c.pid], CODE)
	lm.add_wire(a.pid, "Out", c.pid, "Press", -1); lm.add_wire(c.pid, "Light", l.pid, "On", -1)
	sm._sv_xray_sub(2, [true])
	T.ok(sm._xray.has(2), "x-ray subscribed")
	lm.press(lm.gadgets[a.pid], 0.2)
	await get_tree().create_timer(0.4).timeout
	var chip: Gadget = lm.gadgets[c.pid]
	T.ok(chip.scratch.has("last_ev") and str(chip.scratch.last_ev[0]).begins_with("on_input"), "the chip remembers its last event: %s" % [chip.scratch.get("last_ev")])
	sm._send_xray()
	T.ok(not sm._xray[2].is_empty(), "x-ray values were prepared for the subscriber")
	T.ok(ShareManager.fmt_value(1.0) == "1" and ShareManager.fmt_value(0.5) == "0.50" and ShareManager.fmt_value(Vector3(1, 2, 3)) == "(1.0 2.0 3.0)", "values print short")
	sm._sv_xray_sub(2, [false])
	T.ok(not sm._xray.has(2), "x-ray off")
