extends RoundMode
## OWNER Z. Barricade: co-op, 1 to 16 players. Build prop defences around the Beacon and survive 5 or 10 waves with a boss.
## Design: docs/BARRICADE.md. Numbers: data/barricade_tuning.json (ZTune). Store text: data/barricade_store.json (ZStore).
## Money and wave director are shared code (ZEcon, ZWaves); traps, turrets and walls live in ZDev; the client draws with ZUi / ZView.
## Messages 220-229 (ZMsg). Server only unless noted; the mode object also exists on every client to hold the UI state.
var tune := ZTune.new()
var eco := ZEcon.new(tune)
var dev: ZDev
var wz: ZWaves
var pd := {}                    ## peer -> per-player record (see _new_pd)
var props_info := {}            ## pid -> {owner, points, price, hp, last, device}
var own_spawn := false          ## true while the mode itself spawns a prop (no charge)
var beacon := Vector3(64, 17, 64)
var beacon_hp := 0.0
var beacon_max := 0.0
var shield := 0.0
var gates: Array[Vector3] = []
var active_gates: Array[int] = []
var next_gates: Array[int] = []
var wave := 0
var waves_total := 10
var endless := false
var sub := "setup"              ## setup | wave | break | vote | over
var sub_t := 0.0
var team_dmg_until := 0.0       ## double damage for everyone until this clock time (0 = off)
var double_next := false
var len_votes := {}             ## peer -> 5 or 10
var proposal := {}              ## open team purchase
var solo_match := false
var match_secs := 0.0
var sealed_waves := 0
var me := {}                    ## client: my private state (ZMsg.ME)
var ui: ZUi
var _clock := 0.0
var _acc4 := 0.0
var _acc10 := 0.0
var _push_acc := 0.0
var _dirty := true
var _bonus := false
var _layout_done := false
var _low_t := 0.0
var _said := {}                 ## one-off lines of a wave (the Beacon is low, the last three zombies)
var _end_pending := false
var _revive := {}               ## victim peer -> {by, t, last}
var _hold_ms := {}
var _taunters := {}             ## peer -> until
var truck: V4Truck              ## variant Rolling Fortress (idea 131): the Beacon rides on this truck
var variant_on := false

func title() -> String: return "Barricade"
func description() -> String: return "Build a fort around the Beacon, hold five or ten waves, buy better guns between them."
func min_players() -> int: return 1
func supports_solo() -> bool: return true
func build_seconds() -> float: return tune.f("setup_s")
func play_seconds() -> float: return -1.0
func go_text() -> String: return "Build your defences"   # instead of "Build!" and a second announcement
func build_end_text() -> String: return "Here they come!"   # not "Fight!": the wave card says which wave and where from
func decide_solo() -> bool: return false
func uses_teams() -> bool: return false
func uses_ammo() -> bool: return true
func shared_props() -> bool: return true
func rule_shared_props() -> bool: return true
func max_props() -> int: return 70

# ============================================================================ setup
func _ready() -> void:
	super._ready()
	Net.on_server(ZMsg.BUY, _sv_buy, [Proto.S], 6.0)
	Net.on_server(ZMsg.ROLE, _sv_role, [Proto.S], 3.0)
	Net.on_server(ZMsg.ABILITY, func(peer: int, _d: Array): _ability(Game.players.get(peer)), [], 3.0)
	Net.on_server(ZMsg.HOLD, _sv_hold, [], 8.0)
	Net.on_server(ZMsg.TEAM, _sv_team, [Proto.S, Proto.B], 4.0)
	Net.on_server(ZMsg.LENGTH, _sv_length, [Proto.I], 3.0)
	Net.on_client(ZMsg.ME, func(d: Array): me = d[0]; if ui != null: ui.me_changed())
	Net.on_client(ZMsg.NOTE, func(d: Array): if ui != null: ui.note(d[0], d[1]))
	Net.on_client(ZMsg.FX, _cl_fx)

func setup_client() -> void:
	dev = ZDev.new(self)
	if Net.is_dedicated(): return
	ui = ZUi.new(); ui.name = "ZUi"; ui.mode = self; world.add_child(ui)
	var view := ZView.new(); view.name = "ZView"; view.mode = self; world.add_child(view)
	var tv := V4TruckView.new(); tv.mode = self; world.add_child(tv)

func start() -> void:
	_protect_blocks()
	_layout()
	if V4Variants.active("barricade", Game.map_id): _start_truck()
	wz = ZWaves.new(world, tune.i("spawn_burst"), tune.f("spawn_gap_s"))
	wz.on_spawn = _on_zombie_spawned
	world.npcs.died.connect(_on_died)
	world.npcs.damaged.connect(_on_damaged)
	world.npcs.hit_player.connect(_on_hit_player)
	world.props.prop_added.connect(_on_prop_added)
	world.props.prop_removed.connect(_on_prop_removed)
	_layout_done = true
	beacon_max = tune.beacon_hp(1); beacon_hp = beacon_max
	objective = "Waiting for players"

## Rolling Fortress: the truck is put on its route and the Beacon moves onto it; no route on this map = the normal game.
func _start_truck() -> void:
	var t := V4Truck.new(world)
	var rng := RandomNumberGenerator.new(); rng.seed = int(Config.sv("seed", randi())) + 31
	if not t.setup(rng):
		push_warning("Rolling Fortress: this map has no room for the truck, playing the normal rules")
		return
	truck = t; variant_on = true
	beacon = truck.beacon_world()
	_variant_gates()

## The gates follow the truck: a ring around where it is, every spot with a way to the truck.
func _variant_gates() -> void:
	gates.clear()
	var c := truck.prop.global_position
	for i in 4:
		var found := false
		for ring in [tune.f("gate_ring_radius"), 40.0, 34.0, 52.0, 28.0]:
			for off in [0.0, 12.0, -12.0, 24.0, -24.0]:
				var a := deg_to_rad(45.0 + 90.0 * i + off)
				var x := clampf(c.x + sin(a) * ring, 6.0, 121.0)
				var z := clampf(c.z - cos(a) * ring, 6.0, 121.0)
				var g := Vector3(x, _stand_y(x, z, world.map.surface_y(x, z)), z)
				if world.npcs.path_exists(g, Vector3(c.x, world.map.surface_y(c.x, c.z), c.z)): gates.append(g); found = true; break
			if found: break
		if not found: gates.append(Vector3(clampf(c.x + (40.0 if i % 2 == 0 else -40.0), 6.0, 121.0), c.y, clampf(c.z + (40.0 if i < 2 else -40.0), 6.0, 121.0)))

func _clear_radius() -> float: return V4Truck.CLEAR if truck != null else tune.f("beacon_clear_radius")

## The Beacon and the four gates. A map may offer the points "beacon" and "gates"; otherwise the middle of the map and a ring.
func _layout() -> void:
	var bp: Array = world.map.points("beacon")
	var c := Vector3(bp[0]) if not bp.is_empty() else Vector3(64, world.map.surface_y(64, 64), 64)
	beacon = Vector3(c.x, _stand_y(c.x, c.z, c.y), c.z)
	gates.clear()
	var gp: Array = world.map.points("gates")
	if not gp.is_empty():
		for g in gp: gates.append(Vector3(g))
		return
	for i in 4:
		var found := false
		for ring in [tune.f("gate_ring_radius"), 40.0, 34.0, 52.0, 28.0]:
			for off in [0.0, 12.0, -12.0, 24.0, -24.0]:
				var a := deg_to_rad(45.0 + 90.0 * i + off)
				var x := clampf(beacon.x + sin(a) * ring, 6.0, 121.0)
				var z := clampf(beacon.z - cos(a) * ring, 6.0, 121.0)
				var y := _stand_y(x, z, world.map.surface_y(x, z))
				var g := Vector3(x, y, z)
				if world.npcs.path_exists(g, beacon):
					gates.append(g); found = true; break
			if found: break
		if not found: gates.append(Vector3(beacon.x + (40.0 if i % 2 == 0 else -40.0), beacon.y, beacon.z + (40.0 if i < 2 else -40.0)))

## y of the standing cell (solid below, two free cells above) nearest `hint` in the column.
func _stand_y(x: float, z: float, hint: float) -> float:
	var cx := floori(x); var cz := floori(z)
	for d in [0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5, 6, -6]:
		var y: int = floori(hint) + d
		if y < 1: continue
		if world.voxels.get_block(Vector3i(cx, y - 1, cz)) != 0 and world.voxels.get_block(Vector3i(cx, y, cz)) == 0 and world.voxels.get_block(Vector3i(cx, y + 1, cz)) == 0:
			return float(y)
	return hint

