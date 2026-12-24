extends Node
## WHAT YOU SEE IS WHAT YOU HIT, undead. A dedicated server and one shooter, two processes, no window (tests/rf_hits_net.sh runs both).
##   server: ./gd run -- --server --map=flatgrass --port=P --no-save --lag=L --sim-rtt=L --loss=2 --test=res://tests/rf_hits_net.gd
##   client: ./gd run -- --no-ui --no-save --connect=127.0.0.1:P --name=Rf --lag=L --loss=2 --shots=100 --test=res://tests/rf_hits_net.gd
## --lag=<ms> is the round trip pretended (every handler waits half of it on each side), --sim-rtt=<ms> tells the server's ping_of the same number (loopback has none,
## a real line has it from ENet), --loss=<percent> drops that share of the unreliable messages (undead snapshots, player states). Shots are never dropped.
## A walker and a runner cross in front of a standing shooter, one on each side (so one never stands in the way of the other), 10 m away, hp so large they
## never die. The shooter aims at the drawn chest or the drawn head of the one it sees (the NpcView, as the picture shows it) and sends a FIRE exactly as a click does.
## A shot counts as a hit when the server answers with HIT_CONFIRM (head: the confirm says head). Every combination gets --shots shots.
const KINDS := ["walker", "runner"]
const PARTS := ["body", "head"]
var lag := 0.0
var loss := 0.0
var shots := 100
var w: World
var cam: Camera3D
var _confirm := 0
var _beat := 0
var _confirm_head := false
var _lane := {}                  ## kind -> Npc (server)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready() -> void:
	lag = float(Config.args.get("lag", 0)) * 0.001
	loss = float(Config.args.get("loss", 0)) * 0.01
	shots = int(Config.args.get("shots", 100))
	if Config.is_dedicated(): _server(); return
	get_tree().create_timer(900.0).timeout.connect(func() -> void: printerr("[rf] timeout"); get_tree().quit(2))
	Game.session_ready.connect(_go, CONNECT_ONE_SHOT)

# --- server -------------------------------------------------------------------------------------------------
func _server() -> void:
	for msg: int in Net._server_h.keys():
		var orig: Callable = Net._server_h[msg][0]
		var drop: bool = msg == PMsg.STATE
		Net._server_h[msg][0] = func(peer: int, d: Array) -> void:
			if drop and randf() < loss: return
			if lag > 0.0: await get_tree().create_timer(lag * 0.5).timeout
			if msg == PMsg.FIRE and w != null: _diagnose(peer, d)
			if orig.is_valid(): orig.call(peer, d)
	var shooter: PlayerInfo = null
	while shooter == null:
		await _wait(0.2)
		for p: PlayerInfo in Game.players.values():
			if p.id > 1 and p.ready and p.alive and p.name == "Rf": shooter = p
	await _wait(3.0)
	w = Game.world
	if str(Config.args.get("part", "")) == "grenade": return   # no undead for the grenade part
	var c := shooter.position
	var z := {"walker": -10.0, "runner": 10.0}
	for k: String in KINDS:
		var a := Vector3(c.x - 16.0, c.y, c.z + z[k]); var b := Vector3(c.x + 16.0, c.y, c.z + z[k])
		var n := w.npcs.spawn(k, a, {"hp": 1.0e9, "target": "point", "point": b})
		n.meta["ends"] = [a, b]; n.meta["to"] = 1
		_lane[k] = n
	print("[rf] server: lanes laid around ", c)
	var beat := 0
	while true:
		await _wait(0.1)
		beat += 1
		for k: String in KINDS:
			var n: Npc = _lane[k]
			if not is_instance_valid(n) or not n.alive: continue
			if n.state == Npc.S.IDLE:
				n.meta["to"] = 1 - int(n.meta["to"])
				w.npcs.retarget(n, true, (n.meta["ends"] as Array)[n.meta["to"]])

## For every shot that arrives: would it have hit at a look-back a little longer or shorter than the one the server uses? (the offset in ms -> hits, per kind)
## Printed every 100 shots: a spread of offsets that all hit says the rewind is centred on what was drawn; a peak away from 0 says the delay is off by that much.
const OFFS := [-0.06, -0.04, -0.02, 0.0, 0.02, 0.04, 0.06]
var _tally := {}
var _seen := 0
func _diagnose(peer: int, d: Array) -> void:
	if not w.npcs.has_method("_rewind"): return   # the code before the change has no look-back to scan
	var back := clampf(Net.ping_of(peer) / 1000.0 + 0.1, 0.1, 0.25)
	for off: float in OFFS:
		var r: Dictionary = w.npcs.callv("ray", [d[0], (d[1] as Vector3).normalized(), 60.0, maxf(back + off, 0.0)])
		if r.is_empty(): continue
		var key := "%s %+d ms" % [r.npc.kind, roundi(off * 1000.0)]
		_tally[key] = int(_tally.get(key, 0)) + 1
	_seen += 1
	if _seen % 100 == 0:
		var keys := _tally.keys(); keys.sort()
		var line := "[rf] server: shots %d, hits by look-back offset:" % _seen
		for k in keys: line += "  " + str(k) + " = " + str(_tally[k])
		print(line)

