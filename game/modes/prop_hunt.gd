class_name PropHunt
extends RoundMode
## OWNER E. Prop Hunt. Team 1 = hiders, team 2 = seekers (the seekers rotate: whoever was a seeker last round
## is picked last). Hiders press E (on_use) on a map prop to become it via world.players.set_disguise; E at
## nothing is a taunt. Seekers are frozen and blinded during the 20 s BUILD ("hiding") phase, then hunt with
## blasters. MISS PENALTY: the combat code (owner C) calls on_shot(att, hit, victim) on the mode after every
## blaster shot it resolved on the server; a seeker whose shot hits no living player loses 5 HP through
## world.combat.damage(att, 5, null, "miss"). Shots at decoys count as finds, not misses.
## Solo: you are the seeker and practise on 5 hopping decoy props.
const HIDE_SECONDS := 20.0
const MISS_DAMAGE := 5
const DECOYS := ["proto_barrel_a", "city_box_a", "kitchen_crate", "dungeon_barrel_small", "proto_table_medium"]
static var last_seekers: Array = []
var dead_hiders := {}              ## peer -> true
var decoys := {}                   ## pid -> true (solo)
var decoys_found := 0
var decoys_total := 0
var _hop_t := 1.0
var _taunt := {}
var _blind: CanvasLayer
var _blind_label: Label
var _role_box: Control            ## client: who you are and what to do, left rail
var _role_l: Label
var _hint_l: Label

func title() -> String: return "Prop Hunt"
func go_text() -> String: return "Hide!"
func split_go() -> bool: return true
func go_text_for(p: PlayerInfo) -> String: return "Get ready" if p.team == 2 else "Hide!"   # seekers stand blind while the hiders hide
var _teams_set := false
func _announce_go() -> void:   # the teams are drawn here, one step before the build phase, so the words can differ
	if not solo: _assign_teams(); _teams_set = true
	super()
func build_end_text() -> String: return "Seekers released!"
## The Red / Blue score chips say nothing here (hiders against seekers, no score): the banner counts the hiders left.
func state() -> Dictionary:
	var s := super()
	s["uses_teams"] = false
	if not solo: s["tab_groups"] = [[1, "Hiders"], [2, "Seekers"]]   # the Tab list still groups by role
	return s
func description() -> String: return "Hide as a prop, or hunt the hiders."
func uses_teams() -> bool: return true
func min_players() -> int: return 2
func supports_solo() -> bool: return true
func spotting() -> bool: return rv != null and rv.applies()   ## V3 Spot The Difference
func build_seconds() -> float: return 5.0 if solo else (RvSpot.STUDY_SECONDS + HIDE_SECONDS if spotting() else HIDE_SECONDS)
func play_seconds() -> float: return 120.0 if solo else 180.0

func setup_client() -> void: Net.on_client(EMsg.BLIND, _cl_blind)

func joined(p: PlayerInfo) -> void:
	Game.set_team(p, 2 if phase == Phase.PLAY else 1)
	if phase == Phase.PLAY: dead_hiders.erase(p.id)

func left(p: PlayerInfo) -> void:
	dead_hiders.erase(p.id)
	if phase in [Phase.BUILD, Phase.PLAY] and not solo: _check_hiders()

func solo_setup() -> void:
	for p: PlayerInfo in members(): Game.set_team(p, 2)

func build_started() -> void:
	if not solo and not _teams_set: _assign_teams()
	_teams_set = false
	dead_hiders.clear()
	if spotting(): (rv as RvSpot).study(); return
	for p: PlayerInfo in members():
		if p.team == 2:
			world.players.set_frozen(p, true)
			Net.send(p.id, EMsg.BLIND, [time_left, "Hiders are hiding..."])
			announce_to(p, "You are a SEEKER", Color(1, 0.4, 0.3), 3.0)
		else:
			announce_to(p, "You are a HIDER: press {use} on a prop to turn into it", Color(0.4, 1, 0.5), 3.0)
		Game.set_loadout(p, get_loadout(p))
	objective = "Hiding... seekers are released soon"; push_state()

func _assign_teams() -> void:
	var ps := members()
	ps.shuffle()
	ps.sort_custom(func(a: PlayerInfo, b: PlayerInfo): return (a.id in last_seekers) < (b.id in last_seekers))
	var n_seek := maxi(1, ps.size() / 4)
	last_seekers = []
	for i in ps.size():
		var seeker := i < n_seek
		Game.set_team(ps[i], 2 if seeker else 1)
		if seeker: last_seekers.append(ps[i].id)

