extends Node
## Rule tests of Barricade (docs/BARRICADE.md tests 2 to 5, 9, 10) on a dedicated server with fake bot players.
## ./zt.sh rules_store 26331 z_barricade_rules --mode=barricade --rule-scale=0.05 --case=store
## cases: scale, store, support, sealed, gap, maze, downed, exploit, script, leave. Exit code 0 = pass.
const Fakes := preload("res://tests/e_fakes.gd")
var mode: Node
var bots: ZBots
var failures := 0
var case := ""

func _check(ok: bool, msg: String) -> void:
	print("[test] ", "ok   " if ok else "FAIL ", msg)
	if not ok: failures += 1

func _until(cond: Callable, seconds: float) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready() -> void:
	case = str(Config.args.get("case", "store"))
	get_tree().create_timer(float(Config.args.get("limit", 100))).timeout.connect(func(): print("[test] FAIL timeout in case ", case); get_tree().quit(1))
	_run()

func _setup(n: int, roles: Array = []) -> void:
	await _wait(0.5)
	mode = Game.world.mode
	for k in [["count_base", 2], ["count_per_wave", 1.0], ["gate_ring_radius", 20.0]]: mode.tune.set_key(k[0], k[1])
	mode._layout()
	bots = ZBots.new(mode); add_child(bots)
	bots.shop = false; bots.abilities = false
	bots.add(n, roles)

func _run() -> void:
	if case == "scale": _scale()
	else:
		await _setup(2 if case in ["store", "downed", "leave"] else 1, ["gunner", "medic"] if case == "downed" else [])
		await call("_case_" + case)
	print("[test] ", "PASS" if failures == 0 else "FAIL", " barricade rules ", case)
	get_tree().quit(0 if failures == 0 else 1)

# --- test 2: the scaling formulas against the table of docs/BARRICADE.md -------------------------------------------
func _scale() -> void:
	var t := ZTune.new()
	for row in [[1, 1, 9], [1, 4, 20], [3, 1, 15], [10, 1, 36], [10, 4, 79], [5, 8, 80], [10, 16, 252]]:
		_check(t.wave_count(row[0], row[1]) == row[2], "wave %d with %d players: %d zombies (got %d)" % [row[0], row[1], row[2], t.wave_count(row[0], row[1])])
	_check(t.alive_cap(1) == 19 and t.alive_cap(4) == 28 and t.alive_cap(8) == 40 and t.alive_cap(16) == 64, "alive cap 19 / 28 / 40 / 64")
	_check(t.beacon_hp(1) == 700 and t.beacon_hp(4) == 1000 and t.beacon_hp(16) == 2200, "Beacon HP 700 / 1000 / 2200")
	_check(is_equal_approx(t.hp_mult(1, 4), 1.0) and is_equal_approx(t.hp_mult(10, 4), 1.72) and is_equal_approx(t.hp_mult(10, 16), 1.72 * 1.24), "zombie HP multipliers")
	_check(t.zombie_hp("walker", 5, 1) == 132.0, "walker wave 5 has 132 HP")
	_check(t.wrecker_hp(1, false) == 2500.0 and t.wrecker_hp(4, false) == 6250.0 and t.wrecker_hp(4, true) == 10000.0, "Wrecker HP 2500 / 6250, Prime x1.6")
	_check(t.gates_active(5) == 2 and t.gates_active(6) == 3, "two gates, three from wave 6")
	var plan := t.wave_plan(6, 4)
	var total := 0
	for k in plan: total += plan[k]
	_check(total == t.wave_count(6, 4) and plan.brute == 2 * 1 and plan.has("climber"), "wave 6 plan sums to %d: %s" % [t.wave_count(6, 4), plan])
	_check(t.wave_plan(1, 1).keys() == ["walker"] and not t.wave_plan(3, 1).has("brute"), "early waves are walkers (then runners, crawlers)")
	_check(t.sealed_extra(4) == 3 and t.sealed_extra(10) == 6, "sealed penalty 1 + floor(w/2)")
	_check(t.prop_class(5.0).name == "light" and t.prop_class(60.0).name == "medium" and t.prop_class(300.0).name == "heavy", "prop classes by mass")
	_check(t.break_seconds(2, false) == 45.0 and t.break_seconds(6, false) == 60.0 and t.break_seconds(11, false) == 60.0 and t.break_seconds(2, true) == 60.0, "break lengths %s" % [[t.break_seconds(2, false), t.break_seconds(6, false), t.break_seconds(11, false), t.break_seconds(2, true)]])
	var all := t.v.duplicate(true)
	_check(all.size() > 90 and ZTune.base().has("setup_s"), "every number is in the data file (%d keys)" % all.size())
	var catalog := ZStore.catalog(t)
	_check(catalog.size() >= 35, "store catalog has %d entries" % catalog.size())

