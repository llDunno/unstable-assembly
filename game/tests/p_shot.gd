extends Node
## Screenshots of the party modes on a listen server (host = the local player, three bots join).
## Started by tests/p_shot.sh:  ./gd shot 100 -- --host --map=arena --mode=koth --no-save --port=P --rule-scale=0.4 --scn=koth --test=res://tests/p_shot.gd
## PNGs land next to game/ as shot_p_<scn>_<name>.png.
var w: World
var mode: RoundMode
var me: PlayerInfo
var scn := ""

func _ready() -> void:
	scn = str(Config.args.get("scn", "koth"))
	get_tree().create_timer(88.0).timeout.connect(func(): print("[test] FAIL shot timeout"); get_tree().quit(1))
	_run()

func _snap(name: String) -> void:
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://../shot_p_%s_%s.png" % [scn, name])
	print("[shot] saved ", name, " ", img.get_size())

func _until(cond: Callable, seconds := 30.0) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().create_timer(0.1).timeout
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _face(p: PlayerInfo, from: Vector3, to: Vector3) -> void:
	var d := to - from; d.y = 0
	w.players.teleport(p, Transform3D(Basis.looking_at(d.normalized(), Vector3.UP), from))

func _bots() -> Array:
	return Game.players.values().filter(func(p: PlayerInfo): return p.ready and p.id != 1)

func _run() -> void:
	await _until(func(): return Game.world != null and Game.world.mode != null and Game.players.size() >= 4 and Game.players.values().all(func(p): return p.ready and p.alive), 40.0)
	w = Game.world; mode = w.mode; me = Game.players[1]
	print("[shot] ready ", Game.players.size())
	await call("_" + scn)
	print("[test] PASS shots ", scn)
	get_tree().quit(0)

func _koth() -> void:
	await _until(func(): return mode.phase == GameMode.Phase.PLAY, 30.0)
	var z: Vector3 = mode.zone
	var bots := _bots()
	await get_tree().create_timer(0.5).timeout
	_face(me, z + Vector3(-15, 0.2, 9), z)
	for i in bots.size(): w.players.teleport(bots[i], Transform3D(Basis(), z + Vector3(cos(i * 2.1) * 3.5, 0.3, sin(i * 2.1) * 3.5)))
	await get_tree().create_timer(1.8).timeout
	await _snap("hill_far")
	_face(me, z + Vector3(-4.5, 0.2, 0.5), z + Vector3(5, 1.6, 0))
	await get_tree().create_timer(1.0).timeout
	await _snap("hill_inside")
	for b in bots: w.players.teleport(b, Transform3D(Basis(), z + Vector3(40, 3, 40)))
	await get_tree().create_timer(1.0).timeout
	await _until(func(): return mode._warned, 40.0)
	_face(me, z + Vector3(-16, 0.2, 10), mode.next_zone)
	await get_tree().create_timer(1.0).timeout
	await _snap("hill_warning")

func _gungame() -> void:
	await _until(func(): return mode.phase == GameMode.Phase.PLAY, 30.0)
	var bots := _bots()
	await get_tree().create_timer(1.5).timeout
	mode._set_level(me, 4); mode._set_level(bots[0], 7); mode._set_level(bots[1], 3); mode._set_level(bots[2], 1)
	var base: Vector3 = bots[0].position
	_face(me, base + Vector3(-9, 0.2, 5), base)
	for b in bots: w.players.teleport(b, Transform3D(Basis(), base + Vector3(randf_range(-2, 2), 0.2, randf_range(-2, 2))))
	w.players.teleport(bots[0], Transform3D(Basis(), base))
	await get_tree().create_timer(2.2).timeout
	await _snap("ladder")
	mode._behind(me)
	me.meta["prot"] = Time.get_ticks_msec() / 1000.0 + 4.0
	Net.send(1, PUtil.GG_PROTECT, [3.0])
	await get_tree().create_timer(0.6).timeout
	await _snap("protected")

func _hideseek() -> void:
	await _until(func(): return mode.phase == GameMode.Phase.BUILD, 30.0)
	await get_tree().create_timer(0.5).timeout
	Game.set_team(me, 1)
	mode.last_seekers = []
	Game.set_loadout(me, mode.rule_loadout(me))
	var pos: Vector3 = me.position
	await get_tree().create_timer(1.0).timeout
	await _snap("hider_build")
	# seeker view while frozen and blind
	Game.set_team(me, 2)
	Net.send(1, PUtil.HS_BLIND, [20.0, "The hiders are hiding..."])
	await get_tree().create_timer(0.8).timeout
	await _snap("seeker_blind")
	await _until(func(): return mode.phase == GameMode.Phase.PLAY, 40.0)
	Game.set_team(me, 2)
	Net.send(1, PUtil.HS_BLIND, [0.0, ""])
	var bots := _bots()
	for b in bots: Game.set_team(b, 1)
	_face(me, pos, pos + Vector3(10, 0, 0))
	w.players.teleport(bots[0], Transform3D(Basis(), pos + Vector3(7, 0.1, 1)))
	Net.send(1, PUtil.HS_PULSE, [Vector3(0.8, 0, -0.6), 30])
	await get_tree().create_timer(1.5).timeout
	await _snap("seeker_pulse")
	Game.set_team(me, 1)
	await get_tree().create_timer(0.6).timeout
	await _snap("hider_hunt")

func _traitor() -> void:
	await _until(func(): return mode.phase == GameMode.Phase.PLAY, 30.0)
	await get_tree().create_timer(0.8).timeout
	me.meta["role"] = "saboteur"; me.meta["credits"] = 3
	var bots := _bots()
	bots[0].meta["role"] = "saboteur"
	mode.inspector_id = bots[1].id; bots[1].meta["role"] = "inspector"
	Net.broadcast(PUtil.TR_PUBLIC, [mode.inspector_id])
	mode._send_role(me)
	await get_tree().create_timer(1.2).timeout
	await _snap("role_card")
	await get_tree().create_timer(5.5).timeout
	mode.toggle_shop()
	await _snap("shop")
	mode.toggle_shop()
	var pos: Vector3 = me.position
	var victim: PlayerInfo = bots[2]
	w.players.teleport(victim, Transform3D(Basis(), pos + Vector3(4, 0.1, 0)))
	await get_tree().create_timer(1.0).timeout
	w.combat.damage(victim, 500, me, "blaster")
	await get_tree().create_timer(1.5).timeout
	_face(me, pos, pos + Vector3(4, 0, 0))
	w.players.teleport(bots[1], Transform3D(Basis(), pos + Vector3(-3, 0.1, 6)))
	await get_tree().create_timer(1.0).timeout
	var pid: int = mode.bodies.keys()[0]
	mode.on_use(me, {"kind": "prop", "ref": pid, "dist": 2.0})
	await get_tree().create_timer(0.6).timeout
	await _snap("body_inspect")
