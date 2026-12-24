extends Node
## Pictures of everything L2 added, through ./gd shot (rendered on an invisible desktop):
##   ./gd shot 90 -- --host --port=31150 --no-save --map=flatgrass --test=res://tests/l2_shot.gd --shots=<folder>
## Selection, the workshop, the held blueprint, the paste ghost, the chip question, the x-ray, a block box, and two cartridges running.
var dir := ""
var ok := true
var w: World
var sc: BuildShareClient

func _ready() -> void:
	dir = Config.args.get("shots", ProjectSettings.globalize_path("res://").path_join("../deliver"))
	DirAccess.make_dir_recursive_absolute(dir)
	get_tree().create_timer(85.0).timeout.connect(func(): print("[l2s] FAIL timeout"); get_tree().quit(1))
	await _wait(4.0)
	w = Game.world; sc = w.share.client
	if Game.me() == null or sc == null: print("[l2s] FAIL no player"); get_tree().quit(1); return
	for e in sc.lib.list(): sc.lib.delete(e.slug)
	await _contraption_tour()
	for e in sc.lib.list(): sc.lib.delete(e.slug)
	await _cartridges()
	print("[l2s] ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("l2_%s.png" % n))
	print("[l2s] shot ", n)

func _check(c: bool, msg: String) -> void:
	print("[l2s] ", "ok   " if c else "FAIL ", msg); ok = ok and c

func _face(pos: Vector3, yaw: float) -> void:
	w.players.teleport(Game.me(), Transform3D(Basis(Vector3.UP, yaw), pos))

func _aim_at(target: Vector3) -> void:
	var eye := w.players.eye(Game.me())
	sc.handler.aim_override = {"from": eye, "dir": (target - eye).normalized()}

func _contraption_tour() -> void:
	for x in range(70, 79):
		for z in range(55, 62): w.voxels.set_block(Vector3i(x, 16, z), Registry.block_id("concrete"), 0)
	_face(Vector3(74, 17, 50.5), PI)
	await _wait(1.0)
	var lm := w.logic
	# a little buggy: a pallet on four barrels, with a chip, a button and two lamps on top
	var wheels := []
	for x in [-0.8, 0.8]:
		for z in [-0.6, 0.6]:
			wheels.append(w.props.spawn("proto_barrel_a", Transform3D(Basis(), Vector3(74 + x, 17.6, 58 + z)), 1, false))
	var chassis := w.props.spawn("proto_pallet_large", Transform3D(Basis(), Vector3(74, 18.4, 58)), 1, false)
	await _wait(2.5)
	for wh: Prop in wheels: w.constraints.add("weld", chassis.pid, wh.pid, {}, 1)
	for pr: Prop in wheels + [chassis]: w.props.set_user_frozen(pr, true)
	var top := chassis.global_position + Vector3(0, 0.12 + Registry.prop_size("proto_pallet_large").y * 0.5, 0)
	var btn := w.props.spawn("gadget_button", Transform3D(Basis(), top + Vector3(-0.3, 0.12, -0.3)), 1, true)
	var chip := w.props.spawn("gadget_chip", Transform3D(Basis(), top + Vector3(0.3, 0.07, -0.3)), 1, true)
	var lamp_a := w.props.spawn("gadget_lamp", Transform3D(Basis(), top + Vector3(-0.6, 0.29, 0.3)), 1, true)
	var lamp_b := w.props.spawn("gadget_lamp", Transform3D(Basis(), top + Vector3(0.6, 0.29, 0.3)), 1, true)
	var code := "--@inputs Press\n--@outputs Light\n-- Blink the lamps with every press.\nstate.n = state.n or 0\nfunction on_input(name, value)\n  if value > 0 then\n    state.n = state.n + 1\n    outputs.Light = state.n % 2\n  end\nend\n"
	lm.upload_code(lm.gadgets[chip.pid], code)
	lm.add_wire(btn.pid, "Out", chip.pid, "Press", -1); lm.add_wire(chip.pid, "Light", lamp_a.pid, "On", -1); lm.add_wire(chip.pid, "Light", lamp_b.pid, "On", -1)
	await _wait(3.0)
	Game.set_slot(0, "tool:blueprint"); Game.select(0)
	await _wait(0.6)
	var h := sc.handler
	_aim_at(chassis.global_position)
	await _wait(0.4)
	h.primary(true)
	await _wait(0.5)
	_aim_at(btn.global_position)
	await _wait(0.3)
	h.primary(true)
	await _wait(0.9)
	_check(sc.selected.size() == 9, "two clicks selected the buggy and the wired gadgets (%d props)" % sc.selected.size())
	await _snap("select")
	# the workshop with a selection, then a copy in hand
	sc.panel.open_tab("blueprints")
	await _wait(0.5)
	await _snap("panel_selection")
	sc.panel._copy()
	await _wait(1.0)
	_check(sc.has_clip(), "the copy arrived")
	sc.panel.open_tab("blueprints")
	await _wait(0.4)
	sc.panel._name_edit.text = "Blinking buggy"
	await sc.panel._save_clip()
	await _wait(0.6)
	_check(sc.lib.list().size() == 1 and sc.lib.list()[0].thumb != null, "saved with a thumbnail")
	await _snap("panel_library")
	# paste ghost
	sc.panel._paste_clip()
	await _wait(0.4)
	h.aim_override = {}
	_face(Vector3(74, 17, 46), PI)
	await _wait(0.5)
	var eye := w.players.eye(Game.me())
	h.aim_override = {"from": eye, "dir": (Vector3(66, 16, 55) - eye).normalized()}
	h.yaw = PI / 4.0
	await _wait(0.5)
	await _snap("ghost")
	h.primary(true)
	await _wait(1.2)
	_check(w.props.props.size() == 18, "pasted a second buggy (%d props)" % w.props.props.size())
	_check(sc.popups._open, "the chip question is open")
	await _snap("chip_card")
	sc.popups._answer(true)
	await _wait(0.6)
	h.disarm()
	h.aim_override = {}
	# x-ray
	sc.set_xray(true)
	await _wait(0.5)
	lm.press(lm.gadgets[btn.pid], 0.2)
	await _wait(0.18)
	await _snap("xray_pulse")
	_face(Vector3(74, 17, 54.5), PI)
	await _wait(0.8)
	lm.press(lm.gadgets[btn.pid], 0.2)
	await _wait(0.2)
	await _snap("xray")
	sc.set_xray(false)
	# a box of blocks
	for x in 4:
		for z in 3: w.voxels.set_block(Vector3i(82 + x, 16, 52 + z), Registry.block_id("brick"), 0)
	for y in 3: w.voxels.set_block(Vector3i(82, 17 + y, 52), Registry.block_id("planks"), 0)
	await _wait(1.0)
	h.reload(true)
	await _wait(0.2)
	_aim_at(Vector3(82.5, 16.5, 52.5))
	await _wait(0.4)
	h.primary(true)
	_aim_at(Vector3(85.5, 16.5, 54.5))
	await _wait(0.4)
	h.primary(true)
	await _wait(0.5)
	_check(sc.has_box(), "a block box is selected (%s .. %s)" % [sc.box_min, sc.box_max])
	h.aim_override = {}
	await _snap("blocks_box")
	sc.panel.open_tab("cartridges")
	await _wait(0.5)
	await _snap("panel_cartridges")
	sc.panel.open_tab("world")
	await _wait(0.5)
	await _snap("panel_world")
	sc.panel.close()

func _cartridges() -> void:
	Game.change_session("flatgrass", "cart:koth")
	await _wait(6.0)
	w = Game.world
	_face(Vector3(64, 16, 44), PI)
	await _wait(1.0)
	w.players.teleport(Game.me(), Transform3D(Basis(Vector3.UP, PI), Vector3(64, 19.1, 64)))
	await _wait(8.0)
	_check(Game.me().score >= 2, "King of the Hill: points for standing on the hill (%d)" % Game.me().score)
	w.players.teleport(Game.me(), Transform3D(Basis(Vector3.UP, 0.0), Vector3(64, 16, 84)))
	await _wait(1.5)
	await _snap("koth")
	Game.change_session("flatgrass", "cart:hot_potato")
	await _wait(5.0)
	w = Game.world
	_face(Vector3(64, 16, 54), PI)
	await _wait(1.0)
	await _snap("hot_potato_wait")
	var p := Game.me()
	_check(w.mode is CartMode, "hot potato is loaded")
	# a second player is needed for a round: add a fake one so the chip's round starts for the picture
	var bot := PlayerInfo.new(); bot.id = 777; bot.name = "Dummy"; bot.ready = true; bot.alive = true; bot.position = Vector3(70, 16, 70); bot.uid = "dummy"
	Game.players[777] = bot
	await _wait(9.0)
	await _snap("hot_potato")
	_check(p != null, "done")
