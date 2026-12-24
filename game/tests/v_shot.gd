extends Node
## Pictures of the interface layer, run through ./gd shot:
##   ./gd shot 60 -- --host --port=27420 --no-save --map=flatgrass --mode=sandbox --test=res://tests/v_shot.gd --scene=<day|night|flash|motion> [--out=v]
## Saves shots/<out>_<name>.png next to game/. The local player stands still on the pad; two fake remote players (Mara, Jun)
## are put in front of it so that markers, bubbles, tags and flashlights have someone to belong to.
var out := "v"
var w: World
var pm: PlayerManager
var spawn_at := Vector3(64, 16.05, 64)

func _ready() -> void:
	out = Config.args.get("out", "v")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://").path_join("../shots"))
	get_tree().create_timer(58.0).timeout.connect(func(): print("[v] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func wait(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(s * 1000.0): await get_tree().process_frame

func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shots/%s_%s.png" % [out, n])

func _run() -> void:
	await wait(4.0)
	if str(Config.args.get("scene", "day")) == "settings":
		await _settings(); print("[v] PASS"); get_tree().quit(0); return
	w = Game.world
	pm = w.players
	if pm.local == null: print("[v] FAIL no local player"); get_tree().quit(1); return
	pm.local.third = false
	pm.local.bot = {"move": Vector2.ZERO, "yaw": 0.0, "pitch": -0.04}
	await wait(0.5)
	spawn_at = pm.local.global_position
	match str(Config.args.get("scene", "day")):
		"day": await _day()
		"night": await _night()
		"motion": await _motion()
	print("[v] PASS")
	get_tree().quit(0)

func _fake(peer: int, who: String, team: int, pos: Vector3, yaw: float, flags := PMsg.F_GROUND | PMsg.F_ALIVE) -> RemotePlayer:
	var info := PlayerInfo.new()
	info.id = peer; info.name = who; info.skin = peer % 4; info.team = team; info.alive = true; info.ready = true
	Game.players[peer] = info
	var rp := pm._remote(peer)
	rp.reset(pos, yaw)
	rp.flags = flags
	return rp

func _look_at_world(yaw: float, pitch: float) -> void:
	pm.local.bot = {"move": Vector2.ZERO, "yaw": yaw, "pitch": pitch}

func _day() -> void:
	var base := spawn_at
	var mara := _fake(77, "Mara", 0, base + Vector3(-3.0, 0, -7), 0.3)
	var jun := _fake(78, "Jun", 0, base + Vector3(3.4, 0, -9), -0.4)
	var crate := w.props.spawn("proto_box_a", Transform3D(Basis(Vector3.UP, 0.4), base + Vector3(0.6, 0.6, -8.5)), 1, true)
	var barrel := w.props.spawn("proto_barrel_c", Transform3D(Basis(), base + Vector3(-0.8, 0.6, -6.5)), 1, false)
	await wait(1.5)
	# pings: on the crate (mine), on the ground to the far left (Mara's, off screen to the right when looking away)
	w.ping.limits.forget(1); w.ping.limits.forget(77)
	w.ping.add(1, base + Vector3(0.6, 1.25, -8.5), "Crate")
	w.ping.marks[0].peer = 1
	var m2 := {"id": 900, "peer": 77, "pos": base + Vector3(-6.0, 0.0, -17), "label": "Barricade here", "team": 0, "end": Time.get_ticks_msec() / 1000.0 + 5.0}
	w.ping.marks.append(m2)
	var m3 := {"id": 901, "peer": 78, "pos": base + Vector3(30.0, 4.0, 14), "label": "Loot", "team": 0, "end": Time.get_ticks_msec() / 1000.0 + 5.0}
	w.ping.marks.append(m3)
	w.ping.ping_added.emit(77, m2.pos, m2.label)
	Game.services.chat_received.emit("Mara", "Jun, bring the planks over here!", Color(0.9, 0.9, 0.9))
	Game.services.chat_received.emit("Jun", "On my way", Color(0.9, 0.9, 0.9))
	await wait(0.6)
	await _snap("day_pings")
	w.ping.local_notice("Too far away to place that")
	w.ping.local_notice("Your prop limit is full (60 of 60)")
	await wait(0.35)
	await _snap("day_notice")
	# inspect the crate
	w.ping.client.inspect._panel.visible = false
	var hit := {"kind": "prop", "ref": crate.pid}
	w.ping.client.inspect.show_for(hit)
	await wait(0.4)
	await _snap("day_inspect")
	w.ping.client.inspect.show_for({"kind": "player", "ref": 77})
	await wait(0.4)
	await _snap("day_inspect_player")
	w.ping.client.inspect.show_for({})
	# a tag behind a brick wall (hidden) and one behind a glass pane (shown)
	for x in range(-3, 4): for y in range(0, 2):
		w.voxels.set_block(Vector3i(floori(base.x) + x - 6, 16 + y, floori(base.z) - 5), Registry.block_id("brick"))
		w.voxels.set_block(Vector3i(floori(base.x) + x + 4, 16 + y, floori(base.z) - 5), Registry.block_id("glass"))
	w.props.remove(crate.pid); w.props.remove(barrel.pid)
	mara.reset(base + Vector3(-1.0, 0, -4), 0.3)
	jun.reset(base + Vector3(-6.0, 0, -8), -0.4)
	_fake(79, "Kai", 0, base + Vector3(4.0, 0, -8), 0.2)
	w.ping.marks.clear()
	Game.services.chat_received.emit("Kai", "Can you see me?", Color(0.9, 0.9, 0.9))
	await wait(2.0)
	_look_at_world(0.0, 0.0)
	await wait(0.6)
	await _snap("day_cover")
	print("[v] covered: ", w.ping.client.tags.covered)

func _night() -> void:
	var g := w.get_node("Gfx") as GfxEnv
	g.sun.light_energy = 0.05; g.sun.light_color = Color(0.5, 0.6, 1.0)
	g.env.tonemap_exposure = 1.5
	g.env.ambient_light_energy = 0.1
	g.sky_mat.set_shader_parameter("top_color", Color(0.01, 0.015, 0.05)); g.sky_mat.set_shader_parameter("horizon_color", Color(0.05, 0.07, 0.14))
	g.sky_mat.set_shader_parameter("ground_color", Color(0.02, 0.03, 0.05)); g.sky_mat.set_shader_parameter("cloud_cover", 0.1)
	g.sky_mat.set_shader_parameter("sun_power", 0.0)
	g.env.fog_light_color = Color(0.04, 0.06, 0.1)
	var base := spawn_at
	for i in 6:
		w.props.spawn("proto_box_a", Transform3D(Basis(Vector3.UP, i * 0.5), base + Vector3(-5 + i * 2.0, 0.6, -14 - (i % 2) * 3)), 1, true)
	var mara := _fake(77, "Mara", 0, base + Vector3(-4.0, 0, -7), 0.5)
	var jun := _fake(78, "Jun", 0, base + Vector3(5.0, 0, -9), -0.6)
	await wait(1.5)
	w.ping.lights.on[77] = true; w.ping.lights.on[78] = true
	w.ping.lights.on[1] = true
	await wait(0.8)
	await _snap("night_flash")
	_look_at_world(0.7, -0.05)
	await wait(0.6)
	await _snap("night_flash_side")
	pm.local.third = true
	await wait(0.6)
	await _snap("night_flash_third")
	for peer in [77, 78]: Game.player_removed.emit(Game.players[peer]); Game.players.erase(peer)

func _motion() -> void:
	var base := spawn_at
	_fake(77, "Mara", 0, base + Vector3(-3, 0, -8), 0.3)
	await wait(1.0)
	w.ping.limits.forget(1)
	w.ping.add(1, base + Vector3(0, 0, -10), "Here")
	for i in 6:
		await wait(0.08)
		await _snap("motion_ping%d" % i)

func _settings() -> void:
	var ui: CanvasLayer = null
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false): if n.get("settings") != null: ui = n
	ui.call("_show_menu", ui.settings)
	ui.settings._page("controls")
	await wait(0.6)
	await _snap("settings_controls")
	var sc := ui.settings._pages["controls"] as ScrollContainer
	sc.scroll_vertical = 560
	await wait(0.4)
	await _snap("settings_controls_binds")
