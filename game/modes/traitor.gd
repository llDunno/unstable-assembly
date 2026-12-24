extends RoundMode
## OWNER P. Turncoat: a workshop crew against secret saboteurs. About 1 saboteur per 4 players, one inspector from
## 6 players (the inspector is public, saboteurs also know each other, everybody else knows only themselves).
## Roles never travel in PlayerInfo, mode state, team, score or names: the server sends each role in a private
## message and reveals them all only in the result. There is no kill feed: bodies stay as props and are
## inspected with E. 5 minutes plus 30 s per death. Saboteurs and the inspector spend credits in a small shop.
## Karma shrinks the damage of players who keep killing friends. The dead are spectators who can only talk to
## the dead (this mode wraps the chat handler). Crew wins when time runs out or all saboteurs are down.
const CREW := "crew"
const SABOTEUR := "saboteur"
const INSPECTOR := "inspector"
const ROUND := 300.0
const DEATH_BONUS := 30.0
const BODY := "proto_dummy_base"
const STATION := "furniture_lamp_standing"
const BARREL := "proto_barrel_c"
const KARMA_START := 100.0
const KARMA_FRIENDLY := 30.0
const KARMA_REGEN := 10.0
const KARMA_MIN_SCALE := 0.25
const LOOT := ["shotgun", "smg", "rifle", "marksman", "repeater"]
const SHOP := {
	"barrel": {"name": "Remote barrel", "cost": 2, "role": SABOTEUR, "desc": "Place an explosive barrel. Detonate it from anywhere."},
	"knife": {"name": "Silent knife", "cost": 2, "role": SABOTEUR, "desc": "A quiet melee weapon. Kills leave no sound."},
	"jammer": {"name": "Wire jammer", "cost": 2, "role": SABOTEUR, "desc": "Gadgets near you stop working for 25 s."},
	"fakebody": {"name": "Fake body", "cost": 1, "role": SABOTEUR, "desc": "Leave a body of a crew member who is alive."},
	"scanner": {"name": "Scanner", "cost": 1, "role": INSPECTOR, "desc": "Tells how many saboteurs are within 15 m."},
	"station": {"name": "Health station", "cost": 2, "role": INSPECTOR, "desc": "Heals everybody near it for 20 s."}}
static var karma := {}             ## uid -> karma, survives from round to round while the server runs
static var last_saboteurs: Array = []
var bodies := {}                   ## pid -> {name, died, cause, hint, role, fake}
var stations := {}                 ## pid -> until
var jammers: Array = []            ## [{pos, until}]
var loot_mode := false
var base: V4Base                   ## on the Bunker: the base, and with the variant The Base Turns On You its console (modes/v4_base.gd)
var spots: Array[Vector3] = []
var inspector_id := 0
var _hp := {}
var _chat_orig := Callable()
var _heal_t := 0.0
var _jam_t := 0.0
var _obj_t := 0.0
var _t0 := 0.0
# client
var my_role := ""
var mates: Array = []
var public_inspector := 0
var credits := 0
var _root: Control
var _scr: GameScreen        ## the slots of the screen (ui/screen.gd): the role card, the badge, the shop and the inspect panel sit in them
var _badge: PanelContainer
var _badge_l: Label
var _shop: PanelContainer
var _shop_btn: Button
var _shop_box: VBoxContainer
var _shop_credits: Label
var _inspect: PanelContainer
var _inspect_box: VBoxContainer
var _inspect_until := 0.0
var _dead_shown := false
var _tags := {}
var _body_ids: Array = []
var _body_labels := {}
var _toast_l: Label
var _toast_until := 0.0
var _shop_open := false

func title() -> String: return "Turncoat"
func description() -> String: return "A workshop crew and secret saboteurs. Trust carefully."
func min_players() -> int: return 3
func supports_solo() -> bool: return false
func play_seconds() -> float: return ROUND
func uses_ammo() -> bool: return loot_mode

# --- rules ---------------------------------------------------------------------------------------
func rule_loadout(p: PlayerInfo) -> Array:
	var l := ["weapon:blaster"] if loot_mode else ["weapon:blaster", "weapon:repeater"]
	l.append("tool:physgun")
	if p.meta.get("knife", false) and Registry.weapons.has("knife"): l.append("weapon:knife")
	return l
