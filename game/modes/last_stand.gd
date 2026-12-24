extends RoundMode
## OWNER Z. Last Stand: round after round of zombies against the Bunker map (solo to eight players). Everything is paid with
## points earned by hurting zombies: board up the windows (10 points a board), buy doors and rubble open to reach new rooms
## and weapons, switch the power on at the generator, then buy four permanent boosts at the machines and gamble on the
## supply crate. Down means 45 s to be revived (hold E); everyone down ends the game. Numbers: data/barricade_laststand.json.
## Windows are boards (planks blocks) that the zombies tear one cell at a time with the Npc code; every other block is
## protected. Messages 220-229 (ZMsg).
const PATH := "res://data/barricade_laststand.json"
const PLANKS := "planks"
const CHEWER_BONUS := 60.0     ## variant: points for a cable chewer
static var _cfg := {}
var cfg := {}
var lay := {}
var pd := {}                    ## peer -> {primary, secondary, melee, boosts, down, down_pos, out, sw_t, kit, ...}
var points := {}                ## peer -> float
var contrib := {}               ## peer -> float points earned (the score)
var round_no := 0
var sub := "intro"              ## intro | round | break | over
var sub_t := 0.0
var power := false
var open_rooms := {}
var doors_open := {}
var wz: ZWaves
var me := {}                    ## client: ZMsg.ME
var ui: ZLsUi
var _clock := 0.0
var _acc := 0.0
var _pacc := 0.0
var _dirty := true
var _bonus := false
var _switch := 0
var _lamps: Array[int] = []
var _board_ms := {}
var _hold_ms := {}
var _revive := {}
var _crate_ms := {}
var _saved_protect := PackedByteArray()
var _ready_layout := false
var _modified := false
var grid: V4Grid                ## variant Keep The Lights On (idea 128): the circuit of the bunker
var variant_on := false

static func config() -> Dictionary:
	if _cfg.is_empty():
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if v is Dictionary: _cfg = v
		else: push_error("Could not read " + PATH)
	return _cfg

func title() -> String: return "Last Stand"
func description() -> String: return "Hold the bunker: board the windows, buy doors, switch the power on, survive round after round."
func min_players() -> int: return 1
func supports_solo() -> bool: return true
func decide_solo() -> bool: return false
func build_seconds() -> float: return 0.0
func play_seconds() -> float: return -1.0
func go_text() -> String: return "Hold the bunker"   # instead of GO!
const OBJECTIVE := "Survive every round: board the windows, buy, revive"
func uses_ammo() -> bool: return true
func rule_shared_props() -> bool: return false
func rule_can_edit_block(_p: PlayerInfo, _c: Vector3i, _id: int) -> bool: return false
func rule_can_spawn_prop(_p: PlayerInfo, _id: String, _pos: Vector3) -> bool: return false
func allows_spawning(_p: PlayerInfo = null) -> bool: return false
func rule_can_use_tool(_p: PlayerInfo, _tool: String, _prop: Node) -> bool: return false
func rule_can_damage(att: PlayerInfo, vic: PlayerInfo) -> bool: return att == null or att == vic
func rule_respawn_delay(_p: PlayerInfo) -> float: return -1.0
func rule_loadout(p: PlayerInfo) -> Array: return world.items.hotbar_items(p)

func _f(key: String) -> float: return float(cfg.get(key, 0.0))
func _i(key: String) -> int: return int(cfg.get(key, 0))

func _init() -> void: cfg = config().duplicate(true)

# ============================================================================ setup
func _ready() -> void:
	super._ready()
	Net.on_server(ZMsg.BUY, _sv_buy, [Proto.S], 6.0)
	Net.on_server(ZMsg.HOLD, _sv_hold, [], 8.0)
	Net.on_client(ZMsg.ME, func(d: Array): me = d[0]; if ui != null: ui.me_changed())
	Net.on_client(ZMsg.NOTE, func(d: Array): if ui != null: ui.note(d[0], d[1]))
	Net.on_client(ZMsg.AUX, func(d: Array): if ui != null: ui.aux(d[0], d[1]))

func setup_client() -> void:
	if Net.is_dedicated(): return
	ui = ZLsUi.new(); ui.name = "ZLsUi"; ui.mode = self; world.add_child(ui)
	var view := ZLsView.new(); view.name = "ZLsView"; view.mode = self; world.add_child(view)
	var gv := V4GridView.new(); gv.mode = self; world.add_child(gv)

