extends Node
## A dead address must give up in about 10 s (ENet alone waits 30) and say so. --connect=127.0.0.1:<unused port>
func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	Game.session_ended.connect(func(r: String) -> void:
		var s := (Time.get_ticks_msec() - t0) / 1000.0
		var ok: bool = r == Net.UNREACHABLE and s > 3.0 and s < 20.0
		print("[xnet-dead] ", "ok   " if ok else "FAIL ", "gave up after %.1f s: %s" % [s, r])
		get_tree().quit(0 if ok else 1))
	get_tree().create_timer(40.0).timeout.connect(func() -> void: print("[xnet-dead] FAIL no answer in 40 s"); get_tree().quit(1))