# ============================================================================ players
func role_of(peer: int) -> String: return pd.get(peer, {}).get("role", "gunner")

func _new_pd(p: PlayerInfo) -> Dictionary:
	var counts := {}
	for q: Dictionary in pd.values(): counts[q.role] = counts.get(q.role, 0) + 1
	var pick := "gunner"
	var best := 999
	for r: String in ZStore.role_ids():
		if counts.get(r, 0) < best: best = counts.get(r, 0); pick = r
	return {"role": pick, "primary": "", "secondary": "blaster", "melee": "bat", "mk": {}, "second_wind": 0, "quick": false, "flood": false,
		"cd_until": 0.0, "act_until": 0.0, "down": 0.0, "down_pos": Vector3.ZERO, "out": false, "kit": false, "next_hp": 0, "sw_t": 0.0,
		"name": p.name, "pulse": 0.0, "taken": 0.0, "regen": 0.0}

func joined(p: PlayerInfo) -> void:
	if pd.has(p.id): return
	pd[p.id] = _new_pd(p)
	var catch_up := 0.0
	for w in range(1, wave): catch_up += tune.wave_pay(w) * 0.5
	eco.join(p.id, tune.f("start_coins") + catch_up)
	if sub == "wave" or sub == "break": _scale_beacon()
	_dirty = true

func left(p: PlayerInfo) -> void:
	pd.erase(p.id); eco.leave(p.id); len_votes.erase(p.id); _revive.erase(p.id)
	for v: int in _revive.keys(): if _revive[v].by == p.id: _revive.erase(v)
	if not proposal.is_empty():
		proposal.yes.erase(p.id); proposal.no.erase(p.id)
		_check_proposal()
	_dirty = true
	if members().is_empty() and phase == Phase.PLAY and sub != "over":
		_finish(false, "Everyone left the match.")

func pick_spawn(p: PlayerInfo) -> Transform3D:
	var q: Dictionary = pd.get(p.id, {})
	var pos: Vector3
	if q.get("revive_here", false):
		pos = q.down_pos; q["revive_here"] = false
	elif truck != null:
		pos = truck.deck_point(RandomNumberGenerator.new(), members().filter(func(o: PlayerInfo) -> bool: return o != p and o.alive).map(func(o: PlayerInfo) -> Vector3: return o.position))
	else:
		pos = _ring_spot(members().filter(func(o: PlayerInfo) -> bool: return o != p and o.alive).map(func(o: PlayerInfo) -> Vector3: return o.position))
	return MapUtil.face(pos, beacon)

## Of a dozen spots on the ring round the Beacon the one farthest from the others (at least 4 m is enough): nobody spawns inside a teammate or in his view.
func _ring_spot(others: Array) -> Vector3:
	var best := beacon
	var best_d := -1.0
	for i in 12:
		var a := randf() * TAU
		var r := randf_range(3.5, 6.0) + 0.3 * i   # a crowded ring grows
		var pos := beacon + Vector3(cos(a) * r, 0, sin(a) * r)
		pos.y = _stand_y(pos.x, pos.z, beacon.y)
		if absf(pos.y - beacon.y) > 1.2: continue   # a lamp pillar or a roof near the Beacon is not a floor to spawn on
		var d := 99.0 if world.spot_free(pos + Vector3.UP * 0.05) else -0.5   # a built-in spot (a prop of the first build) comes last
		for o: Vector3 in others: d = minf(d, Vector2(o.x - pos.x, o.z - pos.z).length())
		if d > best_d: best_d = d; best = pos
		if d >= 4.0: break
	return best

func spawned(p: PlayerInfo) -> void:
	var q: Dictionary = pd.get(p.id, {})
	if q.is_empty(): return
	if not q.kit:
		q.kit = true
		world.items.give(p, "weapon:blaster"); world.items.give(p, "weapon:bat")
		world.items.give(p, "ammo:light", int(tune.v.blaster_reserve))
		for t in ["physgun", "weld", "remover"]: world.items.give(p, "tool:" + t)
		world.items.manage_hotbar(p)
		_apply_role_kit(p)
	var hp: int = int(q.next_hp) if int(q.next_hp) > 0 else _max_hp(p)
	q.next_hp = 0
	p.health = hp; Game.push_info(p)
	q.down = 0.0
	_send_me(p)

func _max_hp(p: PlayerInfo) -> int: return int(tune.v.roles.guard.max_hp) if role_of(p.id) == "guard" else 100

func _apply_role_kit(p: PlayerInfo) -> void:
	if role_of(p.id) == "medic": world.items.give(p, "heal:bandage", int(tune.v.roles.medic.bandages))

func rule_loadout(p: PlayerInfo) -> Array: return world.items.hotbar_items(p)
func rule_can_edit_block(_p: PlayerInfo, _cell: Vector3i, _id: int) -> bool: return false
func rule_can_use_weapon(_p: PlayerInfo) -> bool: return true
func rule_can_damage(att: PlayerInfo, vic: PlayerInfo) -> bool: return att == null or att == vic
func rule_respawn_delay(_p: PlayerInfo) -> float: return -1.0
func rule_can_use_tool(_p: PlayerInfo, tool: String, prop: Node) -> bool:
	if tool not in ["physgun", "weld", "remover", "paint"]: return false
	if prop is Prop and props_info.get((prop as Prop).pid) == null: return false
	return true

func rule_can_spawn_prop(p: PlayerInfo, prop_id: String, pos: Vector3) -> bool:
	if phase == Phase.END or sub == "over": return false
	var d: Dictionary = Registry.prop(prop_id)
	if d.get("vehicle", false): return false
	var cls := _class_of(prop_id)
	if not eco.can_afford(p.id, cls.price): note(p, "Not enough coins (%d)" % cls.price, 2); return false
	if not _bp_ok(p.id, cls.points): note(p, "Out of build points", 2); return false
	if Vector2(pos.x - beacon.x, pos.z - beacon.z).length() < _clear_radius(): note(p, "Keep %.0f m clear around the Beacon" % maxf(1.0, snappedf(_clear_radius(), 1.0)), 2); return false
	for g in gates: if Vector2(pos.x - g.x, pos.z - g.z).length() < tune.f("gate_clear_radius"): note(p, "Keep 6 m clear around the gates", 2); return false
	return true

func _class_of(prop_id: String) -> Dictionary:
	if Registry.prop(prop_id).has("gadget"):
		var pr := tune.i("gadget_price")
		return {"name": "gadget", "hp": 150.0, "points": 1, "price": pr}
	return tune.prop_class(float(Registry.prop(prop_id).get("mass", 10.0)))

# --- build points ---------------------------------------------------------------------------
func bp_allow(peer: int) -> int: return tune.i("build_points") + (int(tune.v.roles.builder.bonus_points) if role_of(peer) == "builder" else 0)

func bp_used(peer: int) -> int:
	var s := 0
	for info: Dictionary in props_info.values(): if info.owner == peer: s += int(info.points)
	return s

func _bp_over(extra_peer := 0, extra := 0) -> int:
	var over := 0
	for peer: int in pd:
		var used := bp_used(peer) + (extra if peer == extra_peer else 0)
		over += maxi(0, used - bp_allow(peer))
	return over

func _bp_ok(peer: int, points: int) -> bool: return _bp_over(peer, points) <= tune.i("shared_points")

func bp_left(peer: int) -> int:
	return maxi(0, bp_allow(peer) - bp_used(peer)) + maxi(0, tune.i("shared_points") - _bp_over())

# --- props ------------------------------------------------------------------------------------
func _on_prop_added(prop: Prop) -> void:
	if own_spawn or prop.owner_peer <= 0: return
	var p: PlayerInfo = Game.players.get(prop.owner_peer)
	var cls := _class_of(prop.def_id)
	if p != null and not eco.spend(p.id, cls.price):
		world.props.remove.call_deferred(prop.pid); return
	prop.breakable = true
	prop.max_health = cls.hp; prop.health = cls.hp
	props_info[prop.pid] = {"owner": prop.owner_peer, "points": cls.points, "price": cls.price, "hp": cls.hp, "last": cls.hp, "device": false}
	_dirty = true
	if p != null: _send_me(p)

func _on_prop_removed(prop: Prop) -> void:
	var info: Dictionary = props_info.get(prop.pid, {})
	if info.is_empty(): return
	if prop.broken and sub == "wave" and eco.wallet.has(info.owner):
		eco.earn(info.owner, float(info.last) * tune.f("coin_per_absorb"), "absorb", "absorb")
	props_info.erase(prop.pid)
	dev.prop_gone(prop.pid)
	_dirty = true