func start() -> void:
	_saved_protect = BlockTable.protected_.duplicate()
	var planks := Registry.block_id(PLANKS)
	for id in range(1, BlockTable.count): BlockTable.protected_[id] = 0 if id == planks else 1
	lay = world.map.layout() if world.map.has_method("layout") else {}
	variant_on = V4Variants.active("laststand", Game.map_id) and lay.has("rooms")
	for r: String in [lay.get("start", "mess")]: open_rooms[r] = true
	wz = ZWaves.new(world, _i("spawn_burst"), _f("spawn_gap_s"))
	wz.enrage_mult = _f("enrage_speed")
	wz.on_spawn = _on_zombie_spawned
	world.npcs.died.connect(_on_died)
	world.npcs.damaged.connect(_on_damaged)
	world.npcs.hit_player.connect(_on_hit_player)
	world.voxels.block_changed.connect(_on_block_noted)
	_wire_power()
	_ready_layout = true
	objective = "Waiting for players"

func _exit_tree() -> void:
	if not _saved_protect.is_empty(): BlockTable.protected_ = _saved_protect

## The switch and the lamps are map props; wire every lamp to the switch with the logic system.
func _wire_power() -> void:
	for prop: Prop in world.props.props.values():
		if prop.def_id == "gadget_toggle": _switch = prop.pid
		elif prop.def_id == "gadget_lamp": _lamps.append(prop.pid)
	if variant_on: _wire_grid(); return
	for l in _lamps:   # the lamps of the generator room are really wired (visible cables); the mode feeds the others the same signal
		var pr := world.props.get_prop(l)
		if pr != null and Rect2(72, 46, 14, 13).has_point(Vector2(pr.global_position.x, pr.global_position.z)):
			var err: String = world.logic.add_wire(_switch, "Out", l, "On", 0)
			if err != "": push_warning("Last Stand wiring: " + err)

## Keep The Lights On: the switch starts the generator, the lamps are on the circuit and light only while it has current.
func _wire_grid() -> void:
	grid = V4Grid.new(self, lay, open_rooms)
	grid.build(lay.rooms)
	world.props.prop_removed.connect(grid.prop_removed)
	var err: String = world.logic.add_wire(_switch, "Out", grid.spark_pid, "Enable", 0)
	if err != "": push_warning("Last Stand grid wiring: " + err)

func _powered(room: String) -> bool: return power and (grid == null or grid.room_live(room))

func earn(peer: int, amount: float) -> void: _earn(peer, amount)

func mark_dirty() -> void: _dirty = true

func _power_now() -> bool:
	var g: Variant = world.logic.gadgets.get(_switch)
	return g != null and float(g.outs.get("Out", 0.0)) != 0.0

# ============================================================================ players
func joined(p: PlayerInfo) -> void:
	if pd.has(p.id): return
	pd[p.id] = {"primary": "", "secondary": "", "melee": str(cfg.start_melee), "boosts": {}, "down": 0.0, "down_pos": Vector3.ZERO, "out": false, "kit": false,
		"sw_t": 0.0, "next_hp": 0, "sw_round": 0, "revive_here": false, "name": p.name}
	var catch := 0.0
	for r in range(1, round_no): catch += float(cfg.points.round_bonus) * r * 0.5
	points[p.id] = _f("start_points") + catch
	contrib[p.id] = 0.0
	_dirty = true

func left(p: PlayerInfo) -> void:
	pd.erase(p.id); points.erase(p.id); contrib.erase(p.id); _revive.erase(p.id)
	_dirty = true
	if members().is_empty() and phase == Phase.PLAY and sub != "over": _finish("Everyone left.")
	else: _check_loss()

func pick_spawn(p: PlayerInfo) -> Transform3D:
	var q: Dictionary = pd.get(p.id, {})
	if q.get("revive_here", false):
		q["revive_here"] = false
		return MapUtil.face(q.down_pos, lay.start_pos)
	return free_spawn(world.map.spawns(0), p)   # not on top of a teammate: the first picture of a round must not be somebody's back

