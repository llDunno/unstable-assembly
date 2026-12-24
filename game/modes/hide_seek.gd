class_name HideSeek
extends RoundMode
## OWNER P. Hide and Seek. Hiders (team 1) keep their own body. For 30 s they use the physgun and blocks to
## build a hiding spot while the seekers (team 2, one per 4 players, rotating) stand frozen and blind. Then
## the hunt: seekers tag by touching a hider or hitting one with a melee weapon, and a tagged hider joins the
## seekers. Hiders can whistle (action "whistle", cooldown 15 s) for bonus points; the whistle can be heard by
## everybody. In the last minute a pulse every 30 s shows each seeker the direction of the nearest hider.
## Last hider standing wins; seekers score per tag. 3.5 minutes. Solo: find 5 hopping decoys.
const HIDE := 30.0
const HUNT := 180.0
const TOUCH := 1.3
const TAG_POINTS := 2
const WHISTLE_POINTS := 1
const WHISTLE_CD := 15.0
const WHISTLE_MAX := 4
const SURVIVE_POINTS := 5
const BUILD_TOOLS := ["physgun", "gravgun", "weld", "remover"]
const DECOYS := ["proto_barrel_a", "city_box_a", "kitchen_crate", "dungeon_barrel_small", "proto_table_medium"]
const MELEE := ["bat", "axe", "knife"]
static var last_seekers: Array = []
var spots: Array[Vector3] = []
var decoys := {}                 ## pid -> true (solo)
var decoys_total := 0
var _pulse_at := [60.0, 30.0]
var _pulses := 0
var _hop_t := 1.0
var _whistle_t := 0.0
# client
var _root: Control
var _scr: GameScreen
var _panel: PanelContainer
var _role_l: Label
var _hint_l: Label
var _btn: Button
var _arrow: Label
var _pulse_l: Label
var _pulse_dir := Vector3.ZERO
var _pulse_until := 0.0
var _blind: CanvasLayer
var _blind_until := 0.0
var _blind_text := ""
var _wh_ready := 0.0

func title() -> String: return "Hide and Seek"
func go_text() -> String: return "Hide!"
func split_go() -> bool: return true
func go_text_for(p: PlayerInfo) -> String: return "Get ready" if p.team == 2 else "Hide!"   # seekers stand blind while the hiders hide
var _teams_set := false
func _announce_go() -> void:   # the teams are drawn here, one step before the build phase, so the words can differ
	if not solo: _assign_teams(); _teams_set = true
	super()
func build_end_text() -> String: return "Seekers released!"
## The Red / Blue score chips say nothing here (the numbers are hiders and seekers still in): the banner counts the hiders left.
func state() -> Dictionary:
	var s := super()
	s["uses_teams"] = false
	if not solo: s["tab_groups"] = [[1, "Hiders   %d" % team_scores[1]], [2, "Seekers   %d" % team_scores[2]]]   # the Tab list still groups by role
	return s
func description() -> String: return "Build a hiding spot, then do not get tagged."
func uses_teams() -> bool: return true
func min_players() -> int: return 2
func supports_solo() -> bool: return true
func build_seconds() -> float: return 10.0 if solo else HIDE
func play_seconds() -> float: return 150.0 if solo else HUNT

static func melee_item() -> String:
	for m: String in MELEE: if Registry.weapons.has(m): return "weapon:" + m
	return ""

# --- rules ---------------------------------------------------------------------------------------
func walls() -> bool: return rv != null and rv.applies()   ## V3 Inside The Walls

func rule_loadout(p: PlayerInfo) -> Array:
	if walls() and phase == Phase.PLAY: return (rv as RvWalls).loadout(p)
	if phase == Phase.BUILD and p.team == 1:
		return ["tool:physgun", "tool:gravgun", "tool:weld", "tool:remover", "block:planks", "block:stone", "block:glass", "block:concrete"]
	if phase == Phase.PLAY and p.team == 2 and melee_item() != "": return [melee_item()]
	return []
func rule_max_props() -> int: return 6
func rule_can_edit_block(p: PlayerInfo, cell: Vector3i, id: int) -> bool:
	if walls(): return (rv as RvWalls).can_edit(p, cell, id)
	return phase == Phase.BUILD and p.team == 1

func on_block_changed(cell: Vector3i, old: int, new: int, by: int) -> void:
	if walls(): (rv as RvWalls).block_changed(cell, old, new, by)
