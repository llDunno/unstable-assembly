extends Node
## Player and combat integration test. One script, three kinds of process, run by tests/c_run.sh:
##   server: --server --port=P --test=res://tests/c_game.gd --scn=move|anticheat|combat|fall|explode
##   bot:    --no-ui --connect=127.0.0.1:P --name=<N> --test=res://tests/c_game.gd --scn=<same> --role=<role>
## Bots drive the real LocalController through its scripted input. The server judges positions and combat;
## each bot judges what it saw. Every process exits 0 on pass, 1 on fail.
const REPORT := 99          ## bot -> server: [position of the other player as displayed, its name]
var scn := ""
var role := ""
var t := 0.0
var dedicated := false
var _done_flag := false
var _floor_made := false
# bot state
var _seen_log: Array = []   ## [time, position] of the observed player
var _kills_seen := 0
var _hits := 0
var _died := 0
var _spawned := 0
var _kicked := ""
var _start := Vector3.ZERO
var _reported := false
var _corr := 0
var _offset := 0.0
# server state
var _reports := {}
var _phase := 0
var _phase_t := 0.0
var _removed := {}
var _spawn_pos := Vector3(64, 20, 64)

func _ready() -> void:
	scn = Config.args.get("scn", "move"); role = Config.args.get("role", "")
	dedicated = Config.is_dedicated()
	get_tree().create_timer(40.0).timeout.connect(func(): _finish(false, "timeout"))
	if Game.world: _make_floor()
	Game.session_started.connect(_make_floor)
	if dedicated:
		Net.on_server(REPORT, func(peer: int, d: Array): _reports[peer] = d, [Proto.V3, Proto.S], 5.0, false)
		Game.player_removed.connect(func(p: PlayerInfo): _removed[p.name] = true)
	else:
		Game.session_ended.connect(func(r: String): _kicked = r; _bot_verdict())
		Game.hotbar[0] = "weapon:blaster"; Game.select(0)

func _make_floor() -> void:
	var w := Game.world
	if w == null: return
	var floor_body := StaticBody3D.new(); floor_body.collision_layer = Layers.WORLD; floor_body.collision_mask = 0
	floor_body.set_meta("kind", "decor")
	var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(100, 1, 100); cs.shape = bs
	floor_body.add_child(cs); w.add_child(floor_body); floor_body.global_position = Vector3(64, 19.5, 64)

func _wall() -> void:
	var b := StaticBody3D.new(); b.collision_layer = Layers.WORLD; b.collision_mask = 0; b.set_meta("kind", "decor")
	var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(20, 6, 1); cs.shape = bs
	b.add_child(cs); Game.world.add_child(b); b.global_position = Vector3(64, 23, 59)

func _finish(ok: bool, why: String) -> void:
	if _done_flag: return
	_done_flag = true
	print("[test] ", "PASS " if ok else "FAIL ", ("server " if dedicated else "bot " + role + " "), why)
	get_tree().quit(0 if ok else 1)

func _info(n: String) -> PlayerInfo:
	for p: PlayerInfo in Game.players.values(): if p.name == n: return p
	return null

func _local() -> LocalController:
	return Game.world.players.local if Game.world else null

func _physics_process(dt: float) -> void:
	if _done_flag: return
	if dedicated: _server(dt)
	else: _bot(dt)

# ===================================================================== server
func _server(dt: float) -> void:
	t += dt
	var w := Game.world
	match scn:
		"move": _srv_move()
		"anticheat": _srv_anticheat()
		"combat": _srv_combat(dt)
		"fall": _srv_fall(dt)
		"explode": _srv_explode(dt)
	if w == null: return

func _alive(n: String) -> PlayerInfo:
	var p := _info(n)
	return p if p != null and p.ready and p.alive else null

