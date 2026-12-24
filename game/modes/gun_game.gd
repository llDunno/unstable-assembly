class_name GunGame
extends RoundMode
## OWNER P. Gun Game. Every kill moves you one step up a ladder of 10 weapons; a kill with the last weapon (a
## knife) wins. A melee kill also takes one level from the victim. Respawn after 1.5 s at the spot farthest from
## enemies with 1.5 s of spawn protection (it ends when you shoot). The leader is marked for everyone. Comeback
## help, no randomness: a player 3 or more levels behind the leader gets 2.5 s of protection and jumps two
## levels for killing the leader. Late joiners start at the lowest level. 6 minutes, best level wins.
## Solo: shoot drones to climb the ladder.
const LADDER := ["repeater", "shotgun", "smg", "blaster", "rifle", "marksman", "launcher", "grenade", "bat", "knife"]
const LEVELS := 10
const RESPAWN := 1.5
const PROTECT := 1.5
const PROTECT_BEHIND := 2.5
const BEHIND := 3
var afk := PUtil.Afk.new()
var leader_peer := 0
var _drone_t := 0.0
var _obj_t := 0.0
# client
var _levels := {}
var _leader := 0
var _prot_until := 0.0
var _root: Control
var _lvl_l: Label
var _hint_l: Label
var _weapon_l: Label
var _next_l: Label
var _lead_l: Label
var _prot_l: Label
var _pips: HBoxContainer
var _tags := {}
var _pip_level := -1

func title() -> String: return "Gun Game"
func description() -> String: return "Kill to climb 10 weapons. Win with the knife."
func min_players() -> int: return 2
func supports_solo() -> bool: return true
func play_seconds() -> float: return 360.0

## Item string of the weapon for ladder level 1..10. A weapon missing from the catalogue falls back to the
## blaster or repeater so the ladder still has distinct steps.
static func weapon_item(level: int) -> String:
	var l := clampi(level, 1, LEVELS)
	var id: String = LADDER[l - 1]
	if not Registry.weapons.has(id): id = "blaster" if l % 2 == 0 else "repeater"
	return "weapon:" + id

## A weapon of the catalogue, or the fallback when this build has none by that name.
static func pick_gun(id: String) -> String: return id if Registry.weapons.has(id) else "blaster"

static func weapon_name(level: int) -> String:
	var item := weapon_item(level)
	return Registry.item_name(item)

func level_of(p: PlayerInfo) -> int: return int(p.meta.get("gg", 1))

# --- rules ---------------------------------------------------------------------------------------
## Name of the rung in the HUD and the announcements; V3 Not All Rungs Are Guns has rungs that are not weapons.
func rung_name(level: int) -> String: return (rv as RvRungs).rung_name(level) if rungs() else weapon_name(level)
func rungs() -> bool: return rv != null and rv.applies()

func rule_loadout(p: PlayerInfo) -> Array:
	if rungs(): return (rv as RvRungs).loadout(level_of(p))
	var l := [weapon_item(level_of(p))]
	var melee := "weapon:knife" if Registry.weapons.has("knife") else ""
	if melee != "" and l[0] != melee: l.append(melee)
	return l
func rule_can_edit_block(_p: PlayerInfo, _cell: Vector3i, _id: int) -> bool: return false
func rule_can_spawn_prop(_p: PlayerInfo, _prop_id: String, _pos: Vector3) -> bool: return false
func allows_spawning(_p: PlayerInfo = null) -> bool: return false
func rule_can_use_tool(p: PlayerInfo, tool: String, prop: Node) -> bool: return rungs() and (rv as RvRungs).can_use_tool(p, tool, prop)

func on_use(p: PlayerInfo, hit: Dictionary) -> bool: return rungs() and (rv as RvRungs).on_use(p, hit)
func rule_can_use_weapon(_p: PlayerInfo) -> bool: return phase == Phase.PLAY
func rule_respawn_delay(_p: PlayerInfo) -> float: return RESPAWN
func rule_can_damage(_att: PlayerInfo, vic: PlayerInfo) -> bool:
	return phase == Phase.PLAY and not protected(vic)

func protected(p: PlayerInfo) -> bool: return spawn_protected(p)
func respawn_protect_for(p: PlayerInfo) -> float: return PROTECT_BEHIND if _behind(p) else PROTECT

func pick_spawn(p: PlayerInfo) -> Transform3D:
	return PUtil.spawn_away(world, p, members())

# --- flow ---------------------------------------------------------------------------------------
func start() -> void: objective = "Kill to climb the ladder"

func joined(p: PlayerInfo) -> void:
	var low := LEVELS
	var others := members().filter(func(o: PlayerInfo): return o != p)
	for o: PlayerInfo in others: low = mini(low, level_of(o))
	p.meta["gg"] = low if not others.is_empty() else 1
	p.meta["gg_at"] = Time.get_ticks_msec()
	_sync_score(p)
	_send()

func left(p: PlayerInfo) -> void:
	afk.forget(p.id)
	_refresh_leader()
	_send()

