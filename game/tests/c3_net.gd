extends Node
## C3 network test of the human motion: what other players see of one actor over a real connection.
## Processes (run by c3_net.sh):
##   server   --server ...                  dedicated server: spawns, hits, kills (it judges what it relays)
##   host     --host ...                    listen server that is also the observer (scenario "listen")
##   actor    --connect ... --role=actor    plays a script with the real LocalController: emote, walk, strafe, back, crouch, jump, actions
##   late     --connect ... --role=late     joins about 15 s after the actor and observes it
## The observer reads the RemotePlayer of the actor: its HumanMotion state, hip twist, reverse flag, emote id and the active one-shots.
var role := ""
var scn := "dedicated"
var t := 0.0
var _done := {}
var _fails := 0
var _a_time := -1.0               ## time since the actor was alive (all processes use their own clock from the moment they saw it)
var _seen := {}
var _bot_body := false
var _quit := false
var _obs_peer := 0
var _srv_done := {}

func _ready() -> void:
	role = "server" if Config.is_dedicated() else str(Config.args.get("role", "host"))
	scn = str(Config.args.get("scn", "dedicated"))
	get_tree().create_timer(float(Config.args.get("deadline", 95.0))).timeout.connect(_deadline)
	if Game.world: _make_floor()
	Game.session_started.connect(_make_floor)
	if role == "actor" or role == "late": Game.session_ended.connect(func(_r: String): _finish("session ended"))
	if role == "actor": Game.hotbar[0] = "weapon:blaster"; Game.select(0)

func _make_floor() -> void:
	var w := Game.world
	if w == null: return
	var floor_body := StaticBody3D.new(); floor_body.collision_layer = Layers.WORLD; floor_body.collision_mask = 0
	floor_body.set_meta("kind", "decor")
	var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(100, 1, 100); cs.shape = bs
	floor_body.add_child(cs); w.add_child(floor_body); floor_body.global_position = Vector3(64, 19.5, 64)

func ok(name: String, good: bool, detail := "") -> void:
	if _done.has(name): return
	_done[name] = true
	if good: print("[c3net] ok   ", role, ": ", name, "  ", detail)
	else: _fails += 1; print("[c3net] FAIL ", role, ": ", name, "  ", detail)

func _wants() -> Array:
	match role:
		"actor": return ["own avatar plays the hit it takes", "own avatar plays the heavy knock", "own avatar dies and gets up"]
		"server": return ["server saw the actor alive"]
		_: return ["sees the emote of the actor (fold arms)", "forward: gait at speed", "strafe: hips turned, chest to the view", "backwards: reversed gait", "crouch", "jump: air", "reload one-shot", "melee one-shot", "throw one-shot",
			"directional hit", "heavy hit knocks down", "death", "spawn: gets up"]

func _deadline() -> void:
	for w: String in _wants(): ok(w, false, "never happened")
	_finish("deadline")

func _finish(why: String) -> void:
	if _quit: return
	for w: String in _wants(): ok(w, false, "never happened")
	_quit = true
	print("[test] ", "PASS" if _fails == 0 else "FAIL %d" % _fails, " ", role, " ", why)
	get_tree().quit(0 if _fails == 0 else 1)

func _all_done() -> bool:
	for w: String in _wants(): if not _done.has(w): return false
	return true

func _info(n: String) -> PlayerInfo:
	for p: PlayerInfo in Game.players.values(): if p.name == n: return p
	return null

func _physics_process(dt: float) -> void:
	if _quit: return
	t += dt
	match role:
		"server": _server(dt)
		"actor": _actor(dt)
		"host": _server(dt); _observer(dt)
		_: _observer(dt)
	if role != "server" and role != "host" and _all_done() and t > 5.0: _finish("all checks")

# ---------------------------------------------------------------------------------------------- server
func _server(_dt: float) -> void:
	var a := _info("Actor")
	if a == null or not a.ready: return
	if _a_time < 0.0 and a.alive: _a_time = t; ok("server saw the actor alive", true)
	if _a_time < 0.0: return
	var el := t - _a_time
	var w := Game.world
	if _srv_done.has("killed"):
		if not a.alive and t - float(_srv_done["killed"]) > 4.0 and not _srv_done.has("respawned"):
			_srv_done["respawned"] = true; w.players.spawn(a)
		if t - float(_srv_done["killed"]) > 9.0: _finish("script done")
		return
	if not a.alive: return
	if el > 45.0 and not _srv_done.has("hit1"):
		_srv_done["hit1"] = true
		w.combat.damage(a, 5, null, "test", Vector3(0, 0, 1))          # from the front (the actor looks to -Z)
	if el > 48.0 and not _srv_done.has("hit2"):
		_srv_done["hit2"] = true
		w.combat.damage(a, 40, null, "explosion", Vector3(1, 0, 0))    # heavy: knock-back
	if el > 53.0:
		_srv_done["killed"] = t
		w.players.kill(a, null, "test")


