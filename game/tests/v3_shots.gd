extends Node
## V3: pictures of the seven round variants from the host's own view with the real UI (fake players fill the rounds).
## ./gd shot 150 -- --host --no-save --port=33680 --map=arena --mode=fortwars --rule-scale=0.4 --test=res://tests/v3_shots.gd
var _n := 0

func _ready() -> void:
	get_tree().create_timer(140.0).timeout.connect(func(): print("[v3s] timeout"); get_tree().quit(1))
	_run()

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../shot_v3_%s.png" % name)
	print("[v3s] saved ", name)

func _mode() -> RoundMode: return Game.world.mode as RoundMode

func _hide_card() -> void:
	var c := Game.world.get_node_or_null("RvClient")
	if c != null: c._rules_until = 0.0; c._manual = false

func _fake(m: RoundMode, id: int, name: String) -> PlayerInfo:
	var p := PlayerInfo.new()
	p.id = id; p.name = name; p.ready = true; p.alive = true; p.health = 100; p.alias = name
	p.position = Vector3(64, 20, 64)
	Game.players[id] = p
	m.on_player_join(p)
	return p

func _go(map: String, mode: String, key: String) -> void:
	Config.args[RoundVariants.key_of(mode)] = "true"
	var s0 := Game.session_number()
	Game.change_session.call_deferred(map, mode)
	while Game.session_number() == s0 or Game.world == null or Game.me() == null or not Game.me().alive: await _wait(0.3)
	await _wait(1.0)

func _run() -> void:
	while Game.world == null or Game.me() == null or not Game.me().alive: await _wait(0.5)
	await _wait(1.5)
	var me := Game.me()
	# 1 Swap Sides: the rules card while the round waits, then half time
	await _go("arena", "fortwars", "swap")
	var m := _mode()
	_fake(m, 9001, "Rook")
	await _wait(1.0)
	await _snap("swap_rules")
	m.force_phase(GameMode.Phase.PLAY)
	await _wait(1.0)
	(m as FortWars).damage_core(2, 40, me.id)
	await _wait(2.5)
	_hide_card()
	await _wait(0.3)
	await _snap("swap_halftime")
	# 2 One Shared Tower
	await _go("stackpads", "skystack", "tower")
	m = _mode()
	_fake(m, 9002, "Rook"); _fake(m, 9003, "Pike")
	m.force_phase(GameMode.Phase.PLAY)
	await _wait(5.5)
	_hide_card()
	await _wait(0.3)
	await _snap("tower")
	# 3 Spot The Difference
	await _go("town", "prophunt", "spot")
	m = _mode()
	_fake(m, 9004, "Rook")
	m.force_phase(GameMode.Phase.BUILD)
	await _wait(0.5)
	Game.set_team(me, 2)
	await _wait(0.5)
	var rv := m.rv as RvSpot
	rv.study()
	await _wait(1.0)
	await _snap("spot_study")
	rv._start_add(); Game.set_team(me, 2)
	await _wait(0.5)
	rv.play_started(); Net.send(me.id, EMsg.BLIND, [0.0, ""])
	await _wait(1.5)
	_hide_card()
	await _wait(0.3)
	await _snap("spot_notes")
	# 4 Last Place Rearranges
	await _go("arena", "brawl", "rearrange")
	m = _mode()
	var f := _fake(m, 9005, "Rook"); f.score = 5
	m.force_phase(GameMode.Phase.PLAY)
	await _wait(1.0)
	(m.rv as RvRearrange).t_left = 0.0
	await _wait(1.5)
	_hide_card()
	await _wait(0.3)
	await _snap("rearrange_pick")
	Net.to_server(RoundVariants.PICK, [1])
	await _wait(5.5)
	_hide_card()
	await _wait(0.3)
	await _snap("rearrange_walls")
	# 5 The Hill Grows
	await _go("arena", "koth", "hill")
	m = _mode()
	_fake(m, 9006, "Rook")
	m.force_phase(GameMode.Phase.PLAY)
	await _wait(1.0)
	var kh := m as KingHill
	kh.world.players.teleport(me, Transform3D(Basis(), kh.zone + Vector3(0, 0.1, 0)))
	await _wait(14.0)
	_hide_card()
	await _wait(0.3)
	await _snap("hill")
	# 6 Not All Rungs Are Guns
	await _go("arena", "gungame", "rungs")
	m = _mode()
	_fake(m, 9007, "Rook")
	m.force_phase(GameMode.Phase.PLAY)
	await _wait(1.5)
	(m as GunGame)._set_level(me, 5)
	await _wait(2.0)
	_hide_card()
	await _wait(0.3)
	await _snap("rungs")
	# 7 Inside The Walls
	await _go("meadow", "hideseek", "walls")
	m = _mode()
	_fake(m, 9008, "Rook")
	m.force_phase(GameMode.Phase.PLAY)
	await _wait(1.0)
	Game.set_team(me, 2); Game.set_loadout(me, m.get_loadout(me))
	await _wait(1.5)
	Net.to_server(RoundVariants.LISTEN, [])
	await _wait(1.0)
	_hide_card()
	await _wait(0.3)
	await _snap("walls")
	print("[v3s] done")
	get_tree().quit(0)
