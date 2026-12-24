extends Node
## OWNER N. Multi-process tests with real clients, run by tests/n_net.sh:
##   weapons: dedicated server and two bots (Shooter, Target): every weapon type damages correctly, ammo, reload, ownership,
##            rate and range cheats are refused.
##   late:    one bot joins at the start, one 12 s later; both must see the same npcs and loot as the server.
## The server drives; the bots only send what a real client would send.
const TCMD := 990      ## S->C [name, args]
const TREP := 991      ## C->S [npc views, loot count, mean npc position]
var scn := ""
var role := ""
var dedicated := false
var world: World
var fails := 0
var checks := 0
var _reports := {}
var _done := false

func _ready() -> void:
	scn = Config.args.get("scn", "weapons"); role = Config.args.get("role", "")
	dedicated = Config.is_dedicated()
	get_tree().create_timer(150.0).timeout.connect(func(): _ok(false, "timeout"); _end())
	Game.session_started.connect(_make_floor)
	if Game.world: _make_floor()
	if dedicated:
		Net.on_server(TREP, func(peer: int, d: Array): _reports[peer] = d, [Proto.I, Proto.I, Proto.V3], 5.0, false)
		await _server()
	else:
		Net.on_client(TCMD, _bot_cmd)
		Game.session_ended.connect(func(_r: String): _end())
		await _bot()
	_end()

func _ok(cond: bool, msg: String) -> void:
	checks += 1
	if not cond: fails += 1
	print("[n] ", "ok   " if cond else "FAIL ", msg)

func _end() -> void:
	if _done: return
	_done = true
	print("[n] ", scn, " ", role if role != "" else "server", " RESULT ", "PASS" if fails == 0 else "FAIL", " (", checks, " checks, ", fails, " failed)")
	for cls in ["AudioStreamPlayer", "AudioStreamPlayer3D"]:
		for pl in get_tree().root.find_children("*", cls, true, false):
			pl.stop(); pl.stream = null
	await get_tree().create_timer(0.4).timeout
	get_tree().quit(0 if fails == 0 else 1)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _make_floor() -> void:
	var w := Game.world
	if w == null: return
	var floor_body := StaticBody3D.new(); floor_body.collision_layer = Layers.WORLD; floor_body.collision_mask = 0
	floor_body.set_meta("kind", "decor")
	var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(110, 1, 110); cs.shape = bs
	floor_body.add_child(cs); w.add_child(floor_body); floor_body.global_position = Vector3(64, 19.5, 64)

func _player(n: String) -> PlayerInfo:
	for p: PlayerInfo in Game.players.values(): if p.name == n and p.ready: return p
	return null

# ============================================================================ server
func _server() -> void:
	world = Game.world
	match scn:
		"weapons": await _srv_weapons()
		"late": await _srv_late()

func _tele(p: PlayerInfo, pos: Vector3) -> void:
	world.players.teleport(p, Transform3D(Basis(), pos))

func _cmd(p: PlayerInfo, name: String, args: Array) -> void: Net.send(p.id, TCMD, [name, args])

## Health the target lost since the last call (the target is healed to 100 again).
func _loss(t: PlayerInfo) -> int:
	var l := 100 - t.health
	t.health = 100; t.alive = true
	return l