func rule_can_spawn_prop(p: PlayerInfo, _prop_id: String, _pos: Vector3) -> bool: return phase == Phase.BUILD and p.team == 1
func allows_spawning(p: PlayerInfo = null) -> bool: return p == null or p.team == 1   # seekers never build
func rule_can_use_tool(p: PlayerInfo, tool: String, _prop: Node) -> bool: return phase == Phase.BUILD and p.team == 1 and tool in BUILD_TOOLS
func rule_can_use_weapon(p: PlayerInfo) -> bool: return phase == Phase.PLAY and p.team == 2
func rule_can_damage(att: PlayerInfo, vic: PlayerInfo) -> bool:
	return phase == Phase.PLAY and att != null and att.team == 2 and vic.team == 1
func rule_respawn_delay(_p: PlayerInfo) -> float: return 3.0

# --- flow ---------------------------------------------------------------------------------------
func start() -> void:
	spots = PUtil.flat_spots(world, 16, 2.0, 12.0)
	objective = "Hide, or hunt the hiders"

func joined(p: PlayerInfo) -> void:
	Game.set_team(p, 2 if phase == Phase.PLAY else 1)
	if phase == Phase.PLAY: Game.set_loadout(p, rule_loadout(p))

func left(p: PlayerInfo) -> void:
	if phase == Phase.PLAY and not solo: _ensure_seeker(); _check_end()
	elif phase == Phase.BUILD: _update_objective()

func spawned(p: PlayerInfo) -> void:
	if phase != Phase.WARMUP: Game.set_loadout(p, rule_loadout(p))

func solo_setup() -> void:
	for p: PlayerInfo in members(): Game.set_team(p, 2)
	objective = "Find the hidden decoys"

func build_started() -> void:
	if not solo and not _teams_set: _assign_teams()
	_teams_set = false
	var hiders := members(1)
	for i in hiders.size():
		var p: PlayerInfo = hiders[i]
		if not spots.is_empty():
			var s: Vector3 = spots[i % spots.size()]
			world.players.teleport(p, Transform3D(Basis.from_euler(Vector3(0, randf() * TAU, 0)), s + Vector3.UP * 0.1))
		announce_to(p, "Build a spot with the physgun and blocks", BYTheme.AMBER, 3.0)
	for p: PlayerInfo in members(2):
		world.players.set_frozen(p, true)
		Net.send(p.id, PUtil.HS_BLIND, [time_left / Config.rule_scale, "The hiders are hiding..."])
		announce_to(p, "You are a SEEKER", BYTheme.AMBER, 3.0)
	for p: PlayerInfo in members(): Game.set_loadout(p, rule_loadout(p))
	_update_objective()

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
	_ensure_seeker()
	for p: PlayerInfo in members():
		if p.team == 2:
			world.players.set_frozen(p, false)
			Net.send(p.id, PUtil.HS_BLIND, [0.0, ""])
		Game.set_loadout(p, rule_loadout(p))
	_pulses = 0; _whistle_t = 0.0
	if solo: _spawn_decoys()
	_update_objective()

## There must always be a seeker: if they all left, a hider takes over.
func _ensure_seeker() -> void:
	if solo or members(2).size() > 0 or members(1).size() < 2: return
	var p: PlayerInfo = members(1).pick_random()
	Game.set_team(p, 2); Game.set_loadout(p, rule_loadout(p)); world.players.set_frozen(p, false)
	announce_to(p, "You are a seeker now", BYTheme.AMBER, 2.5)

func hiders() -> Array: return members(1).filter(func(p: PlayerInfo): return p.alive)

func _update_objective() -> void:
	var o := ""
	if phase == Phase.BUILD: o = "The decoys are hiding" if solo else "Build your hiding spot"   # in solo the player is the seeker
	elif phase == Phase.END: o = "Round over"
	elif solo: o = "Decoys found: %d/%d" % [decoys_total - decoys.size(), decoys_total]
	else: o = "Hiders left: %d" % hiders().size()
	team_scores[1] = hiders().size(); team_scores[2] = members(2).size()
	objective = o; push_state()

# --- tick --------------------------------------------------------------------------------------------
func tick(dt: float) -> void:
	if phase != Phase.PLAY: return
	if solo: _tick_decoys(dt)
	else: _tick_tags()
	_tick_pulse()

func _tick_tags() -> void:
	var seekers := members(2).filter(func(p: PlayerInfo): return p.alive)
	for h: PlayerInfo in hiders():
		var tagger: PlayerInfo = null
		for s: PlayerInfo in seekers:
			if PUtil.hdist(s.position, h.position) <= TOUCH and absf(s.position.y - h.position.y) <= 1.7 and (not walls() or (rv as RvWalls).clear_line(s, h)): tagger = s; break
		if tagger == null and h.health < 100:
			var best := 6.0
			for s: PlayerInfo in seekers:
				var d := s.position.distance_to(h.position)
				if d < best and (not walls() or (rv as RvWalls).clear_line(s, h)): best = d; tagger = s
		if tagger != null: _tag(h, tagger)

