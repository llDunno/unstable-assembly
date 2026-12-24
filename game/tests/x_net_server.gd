extends Node
## Server half of x_net.sh. --scenario=names (look-alike names and /trust) | idle (does nothing; the client checks).
var _fails := 0

func _check(ok: bool, what: String) -> void:
	print("[xnet] ", "ok   " if ok else "FAIL ", what)
	if not ok: _fails += 1

func _until(pred: Callable, timeout: float) -> bool:
	var t := Time.get_ticks_msec()
	while not pred.call() and Time.get_ticks_msec() - t < timeout * 1000.0: await get_tree().create_timer(0.1).timeout
	return pred.call()

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 60))).timeout.connect(func() -> void: print("[xnet] server timeout"); get_tree().quit(1))
	if str(Config.args.get("scenario", "idle")) == "names":
		await _until(func() -> bool: return Game.players.values().filter(func(p: PlayerInfo) -> bool: return p.ready).size() >= 3, 40.0)
		var names: Array = Game.players.values().map(func(p: PlayerInfo) -> String: return p.name)
		print("[xnet] names online: ", names)
		_check(names.size() == 3 and _distinct_ignoring_case(names), "no two players have names that differ only by case")
		await _until(func() -> bool: return not Game.world.logic.perm.names.is_empty(), 25.0)
		await get_tree().create_timer(1.0).timeout
		var trusted: Dictionary = Game.world.logic.perm.names
		print("[xnet] trusted: ", trusted.values())
		_check(trusted.size() == 1 and trusted.values()[0] == "Alice", "'/trust Alice' trusted exactly Alice")
		print("[xnet] server done, failures=", _fails)
		get_tree().quit(1 if _fails > 0 else 0)
	else:
		await get_tree().create_timer(float(Config.args.get("limit", 60)) - 2.0).timeout
		get_tree().quit(0)

func _distinct_ignoring_case(names: Array) -> bool:
	var seen := {}
	for n: String in names: seen[n.to_lower()] = true
	return seen.size() == names.size()
