class_name ZBots
extends Node
## OWNER Z. Server-side fake players for the survival tests: they join like real peers (Game._enter), stand near the
## Beacon, shoot the nearest zombie in range with their weapon's real damage figures, revive, repair and shop in breaks.
## Not a network test: the bots call the same server methods the network handlers call.
var mode: Node
var bots: Array[PlayerInfo] = []
var accuracy := 0.6
var shop := true
var abilities := true
var revive := true
var log_lines: Array[String] = []
var _t := 0.0
var _shop_wave := -1

func _init(m: Node) -> void: mode = m

func add(n: int, roles: Array = []) -> void:
	for i in n:
		var p := PlayerInfo.new()
		p.id = 2601 + Game.players.size() + 100 * bots.size(); p.name = "Bot%d" % bots.size(); p.uid = "bot%d" % p.id
		Game.players[p.id] = p; bots.append(p)
		Game._enter(p)
		if i < roles.size(): mode.pd[p.id].role = roles[i]; mode._apply_role_kit(p)

func remove(p: PlayerInfo) -> void:
	if not bots.has(p): return
	bots.erase(p)
	Game._on_peer_left(p.id)

## Best damage per second of what the bot carries (ranged weapons use magazine and reload time).
func dps_of(p: PlayerInfo) -> Array:
	var best := [0.0, 2.0]
	for slot in ["primary", "secondary"]:
		var key: String = mode.pd[p.id].get(slot, "")
		if key == "": continue
		var d: Dictionary = mode.world.combat.weapons.stats(p, key)
		var shots_time := float(d.cd) * int(d.mag) + float(d.reload)
		var dps: float = float(d.dmg) * int(d.pellets) * int(d.mag) / maxf(shots_time, 0.1)
		if d.type == "projectile": dps *= 1.4
		if dps > best[0]: best = [dps, minf(float(d.range), 32.0)]
	return best

func _physics_process(dt: float) -> void:
	if mode == null or mode.world == null: return
	_t += dt
	for p in bots.duplicate():
		if not Game.players.has(p.id): continue
		if not p.alive:
			if revive: _try_revive(p, dt)
			continue
		_shoot(p, dt)
	if _is_ls():
		if shop and mode.phase == GameMode.Phase.PLAY: _ls_chores(dt)
	elif shop and mode.sub in ["break", "setup"] or (shop and mode.phase == GameMode.Phase.BUILD): _shopping()

func _shoot(p: PlayerInfo, dt: float) -> void:
	var q: Dictionary = mode.pd.get(p.id, {})
	if q.is_empty(): return
	var info := dps_of(p)
	var best: Npc
	var bd: float = info[1] * info[1]
	for n: Npc in mode.world.npcs.list():
		var d := n.pos.distance_squared_to(p.position)
		if d < bd: bd = d; best = n
	if best != null:
		var dps: float = info[0] * accuracy
		var dmg := dps * dt
		best.take_damage(dmg, p.id)
		# stay inside the base: walk back towards the Beacon when far
	var to_b: Vector3 = _home() - p.position
	if Vector2(to_b.x, to_b.z).length() > 9.0: p.position += Vector3(to_b.x, 0, to_b.z).normalized() * 5.0 * dt
	if abilities and mode.has_method("_ability") and q.cd_until <= mode._clock and mode.sub == "wave" and not mode.wz.mine.is_empty():
		mode._ability(p)

func _home() -> Vector3:
	return mode.lay.start_pos if mode.get("lay") != null and not mode.lay.is_empty() else mode.beacon

func _is_ls() -> bool: return mode.get("lay") != null

func _try_revive(p: PlayerInfo, dt: float) -> void:
	var q: Dictionary = mode.pd.get(p.id, {})
	if q.get("down", 0.0) <= 0.0: return
	for o in bots:
		if o.alive and o.position.distance_to(q.down_pos) < 12.0:
			o.position = q.down_pos + Vector3(1, 0, 0)
			mode._sv_hold(o.id, [])
			return

func _shopping() -> void:
	if mode.shop_wave() == _shop_wave and mode.phase != GameMode.Phase.BUILD: return
	_shop_wave = mode.shop_wave()
	for p in bots:
		if not p.alive or not mode.pd.has(p.id): continue
		var q: Dictionary = mode.pd[p.id]
		for id in _wish(q):
			var before: int = mode.eco.coins(p.id)
			var err: String = mode._buy(p, id)
			if err == "": log_lines.append("%s bought %s (%d -> %d)" % [p.name, id, before, mode.eco.coins(p.id)])

func _wish(q: Dictionary) -> Array:
	var out := ["ammo:light", "ammo:heavy"]
	if q.primary == "": out = ["weapon:repeater"] + out
	elif q.primary in ["repeater", "shotgun"]: out = ["weapon:rifle", "weapon:smg"] + out
	elif q.primary in ["rifle", "smg"]: out = ["weapon:marksman"] + out
	out.append("mk:" + (q.primary if q.primary != "" else "blaster"))
	return out

# --- Last Stand chores: switch the power on, board windows, buy what is next on the list ---------------------------
var _ls_t := 0.0
var buy_order: Array = []

func _ls_chores(dt: float) -> void:
	_ls_t += dt
	if _ls_t < 0.5: return
	_ls_t = 0.0
	for p in bots:
		if not p.alive: continue
		var home := _home()
		if not mode.power and mode.sub != "round" and mode.doors_open.has("d_hall") and mode.doors_open.has("r_gen"):
			var g: Variant = mode.world.logic.gadgets.get(mode._switch)
			if g != null: mode.world.logic.set_out(g, "Out", 1.0)
		if mode.sub == "round" and not mode.wz.mine.is_empty(): continue
		for w: Dictionary in mode.lay.windows:
			if mode.open_rooms.has(w.room) and mode._missing(w) > 0:
				p.position = w.inside
				mode._repair_board(p, Time.get_ticks_msec() + 100000 * int(mode._clock))
				break
		for id in buy_order:
			for it: Dictionary in mode.items():
				if it.id == id and it.state == 0 and mode.points.get(p.id, 0.0) >= it.cost:
					var back := p.position
					p.position = (it.pos as Vector3) - Vector3(0, 1.2, 0) + Vector3(0.3, 0, 0.3)
					mode._do(p, id)
					p.position = home if back.distance_to(home) < 30.0 else back
		p.position = home + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2)) if p.position.distance_to(home) > 12.0 else p.position