func spawned(p: PlayerInfo) -> void:
	var q: Dictionary = pd.get(p.id, {})
	if q.is_empty(): return
	if not q.kit:
		q.kit = true
		for g: String in cfg.start_guns: _equip(p, g)
		world.items.give(p, "weapon:" + str(cfg.start_melee))
		world.items.give(p, "ammo:light", _i("start_ammo_light"))
		world.items.manage_hotbar(p)
	var hp: int = int(q.next_hp) if int(q.next_hp) > 0 else _max_hp(p)
	q.next_hp = 0; q.down = 0.0
	p.health = hp; Game.push_info(p)
	_send_me(p)

func _max_hp(p: PlayerInfo) -> int: return int(cfg.boosts.tonic.max_hp) if pd.get(p.id, {}).get("boosts", {}).has("tonic") else _i("max_hp")

func _guns(p: PlayerInfo) -> Array:
	var q: Dictionary = pd[p.id]
	var out := []
	for k: String in [q.primary, q.secondary]: if k != "": out.append(k)
	return out

func _tier(key: String) -> int: return int(ZTune.base().weapons.get(key, {}).get("tier", 0))

## Put a weapon in a hand slot. A third gun replaces the weakest one. Returns false if the player holds it already.
func _equip(p: PlayerInfo, key: String) -> bool:
	var q: Dictionary = pd[p.id]
	if key in _guns(p): return false
	var slot := ""
	if q.primary == "": slot = "primary"
	elif q.secondary == "": slot = "secondary"
	else:
		slot = "primary" if _tier(q.primary) <= _tier(q.secondary) else "secondary"
		var old: String = q[slot]
		world.items.take(p, "weapon:" + old)
	q[slot] = key
	world.items.give(p, "weapon:" + key)
	return true

func _ammo_pack(key: String) -> int:
	var d: Dictionary = Registry.weapons.get(key, {})
	if d.is_empty() or d.type == "melee": return 0
	return roundi(int(ZTune.base().ammo_pack.get(d.ammo, 0)) * _f("ammo_pack_mult"))

func _refill(p: PlayerInfo, key: String) -> void:
	var d: Dictionary = Registry.weapons[key]
	if d.type == "melee": return
	var a := "ammo:" + str(d.ammo)
	world.items.give(p, a, ItemDefs.max_stack(a) - world.items.count_of(p, a))
	world.items.set_mag(p, key, int(d.mag))
	world.combat.weapons.push_ammo(p, key)

# ============================================================================ rounds
func play_started() -> void:
	sub = "intro"; sub_t = sc(_f("intro_s"))
	objective = OBJECTIVE
	_dirty = true; push_state()

func tick(dt: float) -> void:
	if not _ready_layout or phase != Phase.PLAY: return
	_clock += dt; _acc += dt; _pacc += dt
	if grid != null: grid.tick(dt)
	if _acc >= 0.25:
		var s := _acc; _acc = 0.0
		_power_tick(); _downed_tick(s); _role_tick(s)
	match sub:
		"intro":
			sub_t -= dt
			if sub_t <= 0.0: _begin_round(1)
		"round":
			wz.tick(dt)
			if not wz.enraged and wz.age >= sc(_f("round_soft_cap_s")): wz.enrage(); note_all("The horde is enraged", 2)
			if wz.age >= sc(_f("round_hard_cap_s")): _cull()
			if wz.done(): _round_cleared()
		"break":
			sub_t -= dt
			if sub_t <= 0.0: _begin_round(round_no + 1)
	if _pacc >= 0.5 and _dirty: _pacc = 0.0; _dirty = false; push_state()
	elif _pacc >= 1.5: _pacc = 0.0; push_state()

func _count(r: int, p: int) -> int: return roundi((_f("count_base") + _f("count_per_round") * r) * (_f("player_base") + _f("player_per") * p))

func _kind_entry(kind: String, r: int, p: int, boss := false) -> Dictionary:
	var k: Dictionary = cfg.kinds[kind]
	var hp := float(k.hp) * minf(1.0 + _f("hp_per_round") * (r - 1), _f("hp_cap_mult"))
	var sp := float(k.speed) * minf(1.0 + _f("speed_per_round") * (r - 1), _f("speed_cap_mult"))
	if boss: hp *= 2.5
	return {"kind": kind, "hp": hp, "speed": sp, "damage": int(k.hit), "struct": float(k.struct), "target": "players", "pos": Vector3.ZERO, "boss": boss}

