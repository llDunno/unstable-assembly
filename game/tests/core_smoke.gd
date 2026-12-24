extends Node
## Core handshake test. Server: --server --test=res://tests/core_smoke.gd --port=P
## Client: --no-ui --connect=127.0.0.1:P --name=Bot --test=res://tests/core_smoke.gd
## The client passes once it is in the game and sees itself in the player list; the server passes once
## a client was ready and then left.
var _seen_ready := false

func _ready() -> void:
	get_tree().create_timer(20.0).timeout.connect(func(): _done(false, "timeout"))
	if Config.is_dedicated():
		Game.player_changed.connect(func(p: PlayerInfo): if p.ready: _seen_ready = true)
		Game.player_removed.connect(func(_p): _done(_seen_ready, "client left"))
	else:
		Game.session_ready.connect(_check)
		Game.session_ended.connect(func(r): _done(false, "session ended: " + r))

func _check() -> void:
	await get_tree().create_timer(0.5).timeout
	var me := Game.me()
	_done(me != null and me.ready and Game.world != null, "client in game as %s" % (me.name if me else "?"))

func _done(ok: bool, why: String) -> void:
	print("[test] ", "PASS " if ok else "FAIL ", why)
	get_tree().quit(0 if ok else 1)
