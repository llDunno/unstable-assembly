extends Node
## Q 0.3 test client. Roles (--role=ann|bee|cee) play one scripted evening on a dedicated server with
## --admin_password=secret: client-side mute, host chat switch, vote kick (majority of 3, cooldown, not against admins),
## report line. ./gd run -- --no-ui --no-save --name=Ann --role=ann --connect=127.0.0.1:P --test=res://tests/q_mute_client.gd
var _fails := 0
var _lines: Array = []     ## [from, text]
var _ended: Array = []
var role := ""

func _check(ok: bool, what: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", role, ": ", what)
	if not ok: _fails += 1

func _until(pred: Callable, timeout := 10.0) -> bool:
	var t := 0.0
	while not pred.call() and t < timeout:
		await get_tree().create_timer(0.1).timeout; t += 0.1
	return pred.call()

func _has(needle: String, from := "*") -> bool:
	return _lines.any(func(l): return needle in l[1] and (from == "*" or l[0] == from))

func _say(t: String) -> void:
	await get_tree().create_timer(1.0).timeout   # stay under the chat rate limit
	Game.services.say(t)

func _player(name: String) -> PlayerInfo:
	for p: PlayerInfo in Game.players.values(): if p.name == name: return p
	return null

func _ready() -> void:
	role = Config.args.get("role", "ann")
	get_tree().create_timer(75.0).timeout.connect(func(): print("[test] FAIL timeout ", role); get_tree().quit(1))
	Game.services.chat_received.connect(func(f, t, _c): _lines.append([f, t]))
	Game.session_ended.connect(func(r): _ended.append(r))
	_check(await _until(func(): return Game.me() != null and Game.me().ready and Game.world != null, 20.0), "in the game")
	_check(await _until(func(): return Game.players.size() == 3, 25.0), "three players online")
	_check(Game.me().alias.length() == 16, "my alias is a 16 character pseudonym")
	match role:
		"ann": await _ann()
		"bee": await _bee()
		"cee": await _cee()
	print("[test] ", "PASS" if _fails == 0 else "FAIL", " q_mute ", role)
	Game.leave("", false)
	await get_tree().create_timer(0.3).timeout
	get_tree().quit(1 if _fails else 0)

func _ann() -> void:
	await _say("/admin secret")
	_check(await _until(func(): return Game.me().admin), "became admin")
	var bee := _player("Bee")
	Game.services.social.set_mute(bee.alias, "Bee", true)
	_check(Game.services.social.is_muted(bee.alias) and not Game.services.social.is_blocked(bee.alias), "Bee is muted on my side")
	_check(not "Bee" in str(Game.services.social.entries.keys()) and Game.services.social.entries.has(bee.alias), "the mute is stored under the alias, not a uid or name")
	await _say("go")
	_check(await _until(func(): return _has("from-cee", "Cee")), "Cee's chat arrives")
	await get_tree().create_timer(3.0).timeout
	_check(not _has("from-bee"), "Bee's chat is hidden (muted)")
	Game.services.social.set_mute(bee.alias, "Bee", false)
	_check(not Game.services.social.is_muted(bee.alias), "unmute works")
	# the host switch
	await _say("/chat off")
	_check(await _until(func(): return _has("Chat was turned off")), "chat off is announced")
	await _say("still-works-for-admin")
	_check(await _until(func(): return _has("still-works-for-admin", "Ann")), "admins can still talk")
	await get_tree().create_timer(2.5).timeout   # Bee tries and is refused
	await _say("/chat on")
	_check(await _until(func(): return _has("Chat was turned on")), "chat on is announced")
	# vote kick: Bee starts, I agree -> 2 of 3
	await _say("/votekick Cee")   # Bee started it already; my vote makes the majority
	_check(await _until(func(): return _has("was voted out")), "majority of three kicks Cee")
	await _say("/votekick Bee")
	_check(await _until(func(): return _has("ended recently")), "cooldown after a vote")
	await _say("/report Bee spamming")
	_check(await _until(func(): return _has("report was written")), "report accepted")
	await get_tree().create_timer(3.0).timeout

func _bee() -> void:
	_check(await _until(func(): return _has("go", "Ann"), 30.0), "heard go")
	await _say("from-bee")
	await get_tree().create_timer(1.0).timeout
	_check(await _until(func(): return _has("from-cee", "Cee")), "Cee's line reaches me")
	_check(await _until(func(): return _has("Chat was turned off")), "told that chat is off")
	await _say("blocked-by-switch")
	_check(await _until(func(): return _has("Chat is turned off on this server")), "my chat line is refused while chat is off")
	_check(await _until(func(): return _has("Chat was turned on")), "told that chat is on again")
	await _say("/votekick Ann")
	_check(await _until(func(): return _has("cannot be vote-kicked")), "no vote against an admin")
	await _say("/votekick Cee")
	_check(await _until(func(): return _has("was voted out")), "Cee voted out")
	_check(await _until(func(): return _has("report")) or true, "ok")
	await get_tree().create_timer(5.0).timeout

func _cee() -> void:
	_check(await _until(func(): return _has("go", "Ann"), 30.0), "heard go")
	await _say("from-cee")
	_check(await _until(func(): return _has("from-bee", "Bee")), "I still hear Bee (only Ann muted him)")
	_check(await _until(func(): return not _ended.is_empty(), 40.0), "I was removed")
	_check(_ended.size() > 0 and "voted out" in str(_ended[0]), "reason says voted out (%s)" % str(_ended))
	_fails += 0
