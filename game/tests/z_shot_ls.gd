extends Node
## Screenshots of Last Stand in the Bunker. ./gd shot 100 -- --host --no-save --port=26312 --map=bunker --mode=laststand --rule-scale=0.2 --test=res://tests/z_shot_ls.gd
var mode: Node

func _ready() -> void:
	get_tree().create_timer(95.0).timeout.connect(func(): print("[test] FAIL shot timeout"); get_tree().quit(1))
	_run()

func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_zls_%s.png" % name)
	print("[shot] saved ", name)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _at(c: LocalController, pos: Vector3, yaw: float, pitch: float) -> void:
	var me := Game.me()
	Game.world.players.teleport(me, Transform3D(Basis.from_euler(Vector3(0, yaw, 0)), pos))
	c.bot = {"yaw": yaw, "pitch": pitch}

func _run() -> void:
	var w: World
	while true:
		await _wait(0.5)
		w = Game.world
		if w != null and w.players.local != null and Game.me() != null and Game.me().alive: break
	mode = w.mode
	var c := w.players.local
	var bots := ZBots.new(mode); add_child(bots); bots.add(2); bots.shop = false
	mode.points[Game.me().id] = 3000.0
	await _wait(2.0)
	_at(c, Vector3(64, 10.1, 77), 0.0, -0.05)            # in the mess hall, facing north to the hall door
	await _wait(1.5); await _snap("mess_door")
	_at(c, Vector3(63.5, 10.1, 74), PI, -0.05)           # facing the boarded windows (south)
	await _wait(1.0); await _snap("mess_windows")
	for id in ["door:d_hall", "door:d_barracks", "door:r_armory", "door:r_gen"]: mode._buy_door(Game.me(), id.get_slice(":", 1))
	await _wait(1.0)
	_at(c, Vector3(64, 10.1, 66.5), 0.0, -0.1)           # the hall with the crate
	await _wait(1.0); await _snap("hall_crate")
	_at(c, Vector3(77, 10.1, 54), PI * 0.5 + 0.0, -0.05) # generator room, switch to the left
	_at(c, Vector3(78.5, 10.1, 50.5), 0.0, 0.0)
	await _wait(1.0); await _snap("gen_off")
	var g: Variant = w.logic.gadgets.get(mode._switch)
	w.logic.set_out(g, "Out", 1.0)
	await _wait(2.0); await _snap("gen_on")
	_at(c, Vector3(63, 10.1, 56), PI, -0.05)             # armory wall weapons (north wall is behind: face north)
	_at(c, Vector3(63, 10.1, 52), 0.0, 0.0)
	await _wait(1.0); await _snap("armory")
	_at(c, Vector3(49, 10.1, 52), PI * 1.5, -0.05)
	await _wait(1.0); await _snap("barracks")
	_at(c, Vector3(64, 10.1, 78), 0.0, -0.08)
	var t0 := Time.get_ticks_msec()
	while mode.sub != "round" and Time.get_ticks_msec() - t0 < 30000: await _wait(0.5)
	await _wait(9.0)
	await _snap("round_hud")
	print("[test] PASS shot")
	get_tree().quit(0)
