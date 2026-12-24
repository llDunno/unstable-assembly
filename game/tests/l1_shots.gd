extends Node
## L1 pictures of what the mode extras look like in the game, from a listen host with the full interface:
##   ./gd shot 90 -- --host --no-save --port=31070 --map=arena --mode=brawl --rule-scale=0.5 --scene=play --test=res://tests/l1_shots.gd
## scenes: play (twists, ballot, Game Master, twist vote), podium (end of a challenge night), sandbox (awards), options (pause menu in
## Deadlands), host (the host dialog with the mode options). Pictures go to deliver/l1_*.png.
var ui: CanvasLayer
var w: World
var mode: RoundMode
var dir := ""

func _ready() -> void:
	get_tree().create_timer(85.0).timeout.connect(func(): print("[l1s] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _snap(name_: String, frames := 20) -> void:
	await _frames(frames)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/l1_%s.png" % [dir, name_])
	print("[l1s] saved ", name_)

func _fake(names: Array) -> void:
	for i in names.size():
		var p := PlayerInfo.new()
		p.id = 101 + i; p.name = names[i]; p.score = 5 - i; p.kills = i + 1; p.ping = 20 + i * 15; p.alive = true; p.ready = true; p.alias = "alias%d" % i
		Game.players[p.id] = p

func _run() -> void:
	dir = ProjectSettings.globalize_path("res://../deliver"); DirAccess.make_dir_recursive_absolute(dir)
	for c in get_parent().get_children(): if c is CanvasLayer and "state" in c: ui = c
	var scene := str(Config.args.get("scene", "play"))
	if scene == "host": await _host(); return
	while Game.world == null or Game.me() == null or not Game.me().ready or Game.world.players.local == null or ui.state != "game": await get_tree().process_frame
	w = Game.world; mode = w.mode
	while mode.phase != GameMode.Phase.PLAY: await get_tree().process_frame
	Game.me().name = "Robin"
	await get_tree().create_timer(1.5).timeout
	match scene:
		"play": await _play()
		"podium": await _podium()
		"sandbox": await _awards()
		"options": await _options()
		"giant": await _giant()
	print("[l1s] PASS")
	get_tree().quit(0)

func _look(pos: Vector3, at: Vector3) -> void:
	var l: LocalController = w.players.local
	w.players.teleport(Game.me(), Transform3D(Basis(), pos))
	var d := at - (pos + Vector3(0, 1.6, 0))
	l.bot = {"yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length()), "move": Vector2.ZERO}

func _play() -> void:
	_fake(["Ada", "Bolt", "Cleo"])
	var mx := mode.mx
	_look(Vector3(64, 12, 40), Vector3(64, 6, 80))
	await _frames(30)
	await _snap("0_plain", 10)
	mx.add("low_gravity"); mx.add("fog")
	await _snap("1_twists", 70)
	mx.ballot.start()
	mx.ballot.votes = {101: 1, 102: 1, 103: 0}
	mx.push()
	await _snap("2_ballot", 20)
	mx.ballot.resolve()
	mx.ballot.open = false
	mx.push()
	var me := Game.me()
	mx.gm.assign(me)
	await _frames(20)
	mx.gm.act(me.id, "explosion")
	await _frames(8)
	mx.gm._gap_until = 0
	mx.gm.act(me.id, "moon")
	await _frames(6)
	mx.gm._gap_until = 0
	mx.gm.act(me.id, "announce", "Something is coming...")
	await _snap("3_game_master", 14)
	mx.gm.assign(null)
	await _frames(10)
	ui.pause.visible = true
	await _snap("4_pause_menu", 20)
	ui.pause.visible = false
	mode.end_round({"title": "Robin wins!", "text": "15 kills", "winners": [me.id]})
	await _snap("5_twist_vote", 30)

func _podium() -> void:
	_fake(["Ada", "Bolt", "Cleo"])
	MxNight.reset()
	MxNight.active = true; MxNight.index = 5
	MxNight.playlist = [["arena", "brawl"], ["arena", "koth"], ["stackpads", "skystack"], ["town", "prophunt"], ["arena", "fortwars"], ["arena", "gungame"]]
	MxNight.points = {"alias0": {"name": "Ada", "pts": 24}, "alias1": {"name": "Bolt", "pts": 19}, "alias2": {"name": "Cleo", "pts": 11}, "me": {"name": "Robin", "pts": 8}}
	MxNight.best = [[8, "Ada punted Bolt from 31 m", "Blaster Brawl"], [7, "Collapse: 14 props came down", "Sky Stack"], [6, "Cleo: triple kill", "Gun Game"]]
	mode.mx.add("slippery")
	await _frames(30)
	var me := Game.me()
	mode.end_round({"title": "Ada wins!", "text": "", "winners": [101]})
	await _snap("6_podium", 40)

func _awards() -> void:
	_fake(["Ada", "Bolt", "Cleo"])
	var aw := mode.mx.awards
	aw.height = {101: 11.5, 102: 4.0}; aw.speed = {102: 24.0}; aw.air = {103: 3.2}; aw.welds = {101: 14}; aw.collapse = {102: 7.5}
	aw.names = {101: "Ada", 102: "Bolt", 103: "Cleo"}
	aw.candidates = [101, 102, 103, Game.me().id]
	aw.voting = true; aw.lines = ["Tallest structure: Ada (11.5 m)", "Fastest vehicle with a rider: Bolt (24 m/s)", "Longest airtime: Cleo (3.2 s)", "Most welds in one machine: Ada (14 welds)", "Biggest collapse: Bolt (7.5 m)"]
	aw.votes = {102: 101, 103: 101}
	aw._ends = Time.get_ticks_msec() + 20000
	mode.mx.push()
	await _snap("7_awards", 40)

func _giant() -> void:
	var pts: Array = w.map.points("pickups")
	for i in 6: w.props.spawn(["kitchen_crate", "proto_barrel_a", "city_box_a"][i % 3], Transform3D(Basis(Vector3.UP, i), (pts[0] as Vector3) + Vector3(i * 1.4 - 4.0, 1.0, 4.0)), 0, false)
	_look((pts[0] as Vector3) + Vector3(0, 0.1, -3), (pts[0] as Vector3) + Vector3(0, 1.0, 4))
	await _frames(60)
	await _snap("a_normal_props", 5)
	mode.mx.add("giant_props")
	await _frames(120)
	await _snap("b_giant_props", 5)

func _options() -> void:
	ui.pause.visible = true
	await _snap("8_pause_options", 30)

func _host() -> void:
	while ui.state != "menu": await get_tree().process_frame
	await get_tree().create_timer(1.5).timeout
	ui._show_menu(ui.host)
	var h: HostDialog = ui.host
	var maps: Array = h._maps
	h._map.selected = maps.find("town"); h._map.item_selected.emit(h._map.selected)
	var i: int = h._modes.find("barricade")
	h._mode.selected = i; h._mode.item_selected.emit(i)
	await _snap("9_host_dialog", 30)
	i = h._modes.find("brawl") if h._modes.has("brawl") else 0
	print("[l1s] PASS")
	get_tree().quit(0)
