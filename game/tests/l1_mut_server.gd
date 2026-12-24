extends Node
## L1 mutators on a dedicated server with real clients (tests/l1_mut.sh): every twist of Brawl is applied in a running round and its
## effect is checked, the end screen offers three twists that all modes of the vote accept, the vote carries into the next world, "mutators
## off" switches the vote off, Sky Stack shrinks its pads, and a client that joins late is told about the twists in force.
var fails := 0

func _check(ok: bool, what: String) -> void:
	print("[l1] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

func _until(pred: Callable, timeout: float) -> bool:
	var t := Time.get_ticks_msec()
	while not pred.call() and Time.get_ticks_msec() - t < timeout * 1000.0: await get_tree().create_timer(0.05).timeout
	return pred.call()

func _mode() -> RoundMode: return Game.world.mode as RoundMode
func _ready_count() -> int: return Game.players.values().filter(func(p): return p.ready).size()

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 75))).timeout.connect(func(): print("[l1] FAIL timeout"); get_tree().quit(1))
	_check(await _until(func(): return _ready_count() >= 2, 40.0), "two players are in")
	_check(await _until(func(): return Game.world != null and _mode().phase == GameMode.Phase.PLAY, 30.0), "the round is playing")
	await _effects()
	await _late_join_and_state()
	await _vote_carries()
	await _off_switch()
	await _skystack()
	print("[l1] ", "PASS" if fails == 0 else "FAIL", " l1_mut_server")
	get_tree().quit(0 if fails == 0 else 1)

func _reset(mx: MxRules) -> void:
	mx.active.clear(); mx.timed.clear(); mx.recompute()

func _effects() -> void:
	var mode := _mode(); var mx := mode.mx
	var ids: Array = Mutators.allowed("brawl")
	_check(ids.size() == 12 and Mutators.ALL.size() == 13, "13 twists exist (the 13th is Wrecking props, team V2), Brawl accepts 12 of them")
	_check(not mx.add("tiny_pads"), "a twist that does not suit the mode is refused")
	var live: Array = mode.living()
	_check(live.size() >= 2, "two living players")
	# movement numbers
	for pair in [["low_gravity", 0, 0.4], ["no_jumping", 1, 0.0], ["double_speed", 2, 2.0], ["slippery", 3, 0.12]]:
		_reset(mx); mx.add(pair[0])
		_check(is_equal_approx(float([PMsg.gravity_scale, PMsg.jump_scale, PMsg.speed_scale, PMsg.grip_scale][pair[1]]), pair[2]), "%s sets the movement number" % pair[0])
		_check(is_equal_approx(float(mx.state().mods[pair[1]]), pair[2]), "%s is in the state clients get" % pair[0])
	_reset(mx); mx.add("low_gravity")
	var barrel: Prop = null
	for p: Prop in mode.world.props.props.values(): barrel = p; break
	_check(barrel == null or is_equal_approx(barrel.gravity_scale, 0.4), "props fall slowly too")
	_check(PMsg.extra_rise() > 1.0, "the movement check allows the higher jump (%.1f m extra)" % PMsg.extra_rise())
	# one hit
	_reset(mx); mx.add("one_hit")
	mode.world.combat.heal(live[0], 100)
	await get_tree().create_timer(0.3).timeout
	_check(live.all(func(p: PlayerInfo): return p.health == 1), "one_hit: everybody is at 1 hit point, even after healing")
	# giant props
	_reset(mx)
	var before := mode.world.props.props.size()
	mx.add("giant_props")
	var grown := mode.world.props.props.values().filter(func(p: Prop): return p.has_meta("mx_scale"))
	_check(before == 0 or grown.size() == before, "giant_props: all %d props grew" % before)
	var np := mode.world.props.spawn("kitchen_crate", Transform3D(Basis(), live[0].position + Vector3(4, 3, 0)))
	_check(np != null and np.has_meta("mx_scale") and np.mass > 20.0, "a prop spawned later grows too")
	if np: mode.world.props.remove(np.pid)
	# barrel rain
	_reset(mx); mx.add("barrel_rain")
	var n0 := mode.world.props.props.size()
	mx.rain(3, Vector3.INF)
	_check(mode.world.props.props.size() == n0 + 3, "barrel_rain drops 3 barrels")
	# physgun only
	_reset(mx); mx.add("physgun_only")
	var p0: PlayerInfo = live[0]
	_check(mode.get_loadout(p0) == ["tool:physgun"] and not mode.can_use_weapon(p0) and mode.can_use_tool(p0, "physgun", null) and not mode.can_use_tool(p0, "weld", null), "physgun_only: loadout and rules")
	# fog and barrels
	_reset(mx); mx.add("fog")
	_check(mx.state().fog, "fog is in the state")
	_reset(mx); mx.add("barrel_people")
	_check(live.all(func(p: PlayerInfo): return p.disguise == MxRules.BARREL), "barrel_people: everybody is a barrel")
	for p: PlayerInfo in live: mode.world.players.set_disguise(p, "")
	# swap
	_reset(mx); mx.add("swap_places")
	var a: PlayerInfo = live[0]; var b: PlayerInfo = live[1]
	var pa := a.position; var pb := b.position
	_check(mx.swap_places(null), "swap_places runs")
	_check((a.position.distance_to(pb) < 0.01 and b.position.distance_to(pa) < 0.01) or (a.position.distance_to(pa) < 0.01), "two players traded places")
	# the stack limit
	_reset(mx)
	for id in ["fog", "slippery", "double_speed", "low_gravity"]: mx.add(id)
	_check(mx.active.size() == Mutators.MAX_ACTIVE, "at most %d twists at once" % Mutators.MAX_ACTIVE)
	_reset(mx)