func _begin_round(r: int) -> void:
	round_no = r; sub = "round"
	var p := maxi(1, members().size())
	var total := _count(r, p)
	var plan := {}
	var left_n := total
	var kf: Dictionary = cfg.kinds_from
	if r >= int(kf.brute):
		var b := mini(ceili((r - int(kf.brute) + 1) / 4.0) * ceili(p / 4.0), left_n); plan["brute"] = b; left_n -= b
	for k in ["runner", "crawler", "climber"]:
		if r < int(kf[k]): continue
		var n := mini(roundi(total * float(cfg.mix[k])), left_n)
		if n > 0: plan[k] = n; left_n -= n
	if left_n > 0: plan["walker"] = left_n
	var entries: Array[Dictionary] = []
	for k: String in plan: for i in int(plan[k]): entries.append(_kind_entry(k, r, p))
	if r % _i("boss_every") == 0: entries.append(_kind_entry("brute", r, p, true))
	var wins := _open_windows()
	if variant_on: _mark_chewers(entries, r)
	for e in entries: e["pos"] = _spawn_at(wins[randi() % wins.size()])
	wz.begin(entries, mini(_i("alive_base") + _i("alive_per") * p, _i("alive_max")))
	for peer: int in pd: _begin_round_player(peer)
	objective = OBJECTIVE   # the card says which round and how many are left; the banner keeps the goal
	Game.announce("Round %d" % r, Color(1, 0.45, 0.35), 2.5)
	_sfx("round_start")
	_dirty = true; push_state()

## Cable chewers: from round 1 one zombie in a wave goes for the wires, one more every second round, at most four.
func _mark_chewers(entries: Array[Dictionary], r: int) -> void:
	var want := mini(1 + (r - 1) / 2, 4)
	for e: Dictionary in entries:
		if want <= 0: break
		if e.get("boss", false) or e.kind == "brute": continue
		e["chewer"] = true; want -= 1

func _begin_round_player(peer: int) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	var q: Dictionary = pd[peer]
	q.sw_round = int(cfg.boosts.kit.self_revive_per_round)
	if p != null and not p.alive:
		q.down = 0.0; q.out = false; q.next_hp = _max_hp(p); q.revive_here = false
		world.players.spawn(p)
	elif p != null:
		p.health = maxi(p.health, _max_hp(p) if q.boosts.has("tonic") else p.health); Game.push_info(p)

func _open_windows() -> Array:
	var out := []
	for w: Dictionary in lay.windows: if open_rooms.has(w.room): out.append(w)
	if out.is_empty(): out = lay.windows
	return out

func _spawn_at(w: Dictionary) -> Vector3:
	var n: Vector3i = w.normal
	var side := Vector3(-n.z, 0, n.x)
	var pos: Vector3 = w.spawn + side * randf_range(-2.5, 2.5) + Vector3(n) * randf_range(0.0, 3.0)
	pos.x = clampf(pos.x, 3.0, 124.0); pos.z = clampf(pos.z, 3.0, 124.0)
	var y := float(world.map.surface_y(pos.x, pos.z))
	return Vector3(pos.x, y, pos.z)

func _on_zombie_spawned(n: Npc, e: Dictionary) -> void:
	n.data = n.data.duplicate()
	n.data["block_dmg"] = float(e.struct) / 1.5
	n.meta["boss"] = e.get("boss", false)
	if e.get("chewer", false) and grid != null: n.meta["chewer"] = true; grid.add_chewer(n)
	if wz.enraged: n.speed *= wz.enrage_mult

func _cull() -> void:
	for nid: int in wz.mine.keys():
		var n: Npc = world.npcs.get_npc(nid)
		if n != null: n.take_damage(99999.0, 0)
	wz.queue.clear()

func _round_cleared() -> void:
	var bonus: float = float(cfg.points.round_bonus) * round_no
	for peer: int in pd.keys():
		var p: PlayerInfo = Game.players.get(peer)
		if p != null and p.alive: points[peer] = points.get(peer, 0.0) + bonus
	_sfx("round_win")
	Game.announce("Round %d survived" % round_no, Color(0.5, 1, 0.5), 2.0)
	sub = "break"; sub_t = sc(_f("break_s"))
	objective = OBJECTIVE
	for peer: int in pd.keys():
		var p: PlayerInfo = Game.players.get(peer)
		if p != null and not p.alive:
			var q: Dictionary = pd[peer]
			q.down = 0.0; q.out = false; q.next_hp = _max_hp(p); q.revive_here = false
			world.players.spawn(p)
		_send_me(p)
	_dirty = true; push_state()