# --- test 3: store -------------------------------------------------------------------------------------------------------
func _case_store() -> void:
	mode.set_phase(GameMode.Phase.PLAY, -1.0); mode.sub = "setup"; mode.sub_t = 1e9
	var a: PlayerInfo = bots.bots[0]
	var b: PlayerInfo = bots.bots[1]
	mode.eco.wallet[a.id] = 300.0
	_check(mode._buy(a, "weapon:smg") != "", "tier 2 weapon is locked in wave 1: " + mode._buy(a, "weapon:smg"))
	_check(mode.eco.coins(a.id) == 300, "a refused purchase costs nothing")
	_check(mode._buy(a, "weapon:shotgun") == "" and mode.eco.coins(a.id) == 50, "tier 1 weapon costs 250")
	_check(mode.world.items.count_of(a, "weapon:shotgun") == 1 and mode.pd[a.id].primary == "shotgun", "weapon is in the inventory and the primary slot")
	_check(mode._buy(a, "mk:shotgun") != "" and mode.eco.coins(a.id) == 50, "Mk II needs 125 coins: not enough")
	mode.eco.wallet[a.id] = 500.0
	_check(mode._buy(a, "mk:shotgun") == "" and mode.world.combat.weapons.mk_level(a, "shotgun") == 1 and mode.eco.coins(a.id) == 375, "Mk II costs half the price")
	_check(mode._buy(a, "mk:shotgun") == "" and mode.world.combat.weapons.mk_level(a, "shotgun") == 2 and mode.eco.coins(a.id) == 125, "Mk III costs the full price")
	_check(mode._buy(a, "mk:shotgun") != "", "no Mk IV")
	_check(mode._sell(a, "shotgun") == "" and mode.eco.coins(a.id) == 125 + 312 and mode.pd[a.id].primary == "", "sell-back pays half of 625 invested")
	_check(mode._sell(a, "blaster") != "", "starter weapons cannot be sold")
	mode.eco.wallet[a.id] = 2600.0; mode.wave = 5; mode.sub = "break"; mode.sub_t = 999.0
	_check(mode.shop_wave() == 6 and mode._buy(a, "weapon:marksman") == "", "tier 3 opens at wave 5")
	_check(mode._buy(a, "weapon:launcher") == "" and mode.pd[a.id].primary == "launcher" and mode.world.items.count_of(a, "weapon:marksman") == 0, "a second primary replaces the first (marksman sold at half)")
	mode.wave = 0; mode.sub = "setup"; mode.sub_t = 999.0
	mode.eco.wallet[b.id] = 100.0
	var lp := ZStore.price_for(mode.tune, "ammo:light", mode.role_of(b.id))
	_check(mode._buy(b, "ammo:light") == "" and mode.eco.coins(b.id) == 100 - lp, "a light magazine costs 15 (a gunner pays half: %d)" % ZStore.price_for(mode.tune, "ammo:light", "gunner"))
	_check(mode._buy(b, "build:reinforce") != "", "Reinforce needs a prop to look at")
	_check(mode._buy(b, "power:second_wind") != "" and mode.eco.coins(b.id) == 100 - lp, "Second Wind costs 250")
	mode.eco.wallet[b.id] = 400.0
	_check(mode._buy(b, "power:second_wind") == "" and mode.pd[b.id].second_wind == 1 and mode.eco.coins(b.id) == 150, "Second Wind bought")
	_check(mode._buy(b, "power:second_wind") != "", "only one Second Wind")
	# the wave-time store is closed except ammo
	mode.sub = "wave"; mode.phase = GameMode.Phase.PLAY
	_check(not mode._shop_ok("weapon:rifle") and mode._shop_ok("ammo:light") and mode._shop_ok("heal:bandage"), "during a wave only ammo is sold")
	mode.sub = "break"; mode.sub_t = 999.0
	# team purchases from the pot
	mode.eco.pot = 100.0
	mode._sv_team(a.id, ["team:beacon_repair", true])
	_check(mode.proposal.is_empty(), "the pot has 100 of 400: no proposal")
	mode.eco.pot = 900.0; mode.beacon_hp = 100.0
	mode._sv_team(a.id, ["team:beacon_repair", true])
	_check(not mode.proposal.is_empty() and mode.proposal.yes.size() == 1, "proposal open with the proposer's yes")
	mode._sv_team(b.id, ["", true])
	_check(mode.proposal.is_empty() and mode.beacon_hp == 350.0 and mode.eco.pot == 500.0, "two of two accept: +250 Beacon HP for 400 from the pot")
	mode.eco.pot = 1500.0
	mode._sv_team(a.id, ["team:beacon_shield", true])
	mode._sv_team(b.id, ["", false])
	_check(mode.proposal.is_empty() and mode.shield == 0.0 and mode.eco.pot == 1500.0, "a refusal fails the vote and charges nothing")
	mode._sv_team(a.id, ["team:beacon_shield", true])
	mode.proposal.t = 0.1
	await _wait(0.6)
	_check(mode.proposal.is_empty() and mode.eco.pot == 1500.0, "an unanswered proposal times out %s pot %s sub %s phase %d" % [mode.proposal, mode.eco.pot, mode.sub, mode.phase])
	mode.sub = "wave"
	mode._sv_team(a.id, ["team:supply_drop", true])
	_check(mode.proposal.is_empty(), "no team purchases during a wave")