func play_started() -> void:
	for p: PlayerInfo in members():
		if p.team == 2:
			world.players.set_frozen(p, false)
			Net.send(p.id, EMsg.BLIND, [0.0, ""])
		Game.set_loadout(p, get_loadout(p))
	if solo: _spawn_decoys()
	_update_objective()

func _update_objective() -> void:
	if solo: objective = "Find the decoys: %d/%d" % [decoys_found, decoys_total]
	else: objective = "Hiders left: %d" % hiders_alive().size()
	push_state()

func hiders_alive() -> Array: return members(1).filter(func(p: PlayerInfo): return not dead_hiders.has(p.id))

# --- rules --------------------------------------------------------------------------------------------
func rule_loadout(p: PlayerInfo) -> Array:
	return ["weapon:blaster"] if p.team == 2 and phase == Phase.PLAY else []
func rule_can_edit_block(_p: PlayerInfo, _cell: Vector3i, _id: int) -> bool: return false
func rule_can_spawn_prop(_p: PlayerInfo, _prop_id: String, _pos: Vector3) -> bool: return false
func allows_spawning(_p: PlayerInfo = null) -> bool: return false
func rule_can_use_tool(_p: PlayerInfo, _tool: String, _prop: Node) -> bool: return false
func rule_can_use_weapon(p: PlayerInfo) -> bool: return p.team == 2 and phase == Phase.PLAY
func rule_can_damage(att: PlayerInfo, vic: PlayerInfo) -> bool:
	return att == null or (phase == Phase.PLAY and att.team == 2 and vic.team == 1)
func rule_respawn_delay(p: PlayerInfo) -> float: return 2.0 if p.team == 2 else -1.0

func can_use_verb(p: PlayerInfo, _verb: String, _prop: Node) -> bool: return p.team != 1   # E on a prop is the hiders' disguise

func on_use(p: PlayerInfo, hit: Dictionary) -> bool:
	if p.team != 1 or not p.alive or phase == Phase.END or phase == Phase.WARMUP: return false
	if not hit.is_empty() and hit.get("kind", "") == "prop" and hit.get("dist", 99.0) < 6.0:
		var prop := world.props.get_prop(hit.ref)
		if prop == null: return false
		if spotting() and not (rv as RvSpot).may_copy(prop): announce_to(p, "Pick a prop inside the room", Color(1, 0.7, 0.3), 1.5); return true
		world.players.set_disguise(p, prop.def_id)
		_sfx("click", p.id)
		return true
	var now := Time.get_ticks_msec()
	if now - _taunt.get(p.id, 0) > 6000:
		_taunt[p.id] = now
		_sfx("coin", 0, p.position)
		return true
	return false

func on_shot(att: PlayerInfo, hit: Dictionary, victim: PlayerInfo) -> void:
	if att == null or att.team != 2 or phase != Phase.PLAY or victim != null: return
	if not hit.is_empty() and hit.get("kind", "") == "prop" and decoys.has(hit.ref):
		_found(hit.ref); return
	world.combat.damage(att, MISS_DAMAGE, null, "miss")

func killed(vic: PlayerInfo, att: PlayerInfo, _cause: String) -> void:
	if vic.team == 1 and phase == Phase.PLAY:
		dead_hiders[vic.id] = true
		if att and att.team == 2: add_score(att, 1)
		if not solo: _check_hiders()
		_update_objective()

func _check_hiders() -> void:
	if phase == Phase.PLAY and hiders_alive().is_empty():
		for p: PlayerInfo in members(2): add_score(p, 3)
		end_round({"title": "Seekers win!", "text": "All hiders were found.", "winners": winners_of(2)})
	elif phase != Phase.PLAY: _update_objective()

func time_up() -> void:
	if solo:
		end_round({"title": "Time is up", "text": "Found %d of %d decoys." % [decoys_found, decoys_total], "winners": []}); return
	var w := hiders_alive().map(func(p: PlayerInfo): return p.id)
	for id: int in w: add_score(Game.players[id], 5)
	if w.is_empty(): end_round({"title": "Seekers win!", "text": "All hiders were found.", "winners": winners_of(2)})
	else: end_round({"title": "Hiders win!", "text": "%d hider%s survived." % [w.size(), "" if w.size() == 1 else "s"], "winners": w})