func _srv_weapons() -> void:
	var s: PlayerInfo = null
	var t: PlayerInfo = null
	var waited := 0.0
	while (s == null or t == null or not s.alive or not t.alive) and waited < 30.0:
		await _wait(0.25); waited += 0.25
		s = _player("Shooter"); t = _player("Target")
	_ok(s != null and t != null, "both bots in game")
	await _wait(1.0)
	var ids := {}
	for k: String in Registry.weapons: ids[k] = int(Registry.weapons[k].id)
	var sp := Vector3(64, 20, 64)
	# --- phase 1: the sandbox rules, infinite ammo
	var table := [["blaster", "body", 6.0, 25, 25], ["repeater", "body", 6.0, 12, 12], ["smg", "body", 6.0, 11, 11], ["rifle", "body", 6.0, 22, 22],
		["marksman", "body", 6.0, 80, 80], ["blaster", "head", 6.0, 40, 40], ["shotgun", "body", 5.0, 9, 72], ["knife", "body", 1.5, 45, 45],
		["bat", "body", 1.7, 34, 34], ["axe", "body", 1.8, 60, 60], ["launcher", "body", 8.0, 30, 85], ["grenade", "feet", 7.0, 1, 90]]
	for row in table:
		_tele(s, sp); _tele(t, sp + Vector3(0, 0, -row[2]))
		await _wait(0.6)
		_loss(t)
		var n := 1
		_cmd(s, "fire", [ids[row[0]], n, 0.3, row[1]])
		await _wait(4.0 if row[0] == "grenade" else 1.4)
		var loss := _loss(t)
		var ok: bool = loss >= row[3] and loss <= row[4]
		if row[0] == "shotgun": ok = ok and loss % 9 == 0
		_ok(ok, "%s (%s) dealt %d, expected %d to %d" % [row[0], row[1], loss, row[3], row[4]])
	# a dead-on shot at the feet of a far target: marksman range 120, blaster 60
	_tele(s, Vector3(64, 20, 100)); _tele(t, Vector3(64, 20, 30))
	await _wait(0.6); _loss(t)
	_cmd(s, "fire", [ids.blaster, 1, 0.3, "body"]); await _wait(1.0)
	_ok(_loss(t) == 0, "blaster out of range (70 m) does nothing")
	_cmd(s, "fire", [ids.marksman, 1, 0.3, "body"]); await _wait(1.0)
	_ok(_loss(t) == 80, "marksman at 70 m hits")
	# --- phase 2: ammo rules
	var m := world.mode
	m.set_script(load("res://tests/n_mode.gd")); m.world = world; m.id = "ntest"
	_tele(s, sp); _tele(t, sp + Vector3(0, 0, -6.0))
	await _wait(0.6); _loss(t)
	_cmd(s, "fire", [ids.blaster, 1, 0.3, "body"]); await _wait(1.0)
	_ok(_loss(t) == 0, "no damage with a weapon you do not own")
	world.items.give(s, "weapon:blaster", 1)
	_ok(world.items.ammo_in_mag(s, "blaster") == 12, "blaster comes with 12 rounds")
	var dmg := 0
	_cmd(s, "fire", [ids.blaster, 16, 0.3, "body"])
	for i in 20:
		await _wait(0.3)
		dmg += _loss(t)
	_ok(dmg == 12 * 25, "exactly 12 shots land, then the magazine is empty (%d damage)" % dmg)
	_ok(world.items.ammo_in_mag(s, "blaster") == 0, "magazine at 0")
	_cmd(s, "reload", [ids.blaster]); await _wait(2.0)
	_ok(world.items.ammo_in_mag(s, "blaster") == 0, "reload without reserve ammo does nothing")
	world.items.give(s, "ammo:light", 30)
	_cmd(s, "reload", [ids.blaster]); _cmd(s, "fire", [ids.blaster, 1, 0.3, "body"]); await _wait(0.6)
	_ok(_loss(t) == 0, "cannot fire while reloading")
	await _wait(1.4)
	_ok(world.items.ammo_in_mag(s, "blaster") == 12 and world.items.count_of(s, "ammo:light") == 18, "reload took 12 of 30 rounds (mag %d, reserve %d)" % [world.items.ammo_in_mag(s, "blaster"), world.items.count_of(s, "ammo:light")])
	_cmd(s, "fire", [ids.rifle, 1, 0.3, "body"]); await _wait(1.0)
	_ok(_loss(t) == 0, "firing a weapon id you do not own does nothing")
	_cmd(s, "fire", [ids.blaster, 40, 0.0, "body"]); await _wait(1.5)
	var burst := _loss(t)
	_ok(burst <= 50 and burst >= 25, "40 shots in one frame give %d damage (rate limit)" % burst)
	_ok(world.items.ammo_in_mag(s, "blaster") >= 12 - 2, "and cost at most 2 rounds (mag %d)" % world.items.ammo_in_mag(s, "blaster"))
	# grenades use ammo from the reserve
	world.items.give(s, "weapon:grenade", 1); world.items.give(s, "ammo:grenade", 2)
	_cmd(s, "fire", [ids.grenade, 1, 0.3, "feet"]); await _wait(0.5)
	_ok(world.items.count_of(s, "ammo:grenade") == 1, "a thrown grenade costs one grenade")
	await _wait(3.5); _loss(t)
	_cmd(s, "end", [])
	await _wait(0.5)

