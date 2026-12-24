extends Node
## Q 0.1 client half. role=seq: joins several times with one key (127.0.0.1, localhost, LAN address, a signature
## that is broken, an address that is not the server's) and checks what the server does. role=other: one join with its
## own key. ./gd run -- --no-ui --no-save --name=Seq --role=seq --connect=127.0.0.1:P --test=res://tests/q_id_client.gd
var _fails := 0
var _lines: Array = []
var _ended: Array = []

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _until(pred: Callable, timeout := 12.0) -> bool:
	var t := 0.0
	while not pred.call() and t < timeout:
		await get_tree().create_timer(0.1).timeout; t += 0.1
	return pred.call()

func _in_game() -> bool: return Game.me() != null and Game.me().ready and Game.world != null

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func(): print("[test] FAIL timeout"); get_tree().quit(1))
	Game.services.chat_received.connect(func(_f, t, _c): _lines.append(t))
	Game.session_ended.connect(func(r): _ended.append(r))
	var port := int(str(Config.args.connect).split(":")[1])
	if Config.args.get("role", "seq") == "other":
		_check(await _until(_in_game), "other: in the game")
		await get_tree().create_timer(1.0).timeout
		_end(); return
	_check(await _until(_in_game), "1: joined via 127.0.0.1")
	await _again("localhost", port); _check(await _until(_in_game), "2: joined via localhost")
	var lan := Services.lan_ip()
	if lan != "": await _again(lan, port); _check(await _until(_in_game), "3: joined via LAN address " + lan)
	else: await _again("127.0.0.1", port); _check(await _until(_in_game), "3: joined again (no LAN address on this machine)")
	# a broken signature is refused
	_ended.clear()
	Game.test_tamper = "sig"
	await _again("127.0.0.1", port)
	_check(await _until(func(): return not _ended.is_empty()), "4: broken signature ends the session")
	_check(_ended.size() > 0 and "Identity" in str(_ended[0]), "4: reason mentions the identity check (%s)" % str(_ended))
	# signed for an address that is not this server's (what a relayed login looks like): accepted but unbound
	Game.test_tamper = "addr:evil.example:%d" % port
	await _again("127.0.0.1", port)
	_check(await _until(_in_game), "5: relayed-address login is accepted")
	_lines.clear()
	Game.services.say("/admin secret")
	_check(await _until(func(): return _lines.any(func(l): return "could not be verified" in l)), "5: unbound identity cannot become admin")
	_check(not Game.me().admin, "5: still not admin")
	Game.test_tamper = ""
	_end()

func _again(host: String, port: int) -> void:
	Game.leave("", false)
	await get_tree().create_timer(1.2).timeout
	Game.join_game(host, port)

func _end() -> void:
	print("[test] ", "PASS" if _fails == 0 else "FAIL", " q_id_client ", Config.args.get("role", "seq"))
	Game.leave("", false)
	await get_tree().create_timer(0.5).timeout
	get_tree().quit(1 if _fails else 0)
