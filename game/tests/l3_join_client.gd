extends Node
## Client for tests/l3_relay_e2e.sh: joined by relay code, walks around for --stay seconds (default 4) so there is real game traffic, and
## passes when it is in the game and the relay code is shown to it. --expect=direct|relay checks which path was used (from the log line).
var _t := 0.0
var _in := false

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func(): _done(false, "timeout"))
	Game.session_ended.connect(func(r): _done(false, "session ended: " + r))
	Game.services.relay_join_failed.connect(func(r): _done(false, "relay join failed: " + r))
	Game.session_ready.connect(func(): _in = true)

func _process(dt: float) -> void:
	if not _in: return
	_t += dt
	var w := Game.world
	if w != null and w.players.local != null:
		w.players.local.bot = {"move": Vector2(0, -1), "yaw": _t * 0.7, "pitch": 0.0, "primary": false, "jump": int(_t * 2.0) % 4 == 0, "sprint": false}
	if _t > float(Config.args.get("stay", 4.0)):
		var me := Game.me()
		_done(me != null and me.ready and Game.players.size() >= 1 and Game.services.join_code() != "", "in game as %s, %d players, code %s" % [me.name if me else "?", Game.players.size(), Game.services.join_code()])

func _done(ok: bool, why: String) -> void:
	print("[test] ", "PASS " if ok else "FAIL ", why)
	get_tree().quit(0 if ok else 1)
