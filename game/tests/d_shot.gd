extends Node
## Screenshot driver. Menu screens:  ./gd shot 40 -- --shots=menu,browser,host,settings
## In-game screens (needs a listen server):  ./gd shot 60 -- --host --port=25430 --shots=hud,spawn,scoreboard,chat,pause,vote
## Writes shot_<name>.png next to the work folder.
var ui: CanvasLayer

func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): print("[shot] timeout"); get_tree().quit(1))
	print("[shot] start")
	for c in get_parent().get_children(): if c is CanvasLayer: ui = c
	for _i in 8: await get_tree().process_frame
	if Config.args.has("host"):
		while Game.me() == null or not Game.me().ready or ui.state != "game": await get_tree().process_frame
	_fake_data()
	for name in str(Config.args.get("shots", "menu")).split(","): await call("_s_" + name)
	get_tree().quit(0)

func _snap(name: String, frames := 6) -> void:
	for _i in frames: await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("res://../shot_%s.png" % name)
	print("[shot] saved ", name)

func _fake_data() -> void:
	var names := ["Robin", "Ada", "Bolt", "Cleo", "Dax", "Eve"]
	if Game.me() == null: return
	Game.me().name = names[0]; Game.me().score = 4; Game.me().kills = 3
	for i in range(1, 6):
		var p := PlayerInfo.new()
		p.id = 100 + i; p.name = names[i]; p.team = 1 + i % 2; p.score = i * 3 % 7; p.kills = i; p.deaths = i % 3; p.ping = 20 + i * 18
		p.alive = i != 3; p.ready = true
		Game.players[p.id] = p
	Game.me().team = 1
	var blocks := Registry.blocks.filter(func(b): return not b.hidden).slice(0, 5).map(func(b): return "block:" + b.key)
	Game.hotbar = blocks + ["tool:physgun", "tool:gravgun", "tool:weld", "weapon:blaster"]
	Game.hotbar_changed.emit(); Game.select(5)

func _s_menu() -> void: await _snap("menu", 20)

func _s_browser() -> void:
	ui.main.join.emit()
	var l: LanListener = ui.browser._listener
	l.servers.append({"name": "Robin's game", "map": "meadow", "mode": "sandbox", "players": 3, "max": 8, "port": 24565, "version": 1, "password": false, "ip": "192.168.1.20", "seen": Time.get_ticks_msec() / 1000.0 + 600.0, "id": "a"})
	l.servers.append({"name": "Fort Wars night", "map": "arena", "mode": "fortwars", "players": 7, "max": 8, "port": 24570, "version": 1, "password": true, "ip": "192.168.1.31", "seen": Time.get_ticks_msec() / 1000.0 + 600.0, "id": "b"})
	l.servers.append({"name": "Brawl room", "map": "town", "mode": "brawl", "players": 2, "max": 12, "port": 24565, "version": 1, "password": false, "ip": "192.168.1.44", "seen": Time.get_ticks_msec() / 1000.0 + 600.0, "id": "c"})
	l.changed.emit()
	await _snap("browser", 10)

func _s_host() -> void:
	ui.main.host.emit()
	await _snap("host", 10)

func _s_settings() -> void:
	ui.main.settings.emit()
	await _snap("settings", 10)

func _s_hud() -> void:
	Game.mode_state = {"mode": "fortwars", "title": "Fort Wars", "phase": 2, "time": 245.0, "teams": [0, 3, 5], "objective": "Destroy the enemy core", "result": {}, "uses_teams": true}
	Game.mode_state_changed.emit(Game.mode_state)
	if Game.world and Game.world.combat:
		Game.world.combat.kill_feed.emit("Ada", "Bolt", "blaster")
		Game.world.combat.kill_feed.emit("Robin", "Eve", "blaster")
		Game.world.combat.kill_feed.emit("", "Dax", "fell")
		Game.world.combat.local_hurt.emit(20, Vector3.RIGHT)
	Game.announced.emit("FIGHT!", Color(1, 0.8, 0.2), 30.0)
	Game.me().health = 62
	await _snap("hud", 25)

func _s_spawn() -> void:
	ui.hud.visible = true
	ui.spawn.visible = true
	ui.spawn._select("props")
	await _snap("spawn", 40)
	ui.spawn._select("blocks")
	await _snap("spawn_blocks", 15)
	ui.spawn.visible = false

func _s_scoreboard() -> void:
	ui.scoreboard.refresh(); ui.scoreboard.visible = true
	await _snap("scoreboard", 8)
	ui.scoreboard.visible = false

func _s_chat() -> void:
	var s: Services = Game.services
	s.chat_received.emit("Ada", "hey, anyone want to build a castle?", PlayerInfo.TEAM_COLORS[1])
	s.chat_received.emit("Bolt", "ready when you are!", PlayerInfo.TEAM_COLORS[2])
	s.chat_received.emit("", "Cleo joined the game.", Services.SYSTEM)
	ui.chat.open("/help")
	await _snap("chat", 10)
	ui.chat.close()

func _s_pause() -> void:
	ui.pause.visible = true
	await _snap("pause", 8)
	ui.pause.visible = false

func _s_vote() -> void:
	Game.mode_state = {"mode": "brawl", "title": "Blaster Brawl", "phase": 3, "time": 10.0, "teams": [0, 0, 0], "objective": "", "uses_teams": false,
		"result": {"title": "Ada wins!", "text": "20 kills in 6:12", "winners": [101]},
		"vote": {"options": [["arena", "brawl", "Arena - Blaster Brawl"], ["meadow", "sandbox", "Meadow - Sandbox"], ["town", "prophunt", "Town - Prop Hunt"]], "counts": [3, 1, 0]}}
	Game.mode_state_changed.emit(Game.mode_state)
	await _snap("vote", 8)
