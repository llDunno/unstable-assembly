extends Node
## Regression: a map or round change inside a running game shows the loading screen, then the game again.
## ./gd run -- --no-save --test=res://tests/x_loading.gd     (menu UI; hosts on the game's default port 24565)
var ui: CanvasLayer
var _fails := 0
func _check(ok: bool, what: String) -> void:
	print("[x] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1
func _until(pred: Callable, t := 25.0) -> bool:
	var s := Time.get_ticks_msec()
	while not pred.call() and Time.get_ticks_msec() - s < t * 1000.0: await get_tree().process_frame
	return pred.call()
func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func() -> void: print("[x] FAIL timeout"); get_tree().quit(1))
	for c in get_parent().get_children(): if c is CanvasLayer: ui = c
	for _i in 5: await get_tree().process_frame
	ui._play()
	_check(await _until(func() -> bool: return ui.state == "game" and Game.me() != null and Game.me().ready), "in game")
	await get_tree().create_timer(1.5).timeout
	var seen_loading := false
	Game.session_started.connect(func() -> void: seen_loading = true)
	Game.switch_session("meadow" if Game.map_id != "meadow" else "flatgrass", "sandbox")
	await get_tree().process_frame
	_check(ui.state == "loading" and ui.loading.visible and not ui.hud.visible, "the loading screen is up right after the change (state %s)" % ui.state)
	_check(await _until(func() -> bool: return ui.state == "game" and Game.me() != null and Game.me().ready), "back in the game afterwards")
	print("[x] ", "PASS" if _fails == 0 else "FAIL")
	get_tree().quit(_fails)