func _srv_late() -> void:
	var waited := 0.0
	while _player("Early") == null and waited < 30.0:
		await _wait(0.25); waited += 0.25
	var gy := 20.0
	world.voxels.gen_fill(Vector3i(30, 19, 30), Vector3i(110, 19, 110), Registry.block_id("stone"))
	for i in 25: world.npcs.spawn("walker", Vector3(50.0 + (i % 5) * 4.0, gy, 50.0 + (i / 5) * 4.0), {"idle": true})
	for i in 15:
		var item: String = ["ammo:light", "heal:bandage", "weapon:rifle", "mat:plank", "armor:plate"][i % 5]
		world.items.drop(item, 1 if item.begins_with("weapon") else 3, Vector3(50.0 + i * 1.5, gy + 1.0, 80.0))
	await _wait(1.0)
	_ok(world.npcs.count() == 25 and world.items.loot_count() == 15, "25 npcs and 15 loot spawned")
	waited = 0.0
	while waited < 60.0 and _reports.size() < 2:
		await _wait(0.5); waited += 0.5
	await _wait(1.0)
	_ok(_reports.size() == 2, "both bots reported")
	for peer: int in _reports:
		var r: Array = _reports[peer]
		_ok(r[0] == 25 and r[1] == 15, "%s sees %d npcs and %d loot items" % [Game.players[peer].name, r[0], r[1]])
	var mean := Vector3.ZERO
	for n in world.npcs.list(): mean += n.pos
	mean /= maxi(world.npcs.count(), 1)
	for peer: int in _reports:
		_ok((_reports[peer][2] as Vector3).distance_to(mean) < 4.0, "%s's npcs are where the server's are (%.2f m)" % [Game.players[peer].name, (_reports[peer][2] as Vector3).distance_to(mean)])
	_cmd(_player("Early"), "end", [])
	_cmd(_player("Late"), "end", [])
	await _wait(0.5)

# ============================================================================ bot
func _bot() -> void:
	if scn == "late":
		var t := 0.0
		while t < 80.0 and (Game.me() == null or not Game.me().alive or Game.world == null or Game.world.players.local == null):
			await _wait(0.25); t += 0.25
		await _wait(7.0)
		var w := Game.world
		var mean := Vector3.ZERO
		var views: Dictionary = w.npcs._views
		for v: NpcView in views.values(): mean += v.position
		mean /= maxi(views.size(), 1)
		Net.to_server(TREP, [views.size(), w.items.loot_count(), mean])
		if Config.args.has("quit"): _end()
	await _wait(100.0)

func _bot_cmd(d: Array) -> void:
	var a: Array = d[1]
	match d[0]:
		"end": _end()
		"fire": _bot_fire(a[0], a[1], a[2], a[3])
		"reload": Net.to_server(WeaponNet.RELOAD, [a[0]])

func _bot_fire(wid: int, count: int, interval: float, aim: String) -> void:
	var w := Game.world
	var c := w.players.local
	var other := _player("Target")
	for i in count:
		var n := w.players.node_of(other.id) if other != null else null
		if n == null or c == null: return
		var off := Vector3(0, 1.0, 0)
		if aim == "head": off.y = 1.65
		elif aim == "feet": off.y = 0.1
		var from := c.eye_pos()
		var dir := ((n as Node3D).global_position + off - from).normalized()
		Net.to_server(PMsg.FIRE, [from, dir, wid])
		if interval > 0.0: await _wait(interval)