# --- client -------------------------------------------------------------------------------------------------
func _go() -> void:
	print("[rf] client in the game")
	await _wait(2.0)
	w = Game.world; cam = w.players.camera()
	var snaps := [NpcManager.SNAP]
	for msg: int in Net._client_h.keys():
		var orig: Callable = Net._client_h[msg]
		var drop := snaps.has(msg)
		var is_confirm: bool = msg == PMsg.HIT_CONFIRM
		Net._client_h[msg] = func(d: Array) -> void:
			if drop and randf() < loss: return
			if lag > 0.0: await get_tree().create_timer(lag * 0.5).timeout
			if is_confirm: _confirm += 1; _confirm_head = d.size() > 2 and bool(d[2])
			if msg == WeaponNet.PROJ_END: _blast(d)
			if orig.is_valid(): orig.call(d)
	if str(Config.args.get("part", "")) == "grenade": await _grenades(); return
	await _wait(8.0)   # the lanes are laid and the first crossing is under way
	var wid := int(Registry.weapons.blaster.id)
	var combos := []
	for k: String in KINDS: for p: String in PARTS: combos.append({"kind": k, "part": p, "n": 0, "hit": 0, "head": 0, "t0": 0.0})
	var origin_peer := cam.global_position
	var total := 0
	var started := Time.get_ticks_msec()
	while total < shots * combos.size() and Time.get_ticks_msec() - started < 800000:
		await get_tree().process_frame
		var pick: Dictionary = {}
		var view: NpcView = null
		for c: Dictionary in combos:
			if int(c.n) >= shots or (not pick.is_empty() and int(c.n) >= int(pick.n)): continue
			var v := _view_of(c.kind, origin_peer)
			if v != null: pick = c; view = v
		if pick.is_empty(): continue
		var data := NpcKinds.data(pick.kind)
		var target := view.position + Vector3.UP * (1.0 if pick.part == "body" else float(data.height) - float(data.radius) * 0.8)
		var from := cam.global_position
		var dir := (target - from).normalized()
		var before := _confirm
		Net.to_server(PMsg.FIRE, [from, dir, wid])
		await _wait(lag + 0.4)
		pick.n += 1; total += 1
		if _confirm > before:
			pick.hit += 1
			if _confirm_head: pick.head += 1
	var ok := true
	for c: Dictionary in combos:
		var line := "[rf] RESULT lag=%d loss=%d %s %s: hit %d of %d" % [roundi(lag * 1000.0), roundi(loss * 100.0), c.kind, c.part, c.hit, c.n]
		if c.part == "head": line += " (counted as head by the server: %d)" % c.head
		print(line)
	print("[rf] DONE")
	get_tree().quit(0)

## The drawn npc of this kind that is crossing now (walking or running, a few metres either side of the shooter's line), or null.
func _view_of(kind: String, at: Vector3) -> NpcView:
	for v: NpcView in w.npcs._views.values():
		if v.kind != kind or v.dead or (v.state != 1 and v.state != 2) or v._mps < 0.5: continue
		if absf(v.position.x - at.x) > 9.0: continue
		return v
	return null

## Part "grenade": six grenades thrown over flat ground in six directions. When the server says where one goes off (PROJ_END), the ball this client draws is
## where it is: the distance from the blast to the drawn ball is what the player sees as "it went off over there".
var _blasts := []
func _blast(d: Array) -> void:
	var v: Dictionary = w.combat.weapons._views.get(int(d[0]), {})
	if v.is_empty() or not is_instance_valid(v.node): _blasts.append(-1.0); return
	_blasts.append(((v.node as Node3D).global_position - (d[1] as Vector3)).length())

func _grenades() -> void:
	await _wait(2.0)
	var origin := cam.global_position
	for i in 6:
		var a := TAU * float(i) / 6.0
		Net.to_server(PMsg.FIRE, [origin, Vector3(cos(a), 0.3, sin(a)).normalized(), 8])
		await _wait(4.5)
	var worst := 0.0
	for b: float in _blasts: worst = maxf(worst, b)
	print("[rf] RESULT lag=%d loss=%d grenade: %d blasts seen, blast to drawn ball: %s m, worst %.2f m" % [roundi(lag * 1000.0), roundi(loss * 100.0), _blasts.size(), str(_blasts.map(func(x: float) -> float: return snappedf(x, 0.01))), worst])
	print("[rf] DONE")
	get_tree().quit(0)