func _srv_move() -> void:
	var a := _info("BotA"); var b := _info("BotB")
	if _reports.size() < 2 or a == null or b == null: return
	var seen_b: Vector3 = _reports[a.id][0]; var seen_a: Vector3 = _reports[b.id][0]
	var ea := seen_a.distance_to(a.position); var eb := seen_b.distance_to(b.position)
	var moved := a.position.distance_to(_spawn_pos) > 8.0 and b.position.distance_to(_spawn_pos) > 8.0
	print("[test] move: A at %s seen by B at %s (err %.2f); B at %s seen by A (err %.2f)" % [a.position, seen_a, ea, b.position, eb])
	_finish(ea < 0.6 and eb < 0.6 and moved, "positions seen %.2f / %.2f m off, moved=%s" % [ea, eb, moved])

func _srv_anticheat() -> void:
	var sp := _info("Speedy"); var te := _info("Tele")
	if sp == null or te == null: return
	var ssp := Game.world.players.server_player(sp.id); var ste := Game.world.players.server_player(te.id)
	if ssp == null or ste == null: return
	_phase_t += get_physics_process_delta_time()
	if _phase_t > 7.0:
		var d1 := sp.position.distance_to(_spawn_pos); var d2 := te.position.distance_to(_spawn_pos)
		print("[test] anticheat: speedy corr=%d dist=%.1f, tele corr=%d dist=%.1f, flood removed=%s" % [ssp.corr_id, d1, ste.corr_id, d2, _removed.has("Flood")])
		_finish(ssp.corr_id > 1 and d1 < 45.0 and ste.corr_id > 1 and d2 < 3.0 and _removed.has("Flood"), "speed/teleport corrected, flooder kicked")

func _srv_combat(dt: float) -> void:
	var s := _info("Shooter"); var v := _info("Target")
	if s == null or v == null or not s.ready or not v.ready: return
	_phase_t += dt
	match _phase:
		0:
			if s.alive and v.alive and _phase_t > 1.5:
				Game.world.players.teleport(v, Transform3D(Basis.from_euler(Vector3(0, PI, 0)), Vector3(64, 20, 54)))
				_phase = 1; _phase_t = 0.0
		1:
			if not v.alive:
				var ok := s.kills == 1 and v.deaths == 1 and s.score >= 1
				print("[test] combat: shooter kills=%d score=%d, target deaths=%d" % [s.kills, s.score, v.deaths])
				if not ok: _finish(false, "kill credit missing"); return
				_phase = 2; _phase_t = 0.0
			elif _phase_t > 10.0: _finish(false, "target never died, health %d" % v.health)
		2:
			if v.alive:
				if _phase_t < Game.world.mode.respawn_delay(v) * 0.8: _finish(false, "respawned too early"); return
				_wall()
				Game.world.players.teleport(v, Transform3D(Basis.from_euler(Vector3(0, PI, 0)), Vector3(64, 20, 54)))
				_phase = 3; _phase_t = 0.0
			elif _phase_t > 8.0: _finish(false, "target did not respawn")
		3:
			if not v.alive: _finish(false, "bullets went through the wall")
			elif _phase_t > 3.0: _finish(true, "kill credit, respawn, wall occlusion (target health %d)" % v.health)

func _srv_fall(dt: float) -> void:
	var p := _alive("Faller")
	if p == null and _phase < 3: return
	_phase_t += dt
	match _phase:
		0:
			if _phase_t > 1.5:
				Game.world.players.teleport(p, Transform3D(Basis(), Vector3(64, 34, 64))); _phase = 1; _phase_t = 0.0
		1:
			if _phase_t > 3.0:
				print("[test] fall: health %d after a 14 m drop" % p.health)
				if not (p.health > 15 and p.health < 40 and p.alive): _finish(false, "fall damage wrong: health %d" % p.health); return
				Game.world.players.teleport(p, Transform3D(Basis(), Vector3(64, -30, 64))); _phase = 2; _phase_t = 0.0
		2:
			var q := _info("Faller")
			if q.deaths == 1 and q.alive: _finish(true, "fall damage ok, void kill and respawn ok")
			elif _phase_t > 8.0: _finish(false, "void kill/respawn missing (deaths %d alive %s)" % [q.deaths, q.alive])