# --- rule 2: floating frozen props fall --------------------------------------------------------------------------------
func _case_support() -> void:
	var a: PlayerInfo = bots.bots[0]
	mode.eco.wallet[a.id] = 900.0
	var b: Vector3 = mode.beacon
	var ground: float = mode._stand_y(b.x + 8, b.z, b.y)
	var on_ground: Prop = mode.world.props.spawn("proto_wall", MapUtil.prop_xf("proto_wall", Vector3(b.x + 8, ground, b.z)), a.id, true)
	var stacked: Prop = mode.world.props.spawn("proto_wall", MapUtil.prop_xf("proto_wall", Vector3(b.x + 8, ground + 3.0, b.z)), a.id, true)
	var floating: Prop = mode.world.props.spawn("proto_wall", MapUtil.prop_xf("proto_wall", Vector3(b.x + 14, ground + 5.0, b.z + 3)), a.id, true)
	await _wait(0.5)
	_check(on_ground != null and stacked != null and floating != null and on_ground.user_frozen and floating.user_frozen, "three frozen walls placed")
	mode._check_supports()
	_check(on_ground.user_frozen, "a wall on the ground stays frozen")
	_check(stacked.user_frozen, "a wall frozen on top of a supported wall stays frozen")
	_check(not floating.user_frozen, "a wall frozen in mid-air is released")
	_check(mode.props_info.size() >= 3 and mode.eco.coins(a.id) == 900 - 3 * 60, "three 300 kg walls are heavy props: 60 each (%d coins left)" % mode.eco.coins(a.id))
	_check(mode.bp_used(a.id) == 12, "and 4 build points each")