func spawned(p: PlayerInfo) -> void:
	Game.set_loadout(p, rule_loadout(p))   # the protection is RoundMode's (respawn_protect_for)

func play_started() -> void:
	for p: PlayerInfo in members():
		p.meta["gg"] = 1; p.meta["gg_at"] = Time.get_ticks_msec(); _sync_score(p)
		world.players.teleport(p, pick_spawn(p))
		Game.set_loadout(p, rule_loadout(p))
		announce_to(p, "Level 1: " + rung_name(1), BYTheme.AMBER, 2.0)
	leader_peer = 0
	objective = "Kill to climb. Melee steals a level."
	push_state(); _send()

func solo_setup() -> void: objective = "Shoot drones to climb the ladder"

func tick(dt: float) -> void:
	if phase != Phase.PLAY: return
	afk.tick(members(), dt)
	if solo:
		_drone_t -= dt
		if _drone_t <= 0.0 and drones.count() < 5: _drone_t = sc(2.5); _spawn_drone()
	_obj_t -= dt
	if _obj_t <= 0.0:
		_obj_t = 1.5
		_refresh_leader(); _send()
		_update_objective()

func _spawn_drone() -> void:
	var ps := living()
	if ps.is_empty(): return
	var tgt: PlayerInfo = ps.pick_random()
	var pts := world.map.points("drone_spawns")
	var pos: Vector3 = pts.pick_random() if not pts.is_empty() else tgt.position + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * 20.0 + Vector3.UP * 8.0
	drones.spawn(pos)

func _update_objective() -> void:
	var o := "Kill to climb. Melee steals a level."
	if solo: o = "Shoot drones to climb the ladder"
	var lead := leader()
	if lead != null and not solo: o = "%s leads on level %d" % [lead.name, level_of(lead)]
	if o != objective: objective = o; push_state()

# --- ladder ---------------------------------------------------------------------------------------
func leader() -> PlayerInfo:
	var best: PlayerInfo = null
	for p: PlayerInfo in members():
		if afk.is_afk(p.id) or level_of(p) < 2: continue
		if best == null or level_of(p) > level_of(best) or (level_of(p) == level_of(best) and p.meta.get("gg_at", 0) < best.meta.get("gg_at", 0)): best = p
	return best

func _refresh_leader() -> void:
	var l := leader()
	var id := l.id if l != null else 0
	if id != leader_peer and id != 0 and l != null and not solo:
		Game.announce("%s takes the lead!" % l.name, BYTheme.AMBER, 1.5)
	leader_peer = id

func _behind(p: PlayerInfo) -> bool:
	var top := 1
	for o: PlayerInfo in members(): top = maxi(top, level_of(o))
	return top - level_of(p) >= BEHIND

func _sync_score(p: PlayerInfo) -> void:
	p.score = level_of(p) - 1; Game.push_info(p)

func _set_level(p: PlayerInfo, lvl: int) -> void:
	if lvl > LEVELS:
		_win(p); return
	lvl = maxi(1, lvl)
	if lvl == level_of(p): return
	var up := lvl > level_of(p)
	p.meta["gg"] = lvl
	if up: p.meta["gg_at"] = Time.get_ticks_msec()
	_sync_score(p)
	Game.set_loadout(p, rule_loadout(p))
	if p.alive:
		announce_to(p, ("Level %d: %s" if up else "Down to level %d: %s") % [lvl, rung_name(lvl)], BYTheme.AMBER if up else Color.WHITE, 1.5)
	_sfx("pickup" if up else "error", p.id)
	_refresh_leader(); _send()

func killed(vic: PlayerInfo, att: PlayerInfo, cause: String) -> void:
	if phase != Phase.PLAY or att == null or att == vic: return
	var gain := 1
	var lead := leader()
	if lead == vic and _behind(att): gain = 2
	var melee := PUtil.is_melee(cause)
	if melee: _set_level(vic, level_of(vic) - 1)
	if rungs() and not (rv as RvRungs).qualifies(att, vic, cause): return   # V3: a gun kill does not climb a rung that wants something else
	_set_level(att, level_of(att) + gain)

func on_drone_killed(_d: Drone, by: int) -> void:
	var p: PlayerInfo = Game.players.get(by)
	if p != null and phase == Phase.PLAY and solo: _set_level(p, level_of(p) + 1)

func _win(p: PlayerInfo) -> void:
	p.score = LEVELS; Game.push_info(p)
	end_round({"title": "%s wins!" % p.name, "text": "Cleared the whole ladder" if solo else "Won with the %s" % rung_name(LEVELS), "winners": [p.id]})

func time_up() -> void:
	var best: PlayerInfo = null
	for p: PlayerInfo in members():
		if best == null or level_of(p) > level_of(best) or (level_of(p) == level_of(best) and p.meta.get("gg_at", 0) < best.meta.get("gg_at", 0)): best = p
	if best == null or (level_of(best) <= 1 and not solo):
		end_round({"title": "Nobody got a kill", "text": "", "winners": []}); return
	if solo:
		end_round({"title": "Time is up", "text": "Reached level %d of %d" % [level_of(best), LEVELS], "winners": []}); return
	end_round({"title": "%s wins!" % best.name, "text": "Highest level: %d of %d" % [level_of(best), LEVELS], "winners": [best.id]})