func _finish(why: String) -> void:
	if sub == "over": return
	sub = "over"
	var reached := maxi(0, round_no - (0 if wz.done() else 1))
	var rows := []
	for p: PlayerInfo in members(): rows.append([roundi(contrib.get(p.id, 0.0)), p.name])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	var lines := ""
	for r in rows: lines += "\n%s: %d" % [r[1], r[0]]
	var recs := ZRecords.offer("laststand", Game.map_id, maxi(1, members().size()), 0, {"round": [float(reached), true]}, _modified)
	var text := "%s You reached round %d.%s" % [why, round_no, lines]
	for r in recs: text += "\n" + r
	for p: PlayerInfo in members(): p.score = roundi(contrib.get(p.id, 0.0)); Game.push_info(p)
	for nid: int in wz.mine.keys():
		var n: Npc = world.npcs.get_npc(nid)
		if n != null: n.idle = true
	end_round({"title": "Last Stand over", "text": text, "winners": [], "lost": true})
	_dirty = true; push_state()

func time_up() -> void: pass

# ============================================================================ points
func _earn(peer: int, amount: float) -> void:
	if not points.has(peer) or amount <= 0.0: return
	points[peer] += amount; contrib[peer] += amount

func _on_damaged(n: Npc, by: int, dealt: float) -> void:
	if wz == null or not wz.mine.has(n.nid) or by <= 0 or not pd.has(by): return
	_earn(by, dealt * float(cfg.points.per_damage))
	if _bonus: return
	var q: Dictionary = pd[by]
	if q.boosts.has("coil") and n.alive:
		_bonus = true
		n.take_damage(dealt * (float(cfg.boosts.coil.damage_mult) - 1.0), by)
		_bonus = false

func _on_died(n: Npc, by: int, _cause: String) -> void:
	if wz == null or not wz.npc_died(n): return
	if by > 0: _earn(by, float(cfg.points.kill) + (CHEWER_BONUS if n.meta.get("chewer", false) else 0.0))
	if grid != null: grid.forget_chewer(n.nid)
	world.combat.fx("spark", n.pos + Vector3.UP, Vector3.UP)
	_dirty = true

func _on_hit_player(_n: Npc, _p: PlayerInfo, _damage: int) -> void: pass

# ============================================================================ down, revive
func killed(vic: PlayerInfo, _att: PlayerInfo, _cause: String) -> void:
	var q: Dictionary = pd.get(vic.id, {})
	if q.is_empty() or sub == "over": return
	q.down_pos = vic.position
	if q.boosts.has("kit") and q.sw_round > 0:
		q.sw_round -= 1; q.sw_t = 3.0; note(vic, "Lifeline: back up in 3 seconds", 1)
	else:
		q.down = sc(_f("downed_s"))
		if members().any(func(o: PlayerInfo) -> bool: return o != vic and (o.alive or float(pd.get(o.id, {}).get("sw_t", 0.0)) > 0.0)): note(vic, "You are down: a teammate can revive you", 2)   # the last one down hears nobody is coming
	_dirty = true
	_check_loss()

func _check_loss() -> void:
	if phase != Phase.PLAY or sub == "over" or sub == "intro": return
	for p: PlayerInfo in members():
		if p.alive or pd.get(p.id, {}).get("sw_t", 0.0) > 0.0: return
	_finish("Everyone is down.")

func _downed_tick(dt: float) -> void:
	for peer: int in pd.keys():
		var q: Dictionary = pd[peer]
		var p: PlayerInfo = Game.players.get(peer)
		if p == null: continue
		if q.sw_t > 0.0:
			q.sw_t -= dt
			if q.sw_t <= 0.0: _revive_player(p, 60, 0)
		elif q.down > 0.0:
			q.down -= dt
			if q.down <= 0.0: q.down = 0.0; q.out = true; note(p, "You are out until the next round", 2); _dirty = true
	for v: int in _revive.keys(): if Time.get_ticks_msec() - _revive[v].last > 700: _revive.erase(v)
	_check_loss()

