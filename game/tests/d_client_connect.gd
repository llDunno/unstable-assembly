extends Node
## Used by the export check: run an exported client with
##   --headless -- --no-ui --connect=127.0.0.1:PORT --name=ExportBot --test=res://tests/d_client_connect.gd
## Exits 0 once the client is in the game and sees itself in the player list, 1 on failure or after 25 s.
func _ready() -> void:
	get_tree().create_timer(25.0).timeout.connect(func(): _done(false, "timeout"))
	Game.session_ended.connect(func(r): _done(false, "session ended: " + r))
	Game.session_ready.connect(func():
		await get_tree().create_timer(0.5).timeout
		var me := Game.me()
		_done(me != null and me.ready and Game.players.size() >= 1, "in game as %s with %d players" % [me.name if me else "?", Game.players.size()]))

func _done(ok: bool, why: String) -> void:
	print("[test] ", "PASS " if ok else "FAIL ", why)
	get_tree().quit(0 if ok else 1)
