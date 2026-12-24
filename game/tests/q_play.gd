extends Node
## Q 0.4: the first Play opens the Yard, later Plays open the Meadow, and the host dialog offers the Yard.
## ./gd shot 60 -- --no-save --test=res://tests/q_play.gd      (menu UI, hosts on the game's default ports 24565+)
var ui: CanvasLayer
var _fails := 0

func _check(ok: bool, what: String) -> void:
	print("[q] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _in_game(map: String) -> bool: return ui.state == "game" and Game.map_id == map and Game.me() != null and Game.me().ready

func _until(pred: Callable, t := 25.0) -> bool:
	var s := Time.get_ticks_msec()
	while not pred.call() and Time.get_ticks_msec() - s < t * 1000.0: await get_tree().process_frame
	return pred.call()

func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func(): print("[q] FAIL timeout"); get_tree().quit(1))
	for c in get_parent().get_children(): if c is CanvasLayer: ui = c
	for _i in 5: await get_tree().process_frame
	Config.settings.set_value("user", "yard_seen", false)
	ui._play()
	_check(await _until(func(): return _in_game("yard")), "first Play loads the Yard (map %s)" % Game.map_id)
	_check(bool(Config.setting("yard_seen", false)), "and remembers it")
	await get_tree().create_timer(1.0).timeout
	Game.leave("")
	await get_tree().create_timer(1.0).timeout
	ui._play()
	_check(await _until(func(): return _in_game("meadow")), "second Play loads the Meadow (map %s)" % Game.map_id)
	Game.leave("")
	_check("yard" in ui.host._maps, "the host dialog lists the Yard")
	print("[q] ", "PASS" if _fails == 0 else "FAIL")
	get_tree().quit(1 if _fails else 0)