func rule_can_edit_block(_p: PlayerInfo, _cell: Vector3i, _id: int) -> bool: return false
func rule_can_spawn_prop(_p: PlayerInfo, _prop_id: String, _pos: Vector3) -> bool: return false
func allows_spawning(_p: PlayerInfo = null) -> bool: return false
func rule_can_use_tool(_p: PlayerInfo, tool: String, _prop: Node) -> bool: return tool in ["physgun", "gravgun"] and phase == Phase.PLAY
func rule_can_use_weapon(p: PlayerInfo) -> bool: return phase == Phase.PLAY and p.alive
func rule_can_damage(_att: PlayerInfo, _vic: PlayerInfo) -> bool: return phase == Phase.PLAY
func rule_respawn_delay(_p: PlayerInfo) -> float: return -1.0 if phase == Phase.PLAY else 2.0

func pick_spawn(p: PlayerInfo) -> Transform3D:
	if phase == Phase.PLAY and not spots.is_empty():
		return Transform3D(Basis.from_euler(Vector3(0, randf() * TAU, 0)), spots[randi() % spots.size()] + Vector3.UP * 0.1)
	return super(p)

func role_of(p: PlayerInfo) -> String: return String(p.meta.get("role", ""))

func karma_of(p: PlayerInfo) -> float: return float(karma.get(p.uid, KARMA_START))

func damage_scale(p: PlayerInfo) -> float: return clampf(karma_of(p) / KARMA_START, KARMA_MIN_SCALE, 1.0)

func _friendly(a: PlayerInfo, b: PlayerInfo) -> bool:
	return (role_of(a) == SABOTEUR) == (role_of(b) == SABOTEUR)

# --- flow ---------------------------------------------------------------------------------------
func start() -> void:
	if world.map.id == "bunker":
		base = V4Base.new(self, V4Variants.active("traitor", "bunker"))
		base.setup()
		spots = V4Base.spots(base.lay)
	else: spots = PUtil.flat_spots(world, 18, 2.0, 7.0)
	objective = "Survive. Trust carefully."
	Net.on_server(PUtil.TR_BUY, _sv_buy, [Proto.S], 4.0)
	Net.on_server(PUtil.TR_DETONATE, _sv_detonate, [], 3.0)
	_wrap_chat()

func _exit_tree() -> void:
	for c in [_badge, _shop, _inspect]: if is_instance_valid(c): c.queue_free()
	if _scr != null and is_instance_valid(_scr): _scr.card_clear("role"); _scr.warn_clear("dead")
	var h = Net._server_h.get(Services.CHAT_SEND)
	if h != null and _chat_orig.is_valid() and (h[0] as Callable) == Callable(self, "_sv_chat"):
		Net.on_server(Services.CHAT_SEND, _chat_orig, h[1], h[2], h[3])

func chat_orig() -> Callable: return _chat_orig

func _wrap_chat() -> void:
	var h = Net._server_h.get(Services.CHAT_SEND)
	if h == null: return
	var cur: Callable = h[0]
	var o := cur.get_object()
	if o != null and o.has_method("chat_orig"): cur = o.call("chat_orig")
	_chat_orig = cur
	Net.on_server(Services.CHAT_SEND, Callable(self, "_sv_chat"), h[1], h[2], h[3])

## Peers that may read what `p` writes right now, or an empty array when the line is public chat.
func chat_targets(p: PlayerInfo, text: String) -> Array:
	if phase != Phase.PLAY or p.alive or text.begins_with("/"): return []
	return members().filter(func(o: PlayerInfo): return not o.alive).map(func(o: PlayerInfo): return o.id)