func _send() -> void:
	var rows := []
	for p: PlayerInfo in members(): rows.append([p.id, level_of(p)])
	Net.broadcast(PUtil.GG_STATE, [rows, leader_peer])

# --- client ----------------------------------------------------------------------------------------
func setup_client() -> void:
	Net.on_client(PUtil.GG_STATE, _cl_state)
	Net.on_client(PUtil.GG_PROTECT, func(d: Array): _prot_until = Time.get_ticks_msec() / 1000.0 + d[0])

func _cl_state(d: Array) -> void:
	_levels.clear()
	for r: Array in d[0]: _levels[r[0]] = r[1]
	_leader = d[1]
	if PUtil.no_visuals() or world == null: return
	if _root == null: _build_ui()

func _build_ui() -> void:
	var v := ModeUi.box(self, "left", 4)   # the left rail of the screen: it goes with the mode
	_root = ModeUi.panel_of(v)
	_lvl_l = UIKit.label("", 20, BYTheme.MUTED, "Caps")
	_weapon_l = UIKit.label("", 34, BYTheme.AMBER, "Display")
	_next_l = UIKit.label("", 20, BYTheme.MUTED)
	_pips = UIKit.hbox(4)
	_lead_l = UIKit.label("", 21)
	_prot_l = UIKit.label("", 22, BYTheme.AMBER)
	_hint_l = UIKit.muted("", 18); _hint_l.custom_minimum_size.x = 260
	for c in [_lvl_l, _weapon_l, _hint_l, _next_l, _pips, _lead_l, _prot_l]: v.add_child(c)

func _process(_dt: float) -> void:
	if _root == null: return
	var me := Game.me()
	if me == null: return
	_root.visible = phase != Phase.END   # the result panel has the ladder
	var lvl: int = _levels.get(me.id, 1)
	_lvl_l.text = "LEVEL %d OF %d" % [lvl, LEVELS]
	var hints: Array = Game.mode_state.get("rv", {}).get("x", {}).get("hints", [])
	if not hints.is_empty() and str(hints[lvl - 1]) != "":
		var skip: Dictionary = Game.mode_state.get("rv", {}).get("x", {}).get("skip", {})
		_hint_l.text = "%s%s" % [hints[lvl - 1], ("  (skip in %d s)" % int(skip.get(me.id, 0))) if skip.has(me.id) else ""]
	else: _hint_l.text = ""
	_hint_l.visible = _hint_l.text != ""
	var rvx: Dictionary = Game.mode_state.get("rv", {}).get("x", {}) if Game.mode_state.get("rv", {}).get("key", "") == "rungs" else {}
	var names: Array = rvx.get("names", [])
	_weapon_l.text = str(names[lvl - 1]) if not names.is_empty() else weapon_name(lvl)
	_next_l.text = ("Next: %s" % (str(names[lvl]) if not names.is_empty() else weapon_name(lvl + 1))) if lvl < LEVELS else "Last weapon: one more kill wins"
	if _pip_level != lvl:
		_pip_level = lvl
		for c in _pips.get_children(): c.queue_free()
		for i in LEVELS:
			var pip := Panel.new(); pip.custom_minimum_size = Vector2(18, 12)
			pip.add_theme_stylebox_override("panel", BYTheme.box(BYTheme.AMBER if i < lvl else Color(0.36, 0.38, 0.42), 2))
			_pips.add_child(pip)
	var lead: PlayerInfo = Game.players.get(_leader)
	_lead_l.text = "" if lead == null else ("You lead" if lead.id == me.id else "Leader: %s  (level %d)" % [lead.name, _levels.get(lead.id, 1)])
	var left := _prot_until - Time.get_ticks_msec() / 1000.0
	_prot_l.text = "PROTECTED  %.1f" % left if left > 0.0 else ""
	_lead_l.visible = _lead_l.text != ""; _prot_l.visible = _prot_l.text != ""   # an empty line takes no room
	_update_tags()

func _update_tags() -> void:
	var want := _leader if _leader != Net.my_id() else 0
	for id: int in _tags.keys():
		if id != want or not is_instance_valid(_tags[id]):
			if is_instance_valid(_tags[id]): _tags[id].queue_free()
			_tags.erase(id)
	if want == 0 or world == null: return
	var lead: PlayerInfo = Game.players.get(want)
	var n: Node3D = world.players.node_of(want)
	if lead == null or n == null: return
	if not _tags.has(want):
		var m := mark3d(Marks.Kind.GOAL, "", 0.04, 60.0); n.add_child(m); m.position = Vector3(0, 2.7, 0); _tags[want] = m   # the leader is the goal: a diamond as well as the words
	var t := (_tags[want] as Node3D).get_node("Text") as Label3D
	t.text = "LEADER  %s  L%d" % [lead.name, _levels.get(want, 1)]; t.visible = true
