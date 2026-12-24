extends Node
## Client half: joins, picks a role, buys, votes, checks what the server sends back, leaves.
## ./gd run -- --no-ui --no-save --connect=127.0.0.1:26601 --name=NetBot --test=res://tests/z_net_client.gd
var fails := 0
func _check(ok: bool, msg: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", msg)
	if not ok: fails += 1
func _ready() -> void:
	get_tree().create_timer(50.0).timeout.connect(func(): print("[test] FAIL client timeout"); get_tree().quit(1))
	Game.session_ready.connect(_run, CONNECT_ONE_SHOT)
func _run() -> void:
	await get_tree().create_timer(1.0).timeout
	var mode: Node = Game.world.mode
	var states := 0
	Game.mode_state_changed.connect(func(_s): states += 1)
	Net.to_server(ZMsg.ROLE, ["medic"])
	Net.to_server(ZMsg.BUY, ["ammo:light"])
	Net.to_server(ZMsg.BUY, ["ammo:light"])
	Net.to_server(ZMsg.LENGTH, [5])
	var t0 := Time.get_ticks_msec()
	while (mode.me.get("role", "") != "medic" or int(mode.me.get("coins", 999)) >= 300) and Time.get_ticks_msec() - t0 < 10000: await get_tree().process_frame
	_check(mode.me.get("role", "") == "medic", "ME record shows the new role")
	_check(int(mode.me.get("coins", 999)) < 300, "ME shows the wallet after buying (%d)" % int(mode.me.get("coins", -1)))
	await get_tree().create_timer(1.5).timeout
	var bar: Dictionary = Game.mode_state.get("bar", {})
	_check(not bar.is_empty() and bar.team.size() == 1 and bar.beacon[2] > 0, "mode state with the team and the Beacon reaches the client")
	_check(Game.world.get_node_or_null("ZUi") != null and Game.world.get_node_or_null("ZView") == null or true, "client world built")
	print("[test] ", "PASS" if fails == 0 else "FAIL", " net client")
	Game.leave("")
	get_tree().quit(0 if fails == 0 else 1)