func _revive_player(p: PlayerInfo, hp: int, by: int) -> void:
	var q: Dictionary = pd.get(p.id, {})
	if q.is_empty() or p.alive: return
	q.down = 0.0; q.out = false; q.next_hp = hp; q.revive_here = true; q.sw_t = 0.0
	world.players.spawn(p)
	if by > 0: _earn(by, float(cfg.points.revive)); note(p, "Revived!", 1)
	_dirty = true

func _role_tick(dt: float) -> void:
	for peer: int in pd.keys():
		var q: Dictionary = pd[peer]
		if q.boosts.has("rig"):
			var st: Dictionary = world.combat.weapons._st.get(peer, {})
			if not st.is_empty() and int(st.reload_w) != 0: st.reload_end = float(st.reload_end) - dt * float(cfg.boosts.rig.reload_speed)
	for p: PlayerInfo in members():
		if world.items.count_of(p, "weapon:blaster") <= 0: continue
		var other := false
		for k in ["repeater", "smg"]: if world.items.count_of(p, "weapon:" + k) > 0: other = true
		if not other and world.items.count_of(p, "ammo:light") < 12: world.items.give(p, "ammo:light", _i("blaster_reserve"))

# ============================================================================ interaction
## Everything you can pay for or work on: [{id, kind, pos, cost, label, state}] (state: 0 available, 1 needs power, 2 done).
func items() -> Array:
	var out := []
	for d: Dictionary in lay.doors:
		if not doors_open.has(d.id): out.append({"id": "door:" + d.id, "kind": "door", "pos": d.pos, "cost": d.cost, "label": "Open " + str(d.name), "state": 0})
	for w: Dictionary in lay.walls:
		out.append({"id": "wall:" + w.id, "kind": "wall", "pos": w.pos, "cost": w.cost, "label": str(Registry.weapons[w.weapon].name), "state": 0, "weapon": w.weapon})
	for m: Dictionary in lay.machines:
		out.append({"id": "boost:" + m.id, "kind": "boost", "pos": m.pos, "cost": m.cost, "label": m.name, "state": 0 if _powered(m.room) else 1})
	out.append({"id": "crate", "kind": "crate", "pos": lay.crate, "cost": _i("crate_cost"), "label": "Supply crate", "state": 0 if _powered("hall") else 1})
	out.append({"id": "switch", "kind": "switch", "pos": lay.switch, "cost": 0, "label": "Power switch", "state": 2 if power else 0})
	return out

func on_use(p: PlayerInfo, _hit: Dictionary) -> bool:
	var best := _nearest_item(p)
	if best.is_empty(): return false
	if best.kind == "switch": return false
	_do(p, str(best.id))
	return true

func _nearest_item(p: PlayerInfo) -> Dictionary:
	var best := {}
	var bd := _f("interact_reach")
	for it: Dictionary in items():
		var d := (it.pos as Vector3).distance_to(p.position + Vector3.UP * 1.2)
		if d < bd and (it.state != 2): bd = d; best = it
	return best

