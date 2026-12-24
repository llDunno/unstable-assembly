extends Node
## L1 Game Master seat, rule ballot and mode options on a dedicated server with three real clients (tests/l1_gm.sh): the host side hands the
## seat to Boss through the chat command, Boss's client sends an action over the network, every one of the 14 actions runs with its effect,
## cooldowns hold, the GM is out of play, the badge reaches everybody, the ballot is voted by the other two clients and adds a twist.
var fails := 0

func _check(ok: bool, what: String) -> void:
	print("[l1] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

func _until(pred: Callable, timeout: float) -> bool:
	var t := Time.get_ticks_msec()
	while not pred.call() and Time.get_ticks_msec() - t < timeout * 1000.0: await get_tree().create_timer(0.05).timeout
	return pred.call()

func _mode() -> RoundMode: return Game.world.mode as RoundMode
func _named(n: String) -> PlayerInfo:
	for p: PlayerInfo in Game.players.values(): if p.name == n: return p
	return null

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 75))).timeout.connect(func(): print("[l1] FAIL timeout"); get_tree().quit(1))
	_check(await _until(func(): return Game.players.values().filter(func(p): return p.ready).size() >= 3, 40.0), "three players are in")
	_check(await _until(func(): return Game.world != null and _mode().phase == GameMode.Phase.PLAY, 30.0), "the round is playing")
	await _seat()
	await _actions()
	await _ballot()
	await _options()
	await _release()
	print("[l1] ", "PASS" if fails == 0 else "FAIL", " l1_gm_server")
	get_tree().quit(0 if fails == 0 else 1)

func _seat() -> void:
	var mode := _mode(); var mx := mode.mx
	var admin := PlayerInfo.new(); admin.id = 9999; admin.name = "Host"; admin.admin = true
	var non_admin := PlayerInfo.new(); non_admin.id = 9998; non_admin.name = "Nobody"
	Game.services._command(9998, non_admin, "/gm Boss")
	_check(mx.gm.current() == null, "a player who is not an admin cannot give the seat")
	Game.services._command(9999, admin, "/gm Boss")
	var boss := _named("Boss")
	_check(mx.gm.current() == boss and MxGm.peer == boss.id, "/gm Boss gives Boss the seat")
	_check(boss.noclip and mode.can_noclip(boss) and mode.get_loadout(boss).is_empty(), "the Game Master flies and holds nothing")
	_check(not mode.can_damage(null, boss) and not mode.can_damage(boss, _named("P1")) and not mode.can_use_weapon(boss), "the Game Master cannot hurt or be hurt")
	_check(not mode.members().has(boss) and not mode.living().has(boss), "the Game Master is not a competitor (members %d)" % mode.members().size())
	var s: Dictionary = mode.state().mx
	_check(s.has("gm") and s.gm.name == "Boss" and s.gm.used == 0, "the badge is in the state everybody gets")
	_check(await _until(func(): return mx.gm.used >= 1, 20.0), "Boss's own client used an action over the network")
	_check(String(mx.gm.last).begins_with("Explosion"), "the last action is named (%s)" % mx.gm.last)
	var used := mx.gm.used
	mx.gm._gap_until = 0
	_check(not mx.gm.act(boss.id, "explosion") and mx.gm.used == used, "the same action again is refused by its cooldown")
	_check(not mx.gm.act(_named("P1").id, "drones") and mx.gm.used == used, "only the Game Master can act")