## Absorbed damage pays the prop's owner (4 times a second).
func _absorb_tick() -> void:
	for pid: int in props_info.keys():
		var info: Dictionary = props_info[pid]
		var prop := world.props.get_prop(pid)
		if prop == null: continue
		var drop: float = float(info.last) - prop.health
		info.last = prop.health
		if drop > 0.01 and sub == "wave" and eco.wallet.has(info.owner):
			eco.earn(info.owner, drop * tune.f("coin_per_absorb"), "absorb", "absorb")

# ============================================================================ phases
func build_started() -> void:
	sub = "setup"; objective = "Pick a role, spend your coins, build around the Beacon"
	if truck == null and next_gates.is_empty(): next_gates = _pick_gates(1)   # the first wave is not a surprise: everybody sees its gates while building
	_scale_beacon(); _dirty = true; push_state()

func play_started() -> void:
	solo_match = members().size() == 1
	_decide_length()
	_scale_beacon()
	match_secs = 0.0
	_begin_wave(1)

func _decide_length() -> void:
	var fixed := int(Config.sv("barricade_waves", 0))
	if fixed in [5, 10]: waves_total = fixed; return
	var a := len_votes.values().count(5)
	var b := len_votes.values().count(10)
	waves_total = 5 if a > b else (10 if b > a else tune.i("default_waves"))

func _scale_beacon() -> void:
	var n := maxi(1, members().size())
	var new_max := float(tune.beacon_hp(n))
	if beacon_max <= 0.0: beacon_hp = new_max
	else: beacon_hp = minf(beacon_hp + maxf(0.0, new_max - beacon_max), new_max)
	beacon_max = new_max

func shop_wave() -> int: return maxi(1, wave + (1 if sub == "break" else 0))
func store_open() -> bool: return phase in [Phase.WARMUP, Phase.BUILD] or sub == "break"

func tick(dt: float) -> void:
	if not _layout_done: return
	_clock += dt
	if truck != null:
		truck.tick(dt, phase == Phase.PLAY and sub == "wave")
		beacon = truck.beacon_world()
	if phase == Phase.WARMUP: return
	_acc4 += dt; _acc10 += dt; _push_acc += dt
	if _acc10 >= 0.1:
		var step := _acc10; _acc10 = 0.0
		dev.tick(step)
		_role_tick(step)
	if _acc4 >= 0.25:
		var step4 := _acc4; _acc4 = 0.0
		_absorb_tick(); _downed_tick(step4); _proposal_tick()
		if sub == "wave": _wave_tick4(step4)
	if phase == Phase.PLAY:
		match sub:
			"wave": _wave_tick(dt)
			"break":
				sub_t -= dt
				if sub_t <= 0.0: _begin_wave(wave + 1)
			"vote": sub_t -= dt
		if sub != "over": match_secs += dt / Config.rule_scale
	if _push_acc >= 0.25 and _dirty: _push_acc = 0.0; _dirty = false; push_state()
	elif _push_acc >= 1.0: _push_acc = 0.0; push_state()

# ============================================================================ waves
func _begin_wave(w: int) -> void:
	wave = w; sub = "wave"; eco.new_wave(w)
	shield = shield if shield > 0.0 else 0.0
	_clear_zones(); _check_supports()
	var p := maxi(1, members().size())
	var win_wave := waves_total
	if truck != null: _variant_gates(); next_gates = _pick_gates(w)   # the gates follow the truck
	if next_gates.is_empty(): next_gates = _pick_gates(w)
	active_gates = next_gates.duplicate(); next_gates = []
	var entries: Array[Dictionary] = []
	var plan := tune.wave_plan(w, p)
	var scripted_plan: Variant = _rule("wave_plan", [w, p])
	var custom: Array = scripted_plan if scripted_plan is Array else []
	var sealed := _is_sealed()
	if sealed:
		plan["brute"] = int(plan.get("brute", 0)) + tune.sealed_extra(w); sealed_waves += 1
		note_all("The base is sealed: brutes will break in", 2)   # a warning line, not a second big message next to "Wave N"
	for k: String in plan:
		for i in int(plan[k]): entries.append(_entry(k, w, p, win_wave))
	if not custom.is_empty():
		entries.clear(); _scripted = true; tune.modified = true
		for e in custom:
			for i in int(e.get("count", 1)):
				var en := _entry(str(e.kind), w, p, win_wave)
				en["gate"] = int(e.get("gate", -1))
				entries.append(en)
	var boss := ""
	if w == tune.i("mini_boss_wave") and not endless and custom.is_empty(): boss = "mini"
	if w == waves_total and waves_total >= 10 and not endless: boss = "prime"
	if endless and w > waves_total and (w - waves_total) % tune.i("endless_wrecker_every") == 0: boss = "mini"
	if boss != "": entries.append(_wrecker(boss == "prime", p, w, win_wave))
	wz.begin(entries, tune.alive_cap(p))
	for e in wz.queue:
		if truck != null: e["target"] = "players"
		var gi: int = int(e.get("gate", -1))
		e["pos"] = _gate_pos(gi if gi >= 0 and gi < gates.size() else active_gates[randi() % active_gates.size()])
	for peer: int in pd:
		if solo_match: pd[peer].second_wind = maxi(int(pd[peer].second_wind), tune.i("solo_second_winds"))
	if solo_match and w == 1: _solo_turrets()
	objective = "Protect the Beacon: stop the zombies reaching it"   # the wave card says which wave and how many are left
	if w > 1: Game.announce("%s%s" % ["Final wave" if w == waves_total and not endless else "Wave %d" % w, " - BOSS" if boss != "" else ""], Color(1, 0.45, 0.35), 2.5)   # wave 1 is the "Here they come!" after the build
	_sfx("round_start")
	_dirty = true; push_state()

func _pick_gates(w: int) -> Array[int]:
	var idx := range(gates.size())
	idx.shuffle()
	var out: Array[int] = []
	for i in mini(tune.gates_active(w), idx.size()): out.append(idx[i])
	return out

func _gate_pos(i: int) -> Vector3:
	var g := gates[i % gates.size()]
	var a := randf() * TAU
	var r := randf_range(0.5, 3.0)
	var x := clampf(g.x + cos(a) * r, 2.0, 125.0)
	var z := clampf(g.z + sin(a) * r, 2.0, 125.0)
	return Vector3(x, _stand_y(x, z, g.y), z)

func _entry(kind: String, w: int, p: int, win_wave: int) -> Dictionary:
	var k := tune.kind(kind)
	return {"kind": kind, "hp": tune.zombie_hp(kind, w, p, win_wave if endless else 0), "speed": float(k.speed), "damage": int(k.hit), "struct": float(k.struct),
		"point": beacon, "target": "point", "pos": Vector3.ZERO}

func _wrecker(prime: bool, p: int, w: int, win_wave: int) -> Dictionary:
	var wr: Dictionary = tune.v.wrecker
	var hp := tune.wrecker_hp(p, prime)
	if endless and w > win_wave: hp *= pow(1.0 + tune.f("endless_hp_per_wave"), w - win_wave)
	return {"kind": "brute", "hp": hp, "speed": float(wr.speed), "damage": roundi(float(wr.hit) * (float(wr.prime_hit_mult) if prime else 1.0)), "struct": float(wr.struct),
		"point": beacon, "target": "point", "pos": Vector3.ZERO, "boss": true}

func _on_zombie_spawned(n: Npc, e: Dictionary) -> void:
	n.data = n.data.duplicate()
	n.data["block_dmg"] = float(e.struct) / 1.5
	n.meta["boss"] = e.get("boss", false)
	n.meta["bt"] = randf() * 1.0
	n.meta["aggro"] = truck != null   # on the road every zombie hunts the people on the truck
	if truck != null: world.npcs.retarget(n, false)
	if e.get("boss", false): n.meta["throw"] = float(tune.v.wrecker.throw_every_s)
	if wz.enraged: n.speed *= wz.enrage_mult

func _wave_tick(dt: float) -> void:
	wz.tick(dt)
	if not wz.enraged and wz.age >= sc(tune.f("wave_soft_cap_s")):
		wz.enrage(); Game.announce("They are enraged!", Color(1, 0.3, 0.2), 2.0); note_all("Zombies enraged: faster", 2)
	if wz.age >= sc(tune.f("wave_hard_cap_s")) and not wz.done(): _cull_wave()
	if wz.done() and wz.total > 0: _wave_cleared()
	elif wz.total == 0: _wave_cleared()
	_beacon_attacks(dt)
	_boss_throws(dt)
	_tension(dt)