func _tag(h: PlayerInfo, seeker: PlayerInfo) -> void:
	if h.team != 1 or phase != Phase.PLAY: return
	Game.set_team(h, 2)
	if h.alive: world.combat.heal(h, 100)
	Game.set_loadout(h, rule_loadout(h))
	add_score(seeker, TAG_POINTS)
	announce_to(h, "Tagged! You are a seeker now", BYTheme.AMBER, 2.5)
	announce_to(seeker, "Tagged %s" % h.name, BYTheme.AMBER, 1.5)
	_sfx("hit")
	_update_objective()
	_check_end()

func killed(vic: PlayerInfo, att: PlayerInfo, _cause: String) -> void:
	if phase != Phase.PLAY or vic.team != 1: return
	var tagger: PlayerInfo = att if att != null and att.team == 2 else null
	if tagger == null:
		for s: PlayerInfo in members(2): tagger = s; break
	if tagger != null: add_score(tagger, TAG_POINTS)
	Game.set_team(vic, 2); _update_objective(); _check_end()

func _check_end() -> void:
	if phase != Phase.PLAY or solo: return
	if hiders().is_empty():
		end_round({"title": "Seekers win!", "text": "Every hider was found.", "winners": winners_of(2)})

func time_up() -> void:
	if solo:
		end_round({"title": "Time is up", "text": "Found %d of %d decoys." % [decoys_total - decoys.size(), decoys_total], "winners": []}); return
	var h := hiders()
	if h.is_empty():
		end_round({"title": "Seekers win!", "text": "Every hider was found.", "winners": winners_of(2)}); return
	var w := h.map(func(p: PlayerInfo): return p.id)
	for p: PlayerInfo in h: add_score(p, SURVIVE_POINTS)
	var names := ", ".join(h.map(func(p: PlayerInfo): return p.name))
	end_round({"title": "Hiders win!", "text": "Still hiding: %s" % names, "winners": w})