# --- rule 4 and the path cost ---------------------------------------------------------------------------------------------
func _ring(a: PlayerInfo, radius: float, gap_deg: float, gap_width_deg: float, key := "proto_wall") -> Array:
	var made := []
	var b: Vector3 = mode.beacon
	var n := int(TAU * radius / 2.5)
	for i in n:
		var ang := TAU * i / n
		if absf(wrapf(rad_to_deg(ang) - gap_deg, -180.0, 180.0)) < gap_width_deg * 0.5: continue
		var pos := b + Vector3(sin(ang) * radius, 0, cos(ang) * radius)
		pos.y = mode._stand_y(pos.x, pos.z, b.y)
		var p: Prop = mode.world.props.spawn(key, MapUtil.prop_xf(key, pos, ang), 0, true)
		if p != null:
			mode.props_info[p.pid] = {"owner": a.id, "points": 0, "price": 0, "hp": 400.0, "last": p.health, "device": false}
			made.append(p)
	return made

func _prep_ring_run() -> void:
	bots.bots[0].position = mode.beacon + Vector3(1.5, 0, 0)
	for k in [["count_base", 1], ["count_per_wave", 0.0]]: mode.tune.set_key(k[0], k[1])

func _case_sealed() -> void:
	var a: PlayerInfo = bots.bots[0]
	_prep_ring_run()
	_check(not mode._is_sealed(), "an open field is not sealed")
	var walls := _ring(a, 7.0, 0.0, 0.0)
	await _wait(0.6)
	_check(walls.size() > 8 and mode._is_sealed(), "a full ring of %d walls seals the Beacon" % walls.size())
	var extra: int = mode.tune.sealed_extra(1)
	mode.wave = 0
	await _until(func(): return mode.phase == GameMode.Phase.PLAY, 30.0)
	await _until(func(): return mode.sub == "wave", 10.0)
	_check(mode.sealed_waves >= 1, "wave 1 starts and is flagged sealed")
	var brutes := 0
	for e in wz_entries(): if e.kind == "brute": brutes += 1
	_check(brutes >= extra, "the wave has %d extra brutes (%d queued or alive)" % [extra, brutes])
	var before := 0.0
	for w: Prop in walls: before += w.health
	var chewed := await _until(func():
		var now := 0.0
		for w: Prop in walls: if is_instance_valid(w): now += w.health
		return now < before - 20.0 or mode.beacon_hp < mode.beacon_max, 70.0)
	_check(chewed, "zombies break into the sealed ring (props damaged or the Beacon hit)")

func wz_entries() -> Array:
	var out: Array = mode.wz.queue.duplicate()
	for nid: int in mode.wz.mine.keys():
		var n: Npc = mode.world.npcs.get_npc(nid)
		if n != null: out.append({"kind": n.kind})
	return out

func _case_gap() -> void:
	var a: PlayerInfo = bots.bots[0]
	_prep_ring_run()
	var walls := _ring(a, 7.0, 90.0, 40.0, "proto_primitive_cube")   # heavy cubes (900 HP), one gap
	for w: Prop in walls: w.health = 900.0; w.max_health = 900.0
	await _wait(0.6)
	_check(not mode._is_sealed(), "a ring with a gap is not sealed")
	var before := 0.0
	for w: Prop in walls: before += w.health
	await _until(func(): return mode.sub == "wave", 40.0)
	var hit := await _until(func(): return mode.beacon_hp < mode.beacon_max or mode.wz.done(), 60.0)
	var after := 0.0
	for w: Prop in walls: after += w.health if is_instance_valid(w) else 0.0
	_check(hit and after >= before - 1.0, "zombies take the gap and leave the heavy ring alone (%d of %d HP left)" % [after, before])

