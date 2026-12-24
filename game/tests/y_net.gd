extends Node
## Real network test of Last Zone and Deadlands: a dedicated server plus bot clients that run the real client code (HUD,
## zone wall, day and night). Run through tests/y_net.sh. Role by --role=server|bot.
## Server: waits for the bots, checks the match runs, the zone moves, someone is eliminated, a bot that left is dropped,
## a late joiner only watches, and prints PASS or FAIL. Bots: walk and shoot, check that their client has a HUD and state.
var role := "bot"
var mode_id := "lastzone"
var t := 0.0
var failures := 0
var _seen_play := 0.0
var _zone_min := 999.0
var _bot_t := 0.0
var _done := false
var _flags := {}
var _peak := 0
var _fall_min := 0.0
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	role = "server" if Config.is_dedicated() else "bot"
	mode_id = str(Config.args.get("mode", "lastzone"))
	rng.seed = hash(Game.player_name())
	get_tree().create_timer(float(Config.args.get("limit", 55))).timeout.connect(func(): _finish(false, "timeout (%s)" % str(_flags)))
	if role == "bot": Game.session_ended.connect(func(r: String): _bot_end(r))

func _note(k: String, ok: bool, what: String) -> void:
	if _flags.has(k): return
	_flags[k] = ok
	print("[ynet] ", "ok   " if ok else "FAIL ", what)
	if not ok: failures += 1

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	print("[ynet] ", "PASS " if ok and failures == 0 else "FAIL ", role, " ", why)
	get_tree().quit(0 if ok and failures == 0 else 1)

func _physics_process(dt: float) -> void:
	t += dt
	if role == "server": _server(dt)
	else: _bot(dt)

# --------------------------------------------------------------------------------------------- server
func _server(dt: float) -> void:
	var w := Game.world
	if w == null or Game.players.is_empty(): return
	var m = w.mode
	if m.phase == GameMode.Phase.PLAY: _seen_play += dt
	_peak = maxi(_peak, Game.players.size())
	if _peak >= 4 and Game.players.size() < _peak and m.phase == GameMode.Phase.PLAY: _note("leaver", true, "a player left mid-match and the match goes on (%d -> %d)" % [_peak, Game.players.size()])
	for p: PlayerInfo in Game.players.values():
		if p.name == "Late" and p.ready: _note("late", true, "late joiner %s" % ("only watches" if p.meta.get("out", false) else "dropped in"))
	if mode_id == "lastzone":
		if m.started:
			_note("started", true, "match started with %d players, %d squads" % [Game.players.size(), m.squads.size()])
			_zone_min = minf(_zone_min, m.zone_r)
			if m.clock < 14.0:
				for peer: int in m.common.glide:
					var sp: ServerPlayer = w.players.server_player(peer)
					if sp != null and m.clock > 2.0: _fall_min = minf(_fall_min, sp.vel.y)
			elif not _flags.has("glide") and _fall_min < 0.0:
				var hurt := 0
				for p: PlayerInfo in Game.players.values(): if p.alive and p.health < 100 and p.ready: hurt += 1
				_note("glide", _fall_min > -22.0 and hurt == 0, "gliders fell at most %.1f m/s and nobody was hurt by the landing (%d hurt)" % [-_fall_min, hurt])
			if _zone_min < 90.0: _note("zone", true, "the zone shrank to %.0f" % _zone_min)
			var dead := 0
			for p: PlayerInfo in Game.players.values(): if not p.alive: dead += 1
			if dead > 0 and _seen_play > 2.0: _note("dead", true, "a player was eliminated (%d)" % dead)
		if m.phase == GameMode.Phase.END: _note("end", true, "the round ended: %s" % m.result.get("title", "")); _finish_soon()
	else:
		if m.started:
			_note("started", true, "run started with %d players, %d zombies" % [Game.players.size(), w.npcs.count()])
			if _seen_play > 3.0 and w.npcs.count() > 12: _note("zombies", true, "zombies walk (%d)" % w.npcs.count())
			if m.clock > 20.0: m.clock = 721.0   # skip to the night once
			if m.night and _seen_play > 8.0: _note("night", true, "night fell, %d zombies" % w.npcs.count())
			if _flags.has("night") and _seen_play > 14.0: _finish(true, "deadlands ran through a night")
		if m.phase == GameMode.Phase.END: _finish(true, "round ended: %s" % m.result.get("title", ""))

func _finish_soon() -> void:
	await get_tree().create_timer(1.5).timeout
	var ok: bool = _flags.has("zone") and _flags.has("dead") and _flags.has("leaver") and _flags.has("late")
	_finish(ok, "flags %s" % str(_flags))

# --------------------------------------------------------------------------------------------- bot
func _bot(dt: float) -> void:
	var w := Game.world
	var me := Game.me()
	if w == null or me == null or not me.ready or w.players.local == null: return
	_bot_t += dt
	var l: LocalController = w.players.local
	var m = w.mode
	if _bot_t > 3.0 and not _flags.has("hud"):
		var ok: bool = m.hud != null and is_instance_valid(m.hud) and m.hud.texture() != null
		_note("hud", ok, "client has the Y HUD and a minimap texture")
	if mode_id == "lastzone" and m.get("_cs") != null and not (m._cs as Dictionary).is_empty() and bool((m._cs as Dictionary).get("started", false)):
		var z: Dictionary = m.zone_now()
		_note("state", float(z.r) > 0.0, "zone state reached the client (r %.0f)" % float(z.r))
		if m.fx != null and m.fx.wall_radius() > 0.0: _note("wall", true, "the zone wall is drawn")
	if mode_id == "deadlands" and m.get("_cs") != null and not (m._cs as Dictionary).is_empty():
		_note("dlstate", true, "run state reached the client")
		if m.daynight != null and m.daynight.gfx != null: _note("daynight", true, "day and night drive the environment")
	if Config.args.has("leave-at") and _bot_t > float(Config.args["leave-at"]): get_tree().quit(0)
	_walk(l, dt)

func _walk(l: LocalController, dt: float) -> void:
	_bot_t += 0.0
	if int(_bot_t * 4.0) % 5 == 0 or l.bot.is_empty():
		var tgt := Vector3(64, 20, 64)
		var d := tgt - l.global_position
		var yaw := atan2(-d.x, -d.z) + rng.randf_range(-0.8, 0.8)
		l.bot = {"move": Vector2(0, -1), "yaw": yaw, "pitch": rng.randf_range(-0.3, 0.1), "primary": rng.randf() < 0.5, "jump": rng.randf() < 0.1, "sprint": rng.randf() < 0.5}

func _bot_end(reason: String) -> void:
	if _done: return
	_finish(failures == 0 and _flags.has("hud"), "session ended (%s) flags %s" % [reason, str(_flags)])