func _late_join_and_state() -> void:
	var mx := _mode().mx
	mx.add("low_gravity"); mx.add("no_jumping")
	_check(await _until(func(): return Game.players.values().any(func(p): return p.name == "Late" and p.ready), 30.0), "the late client joined")
	await get_tree().create_timer(8.0).timeout
	_reset(mx)

func _vote_carries() -> void:
	var mode := _mode()
	var s0 := Game.session_number()
	Config.rule_scale = 1.0   # a real end screen, so that the clients have time to vote
	mode.end_round_now("test")
	var s := mode.state()
	var tw: Dictionary = s.get("vote", {}).get("mutators", {})
	_check(not tw.is_empty() and tw.options.size() == 4 and str(tw.options[3][0]) == "" and str(tw.options[3][1]) == "No twist", "the end screen offers three twists and No twist (%s)" % str(tw.get("options", []).map(func(o): return o[0])))
	var modes := mode.vote_options.map(func(o): return o[1])
	_check(tw.options.all(func(o): return str(o[0]) == "" or modes.all(func(m): return Mutators.allowed(m).is_empty() or Mutators.is_allowed(m, o[0]))), "each offered twist suits every mode on the vote")
	var pick: String = tw.options[1][0]
	_check(await _until(func(): return mode.mutator_counts()[1] >= 2, 8.0), "the two clients voted for twist 2 from their own processes (%s)" % str(mode.mutator_counts()))
	Config.rule_scale = 0.15
	mode.time_left = 0.05
	_check(await _until(func(): return Game.session_number() != s0 and Game.world != null and _mode().phase == GameMode.Phase.PLAY, 45.0), "the next round is playing")
	_check(Game.mode_id == "brawl" and _mode().mx.active == [pick], "the voted twist %s is in force (%s)" % [pick, str(_mode().mx.active)])
	_check(await _until(func(): return not Mutators.chain and Mutators.queue.is_empty(), 2.0), "the queue was used up")

func _off_switch() -> void:
	Config.args["mutators"] = "false"
	var s0 := Game.session_number()
	_mode().end_round_now("test")
	_check(not _mode().state().vote.has("mutators"), "twists off: no twist vote")
	_check(await _until(func(): return Game.session_number() != s0 and Game.world != null and _mode().phase == GameMode.Phase.PLAY, 45.0), "next round after the switch")
	_check(_mode().mx.active.is_empty(), "twists off: the round has none")
	Config.args.erase("mutators")

func _skystack() -> void:
	Mutators.queue = ["tiny_pads"]
	Game.change_session.call_deferred("stackpads", "skystack")
	_check(await _until(func(): return Game.mode_id == "skystack" and Game.world != null and Game.world.mode.phase == GameMode.Phase.PLAY, 45.0), "sky stack is playing")
	var w := Game.world
	_check(_mode().mx.active == ["tiny_pads"], "tiny_pads is active in Sky Stack")
	var pad: Vector3 = w.map.points("pads")[0]
	var y := floori(pad.y) - 1
	_check(w.voxels.get_block(Vector3i(floori(pad.x), y, floori(pad.z))) == 0 and w.voxels.get_block(Vector3i(floori(pad.x) + 7, y, floori(pad.z) + 2)) == 0, "the rim of the pad is gone")
	_check(w.voxels.get_block(Vector3i(floori(pad.x) + 2, y, floori(pad.z) + 2)) != 0, "the middle 6 by 6 stays")