## The last seconds of a wave: a tick every 2 s while the Beacon is under a quarter (with a line once), one line when the last three zombies are left.
func _tension(dt: float) -> void:
	if beacon_hp > 0.0 and beacon_hp <= beacon_max * 0.25:
		_low_t -= dt
		if _low_t <= 0.0:
			_low_t = 2.0; _sfx("countdown")
			if not _said.has("low%d" % wave): _said["low%d" % wave] = true; note_all("The Beacon is nearly gone", 2)
	var left := wz.remaining()
	if left > 0 and left <= 3 and wz.queue.is_empty() and not _said.has("last%d" % wave):
		_said["last%d" % wave] = true; note_all("Last %d: hunt them down" % left, 1)

## A wave always ends: past the hard cap whatever is left (stuck, walled off, out of reach) is removed.
func _cull_wave() -> void:
	for nid: int in wz.mine.keys():
		var n: Npc = world.npcs.get_npc(nid)
		if n != null: n.take_damage(99999.0, 0)
	wz.queue.clear()

func _wave_tick4(_dt: float) -> void:
	if truck != null: return
	var cap := Vector2(tune.f("aggro_in"), tune.f("aggro_out"))
	var living := members().filter(func(p: PlayerInfo): return p.alive)
	var now := _clock
	for nid: int in wz.mine.keys():
		var n: Npc = world.npcs.get_npc(nid)
		if n == null: continue
		var d_min := 1e9
		var is_taunted := false
		for p: PlayerInfo in living:
			var d := Vector2(p.position.x - n.pos.x, p.position.z - n.pos.z).length()
			d_min = minf(d_min, d)
			if _taunters.get(p.id, 0.0) > now and d < tune.f("taunt_radius"): is_taunted = true
		var aggro: bool = n.meta.get("aggro", false)
		var rin: float = tune.f("runner_aggro") if n.kind == "runner" else cap.x
		if not aggro and (d_min < rin or is_taunted): aggro = true
		elif aggro and d_min > (tune.f("runner_aggro") if n.kind == "runner" else cap.y) and not is_taunted: aggro = false
		if aggro != n.meta.get("aggro", false):
			n.meta["aggro"] = aggro
			world.npcs.retarget(n, not aggro, beacon)

## Zombies at the Beacon hit it (the Npc code only idles at its point).
func _beacon_attacks(dt: float) -> void:
	if beacon_hp <= 0.0: return
	var reach := V4Truck.REACH if truck != null else tune.f("beacon_reach")
	for nid: int in wz.mine.keys():
		var n: Npc = world.npcs.get_npc(nid)
		if n == null: continue
		n.meta["bt"] = float(n.meta.get("bt", 0.0)) - dt
		if n.meta.bt > 0.0: continue
		if (truck.beacon_dist(n.pos) if truck != null else Vector2(n.pos.x - beacon.x, n.pos.z - beacon.z).length()) > reach or absf(n.pos.y - beacon.y) > 3.0: continue
		n.meta["bt"] = float(n.data.get("cooldown", 1.2)) + 0.3
		_hit_beacon(float(n.damage) * (3.0 if n.meta.get("boss", false) else 1.0))

func _hit_beacon(amount: float) -> void:
	if sub != "wave" or beacon_hp <= 0.0: return
	if shield > 0.0:
		var soak := minf(shield, amount)
		shield -= soak; amount -= soak
	if amount > 0.0:
		beacon_hp = maxf(0.0, beacon_hp - amount)
		Net.broadcast(ZMsg.FX, ["beacon", beacon, amount], Proto.CH_SNAP)
	_dirty = true
	if beacon_hp <= 0.0: _finish(false, "The Beacon was destroyed on wave %d." % wave)

func _boss_throws(dt: float) -> void:
	for nid: int in wz.mine.keys():
		var n: Npc = world.npcs.get_npc(nid)
		if n == null or not n.meta.get("boss", false): continue
		n.meta["throw"] = float(n.meta.get("throw", 8.0)) - dt
		if n.meta.throw > 0.0: continue
		n.meta["throw"] = float(tune.v.wrecker.throw_every_s)
		var target := beacon
		var best := 30.0
		for p: PlayerInfo in members():
			if p.alive and p.position.distance_to(n.pos) < best: best = p.position.distance_to(n.pos); target = p.position
		_throw_at(n.pos + Vector3.UP * 2.6, target)

func _throw_at(from: Vector3, to: Vector3) -> void:
	var id := str(tune.v.wrecker.throw_prop)
	var vel := (to - from)
	var flat := Vector2(vel.x, vel.z).length()
	var flight := clampf(flat / 14.0, 0.6, 2.2)
	var v := Vector3(vel.x / flight, vel.y / flight + 0.5 * 20.0 * flight, vel.z / flight)
	own_spawn = true
	var prop := world.props.spawn(id, Transform3D(Basis(), from), 0, false)
	own_spawn = false
	if prop == null: return
	prop.linear_velocity = v
	var prop_ref: WeakRef = weakref(prop)   # a lambda must not capture a node that may be freed before it runs
	get_tree().create_timer(flight + 0.1).timeout.connect(func():
		var pr := prop_ref.get_ref() as Prop
		if pr != null and world.props.get_prop(pr.pid) != null: world.props.damage(pr, 9999.0, 0))

func _wave_cleared() -> void:
	if sub != "wave": return
	for peer: int in pd: eco.pay_wave(peer, wave)
	_sfx("round_win")
	Game.announce("Wave %d cleared" % wave, Color(0.5, 1, 0.5), 2.0)
	_end_wave_effects()
	if wave >= waves_total and (not endless or false):
		_won()
		return
	_return_downed()
	sub = "break"; sub_t = sc(tune.break_seconds(wave + 1, solo_match))
	next_gates = _pick_gates(wave + 1)
	if double_next: team_dmg_until = 1e9; double_next = false
	objective = "Break: shop, repair, rebuild"
	for peer: int in pd: _send_me(Game.players.get(peer))
	_dirty = true; push_state()

func _end_wave_effects() -> void:
	shield = 0.0
	team_dmg_until = 0.0
	for q: Dictionary in pd.values(): q.quick = false; q.flood = false
	for peer: int in pd:
		if solo_match: pd[peer].second_wind = tune.i("solo_second_winds")

func _won() -> void:
	if endless or waves_total >= 99:
		_finish(true, "")
		return
	# Offer Endless once, as a team vote.
	if tune.i("endless_wrecker_every") > 0 and not members().is_empty():
		sub = "vote"; sub_t = sc(tune.f("pot_vote_s") + 5.0)
		proposal = {"item": "endless", "name": "Play on in Endless mode?", "by": 0, "yes": {}, "no": {}, "t": sub_t, "price": 0}
		note_all("The Beacon holds! Vote: play on in Endless mode?", 1)
		_dirty = true; push_state()
		return
	_finish(true, "")

func _finish(win: bool, why: String) -> void:
	if sub == "over": return
	sub = "over"
	for nid: int in wz.mine.keys():
		var n: Npc = world.npcs.get_npc(nid)
		if n != null: n.idle = true
	var p := members().size()
	var lines := _result_lines()
	var title := "The Beacon holds!" if win else "The Beacon fell"
	var text := why if why != "" else ("Cleared %d waves in %d:%02d." % [waves_total if win else wave - 1, int(match_secs) / 60, int(match_secs) % 60])
	if win and why == "": text += " Beacon %d/%d." % [int(beacon_hp), int(beacon_max)]
	var reached := (wave if win else maxi(0, wave - 1))
	var recs: Array[String] = []
	if not members().is_empty():
		var fields := {"wave": [float(reached), true]}
		if win and not endless: fields["win time"] = [match_secs, false]; fields["beacon hp"] = [beacon_hp, true]
		recs = ZRecords.offer("barricade", Game.map_id, maxi(p, 1), waves_total, fields, tune.modified or not _only_normal())
	if tune.modified: text += "\nModified rules: no records."
	for r in recs: text += "\n" + r
	text += "\n" + "\n".join(lines)
	var winners: Array = members().map(func(q: PlayerInfo): return q.id) if win else []
	for q: PlayerInfo in members(): q.score = roundi(eco.contrib.get(q.id, 0.0)); Game.push_info(q)
	end_round({"title": title, "text": text, "winners": winners, "lost": not win})
	_dirty = true; push_state()

func _only_normal() -> bool: return not _scripted

var _scripted := false

