class_name ZSim
extends RefCounted
## OWNER Z. Abstract Barricade match for balance runs: one step per wave, with the tuning table, the real money code (ZEcon),
## the real store prices (ZStore) and the weapon data, but a simple model of the fight (damage per second of each bot, the
## share of zombie damage that reaches walls, players and the Beacon). It answers "is the economy and the difficulty curve
## sane", not "is it fun"; the full-engine tests (z_barricade_round.gd and friends) cover the real zombies.
## Model knobs (flagged as assumptions in the test output):
const ACCURACY := 0.55         ## share of a weapon's paper damage that lands
const FIGHT_UPTIME := 0.7      ## share of a fight a bot spends shooting rather than moving, reloading or fetching ammo
const WALL_SHARE := 0.45       ## share of zombie damage soaked by props at wave 1 (falls as waves outgrow the walls)
const BEACON_SHARE := 0.22     ## share of the rest that reaches the Beacon
const ENGAGE := 0.0435          ## share of the unopposed zombie damage that is ever dealt (most die on the way)
var tune := ZTune.new()
var eco: ZEcon
var rng := RandomNumberGenerator.new()
var players: Array[Dictionary] = []   ## {id, role, primary, secondary, mk, trap_dps, wall_hp}
var beacon := 0.0
var beacon_max := 0.0
var wave := 0
var waves_total := 10
var wall_hp := 0.0
var downed_total := 0

func _init(roles: Array, seed_value: int, waves := 10) -> void:
	rng.seed = seed_value; waves_total = waves
	eco = ZEcon.new(tune)
	for i in roles.size():
		var p := {"id": i + 1, "role": roles[i], "weapon": "blaster", "mk": 0, "turrets": 0, "spikes": 0, "up": 0.0, "skill": rng.randf_range(0.75, 1.3)}
		players.append(p); eco.join(p.id)
	if roles.size() == 1: players[0].turrets = tune.i("solo_turrets")
	beacon_max = float(tune.beacon_hp(players.size())); beacon = beacon_max

func _dps(p: Dictionary) -> float:
	var d: Dictionary = Registry.weapons[p.weapon]
	var mult: float = 1.0 + [0.0, 0.25, 0.5][p.mk]
	var shots := float(d.cd) * int(d.mag) + float(d.reload) * (0.85 if p.mk == 2 else 1.0)
	var dps: float = float(d.dmg) * mult * int(d.pellets) * int(d.mag) / maxf(shots, 0.1)
	if d.type == "projectile": dps *= 1.5   # splash
	if d.type == "melee": dps = float(d.dmg) * mult / float(d.cd) * 0.5
	return dps

func _shop(p: Dictionary) -> void:
	# buy what the next tier offers, then upgrades, then ammo is paid per wave
	var order := ["repeater", "smg", "rifle", "marksman"]
	for key: String in order:
		var tier := ZStore.tier_of(tune, key)
		if ZStore.tier_wave(tune, tier) > wave + 1: continue
		if p.weapon == key or _rank(p.weapon) >= _rank(key): continue
		var price := ZStore.weapon_price(tune, key)
		if eco.can_afford(p.id, price): eco.spend(p.id, price); p.weapon = key; p.mk = 0; return
	if p.mk < 2:
		var price2 := ZStore.mk_price(tune, p.weapon, p.mk + 2)
		if eco.can_afford(p.id, price2 + 150): eco.spend(p.id, price2); p.mk += 1; return
	if p.role == "engineer" and p.turrets < 3 and eco.can_afford(p.id, 400 + 150): eco.spend(p.id, ZStore.price_for(tune, "gadget:turret", "engineer")); p.turrets += 1; return
	if eco.can_afford(p.id, 300): eco.spend(p.id, 120); p.spikes += 1; return

func _rank(key: String) -> int: return ["blaster", "repeater", "smg", "rifle", "marksman"].find(key)