func _actions() -> void:
	var mode := _mode(); var mx := mode.mx; var gm := mx.gm
	var boss := _named("Boss")
	_check(MxGm.ACTIONS.size() >= 12, "%d actions on the bar (at least 12)" % MxGm.ACTIONS.size())
	var props0 := mode.world.props.props.size()
	gm._ready_at.clear()
	for a: Dictionary in MxGm.ACTIONS:
		gm._gap_until = 0
		boss.pitch = -0.4
		var ok := gm.act(boss.id, a.id, "Hello everyone")
		_check(ok, "action %s runs" % a.id)
	_check(mode.drones.count() >= 3, "drones: %d in the air" % mode.drones.count())
	_check(mode.world.npcs.count() >= 1, "zombies: %d walking" % mode.world.npcs.count())
	_check(mx.timed.has("low_gravity") and mx.timed.has("slippery") and mx.timed.has("fog") and mx.timed.has("double_speed"), "moon, ice, fog and adrenaline are timed effects")
	_check(is_equal_approx(PMsg.gravity_scale, MxRules.GRAVITY_LOW) and PMsg.grip_scale < 0.2 and PMsg.speed_scale > 1.5, "their movement numbers are in force (%s)" % str(mx.mods))
	_check(mode.world.props.props.size() >= props0 + 4, "barrel drop and supply crate added props")
	_check(Engine.time_scale < 1.0, "slow motion runs (%.2f)" % Engine.time_scale)
	_check(gm.used == MxGm.ACTIONS.size() + 1 or gm.used >= MxGm.ACTIONS.size(), "%d actions counted" % gm.used)
	var st: Dictionary = mx.state().gm
	_check(st.cd.size() >= 10, "the state carries the cooldowns (%d)" % st.cd.size())
	_check(await _until(func(): return Engine.time_scale == 1.0, 9.0), "slow motion ends by itself")
	_check(await _until(func(): return not mx.timed.has("fog") and mx.mods[0] == 1.0 or mx.timed.is_empty(), 16.0), "timed effects end by themselves")
	_check(await _until(func(): return mode.world.items.loot_count() >= 1, 6.0), "the supply drop landed with loot (%d items)" % mode.world.items.loot_count())

func _ballot() -> void:
	var mode := _mode(); var mx := mode.mx
	mx.timed.clear(); mx.recompute()
	var p1 := _named("P1")
	_check(mx.ballot.propose(p1, "fog").begins_with("Proposed"), "/propose puts a pick on the next ballot")
	_check(mx.ballot.start(), "a ballot opens")
	var b: Dictionary = mode.state().mx.ballot
	_check(b.options.size() == 4 and b.options[3] == "" and "fog" in b.options, "three twists, one of them proposed, and keep (%s)" % str(b.options))
	var want: String = b.options[1]
	# the clients P1 and P2 vote for option 1 from their own processes
	_check(await _until(func(): return not mx.ballot.open, 25.0), "the ballot closes once both players voted")
	_check(want in mx.active, "option 1 won and is added to the round (%s in %s)" % [want, str(mx.active)])
	_check(mode.state().mx.get("ballot", {}).is_empty(), "the ballot is gone from the state")

func _options() -> void:
	var mode := _mode()
	var ocfg := ModeOptions.find("barricade", "barricade_waves")
	_check(not ocfg.is_empty() and ModeOptions.set_value(ocfg, 10) and int(Config.sv("barricade_waves", 0)) == 10, "barricade_waves can be set (Config.sv reads %s)" % str(Config.sv("barricade_waves", 0)))
	_check(not ModeOptions.set_value(ocfg, 7), "an impossible value is refused")
	var dd := ModeOptions.find("deadlands", "deadlands_days")
	_check(ModeOptions.set_value(dd, 99) and int(Config.sv("deadlands_days", 1)) == 7, "numbers are clamped to the range")
	_check(ModeOptions.set_value(ModeOptions.find("deadlands", "deadlands_pvp"), true) and bool(Config.sv("deadlands_pvp", false)), "deadlands_pvp switches on")
	_check(ModeOptions.set_value(ModeOptions.find("lastzone", "lastzone_squad"), 3) and int(Config.sv("lastzone_squad", 0)) == 3, "lastzone_squad is a choice")
	for k in ["barricade_waves", "deadlands_days", "deadlands_pvp", "lastzone_squad"]: Config.args.erase(k)
	var admin := PlayerInfo.new(); admin.id = 9999; admin.name = "Host"; admin.admin = true
	Game.services._command(9999, admin, "/option mutators false")
	_check(not bool(Config.sv("mutators", true)) and not mode.mx.ballot.enabled(), "/option mutators false turns the twists off")
	_check(mode.state().mx.opts.get("mutators") == false, "the state shows the option for the pause menu")
	Game.services._command(9999, admin, "/option mutators true")
	_check(bool(Config.sv("mutators", false)), "and on again")
	_check(ModeOptions.for_mode("brawl").size() == 2 and ModeOptions.for_mode("sandbox").is_empty() and ModeOptions.for_mode("barricade").size() == 3, "options per mode: brawl 2, sandbox none, barricade 3")

func _release() -> void:
	var mode := _mode(); var mx := mode.mx
	var boss := _named("Boss")
	mx.gm.assign(null)
	_check(mx.gm.current() == null and MxGm.peer == 0 and not boss.noclip, "taking the seat away makes Boss a player again")
	_check(mode.members().has(boss), "and Boss counts again")