func _srv_explode(dt: float) -> void:
	var p := _alive("Boom")
	if p == null and _phase < 3: return
	_phase_t += dt
	match _phase:
		0:
			if _phase_t > 1.5:
				Game.world.combat.explode(p.position + Vector3(0, 0.5, 2), 8.0, 60.0); _phase = 1; _phase_t = 0.0
		1:
			if p.position.y > _spawn_pos.y + 0.4: _phase = 2; _phase_t = 0.0
			elif _phase_t > 2.0: _finish(false, "no launch (y=%.2f)" % p.position.y)
		2:
			if _phase_t > 2.5:
				print("[test] explode: health %d, moved %.1f m" % [p.health, p.position.distance_to(_spawn_pos)])
				if p.health >= 90 or p.health <= 20: _finish(false, "explosion damage wrong: %d" % p.health); return
				Game.world.combat.explode(p.position, 6.0, 400.0); _phase = 3; _phase_t = 0.0
		3:
			var q := _info("Boom")
			if not q.alive and q.deaths == 1: _finish(true, "explosion damaged, launched and killed")
			elif _phase_t > 3.0: _finish(false, "lethal explosion did not kill")

# ===================================================================== bot
func _bot(dt: float) -> void:
	var c := _local()
	if c == null or not c.alive or _kicked != "": return
	if _start == Vector3.ZERO:
		_start = c.global_position
		var me := Game.me()
		if me: _spawned += 1
		Game.world.players.local_spawned.connect(func(): _spawned += 1)
		Game.world.players.local_died.connect(func(_a, _c): _died += 1)
		Game.world.combat.kill_feed.connect(func(_a, _v, _c): _kills_seen += 1)
		Game.world.combat.hit_marker.connect(func(_k): _hits += 1)
		return
	t += dt
	match scn:
		"move": _bot_move(c)
		"anticheat": _bot_anticheat(c)
		"combat": _bot_combat(c)
		"shot": _bot_shot(c)
	_corr = c.corr_echo; _offset = c.global_position.distance_to(_start)
	_observe()

func _observe() -> void:
	var other := "BotB" if role == "a" else "BotA"
	var o := _info(other)
	if o == null or role not in ["a", "b"]: return
	var n := Game.world.players.node_of(o.id)
	if n != null: _seen_log.append([t, n.global_position])

func _bot_move(c: LocalController) -> void:
	if role == "a":
		c.bot = {"move": Vector2(0, -1) if t > 0.5 and t < 3.5 else Vector2.ZERO, "sprint": true, "yaw": 0.0}
	else:
		c.bot = {"move": Vector2(1, 0) if t > 0.5 and t < 3.5 else Vector2.ZERO, "jump": t > 1.5 and t < 1.6, "yaw": 0.0}
	if t > 6.5 and not _reported:
		_reported = true
		var other := _info("BotB" if role == "a" else "BotA")
		var n := Game.world.players.node_of(other.id)
		Net.to_server(REPORT, [n.global_position, other.name])
		get_tree().create_timer(1.0).timeout.connect(_bot_verdict)

func _bot_anticheat(c: LocalController) -> void:
	c.bot = {"move": Vector2.ZERO, "yaw": 0.0}
	match role:
		"speed":
			if t > 1.0 and t < 4.0:
				c.bot = {"move": Vector2(0, -1), "sprint": true, "yaw": 0.0}
				c.global_position += Vector3(0, 0, -0.35)
			if t > 8.0: _bot_verdict()
		"tele":
			if t > 1.0 and not _reported:
				_reported = true; c.global_position += Vector3(30, 0, 0)
			if t > 8.0: _bot_verdict()
		"flood":
			if t > 1.0 and not _reported:
				_reported = true
				for i in 300: Net.to_server(PMsg.USE)
			if t > 8.0: _bot_verdict()
		_:
			if t > 8.0: _bot_verdict()

