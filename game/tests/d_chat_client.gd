extends Node
## Client half of the chat / admin test. Run against a dedicated server started with --admin_password=secret:
##   --no-ui --name=Admin --connect=127.0.0.1:PORT --role=a --test=res://tests/d_chat_client.gd
## Role "a" tests chat, rate limits, /admin and the admin commands; role "b" is kicked, banned and comes back.
var _lines: Array = []
var _fails := 0
var _ended: Array = []

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _until(pred: Callable, timeout := 8.0) -> bool:
	var t := 0.0
	while not pred.call() and t < timeout:
		await get_tree().create_timer(0.1).timeout; t += 0.1
	return pred.call()

func _say(t: String) -> void:
	await get_tree().create_timer(0.9).timeout   # stay under the chat rate limit
	Game.services.say(t)

func _has(needle: String) -> bool:
	return _lines.any(func(l): return needle in l[1])

func _ready() -> void:
	get_tree().create_timer(55.0).timeout.connect(func(): print("[test] FAIL timeout"); get_tree().quit(1))
	Game.services.chat_received.connect(func(f, t, _c): _lines.append([f, t]))
	Game.session_ended.connect(func(r): _ended.append(r))
	var ready := await _until(func(): return Game.me() != null and Game.me().ready and Game.world != null, 15.0)
	_check(ready, "in the game")
	if not ready: get_tree().quit(1); return
	if Config.args.get("role", "a") == "a": await _role_a()
	else: await _role_b()
	print("[test] ", "PASS" if _fails == 0 else "FAIL", " chat ", Config.args.get("role", "a"))
	get_tree().quit(1 if _fails else 0)

func _role_a() -> void:
	await _say("hello world")
	_check(await _until(func(): return _has("hello world")), "chat message echoed to the sender")
	await _say("[b]bold[/b]")
	await _until(func(): return _has("bold"))
	_check(_lines.any(func(l): return "bold" in l[1] and "[" not in l[1]), "BBCode stripped")
	await _say("/players")
	_check(await _until(func(): return _has("online")), "/players answers")
	await _say("/map flatgrass")
	_check(await _until(func(): return _has("Only admins")), "commands refused for non-admins")
	await _say("/admin wrong")
	_check(await _until(func(): return _has("Wrong password")), "wrong admin password refused")
	_check(not Game.me().admin, "still not admin")
	await _say("/admin secret")
	_check(await _until(func(): return Game.me().admin), "admin granted")
	await _say("/help")
	_check(await _until(func(): return _has("/kick")), "/help lists admin commands")
	# length cap and rate limit
	_lines.clear()
	await get_tree().create_timer(4.0).timeout
	Game.services.say("x".repeat(500))
	await _until(func(): return _lines.any(func(l): return l[1].begins_with("xxx")))
	_check(_lines.any(func(l): return l[1].begins_with("xxx") and l[1].length() == Services.MAX_CHAT), "long message cut to %d characters" % Services.MAX_CHAT)
	_lines.clear()
	await get_tree().create_timer(4.0).timeout
	for i in 14: Game.services.say("spam %d" % i)
	await get_tree().create_timer(1.5).timeout
	var got := _lines.filter(func(l): return l[1].begins_with("spam")).size()
	_check(got >= 3 and got <= 6, "flood limited to a burst (%d of 14 delivered)" % got)
	_check(_has("too fast"), "flooder is told to slow down")
	# kick / ban cycle with the second client
	_check(await _until(func(): return Game.players.size() == 2, 15.0), "second client joined")
	await _say("/kick Bee")
	_check(await _until(func(): return _has("was kicked")), "/kick announced")
	_check(await _until(func(): return Game.players.size() == 1, 5.0), "kicked player gone")
	_check(await _until(func(): return Game.players.size() == 2, 15.0), "kicked player may rejoin")
	await _say("/ban Bee")
	_check(await _until(func(): return _has("was banned")), "/ban announced")
	await get_tree().create_timer(4.0).timeout
	_check(Game.players.size() == 1, "banned player stays out")
	await _say("/unban Bee")
	_check(await _until(func(): return _has("Unbanned")), "/unban works")
	_check(await _until(func(): return Game.players.size() == 2, 20.0), "unbanned player is back")
	var started := [0]
	Game.session_started.connect(func(): started[0] += 1)
	await _say("/map flatgrass")
	_check(await _until(func(): return Game.map_id == "flatgrass", 20.0), "/map changes the map")
	await _say("/cleanup")
	_check(await _until(func(): return _has("removed")), "/cleanup answers")
	await _say("/frobnicate")
	_check(await _until(func(): return _has("Unknown command")), "unknown command answered")

func _role_b() -> void:
	var kicked := await _until(func(): return _ended.size() > 0, 25.0)
	_check(kicked and "Kicked" in _ended[0], "was kicked: %s" % (_ended[0] if kicked else "-"))
	if not kicked: return
	await get_tree().create_timer(1.0).timeout
	Game.join_game("127.0.0.1", int(str(Config.args.connect).split(":")[1]))
	_check(await _until(func(): return Game.me() != null and Game.me().ready, 15.0), "rejoined after the kick")
	_ended.clear()
	var banned := await _until(func(): return _ended.size() > 0, 15.0)
	_check(banned and "banned" in _ended[0], "was banned: %s" % (_ended[0] if banned else "-"))
	_ended.clear()
	var back := false
	for i in 12:
		Game.join_game("127.0.0.1", int(str(Config.args.connect).split(":")[1]))
		if await _until(func(): return Game.me() != null and Game.me().ready, 3.0): back = true; break
	_check(back, "joined again after /unban")
	await get_tree().create_timer(2.0).timeout