# --- solo decoys -----------------------------------------------------------------------------------------
func _spawn_decoys() -> void:
	var spots: Array = world.map.points("pickups").duplicate()
	for t in [0, 1, 2]: for xf: Transform3D in world.map.spawns(t): spots.append(xf.origin)
	spots.shuffle()
	for i in DECOYS.size():
		var base: Vector3 = spots[i % spots.size()] if not spots.is_empty() else Vector3(64, 20, 64)
		var pr := world.props.spawn(DECOYS[i], Transform3D(Basis(), base + Vector3(randf_range(-3, 3), 1.0, randf_range(-3, 3))), 0, false)
		if pr: decoys[pr.pid] = true
	decoys_total = decoys.size()
	if not world.props.prop_removed.is_connected(_on_prop_removed): world.props.prop_removed.connect(_on_prop_removed)

func _on_prop_removed(pr: Prop) -> void:
	if decoys.has(pr.pid): _found(pr.pid)

func _found(pid: int) -> void:
	if not decoys.has(pid): return
	decoys.erase(pid); decoys_found += 1
	var pr := world.props.get_prop(pid)
	if pr: world.props.remove(pid)
	for p: PlayerInfo in members(): add_score(p, 1)
	_sfx("hit")
	_update_objective()
	if decoys.is_empty() and phase == Phase.PLAY:
		end_round({"title": "All decoys found!", "text": "", "winners": members().map(func(p: PlayerInfo): return p.id)})

func tick(dt: float) -> void:
	if not solo or phase != Phase.PLAY: return
	_hop_t -= dt
	if _hop_t > 0.0: return
	_hop_t = 1.8
	for pid: int in decoys:
		var pr := world.props.get_prop(pid)
		if pr: pr.sleeping = false; pr.apply_central_impulse(Vector3(randf_range(-1, 1), 3.2, randf_range(-1, 1)) * pr.mass)

# --- client: blindness -------------------------------------------------------------------------------------
func _cl_blind(d: Array) -> void:
	if Net.is_dedicated(): return
	if d[0] <= 0.0:
		if _blind: _blind.queue_free(); _blind = null
		return
	if _blind == null: _blind = BlindScreen.new(); add_child(_blind)   # the shared hiding screen (ui/blind_screen.gd)
	(_blind as BlindScreen).show_text(str(d[1]))

# --- client: your role and the one thing to do ---------------------------------------------------------------------
## A hider saw one announcement and then nothing at all (no role, no key). The panel in the left rail names the role and the next move with the
## player's own keys; the seeker's carries the price of a miss, which nothing else says.
func _process(_dt: float) -> void:
	if PUtil.no_visuals() or world == null: return
	if _role_box == null: _build_role()
	var me := Game.me()
	_role_box.visible = me != null and me.team in [1, 2] and phase in [Phase.BUILD, Phase.PLAY]
	if not _role_box.visible: return
	var use := KeyNames.action("use")
	if me.team == 1:
		_role_l.text = "HIDING"
		var shape := "" if me.disguise == "" else look_name(me.disguise)   # what the others see: the one thing a hider must know
		var left := maxi(0, ceili(time_left))
		if phase == Phase.BUILD: _hint_l.text = ("You look like: %s. Seekers come in %d s" % [shape, left]) if shape != "" else "Press %s on a prop to turn into it. Seekers come in %d s" % [use, left]
		else: _hint_l.text = ("You look like: %s. Stay still. %s on another prop changes it" % [shape, use]) if shape != "" else "You are not hidden! Press %s on a prop to turn into it" % use
	else:
		_role_l.text = "SEEKING"
		_hint_l.text = "Shoot the prop that does not belong. A miss costs %d\u00a0HP" % MISS_DAMAGE

## The registry name of a variant carries its letter or number ("Barrel A", "Pan 006"): a player reads "Barrel".
static var _variant_rx: RegEx
static func look_name(def_id: String) -> String:
	if _variant_rx == null: _variant_rx = RegEx.create_from_string(" ([A-Z]|[0-9]{1,3})$")
	return _variant_rx.sub(Registry.item_name("prop:" + def_id), "")

func _build_role() -> void:
	var v := ModeUi.box(self, "left", 4)
	_role_box = ModeUi.panel_of(v)
	_role_l = UIKit.label("", 28, BYTheme.AMBER, "Display"); v.add_child(_role_l)
	_hint_l = UIKit.label("", 20, BYTheme.MUTED); _hint_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _hint_l.custom_minimum_size.x = 250; v.add_child(_hint_l)