# --- whistle ------------------------------------------------------------------------------------------
func _sv_whistle(peer: int, _d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or phase != Phase.PLAY or p.team != 1 or not p.alive: return
	var now := Time.get_ticks_msec() / 1000.0
	if now < float(p.meta.get("whistle_at", 0.0)) or int(p.meta.get("whistles", 0)) >= WHISTLE_MAX: return
	p.meta["whistle_at"] = now + sc(WHISTLE_CD)
	p.meta["whistles"] = int(p.meta.get("whistles", 0)) + 1
	_sfx("coin", 0, p.position + Vector3.UP)
	add_score(p, WHISTLE_POINTS)
	announce_to(p, "Whistle! +%d  (%d left)" % [WHISTLE_POINTS, WHISTLE_MAX - int(p.meta.whistles)], BYTheme.AMBER, 1.2)

## Client request, also callable from an on-screen button.
func request_whistle() -> void: Net.to_server(PUtil.HS_WHISTLE, [])

# --- pulse ---------------------------------------------------------------------------------------------
func _tick_pulse() -> void:
	if _pulses >= _pulse_at.size(): return
	if time_left > sc(_pulse_at[_pulses]) or time_left < 0.0: return
	_pulses += 1
	for s: PlayerInfo in members(2).filter(func(p: PlayerInfo): return p.alive):
		var best := 1e9; var dir := Vector3.ZERO
		var targets: Array[Vector3] = []
		if solo: for pid: int in decoys: if world.props.get_prop(pid) != null: targets.append(world.props.get_prop(pid).global_position)
		else: for h: PlayerInfo in hiders(): targets.append(h.position)
		for t: Vector3 in targets:
			var d := s.position.distance_to(t)
			if d < best: best = d; dir = PUtil.flat(t - s.position)
		if dir.length() < 0.01: continue
		Net.send(s.id, PUtil.HS_PULSE, [dir.normalized(), int(round(best / 10.0)) * 10])
	_sfx("countdown")

# --- solo decoys ---------------------------------------------------------------------------------------
func _spawn_decoys() -> void:
	var pool: Array[Vector3] = spots.duplicate()
	pool.shuffle()
	for i in DECOYS.size():
		var base: Vector3 = pool[i % pool.size()] if not pool.is_empty() else Vector3(64, 20, 64)
		var pr := world.props.spawn(DECOYS[i], Transform3D(Basis(), base + Vector3(0, 1.0, 0)), 0, false)
		if pr: decoys[pr.pid] = true
	decoys_total = decoys.size()

func _tick_decoys(dt: float) -> void:
	_hop_t -= dt
	var hop := _hop_t <= 0.0
	if hop: _hop_t = 2.0
	var seekers := members(2).filter(func(p: PlayerInfo): return p.alive)
	for pid: int in decoys.keys():
		var pr := world.props.get_prop(pid)
		if pr == null: decoys.erase(pid); continue
		if hop: pr.sleeping = false; pr.apply_central_impulse(Vector3(randf_range(-1, 1), 2.4, randf_range(-1, 1)) * pr.mass)
		for s: PlayerInfo in seekers:
			if s.position.distance_to(pr.global_position) <= TOUCH + 0.7:
				decoys.erase(pid); world.props.remove(pid)
				add_score(s, TAG_POINTS); _sfx("hit"); _update_objective()
				break
	if decoys.is_empty() and phase == Phase.PLAY:
		end_round({"title": "All decoys found!", "text": "", "winners": members().map(func(p: PlayerInfo): return p.id)})

# --- client ----------------------------------------------------------------------------------------------
func setup_client() -> void:
	Net.on_server(PUtil.HS_WHISTLE, _sv_whistle, [], 2.0)
	Net.on_client(PUtil.HS_BLIND, _cl_blind)
	Net.on_client(PUtil.HS_PULSE, _cl_pulse)
	if not InputMap.has_action("whistle"):
		InputMap.add_action("whistle")
		var e := InputEventKey.new(); e.physical_keycode = KEY_X; InputMap.action_add_event("whistle", e)
	if not PUtil.no_visuals(): _build_ui()

func _cl_blind(d: Array) -> void:
	if PUtil.no_visuals(): return
	if d[0] <= 0.0:
		if _blind: _blind.queue_free(); _blind = null
		return
	_blind_until = Time.get_ticks_msec() / 1000.0 + d[0]; _blind_text = d[1]
	if _blind == null: _blind = BlindScreen.new(); add_child(_blind)   # the shared hiding screen (ui/blind_screen.gd)

func _cl_pulse(d: Array) -> void:
	_pulse_dir = d[0]; _pulse_until = Time.get_ticks_msec() / 1000.0 + 6.0
	if _pulse_l: _pulse_l.text = "PULSE: about %d m" % d[1]
	Sfx.play("countdown")

func _build_ui() -> void:
	_root = PUtil.ui_layer(self)
	_scr = GameScreen.current
	if _scr == null: _scr = GameScreen.new(); _root.add_child(_scr)   # no interface running (a headless test): a private screen
	var panel := UIKit.panel("Hud"); panel.mouse_filter = Control.MOUSE_FILTER_IGNORE   # the role panel sits in the left rail, clear of the banner and the cards
	_scr.adopt("left", panel); _panel = panel
	var v := UIKit.vbox(6)
	panel.add_child(v)
	_role_l = UIKit.label("", 28, BYTheme.AMBER, "Display")
	_hint_l = UIKit.label("", 20, BYTheme.MUTED); _hint_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _hint_l.custom_minimum_size.x = 250   # a rail panel is as wide as its rail
	_btn = UIKit.button("Whistle", "", request_whistle)
	_btn.custom_minimum_size = Vector2(150, 54)
	var row := UIKit.hbox(8)
	_arrow = UIKit.label("^", 34, BYTheme.AMBER); _arrow.pivot_offset = Vector2(11, 20); _arrow.custom_minimum_size = Vector2(26, 40)
	_pulse_l = UIKit.label("", 22)
	row.add_child(_arrow); row.add_child(_pulse_l)
	for c in [_role_l, _hint_l, _btn, row]: v.add_child(c)

func _exit_tree() -> void:
	if _panel != null and is_instance_valid(_panel): _panel.queue_free()

func _process(_dt: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if _blind != null:
		(_blind as BlindScreen).show_text(_blind_text, maxi(0, ceili(_blind_until - now)), "You can look and move when the countdown ends.")
		if now > _blind_until + 2.0: _blind.queue_free(); _blind = null
	if _root == null: return
	var me := Game.me()
	if me == null: return
	_role_l.text = "HIDING" if me.team == 1 else ("SEEKING" if me.team == 2 else "")
	_btn.visible = me.team == 1 and phase == Phase.PLAY
	_hint_l.text = "Build for %d s, then stay hidden" % maxi(0, ceili(time_left)) if me.team == 1 and phase == Phase.BUILD else (
		"Stay out of sight. Press %s or tap to whistle (+%d): the seekers hear it" % [KeyNames.action("whistle"), WHISTLE_POINTS] if me.team == 1 else ("Touch or hit hiders" if me.team == 2 else ""))
	var pulsing := now < _pulse_until
	_arrow.visible = pulsing; _pulse_l.visible = pulsing
	if pulsing and world != null:
		var cam := world.players.camera()
		if cam != null: _arrow.rotation = PUtil.bearing(world, cam.global_position + _pulse_dir * 10.0)
	if Input.is_action_just_pressed("whistle") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and me.team == 1: request_whistle()