## Poses for the screenshot test: one bot stands and shoots now and then, one runs back and forth.
func _bot_shot(c: LocalController) -> void:
	if role == "stand":
		c.bot = {"move": Vector2(0.6, -0.8) if t < 0.7 else Vector2.ZERO, "yaw": 0.0 if t < 0.7 else 0.6, "pitch": 0.0,
			"primary": t > 3.0 and t < 7.0 and fmod(t, 1.0) < 0.1}
	else:
		c.bot = {"move": Vector2(-0.3, -1.0) if t > 0.5 else Vector2.ZERO, "sprint": true, "yaw": 0.0 if int(t / 2.0) % 2 == 0 else PI}

func _bot_combat(c: LocalController) -> void:
	c.bot = {"move": Vector2.ZERO, "yaw": 0.0}
	if role == "shooter":
		if Game.item() != "weapon:blaster" and "weapon:blaster" in Game.hotbar: Game.select(Game.hotbar.find("weapon:blaster"))
		var v := _info("Target")
		var n := Game.world.players.node_of(v.id) if v else null
		if n != null and n.global_position.distance_to(c.global_position) > 5.0 and n.global_position.distance_to(c.global_position) < 20.0:
			var d: Vector3 = (n.global_position + Vector3(0, 1.0, 0)) - c.eye_pos()
			c.bot = {"move": Vector2.ZERO, "yaw": atan2(-d.x, -d.z), "pitch": atan2(d.y, Vector2(d.x, d.z).length()),
				"primary": fmod(t, 0.4) < 0.15}
	if t > 24.0: _bot_verdict()

func _bot_verdict() -> void:
	if _done_flag: return
	var ok := false
	var why := ""
	match scn:
		"move":
			var w := _window_speeds()
			ok = w[0] <= 24.0 and w[1] >= 4.0   # a stalled player catches up at up to about 20 m/s on a loaded PC (RemotePlayer), a snap is 35 and more
			why = "displayed other player speed windows: max %.1f m/s, peak walking %.1f m/s" % [w[0], w[1]]
		"anticheat":
			match role:
				"speed": ok = _corr > 1; why = "corrections received %d" % _corr
				"tele": ok = _corr > 1 and _offset < 3.0; why = "corrected back, offset %.1f m, corrections %d" % [_offset, _corr]
				"flood": ok = _kicked != "" and "invalid" in _kicked; why = "kicked: '%s'" % _kicked
				_: ok = true; why = "idle"
		"combat":
			if role == "shooter": ok = _hits >= 4 and _kills_seen >= 1; why = "hit markers %d, kill feed %d" % [_hits, _kills_seen]
			else: ok = _died >= 1 and _spawned >= 2; why = "died %d, spawned %d" % [_died, _spawned]
		_:
			ok = true; why = "stayed connected until the server finished"
	_finish(ok, why)

## [max speed over 0.1 s windows, fastest window] of the observed player's displayed position.
func _window_speeds() -> Array:
	var mx := 0.0; var best := 0.0
	var i := 0
	while i < _seen_log.size():
		var j := i
		while j < _seen_log.size() and _seen_log[j][0] - _seen_log[i][0] < 0.1: j += 1
		if j >= _seen_log.size(): break
		var sp: float = (_seen_log[j][1] - _seen_log[i][1]).length() / maxf(_seen_log[j][0] - _seen_log[i][0], 0.001)
		if sp > mx: print("[c_game] fastest window so far %.1f m/s: t %.2f -> %.2f, from %s to %s" % [sp, _seen_log[i][0], _seen_log[j][0], _seen_log[i][1], _seen_log[j][1]])
		mx = maxf(mx, sp); best = maxf(best, sp)
		i = j
	return [mx, best]