func _result_lines() -> Array[String]:
	var rows := []
	for p: PlayerInfo in members(): rows.append([roundi(eco.contrib.get(p.id, 0.0)), p.name, role_of(p.id)])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	var out: Array[String] = []
	for r in rows: out.append("%s (%s): %d" % [r[1], str(r[2]).capitalize(), r[0]])
	return out

func time_up() -> void: pass

# ============================================================================ zombies: pay, bonuses
func _on_damaged(n: Npc, by: int, dealt: float) -> void:
	if wz == null or not wz.mine.has(n.nid) or by <= 0: return
	var p: PlayerInfo = Game.players.get(by)
	if p == null: return
	eco.earn(by, dealt * tune.f("coin_per_damage"), "damage")
	if _bonus: return
	var mult := 1.0
	var q: Dictionary = pd.get(by, {})
	if q.get("role", "") == "gunner":
		mult *= float(tune.v.roles.gunner.damage_mult)
		if q.act_until > _clock: mult *= float(tune.v.roles.gunner.overdrive)
	if team_dmg_until > _clock: mult *= tune.f("double_damage_mult")
	if n.meta.get("marked", 0.0) > _clock: mult *= 1.0 + float(tune.v.roles.scout.mark_bonus)
	if mult > 1.001 and n.alive:
		_bonus = true
		n.take_damage(dealt * (mult - 1.0), by)
		_bonus = false

func _on_died(n: Npc, by: int, _cause: String) -> void:
	if wz == null or not wz.npc_died(n): return
	world.combat.fx("spark", n.pos + Vector3.UP, Vector3.UP)
	if n.meta.get("marked", 0.0) > _clock and eco.wallet.has(n.meta.get("marked_by", 0)):
		eco.earn(n.meta.marked_by, tune.f("spot_coins"), "spot")
	_dirty = true

func _on_hit_player(_n: Npc, p: PlayerInfo, damage: int) -> void:
	var q: Dictionary = pd.get(p.id, {})
	if q.is_empty(): return
	if q.role == "guard" and p.alive:
		p.health = mini(_max_hp(p), p.health + roundi(damage * float(tune.v.roles.guard.damage_cut)))
		Game.push_info(p)
	# damage taken near the Beacon or a teammate pays
	var near := p.position.distance_to(beacon) < tune.f("taken_radius")
	if not near:
		for o: PlayerInfo in members():
			if o != p and o.alive and o.position.distance_to(p.position) < tune.f("taken_radius"): near = true; break
	if near: eco.earn(p.id, damage * tune.f("coin_per_taken"), "taken", "taken")

# ============================================================================ downed, revive
func killed(vic: PlayerInfo, _att: PlayerInfo, _cause: String) -> void:
	var q: Dictionary = pd.get(vic.id, {})
	if q.is_empty() or sub == "over": return
	q.down_pos = vic.position
	if q.second_wind > 0:
		q.second_wind -= 1; q.sw_t = 3.0
		note(vic, "Second Wind in 3 seconds", 1)
	else:
		q.down = sc(tune.f("downed_s"))
		note(vic, "You are down. A teammate can revive you (hold {use})", 2)
	_dirty = true
	_check_loss()

func _check_loss() -> void:
	if phase != Phase.PLAY or sub != "wave": return
	for p: PlayerInfo in members():
		if p.alive: return
		if pd.get(p.id, {}).get("sw_t", 0.0) > 0.0: return
	_finish(false, "Every player is down.")

func _downed_tick(dt: float) -> void:
	for peer: int in pd.keys():
		var q: Dictionary = pd[peer]
		var p: PlayerInfo = Game.players.get(peer)
		if p == null: continue
		if q.sw_t > 0.0:
			q.sw_t -= dt
			if q.sw_t <= 0.0: _revive_player(p, 50, 0)
		elif q.down > 0.0:
			q.down -= dt
			if q.down <= 0.0:
				q.down = 0.0; q.out = true
				note(p, "You are out until the next break", 2); _dirty = true
	for v: int in _revive.keys():   # a revive stops when the reviver lets go
		if Time.get_ticks_msec() - _revive[v].last > 700: _revive.erase(v)

func _revive_player(p: PlayerInfo, hp: int, by: int) -> void:
	var q: Dictionary = pd.get(p.id, {})
	if q.is_empty() or p.alive: return
	q.down = 0.0; q.out = false; q.next_hp = hp; q.revive_here = true; q.sw_t = 0.0
	world.players.spawn(p)
	if by > 0:
		eco.earn(by, tune.f("revive_coins"), "revive")
		note(p, "Revived!", 1)
	_dirty = true

func _return_downed() -> void:
	for peer: int in pd.keys():
		var p: PlayerInfo = Game.players.get(peer)
		var q: Dictionary = pd[peer]
		if p == null: continue
		if not p.alive:
			q.down = 0.0; q.out = false; q.next_hp = _max_hp(p); q.revive_here = false
			world.players.spawn(p)
		else:
			p.health = _max_hp(p); Game.push_info(p)

func _recall_all() -> void:
	for peer: int in pd.keys():
		var p: PlayerInfo = Game.players.get(peer)
		var q: Dictionary = pd[peer]
		if p != null and not p.alive:
			q.down = 0.0; q.out = false; q.next_hp = _max_hp(p); q.revive_here = false
			world.players.spawn(p)

# ============================================================================ roles and abilities
func overclock_mult(peer: int) -> float:
	var q: Dictionary = pd.get(peer, {})
	if q.get("role", "") == "engineer" and q.act_until > _clock: return float(tune.v.roles.engineer.overclock)
	return 1.0

func _role_tick(dt: float) -> void:
	for peer: int in pd.keys():
		var q: Dictionary = pd[peer]
		var p: PlayerInfo = Game.players.get(peer)
		if p == null or not p.alive: continue
		if q.role == "medic":
			q.regen += dt * float(tune.v.roles.medic.regen)
			if q.regen >= 1.0 and p.health < _max_hp(p):
				var add := floori(q.regen); q.regen -= add
				p.health = mini(_max_hp(p), p.health + add); Game.push_info(p)
			elif q.regen >= 1.0: q.regen = 0.0
		if q.quick:
			var st: Dictionary = world.combat.weapons._st.get(peer, {})
			if not st.is_empty() and int(st.reload_w) != 0: st.reload_end = float(st.reload_end) - dt * (tune.f("quick_hands_mult") - 1.0)
	_blaster_reserve()

func _blaster_reserve() -> void:
	if int(_clock) % 2 != 0 or _acc10 > 0.05: return
	for p: PlayerInfo in members():
		if world.items.count_of(p, "weapon:blaster") <= 0: continue
		var need := 12
		for k in ["repeater", "smg"]: if world.items.count_of(p, "weapon:" + k) > 0: need = 0
		if need == 0: continue
		var have := world.items.count_of(p, "ammo:light")
		if have < need: world.items.give(p, "ammo:light", int(tune.v.blaster_reserve) - have)