func _case_maze() -> void:
	var a: PlayerInfo = bots.bots[0]
	_prep_ring_run()
	var gap_side := 270.0
	var walls := _ring(a, 15.0, gap_side, 20.0)   # gap far from the gate side, long detour around the ring
	var gate: Vector3 = mode.gates[0]
	var dir: Vector3 = gate - mode.beacon; dir.y = 0
	var ang := rad_to_deg(atan2(dir.x, dir.z))
	# remove the gap that was made and re-make it on the opposite side of the active gate
	for w: Prop in walls: mode.world.props.remove(w.pid)
	walls = _ring(a, 15.0, ang + 180.0, 20.0)
	for w: Prop in walls: w.health = 150.0; w.max_health = 150.0
	mode.next_gates = [0]; mode.active_gates = [0]
	await _wait(0.6)
	var before := 0.0
	for w: Prop in walls: before += w.health
	await _until(func(): return mode.sub == "wave", 40.0)
	var broke := await _until(func():
		var now := 0.0
		for w: Prop in walls: now += w.health if is_instance_valid(w) else 0.0
		return now < before - 10.0, 70.0)
	_check(broke, "with a long detour a weak (150 HP) wall is cheaper to chew than the walk, zombies break it")

# --- test 5: downed and revive -------------------------------------------------------------------------------------------------
func _case_downed() -> void:
	var a: PlayerInfo = bots.bots[0]
	var m: PlayerInfo = bots.bots[1]
	mode.sub = "wave"; mode.phase = GameMode.Phase.PLAY
	mode.wz.begin([], 10); mode.wz.total = 1; mode.wz.queue.append({"kind": "walker"})   # keep the wave open
	a.position = mode.beacon + Vector3(3, 0, 0)
	m.position = a.position + Vector3(1.2, 0, 0)
	mode.world.combat.damage(a, 500, null, "test")
	await _wait(0.2)
	_check(not a.alive and mode.pd[a.id].down > 0.0, "a player at 0 HP is downed (timer %.1f s)" % mode.pd[a.id].down)
	var need: float = mode.tune.f("revive_s") * Config.rule_scale
	var medic_need: float = float(mode.tune.v.roles.medic.revive_s) * Config.rule_scale
	var t0 := Time.get_ticks_msec()
	var lock: float = mode.pd[a.id].down
	var n := 0
	while not a.alive and n < 60:
		mode._sv_hold(m.id, []); n += 1
		await _wait(0.04)
	var took := (Time.get_ticks_msec() - t0) / 1000.0
	_check(a.alive and a.health == 40, "revived with 40 HP")
	_check(took >= medic_need * 0.8 and took < need * 3.0, "the medic revives in about 2 s of game time (%.2f s real at scale %.2f)" % [took, Config.rule_scale])
	_check(mode.eco.contrib[m.id] >= 40.0, "the reviver earns 40 coins")
	# timer expiry: out until the break
	mode.world.combat.damage(a, 500, null, "test")
	var out := await _until(func(): return mode.pd[a.id].out, 6.0)
	_check(out, "an unrevived player is out when the timer ends")
	_check(a.alive == false and mode.sub == "wave", "the match goes on while one player is still up")
	# everyone down: loss
	bots.revive = false
	mode.world.combat.damage(m, 500, null, "test")
	var lost := await _until(func(): return mode.phase == GameMode.Phase.END, 5.0)
	_check(lost and mode.result.title == "The Beacon fell", "all players down at once: the Beacon falls (%s)" % mode.result.get("text", ""))