## One wave. Returns false when the match is lost.
func step() -> bool:
	wave += 1
	eco.new_wave(wave)
	var n := players.size()
	var plan := tune.wave_plan(wave, n)
	var hp_total := 0.0
	var dmg_rate := 0.0   # zombie damage per second if unopposed, per zombie kind weighted
	var count := 0
	for k: String in plan:
		var c: int = plan[k]; count += c
		hp_total += c * tune.zombie_hp(k, wave, n)
		dmg_rate += c * float(tune.kind(k).hit) / 1.3
	if wave == tune.i("mini_boss_wave"): hp_total += tune.wrecker_hp(n, false); dmg_rate += 40.0 / 1.3
	if wave == waves_total and waves_total >= 10: hp_total += tune.wrecker_hp(n, true); dmg_rate += 50.0 / 1.3
	# team damage per second
	var team_dps := 0.0
	var shares := {}
	for p in players:
		var base: float = _dps(p) * ACCURACY * FIGHT_UPTIME * p.skill
		match p.role:
			"gunner": base *= 1.0 * (1.0 + 0.4 * 6.0 / 60.0)
			"builder": base *= 0.65
			"medic": base *= 0.6
			"engineer": base *= 0.85
			"guard": base *= 0.7
			"scout": base *= 0.75
		var passive: float = p.turrets * tune.f("turret_dps") * (2.0 if p.role == "engineer" else 1.0) * (1.0 + 0.0) * 0.8 + p.spikes * tune.f("spike_damage") / tune.f("spike_cycle_s") * 0.2
		if p.role == "engineer": passive *= 1.0 + 0.4 * 8.0 / 60.0
		var total: float = base + passive
		shares[p.id] = total; team_dps += total
	var scouts := players.filter(func(p): return p.role == "scout").size()
	if scouts > 0: team_dps *= 1.0 + float(tune.v.roles.scout.mark_bonus) * 10.0 / 45.0
	# one gunner bonus per team is not stacked
	var t_fight := maxf(hp_total / maxf(team_dps, 1.0), 6.0 + count * 0.4)
	# damage that gets through the first line
	var guards := players.filter(func(p): return p.role == "guard").size()
	var builders := players.filter(func(p): return p.role == "builder").size()
	var medics := players.filter(func(p): return p.role == "medic").size()
	var wall_share := clampf(WALL_SHARE * (0.5 + 0.5 * minf(1.0, (wall_hp + 40.0 * n) / (60.0 * wave * (1 + n * 0.3)))), 0.1, 0.6)
	var incoming := dmg_rate * t_fight * ENGAGE * pow(clampf(float(n), 3.0, 16.0) / 4.0, -0.33) * (0.5 if n == 1 else 1.0) * rng.randf_range(0.6, 1.6)
	var to_walls := incoming * wall_share
	var rest := incoming - to_walls
	var guard_cut := 1.0 - minf(0.3, 0.15 * guards)
	var to_players := rest * (1.0 - BEACON_SHARE) * guard_cut
	var to_beacon := rest * BEACON_SHARE * (1.0 - minf(0.5, 0.12 * guards))
	var repairs := 0.0
	for p in players:
		var rate := tune.f("repair_rate") * (float(tune.v.roles.builder.repair_mult) if p.role == "builder" else 1.0) * (0.55 if p.role == "builder" else 0.06)
		repairs += rate * t_fight * 0.5
	var healed := 0.0
	for p in players:
		if p.role == "medic": healed += (float(tune.v.roles.medic.pulse_hp) * (t_fight / 45.0 + 1.0) * 1.6) + float(tune.v.roles.medic.regen) * t_fight * 0.3
		else: healed += 0.5 * t_fight
	var absorbed := minf(to_walls, wall_hp + 150.0 * n + repairs)
	to_beacon += (to_walls - absorbed) * 0.5
	# income
	for p in players:
		var share: float = shares[p.id] / maxf(team_dps, 0.001)
		eco.earn(p.id, hp_total * share * tune.f("coin_per_damage") * (team_dps / maxf(team_dps, 1.0)), "damage")
		var builder_share := 1.0 / maxf(1, builders) if p.role == "builder" else (0.3 / n if builders > 0 else 1.0 / n)
		eco.earn(p.id, absorbed * builder_share * tune.f("coin_per_absorb"), "absorb", "absorb")
		eco.earn(p.id, repairs * (1.0 / n if p.role != "builder" else 1.0 / maxf(1, builders)) * (0.35 if p.role != "builder" else 0.65) * tune.f("coin_per_repair"), "repair", "repair")
		eco.earn(p.id, (to_players * (1.0 / n) * (2.8 if p.role == "guard" else 0.7)) * tune.f("coin_per_taken"), "taken", "taken")
		if p.role == "medic": eco.earn(p.id, healed * 0.6 * tune.f("coin_per_heal") * 1.0, "heal")
		elif p.role == "scout": eco.earn(p.id, count * 0.22 * tune.f("spot_coins"), "spot")
		else: eco.earn(p.id, healed * 0.4 / maxf(1, n) * tune.f("coin_per_heal"), "heal")
	if OS.has_environment("Z_DEBUG"): print("[sim] w%d hp %.0f dps %.0f fight %.0fs incoming %.0f walls %.0f players %.0f beacon %.0f/%.0f coins %s" % [wave, hp_total, team_dps, t_fight, incoming, to_walls, to_players, to_beacon, beacon, players.map(func(p): return eco.coins(p.id))])
	wall_hp = maxf(0.0, wall_hp + repairs - absorbed)
	# players spend on props: every spare 60 coins is a heavy wall
	beacon = maxf(0.0, beacon - maxf(0.0, to_beacon - 6.0 * medics * 0.0))
	# players may go down: damage to players above what the team heals
	var net := to_players - healed - (200.0 if n == 1 else 0.0)   # the free Second Wind of a solo player
	if net > 100.0 * n * 1.2:
		downed_total += 1
		if net > 100.0 * n * 3.0: return false
	for p in players:
		eco.pay_wave(p.id, wave)
		var spare := eco.coins(p.id)
		if spare >= 60 and wall_hp < 400.0 * 9.0:
			var walls := mini(spare / 120, 4)
			if walls > 0 and p.role in ["builder", "guard"]: eco.spend(p.id, walls * 60); wall_hp += walls * 400.0
		for k in 4: _shop(p)
		# ammunition: the magazines it took to deal the damage this wave
		var d: Dictionary = Registry.weapons[p.weapon]
		if d.type != "melee":
			var mag_dmg: float = float(d.dmg) * int(d.pellets) * int(d.mag) * (1.0 + [0.0, 0.25, 0.5][p.mk]) * ACCURACY
			var mags: float = hp_total * (shares[p.id] / maxf(team_dps, 0.001)) / maxf(mag_dmg, 1.0)
			eco.wallet[p.id] = maxf(0.0, eco.wallet[p.id] - mags * ZStore.price_for(tune, "ammo:" + str(d.ammo), p.role))
	if beacon <= 0.0: return false
	return true

## Run to the end. {won, wave, beacon, income: {role: [per player...]}}.
func play() -> Dictionary:
	var alive := true
	while wave < waves_total and alive: alive = step()
	var inc := {}
	for p in players:
		if not inc.has(p.role): inc[p.role] = []
		inc[p.role].append(eco.contrib[p.id])
	return {"won": alive and wave >= waves_total, "wave": wave if alive else wave, "beacon": beacon / beacon_max, "income": inc, "contrib": eco.contrib.values()}