func _sv_role(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	var q: Dictionary = pd.get(peer, {})
	if p == null or q.is_empty() or d[0] not in ZStore.role_ids(): return
	if not (phase in [Phase.WARMUP, Phase.BUILD] or sub == "break"):
		note(p, "You can change role in the next break", 2); return
	if q.role == d[0]: return
	q.role = d[0]; q.cd_until = 0.0; q.act_until = 0.0
	if p.alive:
		p.health = mini(p.health, _max_hp(p)) if _max_hp(p) < p.health else p.health
		if d[0] == "guard": p.health = _max_hp(p)
		if d[0] == "medic": world.items.give(p, "heal:bandage", int(tune.v.roles.medic.bandages))
		Game.push_info(p)
	note(p, "Role: " + ZStore.role_text(d[0]).name, 1)
	_dirty = true; _send_me(p)

func _ability(p: PlayerInfo) -> void:
	if p == null or not p.alive or pd.is_empty(): return
	var q: Dictionary = pd.get(p.id, {})
	if q.is_empty() or q.cd_until > _clock: return
	if phase == Phase.WARMUP: return
	var r: Dictionary = tune.v.roles[q.role]
	match q.role:
		"builder":
			var f := world.players.look(p); f.y = 0.0
			f = f.normalized() if f.length() > 0.01 else Vector3.FORWARD
			var base := p.position + f * 3.0
			base.y = _stand_y(base.x, base.z, p.position.y)
			dev.add_wall(base, atan2(f.x, f.z) + PI, float(r.wall_life))
			_sfx("place", 0, base)
		"gunner": q.act_until = _clock + sc(float(r.ability_len))
		"medic":
			for o: PlayerInfo in members():
				if o.alive and o.position.distance_to(p.position) <= float(r.pulse_radius):
					var healed := mini(_max_hp(o) - o.health, int(r.pulse_hp))
					if healed > 0:
						o.health += healed; Game.push_info(o)
						eco.earn(p.id, healed * tune.f("coin_per_heal"), "heal")
			world.combat.fx("spark", p.position + Vector3.UP, Vector3.UP)
		"engineer": q.act_until = _clock + sc(float(r.ability_len))
		"guard":
			q.act_until = _clock + sc(float(r.ability_len)); _taunters[p.id] = q.act_until
		"scout":
			q.act_until = _clock + sc(float(r.ability_len))
			for n: Npc in world.npcs.list():
				if n.pos.distance_to(p.position) <= float(r.flare_radius): n.meta["marked"] = q.act_until; n.meta["marked_by"] = p.id
	q.cd_until = _clock + sc(float(r.ability_cd))
	_sfx("tool", p.id)
	_send_me(p); _dirty = true

# ============================================================================ hold E: revive, repair
func _sv_hold(peer: int, _d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not p.alive: return
	var now := Time.get_ticks_msec()
	var dt := clampf((now - _hold_ms.get(peer, now - 200)) / 1000.0, 0.02, 0.35)
	_hold_ms[peer] = now
	var q: Dictionary = pd.get(peer, {})
	if q.is_empty(): return
	# someone to revive within reach?
	for vp: int in pd.keys():
		var v: Dictionary = pd[vp]
		if v.down > 0.0 and v.down_pos.distance_to(p.position) <= tune.f("revive_reach"):
			var r: Dictionary = _revive.get_or_add(vp, {"by": peer, "t": 0.0, "last": now})
			if r.by != peer: continue
			r.t += dt; r.last = now
			var need := float(tune.v.roles.medic.revive_s) if q.role == "medic" else tune.f("revive_s")
			if r.t >= need * Config.rule_scale:
				_revive.erase(vp)
				_revive_player(Game.players[vp], tune.i("revive_hp"), peer)
			return
	# otherwise repair the prop in front of you
	var hit := world.aim(world.players.eye(p), world.players.look(p), 5.5, Layers.PROPS)
	if hit.get("kind", "") != "prop": return
	var prop := world.props.get_prop(int(hit.ref))
	if prop == null or not props_info.has(prop.pid) or prop.health >= prop.max_health: return
	var rate := tune.f("repair_rate")
	if q.role == "builder": rate *= float(tune.v.roles.builder.repair_mult)
	if q.quick: rate *= tune.f("quick_hands_mult")
	var add := minf(rate * dt, prop.max_health - prop.health)
	prop.health += add
	props_info[prop.pid].last = prop.health
	eco.earn(peer, add * tune.f("coin_per_repair"), "repair", "repair")
	if randf() < 0.3: Net.send(peer, ZMsg.FX, ["repair", prop.global_position, add])

# ============================================================================ store
func _sv_length(peer: int, d: Array) -> void:
	if phase not in [Phase.WARMUP, Phase.BUILD] or d[0] not in [5, 10]: return
	len_votes[peer] = d[0]; _dirty = true

func _shop_ok(id: String) -> bool:
	if store_open(): return true
	return id.begins_with("ammo:") or id.begins_with("heal:")

func _sv_buy(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not pd.has(peer): return
	var id: String = d[0]
	if not p.alive and not id.begins_with("power:"): note(p, "You are down", 2); return
	if not _shop_ok(id): note(p, "The store opens in the next break (ammo is always available)", 2); return
	var msg := _buy(p, id)
	if msg != "": note(p, msg, 2); Net.send(peer, EMsg.SFX, ["error", Vector3.ZERO])
	else: Net.send(peer, EMsg.SFX, ["coin", Vector3.ZERO])
	_send_me(p); _dirty = true

## Returns "" on success or the reason it did not work. Never charges when it fails.
func _buy(p: PlayerInfo, id: String) -> String:
	var kind := id.get_slice(":", 0)
	var name := id.get_slice(":", 1)
	var role := role_of(p.id)
	match kind:
		"weapon": return _buy_weapon(p, name)
		"mk": return _buy_mk(p, name)
		"sell": return _sell(p, name)
		"ammo":
			var price := ZStore.price_for(tune, id, role)
			if not eco.can_afford(p.id, price): return "Not enough coins"
			var n := int(tune.v.ammo_pack[name])
			var got: int = world.items.give(p, id, n)
			if got <= 0: return "You cannot carry more"
			if name == "grenade" and world.items.count_of(p, id) > tune.i("grenade_hold"): world.items.take(p, id, world.items.count_of(p, id) - tune.i("grenade_hold"))
			eco.spend(p.id, price); return ""
		"heal":
			var price2 := ZStore.price_for(tune, id, role)
			if not eco.can_afford(p.id, price2): return "Not enough coins"
			if world.items.give(p, id, 1) <= 0: return "You cannot carry more"
			eco.spend(p.id, price2); return ""
		"power": return _buy_power(p, name)
		"build", "gadget": return _buy_placed(p, id)
	return "Unknown item"

func _slot_key(q: Dictionary, slot: String) -> String: return str(q.get(slot, ""))

func _buy_weapon(p: PlayerInfo, key: String) -> String:
	var q: Dictionary = pd[p.id]
	var slot := ZStore.slot_of(tune, key)
	if slot == "" or not Registry.weapons.has(key): return "Unknown weapon"
	if _slot_key(q, slot) == key: return _buy_mk(p, key)
	var tier := ZStore.tier_of(tune, key)
	if shop_wave() < ZStore.tier_wave(tune, tier): return "Unlocks in wave %d" % ZStore.tier_wave(tune, tier)
	var price := ZStore.weapon_price(tune, key)
	var old := _slot_key(q, slot)
	var back := roundi(ZStore.invested(tune, old, int(q.mk.get(old, 0))) * tune.f("sell_back")) if old != "" else 0
	if eco.wallet[p.id] + back < price: return "Not enough coins"
	if old != "": _drop_weapon(p, old, slot)
	eco.refund(p.id, back)
	eco.spend(p.id, price)
	q[slot] = key; q.mk[key] = 0
	world.items.give(p, "weapon:" + key)
	world.combat.weapons.set_mk(p, key, 0)
	var def: Dictionary = Registry.weapons[key]
	if def.type != "melee": world.items.give(p, "ammo:" + str(def.ammo), int(tune.v.ammo_pack.get(def.ammo, 0)))
	return ""

func _drop_weapon(p: PlayerInfo, key: String, slot: String) -> void:
	var q: Dictionary = pd[p.id]
	world.items.take(p, "weapon:" + key)
	world.combat.weapons.set_mk(p, key, 0)
	q.mk.erase(key); q[slot] = ""

func _buy_mk(p: PlayerInfo, key: String) -> String:
	var q: Dictionary = pd[p.id]
	var slot := ZStore.slot_of(tune, key)
	if slot == "" or _slot_key(q, slot) != key: return "Buy the weapon first"
	var lvl: int = int(q.mk.get(key, 0))
	if lvl >= 2: return "Already Mk III"
	var price := ZStore.mk_price(tune, key, lvl + 2)
	if not eco.spend(p.id, price): return "Not enough coins"
	q.mk[key] = lvl + 1
	world.combat.weapons.set_mk(p, key, lvl + 1)
	return ""

func _sell(p: PlayerInfo, key: String) -> String:
	var q: Dictionary = pd[p.id]
	var slot := ZStore.slot_of(tune, key)
	if slot == "" or _slot_key(q, slot) != key: return "You do not own that"
	var inv := ZStore.invested(tune, key, int(q.mk.get(key, 0)))
	if inv <= 0: return "Starter weapons cannot be sold"
	eco.refund(p.id, inv * tune.f("sell_back"))
	_drop_weapon(p, key, slot)
	var base := "blaster" if slot == "secondary" else ("bat" if slot == "melee" else "")
	if base != "" and _slot_key(q, slot) == "":
		q[slot] = base; q.mk[base] = 0; world.items.give(p, "weapon:" + base)
	return ""

func _buy_power(p: PlayerInfo, name: String) -> String:
	var q: Dictionary = pd[p.id]
	var price := int(tune.v.powerup_price[name])
	if name == "second_wind" and q.second_wind > 0: return "You already have one"
	if name != "second_wind" and q.get(name, false): return "Already active"
	if not eco.spend(p.id, price): return "Not enough coins"
	if name == "second_wind": q.second_wind = 1
	else: q[name] = true
	return ""

## Things placed where you look: Reinforce, tar, barrels, traps, gates, turrets and gadget parts.
func _buy_placed(p: PlayerInfo, id: String) -> String:
	var role := role_of(p.id)
	var price := ZStore.price_for(tune, id, role)
	if not eco.can_afford(p.id, price): return "Not enough coins"
	var hit := world.aim(world.players.eye(p), world.players.look(p), 9.0, Layers.WORLD | Layers.PROPS)
	if hit.is_empty(): return "Look at the place first, then open the store"
	var at: Vector3 = hit.pos
	if id == "build:reinforce":
		if hit.kind != "prop": return "Look at one of your props"
		var prop := world.props.get_prop(int(hit.ref))
		if prop == null or not props_info.has(prop.pid) or props_info[prop.pid].device: return "That cannot be reinforced"
		if prop.max_health > float(props_info[prop.pid].hp) * 1.01: return "Already reinforced"
		var mult := tune.f("reinforce_mult")
		prop.max_health *= mult; prop.health = minf(prop.health + prop.max_health / mult, prop.max_health)
		props_info[prop.pid].last = prop.health
		world.props.set_tint(prop, 14)
		eco.spend(p.id, price); return ""
	for g in gates: if Vector2(at.x - g.x, at.z - g.z).length() < tune.f("gate_clear_radius"): return "Too close to a gate"
	if Vector2(at.x - beacon.x, at.z - beacon.z).length() < _clear_radius(): return "Too close to the Beacon"
	if hit.kind == "prop" and id != "gadget:turret": at = hit.pos
	var yaw := p.yaw + PI
	match id:
		"build:tar":
			dev.add_tar(at)
		"build:barrel":
			own_spawn = true
			var b := world.props.spawn("proto_barrel_c", MapUtil.prop_xf("proto_barrel_c", at, yaw), p.id, false)
			own_spawn = false
			if b == null: return "Too many props"
			b.breakable = true
			props_info[b.pid] = {"owner": p.id, "points": 0, "price": price, "hp": b.max_health, "last": b.health, "device": true}
		"gadget:chip", "gadget:ranger", "gadget:timer", "gadget:button":
			var pid: String = str(ZStore.data().items[id].prop)
			own_spawn = true
			var g := world.props.spawn(pid, MapUtil.prop_xf(pid, at, yaw), p.id, false)
			own_spawn = false
			if g == null: return "Too many props"
			props_info[g.pid] = {"owner": p.id, "points": 0, "price": price, "hp": g.max_health, "last": g.health, "device": true}
		_:
			if not dev.add(id.get_slice(":", 1), p.id, at, yaw): return "Could not place that here"
	eco.spend(p.id, price)
	return ""

# --- team purchases and votes ------------------------------------------------------------------------
func _sv_team(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not pd.has(peer): return
	var item: String = d[0]
	if item == "":
		if proposal.is_empty(): return
		(proposal.yes if d[1] else proposal.no)[peer] = true
		(proposal.no if d[1] else proposal.yes).erase(peer)
		_check_proposal(); _dirty = true
		return
	if not proposal.is_empty(): note(p, "A vote is already open", 2); return
	if not ZStore.is_team(item) or not store_open(): note(p, "Team purchases are made in setup and breaks", 2); return
	var price := ZStore.base_price(tune, item)
	if eco.pot < price: note(p, "The team pot has %d of %d coins" % [int(eco.pot), price], 2); return
	var entry: Dictionary = ZStore.data().items.get(item, {})
	proposal = {"item": item, "name": entry.get("name", item), "by": peer, "yes": {peer: true}, "no": {}, "t": sc(tune.f("pot_vote_s")), "price": price}
	note_all("%s proposes: %s (%d coins from the pot)" % [p.name, proposal.name, price], 0)
	_check_proposal(); _dirty = true

func _living_count() -> int: return maxi(1, members().filter(func(p: PlayerInfo): return p.alive).size())

func _check_proposal() -> void:
	if proposal.is_empty(): return
	var n := _living_count()
	if proposal.yes.size() * 2 > n: _resolve_proposal(true)
	elif proposal.no.size() * 2 >= n: _resolve_proposal(false)

func _proposal_tick() -> void:
	if proposal.is_empty(): return
	proposal.t -= 0.25
	if proposal.t <= 0.0: _resolve_proposal(proposal.yes.size() * 2 > _living_count())
	else: _dirty = true
	if sub == "vote" and sub_t <= 0.0 and not proposal.is_empty(): _resolve_proposal(false)

func _resolve_proposal(ok: bool) -> void:
	var pr := proposal
	proposal = {}
	_dirty = true
	if pr.item == "endless":
		if ok:
			endless = true; waves_total = 999
			note_all("Endless mode: it only gets harder", 1)
			_return_downed()
			sub = "break"; sub_t = sc(tune.break_seconds(wave + 1, solo_match)); next_gates = _pick_gates(wave + 1)
		else: _finish(true, "")
		return
	if not ok: note_all("%s: vote failed" % pr.name, 2); return
	if not eco.spend_pot(pr.price): note_all("The pot is too low now", 2); return
	_team_effect(str(pr.item).get_slice(":", 1))
	note_all("%s bought for the team" % pr.name, 1)

func _team_effect(name: String) -> void:
	match name:
		"beacon_repair": beacon_hp = minf(beacon_max, beacon_hp + tune.f("beacon_repair_hp"))
		"beacon_shield": shield = tune.f("beacon_shield_hp")
		"supply_drop":
			for p: PlayerInfo in members():
				for key: String in pd[p.id].mk.keys() + [pd[p.id].primary, pd[p.id].secondary]:
					if key == "" or not Registry.weapons.has(key) or Registry.weapons[key].type == "melee": continue
					var a := "ammo:" + str(Registry.weapons[key].ammo)
					var cap := ItemDefs.max_stack(a)
					world.items.give(p, a, cap - world.items.count_of(p, a))
					world.items.set_mag(p, key, int(world.combat.weapons.stats(p, key).mag))
					world.combat.weapons.push_ammo(p, key)
		"recall": _recall_all()
		"double_damage":
			if sub == "break" or phase != Phase.PLAY: double_next = true
			else: team_dmg_until = 1e9
	_sfx("pickup")

# ============================================================================ anti-exploit rules
func _clear_zones() -> void:
	for pid: int in props_info.keys():
		var prop := world.props.get_prop(pid)
		if prop == null: continue
		var bad := Vector2(prop.global_position.x - beacon.x, prop.global_position.z - beacon.z).length() < _clear_radius()
		for g in gates: if Vector2(prop.global_position.x - g.x, prop.global_position.z - g.z).length() < tune.f("gate_clear_radius"): bad = true
		if bad and not props_info[pid].device:
			var owner: int = props_info[pid].owner
			eco.refund(owner, float(props_info[pid].price))
			world.props.remove(pid)
			if Game.players.has(owner): note(Game.players[owner], "A prop in a clear zone was removed and refunded", 2)

## Frozen player props must rest on the ground, a block or another supported prop; the rest fall.
func _check_supports() -> void:
	var space := world.get_world_3d().direct_space_state
	var frozen: Dictionary = {}
	for pid: int in props_info.keys():
		var prop := world.props.get_prop(pid)
		if prop != null and prop.user_frozen: frozen[pid] = prop
	if frozen.is_empty(): return
	var grounded: Dictionary = {}
	var adj: Dictionary = {}
	var gap := tune.f("frozen_support_gap")
	for pid: int in frozen:
		var prop: Prop = frozen[pid]
		var shape := BoxShape3D.new(); shape.size = prop.size + Vector3.ONE * gap * 2.0
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = shape; q.transform = prop.global_transform; q.collision_mask = Layers.WORLD | Layers.PROPS; q.exclude = [prop.get_rid()]
		for h in space.intersect_shape(q, 24):
			var col: Object = h.collider
			var kind: String = col.get_meta("kind", "decor") if col.has_meta("kind") else "decor"
			if kind == "prop":
				var ref := int(col.get_meta("ref", 0))
				var other := world.props.get_prop(ref)
				if other == null: continue
				if frozen.has(ref): adj.get_or_add(pid, []).append(ref)
				elif other.owner_peer == 0 and other.user_frozen: grounded[pid] = true
			else: grounded[pid] = true
	var todo: Array = grounded.keys()
	while not todo.is_empty():
		var cur: int = todo.pop_back()
		for pid: int in frozen:
			if not grounded.has(pid) and (cur in adj.get(pid, [])): grounded[pid] = true; todo.append(pid)
	for pid: int in frozen:
		if grounded.has(pid) or props_info[pid].device: continue
		world.props.set_user_frozen(frozen[pid], false)
		var owner: PlayerInfo = Game.players.get(props_info[pid].owner)
		if owner != null: note(owner, "A frozen prop was floating and fell: frozen props must rest on something", 2)

## True when the Beacon cannot be reached on foot at all: a flood fill from the Beacon stays inside the fort.
func _is_sealed() -> bool:
	if truck != null: return false
	var radius := 14
	var bx := floori(beacon.x); var bz := floori(beacon.z)
	var blockers: Array[AABB] = []
	for prop: Prop in world.props.props.values():
		if not is_instance_valid(prop) or prop.broken: continue
		if not (prop.freeze or prop.mass >= 90.0) or prop.size.y < 0.6: continue
		var b := prop.global_transform.basis
		var s := prop.size
		var half := Vector3(absf(b.x.x) * s.x + absf(b.y.x) * s.y + absf(b.z.x) * s.z, absf(b.x.y) * s.x + absf(b.y.y) * s.y + absf(b.z.y) * s.z,
			absf(b.x.z) * s.x + absf(b.y.z) * s.y + absf(b.z.z) * s.z) * 0.5
		var c := prop.global_position
		if absf(c.x - beacon.x) < radius + 4 and absf(c.z - beacon.z) < radius + 4: blockers.append(AABB(c - half, half * 2.0))
	var seen := {Vector2i(bx, bz): beacon.y}
	var queue: Array[Vector2i] = [Vector2i(bx, bz)]
	var head := 0
	while head < queue.size():
		var cur: Vector2i = queue[head]; head += 1
		var y: float = seen[cur]
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: Vector2i = cur + d
			if seen.has(nx): continue
			if absi(nx.x - bx) > radius or absi(nx.y - bz) > radius:
				if OS.has_environment("Z_DEBUG"): print("[seal] escaped via ", cur, " blockers ", blockers.size())
				return false   # escaped: not sealed
			var ny := _walk_y(nx.x, nx.y, int(y))
			if ny < 0: continue
			var blocked := false
			var from_p := Vector3(cur.x + 0.5, ny + 1.0, cur.y + 0.5)
			var to_p := Vector3(nx.x + 0.5, ny + 1.0, nx.y + 0.5)
			for bb in blockers:
				if bb.position.y >= ny + 1.8 or bb.end.y <= ny + 1.05: continue
				var grown := AABB(bb.position - Vector3(0.3, 5.0, 0.3), bb.size + Vector3(0.6, 10.0, 0.6))
				if grown.has_point(to_p) or grown.intersects_segment(from_p, to_p) != null:
					blocked = true; break
			if blocked: continue
			seen[nx] = float(ny); queue.append(nx)
	return true

func _walk_y(x: int, z: int, from_y: int) -> int:
	for d in [0, 1, -1, -2, -3]:
		var y: int = from_y + d
		if y < 1: continue
		if world.voxels.get_block(Vector3i(x, y - 1, z)) != 0 and world.voxels.get_block(Vector3i(x, y, z)) == 0 and world.voxels.get_block(Vector3i(x, y + 1, z)) == 0: return y
	return -1

func _solo_turrets() -> void:
	if truck != null: return
	for i in tune.i("solo_turrets"):
		var a := PI * 0.5 + PI * i
		var at := beacon + Vector3(cos(a) * 5.0, 0, sin(a) * 5.0)
		at.y = _stand_y(at.x, at.z, beacon.y)
		var peer: int = members()[0].id
		dev.add("turret", peer, at, a)

## Blocks are indestructible: every block counts as protected (zombies treat them as walls, explosions leave them alone).
func _protect_blocks() -> void:
	_saved_protect = BlockTable.protected_.duplicate()
	for id in range(1, BlockTable.count): BlockTable.protected_[id] = 1

func _exit_tree() -> void:
	if not _saved_protect.is_empty(): BlockTable.protected_ = _saved_protect

var _saved_protect := PackedByteArray()

# ============================================================================ use key
func on_use(p: PlayerInfo, hit: Dictionary) -> bool:
	if hit.get("kind", "") == "prop" and dev.gate_pid(int(hit.ref)):
		var prop := world.props.get_prop(int(hit.ref))
		if prop == null: return true
		var away := prop.global_position - p.position; away.y = 0.0
		var through := prop.global_position + away.normalized() * 1.7
		through.y = _stand_y(through.x, through.z, p.position.y)
		world.players.teleport(p, Transform3D(Basis(Vector3.UP, p.yaw), through))
		return true
	return false

# ============================================================================ network out
func note(p: PlayerInfo, text: String, kind := 0) -> void:
	if p != null: Net.send(p.id, ZMsg.NOTE, [text, kind])

func note_all(text: String, kind := 0) -> void: Net.broadcast(ZMsg.NOTE, [text, kind])

func _send_me(p: PlayerInfo) -> void:
	if p == null or not pd.has(p.id): return
	var q: Dictionary = pd[p.id]
	var r: Dictionary = tune.v.roles[q.role]
	Net.send(p.id, ZMsg.ME, [{"coins": eco.coins(p.id), "role": q.role, "cd": maxf(0.0, q.cd_until - _clock), "cd_max": sc(float(r.ability_cd)),
		"act": maxf(0.0, q.act_until - _clock), "primary": q.primary, "secondary": q.secondary, "melee": q.melee, "mk": q.mk.duplicate(), "sw": q.second_wind,
		"quick": q.quick, "flood": q.flood, "bp_used": bp_used(p.id), "bp_left": bp_left(p.id), "shop_wave": shop_wave(), "open": store_open(),
		"down": q.down, "double": team_dmg_until > _clock}])

func _cl_fx(d: Array) -> void:
	if Net.is_dedicated(): return
	match d[0]:
		"beacon": Sfx.play("hit", d[1])
		"repair": Sfx.play("place", d[1], -10.0)

func state() -> Dictionary:
	var s := super()
	if not _layout_done: return s
	var team := []
	for p: PlayerInfo in members():
		var q: Dictionary = pd.get(p.id, {})
		team.append([p.id, q.get("role", ""), eco.coins(p.id), snappedf(q.get("down", 0.0), 0.1), q.get("out", false)])
	var gl := []
	for i in gates.size(): gl.append([gates[i], i in active_gates])
	var downed := []
	for peer: int in pd: if pd[peer].down > 0.0: downed.append([peer, pd[peer].down_pos])
	var prop_s := {}
	if not proposal.is_empty():
		prop_s = {"item": proposal.item, "name": proposal.name, "by": proposal.by, "yes": proposal.yes.size(), "no": proposal.no.size(), "left": snappedf(proposal.t, 0.1), "price": proposal.price}
	var t := sub_t if sub in ["break", "vote"] else (time_left if phase == Phase.BUILD else 0.0)
	s["bar"] = {"sub": sub, "wave": wave, "waves": waves_total, "endless": endless, "t": t, "left": wz.remaining() if wz != null and sub == "wave" else 0,
		"gates": gl, "next": next_gates, "beacon": [beacon, beacon_hp, beacon_max, shield], "pot": int(eco.pot), "team": team, "prop": prop_s,
		"len": [len_votes.values().count(5), len_votes.values().count(10)], "len_fixed": int(Config.sv("barricade_waves", 0)) in [5, 10], "tar": dev.zone_list(),
		"downed": downed, "truck": truck.stats() if truck != null else {}, "mod": tune.modified, "solo": solo_match, "boss": _boss_alive(), "double": team_dmg_until > _clock}
	return s

func _boss_alive() -> bool:
	if wz == null: return false
	for nid: int in wz.mine: var n := world.npcs.get_npc(nid); if n != null and n.meta.get("boss", false): return true
	return false

# --- trusted scripts (docs/BARRICADE.md section 9) --------------------------------------------------------------
## game.mode_set("key", value): change a tuning key. The match is flagged modified and sets no records.
func mode_set(key: String, value: Variant) -> bool:
	_scripted = true
	return tune.set_key(key, value)

func mode_call(fn: String, a: Variant = null, b: Variant = null, c: Variant = null, d: Variant = null) -> Variant:
	_scripted = true; tune.modified = true
	match fn:
		"store_set": tune.v.team_price[str(a)] = int(b) if tune.v.team_price.has(str(a)) else tune.v.team_price.get(str(a)); return true
		"spawn":
			if wz == null or sub != "wave": return false
			wz.queue.append(_entry(str(a), maxi(wave, 1), maxi(1, members().size()), 0).merged({"pos": Vector3(float(b), float(c), float(d))}))
			wz.total += 1
			return true
	return null
