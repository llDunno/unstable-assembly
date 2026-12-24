extends Node
## Screenshots of Barricade with the real UI on a hidden desktop. ./gd shot 100 -- --host --no-save --port=26311 --map=meadow --mode=barricade --rule-scale=0.12 --test=res://tests/z_shot.gd
## PNGs land next to game/ as shot_z_<name>.png.
var mode: Node
var ui: Node

func _ready() -> void:
	get_tree().create_timer(95.0).timeout.connect(func(): print("[test] FAIL shot timeout"); get_tree().quit(1))
	_run()

func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_z_%s.png" % name)
	print("[shot] saved ", name)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _look(c: LocalController, yaw: float, pitch: float) -> void: c.bot = {"yaw": yaw, "pitch": pitch}

func _run() -> void:
	var w: World
	while true:
		await _wait(0.5)
		w = Game.world
		if w != null and w.players.local != null and Game.me() != null and Game.me().alive: break
	mode = w.mode
	for k in [["count_base", 4], ["count_per_wave", 2.0], ["gate_ring_radius", 24.0], ["start_coins", 900]]: mode.tune.set_key(k[0], k[1])
	mode._layout()
	var bots := ZBots.new(mode); add_child(bots); bots.add(3, ["gunner", "medic", "guard"])
	var c := w.players.local
	var me := Game.me()
	mode.pd[me.id].role = "builder"
	var b: Vector3 = mode.beacon
	var spot := b + Vector3(2.5, 0, 5.5)
	spot.y = mode._stand_y(spot.x, spot.z, b.y) + 0.1
	w.players.teleport(me, Transform3D(Basis(), spot))
	_look(c, 0.25, -0.12)
	await _wait(2.5)
	await _snap("hud_setup")
	ui = w.get_node("ZUi")
	ui.toggle_store(); await _wait(0.4); await _snap("store_weapons")
	ui._tab = "gadgets"; ui._fill_store(); await _wait(0.2); await _snap("store_gadgets")
	ui._show_detail(ui._catalog[0], 0); ui._tab = "team"; ui._fill_store(); await _wait(0.2); await _snap("store_team")
	ui.toggle_roles(); await _wait(0.4); await _snap("roles")
	ui.toggle_roles()
	# a prop fort: a ring of walls and a few boxes at 6 m from the Beacon on the gate side
	var made := 0
	for i in 17:
		var a := PI * 0.5 + 0.35 + i * (TAU / 21.0)
		var pos := b + Vector3(sin(a) * 9.0, 0, cos(a) * 9.0)
		pos.y = mode._stand_y(pos.x, pos.z, b.y)
		var xf := MapUtil.prop_xf("proto_wall", pos, a)
		var p: Prop = w.props.spawn("proto_wall", xf, me.id, true)
		if p != null: made += 1
	await _wait(0.5)
	print("[test] fort props ", made)
	var t0 := Time.get_ticks_msec()
	while mode.sub != "wave" and Time.get_ticks_msec() - t0 < 40000: await _wait(0.5)
	_look(c, 0.35, -0.12)
	await _wait(15.0)
	await _snap("wave_fort")
	_look(c, PI * 0.9, -0.12)
	await _wait(2.0)
	await _snap("wave_back")
	print("[test] PASS shot")
	get_tree().quit(0)