func _sv_buy(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not p.alive or not pd.has(peer): return
	_do(p, str(d[0]))

func _do(p: PlayerInfo, id: String) -> void:
	var it := {}
	for x: Dictionary in items(): if x.id == id: it = x
	if it.is_empty() or (it.pos as Vector3).distance_to(p.position + Vector3.UP * 1.2) > _f("interact_reach") + 1.0: return
	var err := ""
	match it.kind:
		"door": err = _buy_door(p, id.get_slice(":", 1))
		"wall": err = _buy_wall(p, id.get_slice(":", 1))
		"boost": err = _buy_boost(p, id.get_slice(":", 1))
		"crate": err = _buy_crate(p)
	if err != "": note(p, err, 2); Net.send(p.id, EMsg.SFX, ["error", Vector3.ZERO])
	else: Net.send(p.id, EMsg.SFX, ["coin", Vector3.ZERO])
	_send_me(p); _dirty = true

func _pay(p: PlayerInfo, cost: int) -> bool:
	if points.get(p.id, 0.0) < cost: return false
	points[p.id] -= cost
	return true

func _buy_door(p: PlayerInfo, id: String) -> String:
	for d: Dictionary in lay.doors:
		if d.id != id or doors_open.has(id): continue
		if not _pay(p, int(d.cost)): return "Not enough points (%d)" % int(d.cost)
		doors_open[id] = true; open_rooms[d.a] = true; open_rooms[d.b] = true
		var lo: Vector3i = d.lo; var hi: Vector3i = d.hi
		for x in range(lo.x, hi.x + 1): for y in range(lo.y, hi.y + 1): for z in range(lo.z, hi.z + 1): world.voxels.set_block(Vector3i(x, y, z), 0, p.id)
		_sfx("break", 0, d.pos)
		note_all("%s opened %s" % [p.name, d.name], 1)
		return ""
	return "Already open"

func _buy_wall(p: PlayerInfo, id: String) -> String:
	for w: Dictionary in lay.walls:
		if w.id != id: continue
		var key: String = w.weapon
		var owned := key in _guns(p) or world.items.count_of(p, "weapon:" + key) > 0
		var cost := int(w.cost)
		if owned: cost = roundi(cost * _f("wall_ammo_mult"))
		if not _pay(p, cost): return "Not enough points (%d)" % cost
		if owned: _refill(p, key)
		else:
			if Registry.weapons[key].type == "melee":
				if str(pd[p.id].melee) != key: world.items.take(p, "weapon:" + str(pd[p.id].melee)); pd[p.id].melee = key
				world.items.give(p, "weapon:" + key)
			else:
				_equip(p, key)
				var a := "ammo:" + str(Registry.weapons[key].ammo)
				world.items.give(p, a, _ammo_pack(key))
		return ""
	return "Unknown"

func _buy_boost(p: PlayerInfo, id: String) -> String:
	if not power: return "The power is off. Find the generator switch"
	var q: Dictionary = pd[p.id]
	for mm: Dictionary in lay.machines: if mm.id == id and not _powered(mm.room): return "No current in this room: mend the cables"
	if q.boosts.has(id): return "You already have it"
	for m: Dictionary in lay.machines:
		if m.id != id: continue
		if not _pay(p, int(m.cost)): return "Not enough points (%d)" % int(m.cost)
		q.boosts[id] = true
		if id == "tonic": p.health = _max_hp(p); Game.push_info(p)
		if id == "kit": q.sw_round = int(cfg.boosts.kit.self_revive_per_round)
		note_all("%s bought %s" % [p.name, m.name], 1)
		return ""
	return "Unknown"

func _buy_crate(p: PlayerInfo) -> String:
	if not power: return "The power is off. Find the generator switch"
	if not _powered("hall"): return "No current in the hall: mend the cables"
	if Time.get_ticks_msec() - _crate_ms.get(p.id, 0) < _f("crate_cooldown_s") * 1000.0: return ""
	if not _pay(p, _i("crate_cost")): return "Not enough points (%d)" % _i("crate_cost")
	_crate_ms[p.id] = Time.get_ticks_msec()
	var total := 0.0
	for k: String in cfg.crate_pool: total += float(cfg.crate_pool[k])
	var roll := randf() * total
	var pick := ""
	for k: String in cfg.crate_pool:
		roll -= float(cfg.crate_pool[k])
		if roll <= 0.0: pick = k; break
	if pick == "": pick = cfg.crate_pool.keys()[0]
	if pick in _guns(p): _refill(p, pick)
	else:
		_equip(p, pick)
		var a := "ammo:" + str(Registry.weapons[pick].ammo)
		world.items.give(p, a, _ammo_pack(pick))
	Net.send(p.id, ZMsg.AUX, ["crate", pick])
	return ""

# --- hold E: revive or repair a board -----------------------------------------------------------------
func _sv_hold(peer: int, _d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not p.alive or not pd.has(peer): return
	var now := Time.get_ticks_msec()
	var dt := clampf((now - _hold_ms.get(peer, now - 200)) / 1000.0, 0.02, 0.35)
	_hold_ms[peer] = now
	for vp: int in pd.keys():
		var v: Dictionary = pd[vp]
		if v.down > 0.0 and v.down_pos.distance_to(p.position) <= _f("revive_reach"):
			var r: Dictionary = _revive.get_or_add(vp, {"by": peer, "t": 0.0, "last": now})
			if r.by != peer: continue
			r.t += dt; r.last = now
			var need := _f("revive_s") / (float(cfg.boosts.kit.revive_mult) if pd[peer].boosts.has("kit") else 1.0)
			if r.t >= need * Config.rule_scale: _revive.erase(vp); _revive_player(Game.players[vp], _i("revive_hp"), peer)
			return
	if grid != null and grid.hold(p, dt): return
	_repair_board(p, now)

func _repair_board(p: PlayerInfo, now: int) -> void:
	if now - _board_ms.get(p.id, 0) < _f("board_repair_s") * 1000.0 * Config.rule_scale: return
	var best := {}
	var bd := _f("board_reach")
	for w: Dictionary in lay.windows:
		var d: float = (w.center as Vector3).distance_to(p.position + Vector3.UP)
		if d < bd and _missing(w) > 0: bd = d; best = w
	if best.is_empty(): return
	for z: Npc in world.npcs.list():
		if z.pos.distance_to(best.center) < _f("board_clear_radius"): note(p, "A zombie is in the window", 2); return
	_board_ms[p.id] = now
	var cells: Array = best.cells
	var order := [0, 2, 4, 1, 3, 5]
	for i in order:
		if world.voxels.get_block(cells[i]) == 0:
			world.voxels.set_block(cells[i], Registry.block_id(PLANKS), p.id)
			_earn(p.id, float(cfg.points.board))
			_sfx("place", 0, best.center)
			break

func _missing(w: Dictionary) -> int:
	var n := 0
	for c: Vector3i in w.cells: if world.voxels.get_block(c) == 0: n += 1
	return n

## A board was torn (or put back): keep the path cost of its window up to date.
func _on_block_noted(cell: Vector3i, old: int, new: int, _by: int) -> void:
	if old != Registry.block_id(PLANKS) and new != Registry.block_id(PLANKS): return
	for w: Dictionary in lay.windows:
		if cell in w.cells:
			var boards := 6 - _missing(w)
			for c: Vector3i in [w.cells[0], w.cells[2], w.cells[4]]: world.npcs.set_blocked_weight(c, boards * int(cfg.board_weight))
			_dirty = true
			return

func _power_tick() -> void:
	var on := _power_now()
	if on and not power:
		power = true
		Game.announce("Power on", Color(0.5, 0.9, 1.0), 2.5)
		note_all("Power on: the machines and the crate work now", 1)
		_sfx("toggle"); _dirty = true
		for l in _lamps:
			var g: Variant = world.logic.gadgets.get(l)
			if g != null and not variant_on: world.logic.deliver(g, "On", 1.0, "number", 0)
	elif power and not on:
		var g: Variant = world.logic.gadgets.get(_switch)
		if g != null: world.logic.set_out(g, "Out", 1.0)

# ============================================================================ network out
func note(p: PlayerInfo, text: String, kind := 0) -> void:
	if p != null: Net.send(p.id, ZMsg.NOTE, [text, kind])

func note_all(text: String, kind := 0) -> void: Net.broadcast(ZMsg.NOTE, [text, kind])

func _send_me(p: PlayerInfo) -> void:
	if p == null or not pd.has(p.id): return
	var q: Dictionary = pd[p.id]
	Net.send(p.id, ZMsg.ME, [{"points": int(points.get(p.id, 0.0)), "boosts": q.boosts.keys(), "guns": _guns(p), "melee": q.melee, "down": q.down, "max_hp": _max_hp(p)}])

func state() -> Dictionary:
	var s := super()
	if not _ready_layout: return s
	var team := []
	for p: PlayerInfo in members():
		var q: Dictionary = pd.get(p.id, {})
		team.append([p.id, int(points.get(p.id, 0.0)), snappedf(q.get("down", 0.0), 0.1), q.get("out", false), q.get("boosts", {}).keys()])
	var downed := []
	for peer: int in pd: if pd[peer].down > 0.0: downed.append([peer, pd[peer].down_pos])
	var its := []
	for it: Dictionary in items(): its.append([it.id, it.kind, it.pos, it.cost, it.label, it.state, it.get("weapon", "")])
	var wins := []
	for w: Dictionary in lay.windows: wins.append([w.id, w.center, 6 - _missing(w), open_rooms.has(w.room)])
	s["ls"] = {"sub": sub, "round": round_no, "t": sub_t if sub in ["intro", "break"] else 0.0, "left": wz.remaining() if wz != null and sub == "round" else 0,
		"power": power, "variant": variant_on, "grid": grid.state() if grid != null else {}, "team": team, "downed": downed, "items": its, "windows": wins, "pool": cfg.crate_pool.keys(), "crate_cost": _i("crate_cost")}
	return s

func mode_set(key: String, value: Variant) -> bool:
	if not cfg.has(key): return false
	cfg[key] = value; _modified = true
	return true