# ---------------------------------------------------------------------------------------------- the actor
func _local() -> LocalController: return Game.world.players.local if Game.world else null

func _actor(dt: float) -> void:
	var c := _local()
	if not _bot_body:
		_bot_body = true
		var o := Outfit.new(); o.body = 7
		WardrobeHub.my_bytes = o.to_bytes(); WardrobeHub._send_mine()
	if c == null: return
	c.third = true      # the own body is only animated while it is drawn
	_own(c)
	if not c.alive: return
	if Game.item() != "weapon:blaster" and "weapon:blaster" in Game.hotbar: Game.select(Game.hotbar.find("weapon:blaster"))
	if _a_time < 0.0: _a_time = 0.0
	_a_time += dt
	var a := _a_time
	c.bot = {"move": Vector2.ZERO, "yaw": 0.0}
	if a > 2.0 and a < 22.0 and c.emote != 6: c.set_emote(6)
	if a >= 22.0 and c.emote != 0 and a < 23.0: c.set_emote(0)
	if a >= 23.0 and a < 25.5: c.bot = {"move": Vector2(0, -1), "yaw": 0.0}
	elif a >= 25.5 and a < 28.0: c.bot = {"move": Vector2(1, 0), "yaw": 0.0}
	elif a >= 28.0 and a < 30.5: c.bot = {"move": Vector2(0, 1), "yaw": 0.0}
	elif a >= 30.5 and a < 33.0: c.bot = {"move": Vector2.ZERO, "crouch": true, "yaw": 0.0}
	elif a >= 33.5 and a < 33.7: c.bot = {"move": Vector2.ZERO, "jump": true, "yaw": 0.0}
	if a > 38.0 and not _seen.has("reload"): _seen["reload"] = true; Game.world.players.local_act(HumanMotion.ACT_RELOAD)
	if a > 39.0 and not _seen.has("melee"): _seen["melee"] = true; Game.world.players.local_act(HumanMotion.ACT_MELEE)
	if a > 40.5 and not _seen.has("throw"): _seen["throw"] = true; Game.world.players.local_act(HumanMotion.ACT_THROW)

## What the actor's own body shows when it is hit and killed.
func _own(c: LocalController) -> void:
	var m := c.avatar._motion
	if m == null: return
	if _active(m, "Hit"): _seen["own_hit"] = true
	if _active(m, "Knock"): _seen["own_knock"] = true
	if m.state == "dead": _seen["own_dead"] = true
	if _seen.has("own_dead") and m.state != "dead" and c.alive: _seen["own_up"] = true
	if _seen.has("own_hit"): ok("own avatar plays the hit it takes", true)
	if _seen.has("own_knock"): ok("own avatar plays the heavy knock", true)
	if _seen.has("own_up"): ok("own avatar dies and gets up", true)

func _active(m: HumanMotion, layer: String) -> bool:
	return bool(m.tree.get("parameters/%s/active" % layer))

# ---------------------------------------------------------------------------------------------- the observer
func _observer(dt: float) -> void:
	var a := _info("Actor")
	if a == null or Game.world == null: return
	var rp := Game.world.players.node_of(a.id) as RemotePlayer
	if rp == null or rp.avatar == null or rp.avatar._motion == null:
		return
	var m := rp.avatar._motion
	var em := (rp.flags >> PMsg.EMOTE_SHIFT) & 15
	if not _seen.has("first"): _seen["first"] = true; print("[c3net] ", role, " first sees the actor at ", snappedf(t, 0.1), " s: state ", m.state, " emote ", em, " flags ", rp.flags)
	if m.state == "emote" and em == 6: ok("sees the emote of the actor (fold arms)", true, "first seen at observer time %.1f s" % t)
	if m.state == "gait" and m.spd > 4.0 and absf(m.twist) < 0.35 and not m.reverse and em == 0: _seen["fwd"] = true
	if _seen.has("fwd"): ok("forward: gait at speed", true, "speed %.1f" % m.spd)
	if m.state == "gait" and m.spd > 4.0 and m.twist < -1.1 and absf(rp.avatar._motion.pose.counter - (-m.twist)) < 0.01 and not m.reverse: ok("strafe: hips turned, chest to the view", true, "twist %.2f counter %.2f" % [m.twist, m.pose.counter])
	if m.state == "gait" and m.reverse and m.spd > 3.0: ok("backwards: reversed gait", true, "speed %.1f twist %.2f" % [m.spd, m.twist])
	if m.state == "crouch": ok("crouch", true)
	if m.state == "air": ok("jump: air", true)
	if _active(m, "Reload"): ok("reload one-shot", true)
	if _active(m, "Melee"): ok("melee one-shot", true)
	if _active(m, "Throw"): ok("throw one-shot", true)
	if _active(m, "Hit"): ok("directional hit", true)
	if _active(m, "Knock"): ok("heavy hit knocks down", true)
	if m.state == "dead": ok("death", true)
	if _done.has("death") and m.state != "dead" and _active(m, "Spawn"): ok("spawn: gets up", true)