func _sv_chat(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	var text := String(d[0]).strip_edges().substr(0, Services.MAX_CHAT)
	var to := chat_targets(p, text) if p != null else []
	if to.is_empty():
		if _chat_orig.is_valid(): _chat_orig.call(peer, d)
		return
	if text.is_empty(): return
	for id: int in to: Net.send(id, Services.CHAT_MSG, ["[dead] " + p.name, text, Services.SYSTEM])

func joined(p: PlayerInfo) -> void:
	Net.send(p.id, PUtil.TR_PUBLIC, [inspector_id])
	Net.send(p.id, PUtil.TR_BODIES, [_body_list()])

func left(p: PlayerInfo) -> void:
	_hp.erase(p.id)
	if phase == Phase.PLAY: _check_win()

func spawned(p: PlayerInfo) -> void:
	if phase == Phase.PLAY and role_of(p) == "":
		p.meta["late"] = true
		world.players.kill(p, null, "late")
		return
	Game.set_loadout(p, rule_loadout(p))
	if loot_mode and phase == Phase.PLAY: _give_ammo(p)

func play_started() -> void:
	var ps := members()
	ps.shuffle()
	ps.sort_custom(func(a: PlayerInfo, b: PlayerInfo): return (a.uid in last_saboteurs) < (b.uid in last_saboteurs))
	var ns := maxi(1, ps.size() / 4)
	last_saboteurs = []
	inspector_id = 0
	for i in ps.size():
		var p: PlayerInfo = ps[i]
		p.meta["role"] = SABOTEUR if i < ns else CREW
		p.meta["credits"] = 0; p.meta["barrels"] = []; p.meta["knife"] = false; p.meta["late"] = false
		if i < ns: last_saboteurs.append(p.uid)
	if ps.size() >= 6:
		var cands := ps.filter(func(p: PlayerInfo): return role_of(p) == CREW)
		var ins: PlayerInfo = cands.pick_random()
		ins.meta["role"] = INSPECTOR; inspector_id = ins.id
	for p: PlayerInfo in ps:
		if role_of(p) != CREW: p.meta["credits"] = 2
	loot_mode = _probe_items()
	_scatter_loot()
	var i := 0
	for p: PlayerInfo in ps:
		if not spots.is_empty(): world.players.teleport(p, Transform3D(Basis.from_euler(Vector3(0, randf() * TAU, 0)), spots[i % spots.size()] + Vector3.UP * 0.1))
		i += 1
		Game.set_loadout(p, rule_loadout(p))
		if loot_mode: _give_ammo(p)
	_t0 = time_left
	bodies.clear(); stations.clear(); jammers.clear(); _hp.clear()
	Net.broadcast(PUtil.TR_PUBLIC, [inspector_id])
	_send_bodies()
	for p: PlayerInfo in ps: _send_role(p)
	objective = "Survive. Trust carefully."
	push_state()
	_sfx("round_start")

func _probe_items() -> bool:
	if world.items == null: return false
	var id := world.items.drop("weapon:blaster", 1, Vector3(64, 60, 64))
	if id <= 0: return false
	world.items.remove(id)
	return true

func _scatter_loot() -> void:
	if not loot_mode: return
	var kinds: Array = LOOT.filter(func(w: String): return Registry.weapons.has(w))
	if kinds.is_empty(): return
	for i in spots.size():
		var w: String = kinds[i % kinds.size()]
		world.items.drop("weapon:" + w, 1, PUtil.free_item_pos(world, spots[i] + Vector3.UP * 0.6))
		world.items.drop("ammo:" + String(Registry.weapons[w].get("ammo", "light")), 24, PUtil.free_item_pos(world, spots[i] + Vector3(1.0, 0.6, 0.5)))

func _give_ammo(p: PlayerInfo) -> void:
	world.items.give(p, "ammo:light", 48)

func _send_role(p: PlayerInfo) -> void:
	var mates_ids: Array = []
	if role_of(p) == SABOTEUR:
		for o: PlayerInfo in members(): if o != p and role_of(o) == SABOTEUR: mates_ids.append(o.id)
	Net.send(p.id, PUtil.TR_ROLE, [role_of(p), mates_ids, int(p.meta.get("credits", 0))])

func _roles_text(role: String) -> String:
	return ", ".join(members().filter(func(p: PlayerInfo): return role_of(p) == role).map(func(p: PlayerInfo): return p.name))

# --- tick ----------------------------------------------------------------------------------------
func tick(dt: float) -> void:
	if phase != Phase.PLAY: return
	if base != null: base.tick(dt)
	_hp_snapshot()
	_heal_t -= dt
	if _heal_t <= 0.0: _heal_t = 0.5; _tick_stations()
	_jam_t -= dt
	if _jam_t <= 0.0: _jam_t = 0.3; _tick_jammers()
	_obj_t -= dt
	if _obj_t <= 0.0: _obj_t = 1.0; _prune_props()

func _hp_snapshot() -> void:
	for p: PlayerInfo in members(): _hp[p.id] = p.health

## Karma: damage of a player with low karma is partly undone right after the shot that dealt it (the core has
## no damage scale hook). A shot that kills outright cannot be reduced.
func on_shot(att: PlayerInfo, _hit: Dictionary, victim: PlayerInfo) -> void:
	if att == null or victim == null or phase != Phase.PLAY: return
	var s := damage_scale(att)
	var before: int = _hp.get(victim.id, victim.health)
	if s < 1.0 and victim.alive and before > victim.health:
		world.combat.heal(victim, roundi((before - victim.health) * (1.0 - s)))
	_hp[victim.id] = victim.health

## The core neither credits the kill nor names the killer on the wire while a round is on (see PlayerManager.kill).
func hides_killer(vic: PlayerInfo) -> bool: return phase == Phase.PLAY and role_of(vic) != ""

func killed(vic: PlayerInfo, att: PlayerInfo, cause: String) -> void:
	if phase != Phase.PLAY or role_of(vic) == "": return
	_make_body(vic, att, cause, false)
	set_time(time_left + sc(DEATH_BONUS))
	if att != null and att != vic and role_of(att) != "":
		if _friendly(att, vic):
			karma[att.uid] = maxf(0.0, karma_of(att) - KARMA_FRIENDLY)
			Net.send(att.id, PUtil.TR_TOAST, ["Friendly kill: your damage is reduced"])
		elif role_of(att) == SABOTEUR: _pay(att, 1)
	if role_of(vic) == SABOTEUR:
		for o: PlayerInfo in members(): if role_of(o) == INSPECTOR and o.alive: _pay(o, 1)
	if not vic.meta.get("late", false): Net.send(vic.id, PUtil.TR_TOAST, ["You are dead. Only the dead can hear you."])
	_check_win()

func _pay(p: PlayerInfo, n: int) -> void:
	p.meta["credits"] = int(p.meta.get("credits", 0)) + n
	_send_shop(p)

func _check_win() -> void:
	if phase != Phase.PLAY: return
	var sabs := members().filter(func(p: PlayerInfo): return role_of(p) == SABOTEUR)
	var sab_alive := sabs.filter(func(p: PlayerInfo): return p.alive).size()
	var crew_alive := members().filter(func(p: PlayerInfo): return role_of(p) in [CREW, INSPECTOR] and p.alive).size()
	if sab_alive == 0: _end(true, "Every saboteur is down.")
	elif crew_alive == 0: _end(false, "No crew is left standing.")

func time_up() -> void: _end(true, "The crew held out until the end.")

func _end(crew_won: bool, why: String) -> void:
	var w: Array = []
	for p: PlayerInfo in members():
		var r := role_of(p)
		if r == "": continue
		if (r == SABOTEUR) != crew_won: w.append(p.id); add_score(p, 5 if r == SABOTEUR else 3)
		karma[p.uid] = minf(KARMA_START, karma_of(p) + KARMA_REGEN)
	end_round({"title": "Crew wins!" if crew_won else "Saboteurs win!", "text": "%s Saboteurs: %s" % [why, _roles_text(SABOTEUR)], "winners": w})

# --- bodies and inspection --------------------------------------------------------------------------
func _make_body(vic: PlayerInfo, att: PlayerInfo, cause: String, fake: bool, at := Vector3.ZERO, fake_name := "") -> void:
	var pos := (vic.position if not fake else at) + Vector3.UP * 0.9
	var pr := world.props.spawn(BODY, Transform3D(Basis.from_euler(Vector3(0, randf() * TAU, PI * 0.5)), pos - Vector3.UP * 0.4), 0, false)
	if pr == null: return
	var hint := ""
	if att != null and att != vic and not fake:
		hint = "someone whose name starts with %s was about %d m away" % [att.name.substr(0, 1).to_upper(), maxi(2, int(round(att.position.distance_to(vic.position) / 3.0)) * 3)]
	bodies[pr.pid] = {"name": fake_name if fake else vic.name, "died": Time.get_ticks_msec(), "elapsed": maxf(0.0, (_t0 - time_left) / Config.rule_scale),
		"kind": PUtil.cause_kind(cause), "hint": hint, "role": CREW if fake else role_of(vic), "fake": fake}
	_send_bodies()

func _body_list() -> Array:
	var l := []
	for pid: int in bodies: l.append([pid, "body"])
	for pid: int in stations: l.append([pid, "station"])
	return l

func _send_bodies() -> void: Net.broadcast(PUtil.TR_BODIES, [_body_list()])

func _prune_props() -> void:
	var changed := false
	for pid: int in bodies.keys(): if world.props.get_prop(pid) == null: bodies.erase(pid); changed = true
	for pid: int in stations.keys(): if world.props.get_prop(pid) == null: stations.erase(pid); changed = true
	if changed: _send_bodies()

func on_use(p: PlayerInfo, hit: Dictionary) -> bool:
	if phase == Phase.PLAY and p.alive and base != null and base.grid != null and base.grid.hold(p, 0.8, true): return true   # E at a cut cable: three presses mend it
	if phase != Phase.PLAY or not p.alive or hit.get("kind", "") != "prop" or float(hit.get("dist", 99.0)) > 4.5: return false
	if base != null and base.on_use(p, hit): return true
	var b: Dictionary = bodies.get(int(hit.ref), {})
	if b.is_empty(): return false
	var ago := int((Time.get_ticks_msec() - int(b.died)) / 1000.0 / maxf(0.001, Config.rule_scale))
	var lines: Array = ["Body of %s" % b.name, "Died %d s ago, at %s" % [ago, UIKit.time_text(float(b.elapsed))], "Killed by %s" % b.kind]
	if role_of(p) == INSPECTOR:
		lines.append("Last contact: %s" % (b.hint if b.hint != "" else "none noticed"))
		lines.append("They were %s" % ("a saboteur" if b.role == SABOTEUR else "crew"))
	Net.send(p.id, PUtil.TR_INSPECT, [lines])
	if not b.get("found", false):
		b["found"] = true
		Game.announce("Body found: %s" % b.name, BYTheme.TEXT, 2.0)
	return true

# --- base (the Bunker) -----------------------------------------------------------------------------
## What V4Grid asks of its mode.
func note(p: PlayerInfo, text: String, _kind := 0) -> void: Net.send(p.id, PUtil.TR_TOAST, [text])
func note_all(text: String, _kind := 0) -> void: Game.announce(text, BYTheme.TEXT, 2.0)
func earn(_peer: int, _amount: float) -> void: pass
func mark_dirty() -> void: push_state()

func state() -> Dictionary:
	var s := super()
	if base != null: s["tc"] = {"grid": base.state()}
	return s

# --- shop --------------------------------------------------------------------------------------------
func _send_shop(p: PlayerInfo) -> void:
	Net.send(p.id, PUtil.TR_SHOP, [int(p.meta.get("credits", 0))])

func _sv_buy(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	var item := String(d[0])
	if p == null or phase != Phase.PLAY or not p.alive or not SHOP.has(item): return
	var def: Dictionary = SHOP[item]
	if role_of(p) != def.role or int(p.meta.get("credits", 0)) < int(def.cost):
		Net.send(peer, PUtil.TR_TOAST, ["Not available"]); return
	var ok := false
	var fwd := world.players.look(p) * Vector3(1, 0, 1)
	var ahead := p.position + (fwd.normalized() if fwd.length() > 0.1 else Vector3.FORWARD) * 1.6 + Vector3.UP * 0.5
	match item:
		"barrel":
			var list: Array = p.meta.get("barrels", [])
			list = list.filter(func(pid: int): return world.props.get_prop(pid) != null)
			if list.size() < 2:
				var pr := world.props.spawn(BARREL, Transform3D(Basis(), ahead), p.id, false)
				if pr != null: list.append(pr.pid); ok = true
			p.meta["barrels"] = list
		"knife":
			if Registry.weapons.has("knife") and not p.meta.get("knife", false):
				p.meta["knife"] = true; Game.set_loadout(p, rule_loadout(p)); ok = true
		"jammer":
			if jammers.size() < 3: jammers.append({"pos": p.position, "until": Time.get_ticks_msec() / 1000.0 + sc(25.0)}); ok = true
		"fakebody":
			var pool := members().filter(func(o: PlayerInfo): return o.alive and role_of(o) != SABOTEUR)
			if not pool.is_empty():
				_make_body(p, null, "", true, ahead - Vector3.UP * 0.5, (pool.pick_random() as PlayerInfo).name); ok = true
		"scanner":
			var n := members().filter(func(o: PlayerInfo): return o != p and o.alive and role_of(o) == SABOTEUR and o.position.distance_to(p.position) <= 15.0).size()
			Net.send(peer, PUtil.TR_TOAST, ["Scanner: %d saboteur%s within 15 m" % [n, "" if n == 1 else "s"]]); ok = true
		"station":
			if stations.is_empty():
				var pr := world.props.spawn(STATION, Transform3D(Basis(), ahead), p.id, false)
				if pr != null: stations[pr.pid] = Time.get_ticks_msec() / 1000.0 + sc(20.0); ok = true; _send_bodies()
	if not ok:
		Net.send(peer, PUtil.TR_TOAST, ["Not available"]); return
	p.meta["credits"] = int(p.meta.credits) - int(def.cost)
	_sfx("pickup", peer)
	_send_shop(p)

func _sv_detonate(peer: int, _d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or phase != Phase.PLAY or not p.alive or role_of(p) != SABOTEUR: return
	var list: Array = p.meta.get("barrels", [])
	for pid: int in list:
		var pr := world.props.get_prop(pid)
		if pr != null: world.props.damage(pr, 10000.0, p.id)
	p.meta["barrels"] = []

func _tick_stations() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for pid: int in stations.keys():
		var pr := world.props.get_prop(pid)
		if pr == null or now > float(stations[pid]):
			stations.erase(pid)
			if pr != null: world.props.remove(pid)
			_send_bodies(); continue
		for p: PlayerInfo in living():
			if p.position.distance_to(pr.global_position) <= 3.5 and p.health < 100: world.combat.heal(p, 3)

func _tick_jammers() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	jammers = jammers.filter(func(j: Dictionary): return now < float(j.until))
	if jammers.is_empty() or world.logic == null: return
	for g: Gadget in world.logic.gadgets.values():
		for j: Dictionary in jammers:
			if world.logic.gadget_pos(g).distance_to(j.pos) > 14.0: continue
			if g.kind == "chip" and g.state == Gadget.S_RUN: world.logic.stop_chip(g)
			g.pending.clear()
			break

# --- client ----------------------------------------------------------------------------------------
func setup_client() -> void:
	Net.on_client(PUtil.TR_ROLE, _cl_role)
	Net.on_client(PUtil.TR_PUBLIC, func(d: Array): public_inspector = d[0])
	Net.on_client(PUtil.TR_SHOP, func(d: Array): credits = d[0]; _refresh_shop())
	Net.on_client(PUtil.TR_INSPECT, _cl_inspect)
	Net.on_client(PUtil.TR_BODIES, func(d: Array): _body_ids = d[0])
	Net.on_client(PUtil.TR_TOAST, _cl_toast)
	for a: Array in [["shop", KEY_B], ["detonate", KEY_H]]:
		if not InputMap.has_action(a[0]):
			InputMap.add_action(a[0])
			var e := InputEventKey.new(); e.physical_keycode = a[1] as Key; InputMap.action_add_event(a[0], e)
	if not PUtil.no_visuals(): _build_ui()
	if not Net.is_dedicated():   # the views draw nothing on a test bot but keep the state the tests read
		var gv := V4GridView.new(); gv.mode = self; world.add_child(gv)
		var bv := V4BaseView.new(); bv.mode = self; world.add_child(bv)

## What this client knows about roles: itself, its saboteur partners and the public inspector. Nothing else.
func known_roles() -> Dictionary:
	var k := {}
	if my_role != "": k[Net.my_id()] = my_role
	for id: int in mates: k[id] = SABOTEUR
	if public_inspector != 0: k[public_inspector] = INSPECTOR
	return k

func _cl_role(d: Array) -> void:
	my_role = d[0]; mates = d[1]; credits = d[2]
	if _root == null: return
	_fill_card(); _refresh_shop()
	Sfx.play("round_start")

func _cl_toast(d: Array) -> void:
	_toast_until = Time.get_ticks_msec() / 1000.0 + 4.0
	if _toast_l: _toast_l.text = d[0]; _toast_l.visible = _toast_l.text != ""

func _cl_inspect(d: Array) -> void:
	if _inspect == null: return
	for c in _inspect_box.get_children(): c.queue_free()
	var first := true
	for line: String in d[0]:
		var l := UIKit.label(line, 26 if first else 21, BYTheme.AMBER if first else BYTheme.TEXT, "Display" if first else "")
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size.x = 300.0   # a long line wraps inside the right rail instead of pushing the middle of the screen aside
		_inspect_box.add_child(l)
		first = false
	_inspect.visible = true; _inspect_until = Time.get_ticks_msec() / 1000.0 + 8.0

func _build_ui() -> void:
	_root = PUtil.ui_layer(self)
	_scr = GameScreen.current
	if _scr == null: _scr = GameScreen.new(); _root.add_child(_scr)   # no interface running (a headless test): a private screen
	_badge = UIKit.panel("Hud"); _badge.mouse_filter = Control.MOUSE_FILTER_IGNORE; _scr.adopt("left", _badge)
	var bv := UIKit.vbox(6); _badge.add_child(bv)
	_badge_l = UIKit.label("", 24, BYTheme.AMBER, "Display")
	bv.add_child(_badge_l)
	_shop_btn = UIKit.button("Shop", "", toggle_shop); _shop_btn.custom_minimum_size = Vector2(130, 52)
	bv.add_child(_shop_btn)
	_toast_l = UIKit.label("", 22, BYTheme.AMBER); _toast_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _toast_l.custom_minimum_size = Vector2(240, 0)
	_toast_l.visible = false   # an empty line would leave a gap at the foot of the badge
	bv.add_child(_toast_l)
	_shop = UIKit.panel("Hud"); _shop.visible = false; _scr.adopt_end(_shop)   # the shop opens in the middle, clear of the banner and the hotbar
	_shop_box = UIKit.vbox(8); _shop.add_child(_shop_box)
	_inspect = UIKit.panel("Hud"); _inspect.mouse_filter = Control.MOUSE_FILTER_IGNORE; _inspect.visible = false; _inspect.size_flags_horizontal = Control.SIZE_SHRINK_END; _scr.adopt("right", _inspect)
	_inspect_box = UIKit.vbox(4); _inspect.add_child(_inspect_box)

func _fill_card() -> void:
	var big: String = {SABOTEUR: "YOU ARE A SABOTEUR", INSPECTOR: "YOU ARE THE INSPECTOR", CREW: "YOU ARE CREW"}.get(my_role, "")
	var sub: String = {SABOTEUR: "Take the crew down quietly. Do not get caught.", INSPECTOR: "Inspect bodies with {use}. Find the saboteurs.", CREW: "Stay alive. Find the saboteurs."}.get(my_role, "")
	var lines: Array = [sub]
	if my_role == SABOTEUR:
		var names := ", ".join(mates.map(func(i: int): return (Game.players[i].name if Game.players.has(i) else "?")))
		lines.append([("Your partners: %s" % names) if not mates.is_empty() else "You work alone", Marks.Kind.TEAMMATE])   # [text, mark]: a line with a mark in front of it
	if my_role in [SABOTEUR, INSPECTOR]: lines.append("%s opens the shop: you have %d credits" % [KeyNames.action("shop"), credits])
	_scr.card("role", big, lines, BYTheme.AMBER if my_role != CREW else BYTheme.TEXT, 6.0)

## Opens or closes the shop. Also bound to the action "shop" and to an on-screen button.
func toggle_shop() -> void:
	if _shop == null or (my_role != SABOTEUR and my_role != INSPECTOR): return
	_shop_open = not _shop_open
	_shop.visible = _shop_open
	Engine.set_meta("ui_modal", _shop_open)
	if _shop_open: _refresh_shop()

func _refresh_shop() -> void:
	if _shop_box == null: return
	for c in _shop_box.get_children(): c.queue_free()
	_shop_credits = UIKit.label("", 30, BYTheme.AMBER, "Display")
	_shop_credits.text = "%s  -  %d credits" % [my_role.to_upper(), credits]
	_shop_box.add_child(_shop_credits)
	for id: String in SHOP:
		var def: Dictionary = SHOP[id]
		if def.role != my_role: continue
		if id == "knife" and not Registry.weapons.has("knife"): continue
		var b := UIKit.button("%s   (%d)\n%s" % [def.name, def.cost, def.desc], "", func(): Net.to_server(PUtil.TR_BUY, [id]))
		b.custom_minimum_size = Vector2(420, 66); b.disabled = credits < int(def.cost)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_shop_box.add_child(b)
	if my_role == SABOTEUR:
		var det := UIKit.button("Detonate barrels [%s]" % KeyNames.action("detonate"), "", request_detonate); det.custom_minimum_size = Vector2(420, 54)
		_shop_box.add_child(det)
	var close := UIKit.button("Close", "", toggle_shop); close.custom_minimum_size = Vector2(420, 54)
	_shop_box.add_child(close)

## Also bound to the action "detonate" and to the shop's button.
func request_detonate() -> void: Net.to_server(PUtil.TR_DETONATE, [])

func buy(item: String) -> void: Net.to_server(PUtil.TR_BUY, [item])

func _process(_dt: float) -> void:
	if world == null or PUtil.no_visuals(): return
	_mute_kill_feed()
	var now := Time.get_ticks_msec() / 1000.0
	var me := Game.me()
	if _root != null and me != null:
		if _inspect.visible and now > _inspect_until: _inspect.visible = false
		var dead_now := not me.alive and phase == Phase.PLAY   # a warning on the plate of the screen, as every other one
		if dead_now != _dead_shown:
			_dead_shown = dead_now
			if dead_now: _scr.warn("dead", "You are dead: only the dead can hear you", 0.0, BYTheme.AMBER)
			else: _scr.warn_clear("dead")
		_badge.visible = my_role != "" and phase == Phase.PLAY
		_shop_btn.visible = my_role in [SABOTEUR, INSPECTOR]   # the crew has nothing to buy
		_shop_btn.text = "Shop [%s]" % KeyNames.action("shop")
		var extra := " - %d cr" % credits if my_role in [SABOTEUR, INSPECTOR] else ""
		_badge_l.text = my_role.to_upper() + extra
		if _toast_l.text != "" and now > _toast_until: _toast_l.text = ""; _toast_l.visible = false
		if phase != Phase.PLAY and _shop_open: toggle_shop()
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _shop_open:
			if Input.is_action_just_pressed("shop"): toggle_shop()
			if Input.is_action_just_pressed("detonate") and my_role == SABOTEUR: request_detonate()
	_update_tags()
	_update_body_labels()

## No kill feed in this mode: the HUD's connections to the feed signal are cut as soon as they appear.
func _mute_kill_feed() -> void:
	var c: Combat = world.combat
	if c == null: return
	for con: Dictionary in c.kill_feed.get_connections(): c.kill_feed.disconnect(con.callable)

func _update_tags() -> void:
	var want := {}
	for id: int in known_roles():
		if id == Net.my_id(): continue
		want[id] = "INSPECTOR" if known_roles()[id] == INSPECTOR else "SABOTEUR"
	for id: int in _tags.keys():
		if not want.has(id) or not is_instance_valid(_tags[id]):
			if is_instance_valid(_tags[id]): _tags[id].queue_free()
			_tags.erase(id)
	for id: int in want:
		var n: Node3D = world.players.node_of(id)
		if n == null or not is_instance_valid(n): continue
		if not _tags.has(id):
			var m := PUtil.marker(want[id], BYTheme.AMBER, 0.04); n.add_child(m); m.position = Vector3(0, 2.4, 0); _tags[id] = m
			if want[id] == "SABOTEUR": m.add_child(_mark3d(Marks.Kind.TEAMMATE, 0.0))   # a partner is on your side: the chevron, as well as the word

## A mark above a label (a child of it): fixed size on the screen, drawn through walls like the label.
func _mark3d(kind: int, _unused: float) -> Sprite3D:
	var s := Sprite3D.new(); s.texture = Marks.texture(kind); s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.fixed_size = true; s.pixel_size = 0.0009; s.position = Vector3(0, 0.0, 0); s.no_depth_test = true; s.render_priority = 10
	s.offset = Vector2(0, 60)   # above the text, in pixels of the sprite
	return s

func _update_body_labels() -> void:
	var seen := {}
	var cam := world.players.camera()
	for e: Array in _body_ids:
		var pr := world.props.get_prop(e[0])
		if pr == null or cam == null: continue
		seen[e[0]] = true
		if not _body_labels.has(e[0]):
			var m := PUtil.marker("", BYTheme.TEXT, 0.04); pr.add_child(m); m.position = Vector3(0, 1.2, 0); _body_labels[e[0]] = m
			m.add_child(_mark3d(Marks.Kind.USABLE, 0.0))   # usable: an open ring
		var m: Label3D = _body_labels[e[0]]
		var near := cam.global_position.distance_to(pr.global_position) < 6.0
		m.visible = near
		m.text = "BODY  [%s]" % KeyNames.action("use") if e[1] == "body" else "HEALTH STATION"
	for pid: int in _body_labels.keys():
		if not seen.has(pid):
			if is_instance_valid(_body_labels[pid]): _body_labels[pid].queue_free()
			_body_labels.erase(pid)