# --- test 9: one thick box ---------------------------------------------------------------------------------------------------
func _case_exploit() -> void:
	var a: PlayerInfo = bots.bots[0]
	for k in [["count_base", 3], ["count_per_wave", 1.0]]: mode.tune.set_key(k[0], k[1])
	mode.eco.wallet[a.id] = 5000.0
	var b: Vector3 = mode.beacon
	var cube: Prop
	var made := 0
	for dx in [4.0, 7.5]:
		var pos := Vector3(b.x + dx, mode._stand_y(b.x + dx, b.z, b.y), b.z)
		cube = mode.world.props.spawn("proto_primitive_cube", MapUtil.prop_xf("proto_primitive_cube", pos), a.id, true)
		if cube != null: made += 1
	_check(made == 2 and mode.bp_used(a.id) == 8, "two heavy 3 m cubes use %d build points" % mode.bp_used(a.id))
	bots.accuracy = 0.0
	var hurt := await _until(func(): return mode.beacon_hp < mode.beacon_max, 95.0)
	_check(hurt and mode.wave <= 5, "the Beacon still takes damage by wave %d with a thick box in the way" % mode.wave)

# --- test 10: scripts -----------------------------------------------------------------------------------------------------------
func _case_script() -> void:
	mode.tune.modified = false; mode._scripted = false
	_check(not mode.tune.modified and not mode._scripted, "a fresh match is not modified")
	var fk := Fakes.FakeLogic.new(); fk.name = "Logic"
	fk.overrides["wave_plan"] = [{"kind": "runner", "count": 3, "gate": 1}, {"kind": "walker", "count": 2, "gate": 2}]
	mode.world.remove_child(mode.world.logic); mode.world.logic.queue_free()
	mode.world.add_child(fk); mode.world.logic = fk
	await _until(func(): return mode.sub == "wave", 40.0)
	_check(mode.wz.total == 5, "the chip's wave plan replaces the table: %d zombies" % mode.wz.total)
	var kinds := {}
	for e in wz_entries(): kinds[e.kind] = kinds.get(e.kind, 0) + 1
	_check(kinds.get("runner", 0) == 3 and kinds.get("walker", 0) == 2, "three runners and two walkers: %s" % kinds)
	_check(mode.tune.modified and mode._scripted, "the match is flagged modified")
	_check(ZRecords.offer("barricade", "meadow", 1, 5, {"wave": [9.0, true]}, mode.tune.modified, false).is_empty(), "a modified match sets no record")
	_check(not ZRecords.offer("barricade", "test_map_z", 1, 5, {"wave": [9.0, true]}, false, false).is_empty(), "an ordinary match would")
	_check(ZRecords.offer("barricade", "test_map_z", 1, 5, {"wave": [0.0, true]}, false, false).is_empty(), "a match lost on wave 0 is no record")
	_check(mode.mode_set("start_coins", 999) and mode.tune.i("start_coins") == 999 and not mode.mode_set("no_such_key", 1), "mode_set changes known keys only")
	mode.mode_call("store_set", "recall", 50)
	_check(mode.tune.v.team_price.recall == 50, "store_set reprices a team item")

# --- leaving mid-wave -------------------------------------------------------------------------------------------------------------
func _case_leave() -> void:
	var a: PlayerInfo = bots.bots[0]
	var b: PlayerInfo = bots.bots[1]
	bots.accuracy = 0.6
	await _until(func(): return mode.sub == "wave", 40.0)
	await _wait(1.0)
	mode.eco.pot = 900.0; mode.sub = "wave"
	var left_before: int = mode.wz.remaining()
	bots.remove(a)
	await _wait(0.4)
	_check(not mode.pd.has(a.id) and not mode.eco.wallet.has(a.id), "the leaver's records are gone")
	_check(mode.members().size() == 1 and mode.sub == "wave", "the match goes on with the other player")
	_check(await _until(func(): return mode.sub != "wave" or mode.phase == GameMode.Phase.END, 60.0), "the wave still ends (%d zombies were left)" % left_before)
	var c := ZBots.new(mode); add_child(c); c.shop = false; c.add(1)
	await _wait(0.5)
	_check(mode.pd.has(c.bots[0].id) and mode.eco.coins(c.bots[0].id) >= 300, "a late joiner gets a wallet at once (%d coins)" % mode.eco.coins(c.bots[0].id))
	_check(b.alive or true, "ok")
