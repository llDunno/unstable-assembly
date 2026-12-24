class_name RoundMode
extends GameMode
## OWNER E. Shared base of all gamemodes: round flow WARMUP -> [BUILD] -> PLAY -> END(+vote) -> next session,
## solo handling, countdown sounds, results, drones, the uniform rule hook wrappers for world.logic (trusted
## scripts may override any hook through world.logic.rule) and game events for scripts.
## Subclasses override the lowercase virtuals (rule_*, joined, killed, start, tick, play_started, ...).
const WARMUP_FRESH := 15.0   ## first player on a fresh server
const WARMUP_QUICK := 5.0    ## two or more players already in, or any round after the first (docs/LOOP_AND_CLIPS.md A1)
const END_SECONDS := 12.0
const NO_BUILD := 0.0

var phase_log: Array[String] = []   ## names of the phases entered, in order (tests read this)
var solo := false                   ## decided when the warmup ends
var drones: DroneField
var rv: RvBase                       ## V3: the round variant in force (modes/round_variants.gd), null = the normal rules
var mx: MxRules                      ## L1: mutators, rule ballot, Game Master, challenge night, awards (modes/mx_*.gd)
var vote_options: Array = []        ## [[map, mode, label]]
var votes := {}                     ## peer -> option index
var mutator_options: Array = []     ## twist ids offered on the end screen (docs/LOOP_AND_CLIPS.md A2)
var mutator_votes := {}             ## peer -> index into mutator_options
var _counting := false
var _last_sec := -1
var sfx_log: Array[String] = []     ## the sounds this round has sent, newest last (tests)
var _phase_len := 0.0               ## seconds the phase now running was given (the last-ten cue needs a phase of 25 s or more)
var _last_play_sec := -1
var _voted_out := false
var _runs := {}                     ## peer -> kills since the last death (records: best kill run)
var _best_runs := {}
var _took_part: Array = []          ## peers that were in the round when it ended (state.took_part, for the You win / You lose chip)
var _death_at := {}                 ## peer -> seconds into the round when they were killed (records: hider survival)

# --- configuration for subclasses -----------------------------------------------
func has_rounds() -> bool: return true
func supports_solo() -> bool: return false
func build_seconds() -> float: return NO_BUILD
func play_seconds() -> float: return 240.0
## The one word on screen when the warmup ends and play starts. A mode with a word of its own ("Hold the bunker", "Drop!") overrides
## this instead of announcing a second thing next to "GO!".
func go_text() -> String: return start_text()
## A mode whose roles hear different words (Hide and Seek: hiders "Hide!", seekers "Get ready") returns true and gives go_text_for(p).
func split_go() -> bool: return false
func go_text_for(_p: PlayerInfo) -> String: return go_text()

func _ready() -> void:
	Net.on_client(EMsg.SFX, func(d: Array): Sfx.play(d[0], d[1] if d[1] != Vector3.ZERO else null))
	Net.on_client(EMsg.DRONES, func(d: Array): drones.client_state(d[0]))
	Net.on_server(EMsg.VOTE, _sv_vote, [Proto.I], 4.0)
	drones = DroneField.new(); drones.name = "Drones"; drones.mode = self; world.add_child(drones)
	ReplayServer.attach(self)   # H: highlight scoring and the allow_recording answer (server only)
	_mx_setup()
	RoundVariants.net_setup(self)
	if not Net.is_dedicated(): RvClient.attach(self)
	if not PUtil.no_visuals():
		Game.mode_state_changed.connect(_result_chip)
		tree_exiting.connect(func() -> void:   # the chip lives in GameScreen, which outlives the session
			if Game.mode_state_changed.is_connected(_result_chip): Game.mode_state_changed.disconnect(_result_chip)
			RoundResult.clear())
	setup_client()

# --- virtuals ---------------------------------------------------------------------------
func setup_client() -> void: pass                  ## runs on every peer when the world is created
func start() -> void: pass                         ## server, world loaded
func tick(_dt: float) -> void: pass                ## server, every physics frame
func joined(_p: PlayerInfo) -> void: pass          ## server, assign teams
func left(_p: PlayerInfo) -> void: pass
func spawned(_p: PlayerInfo) -> void: pass
func killed(_vic: PlayerInfo, _att: PlayerInfo, _cause: String) -> void: pass
func decide_solo() -> bool: return supports_solo() and members().size() < min_players()
func solo_setup() -> void: pass                    ## the only player plays alone: set up drones, decoys, ...
func build_started() -> void: pass
func play_started() -> void: pass
## What the screen says when the build time is over (modes that do not fight say something else: never "Fight!" and "GO!" for one start).
func build_end_text() -> String: return "Fight!"
## What the screen says when the warm-up ends: "GO!" when play starts at once, "Build!" when a build phase follows; "" says nothing (a mode
## that announces its own first step). One word, never "GO!" and "Fight!" together. go_text() is the same word under the name the
## modes of the first rollout use; override either.
func start_text() -> String: return "GO!" if build_seconds() <= 0.0 else "Build!"
## "Ada wins", "Ada and Bolt win", "Ada, Bolt and Cleo win": the verb agrees with how many won.
static func wins_title(names: Array, bang := false) -> String:
	var n := names.size()
	var who := str(names[0]) if n <= 1 else ", ".join(names.slice(0, n - 1)) + " and " + str(names[n - 1])
	return who + (" wins" if n <= 1 else " win") + ("!" if bang else "")
## The words for the last ten seconds of a timed play phase of 25 s or more ("" keeps only the tick); modes that count down themselves return "".
func last_ten_text() -> String: return "10 seconds left"
func time_up() -> void: end_round({"title": "Time is up", "text": "", "winners": []})
func on_drone_killed(_d: Drone, _by: int) -> void: pass
func rule_can_edit_block(_p: PlayerInfo, _cell: Vector3i, _id: int) -> bool: return true
## Using a signal switch (E). The mode's own answer; by default the same as editing the block.
func rule_can_flip_switch(p: PlayerInfo, cell: Vector3i, id: int) -> bool: return rule_can_edit_block(p, cell, id)
func rule_can_spawn_prop(_p: PlayerInfo, _prop_id: String, _pos: Vector3) -> bool: return true
func rule_can_use_tool(_p: PlayerInfo, _tool: String, _prop: Node) -> bool: return true
func rule_can_use_weapon(_p: PlayerInfo) -> bool: return true
func rule_can_damage(_att: PlayerInfo, _vic: PlayerInfo) -> bool: return true
func rule_can_noclip(_p: PlayerInfo) -> bool: return false
func rule_respawn_delay(_p: PlayerInfo) -> float: return 2.0
func rule_loadout(_p: PlayerInfo) -> Array: return []
func rule_shared_props() -> bool: return false
func rule_max_props() -> int: return Config.sv("max_props_per_player", 60)

# --- GameMode hooks with the logic override in front --------------------------------------
func _rule(hook: String, args: Array) -> Variant:
	if world == null or world.logic == null: return null
	return world.logic.rule(hook, args)

func can_edit_block(p: PlayerInfo, cell: Vector3i, id: int) -> bool:
	var r = _rule("can_edit_block", [p, cell, id]); if r != null: return r
	return mx.can_edit_block(p, rule_can_edit_block(p, cell, id))
func can_flip_switch(p: PlayerInfo, cell: Vector3i, id: int) -> bool:
	var r = _rule("can_edit_block", [p, cell, id]); if r != null: return r
	return mx.can_edit_block(p, rule_can_flip_switch(p, cell, id))
func can_spawn_prop(p: PlayerInfo, prop_id: String, pos: Vector3) -> bool:
	var r = _rule("can_spawn_prop", [p, prop_id, pos]); if r != null: return r
	return mx.can_spawn_prop(p, rule_can_spawn_prop(p, prop_id, pos))
func can_use_tool(p: PlayerInfo, tool: String, prop: Node) -> bool:
	var r = _rule("can_use_tool", [p, tool, prop]); if r != null: return r
	return mx.can_use_tool(p, tool, rule_can_use_tool(p, tool, prop))
func can_use_weapon(p: PlayerInfo) -> bool:
	var r = _rule("can_use_weapon", [p]); if r != null: return r
	return mx.can_use_weapon(p, rule_can_use_weapon(p))
func can_damage(att: PlayerInfo, vic: PlayerInfo) -> bool:
	var r = _rule("can_damage", [att, vic]); if r != null: return r
	if att != null and att != vic and spawn_protected(vic): return false   # the 1.5 s after a respawn (respawn_protect_for)
	return mx.can_damage(att, vic, rule_can_damage(att, vic))

## The respawn rule's protection: seconds a player who has just respawned in the round (PLAY) cannot be hurt by others. 0 = the mode has none. It ends with the
## player's first shot (on_shot). Brawl, King of the Hill and Gun Game use 1.5 s; the spawn itself is PUtil.spawn_away.
func respawn_protect_for(_p: PlayerInfo) -> float: return 0.0
func spawn_protected(p: PlayerInfo) -> bool: return p != null and Time.get_ticks_msec() / 1000.0 < float(p.meta.get("prot", 0.0))
## Client: the server's message that this player is protected (PUtil.GG_PROTECT [seconds]); Brawl and King of the Hill show it as a short line (Gun Game has its panel).
func _cl_protect(d: Array) -> void:
	if PUtil.no_visuals(): return   # a display only, so the listen host sees it too (it changes no state)
	ModeUi.note("protect", "Protected for %.1f s. Shooting ends it" % float(d[0]), BYTheme.AMBER, float(d[0]), Marks.Kind.USABLE)
## Server, called by WeaponNet.fire as soon as an attack of any weapon type is accepted (not by gravity gun or physgun): it ends the respawn protection.
func end_spawn_protection(p: PlayerInfo) -> void:
	if p != null: p.meta["prot"] = 0.0
## Server, called by the weapon code after every shot of `att`: firing ends the protection.
func on_shot(att: PlayerInfo, _hit: Dictionary, _victim: PlayerInfo) -> void:
	if att != null: att.meta["prot"] = 0.0
func can_noclip(p: PlayerInfo) -> bool:
	var r = _rule("can_noclip", [p]); if r != null: return r
	return mx.can_noclip(p, rule_can_noclip(p))
func respawn_delay(p: PlayerInfo) -> float:
	var r = _rule("respawn_delay", [p]); if r != null: return r
	return mx.respawn_delay(p, rule_respawn_delay(p))
func get_loadout(p: PlayerInfo) -> Array:
	var r = _rule("get_loadout", [p]); if r != null: return r
	return mx.loadout(p, rule_loadout(p))
func shared_props() -> bool:
	var r = _rule("shared_props", []); if r != null: return r
	return rule_shared_props()
func max_props() -> int:
	var r = _rule("max_props", []); if r != null: return r
	return rule_max_props()

func _event(name: String, data: Dictionary) -> void:
	if world != null and world.logic != null: world.logic.game_event(name, data)

## A marker in the world in the language of ui/marks.gd (the shape of `kind`, never colour alone) with a short text under it: a billboard drawn through
## walls at one size on the screen. Children "Shape" (Sprite3D) and "Text" (Label3D). `range_m` > 0 hides it beyond that distance.
static func mark3d(kind: int, text := "", px := 0.05, range_m := 0.0) -> Node3D:
	var n := Node3D.new()
	var sp := Sprite3D.new(); sp.name = "Shape"; sp.texture = Marks.texture(kind, 64)
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED; sp.no_depth_test = true; sp.fixed_size = true; sp.pixel_size = px * 0.024; sp.render_priority = 10
	n.add_child(sp)
	var l := PUtil.marker(text, Marks.color(kind), px * 0.8); l.name = "Text"; l.offset = Vector2(0, -60); l.visible = text != ""   # under the shape, same scale
	n.add_child(l)
	if range_m > 0.0: sp.visibility_range_end = range_m; l.visibility_range_end = range_m
	return n

static var _vote_warm := false
## The vote at the end of a round builds every map and mode once to read their names; their scripts compiled right then, a 2 to 4 second
## freeze at the first round end of a process (measured, hide and seek, headless). Compile them in a thread while the round is still starting.
func _warm_vote_scripts() -> void:
	if _vote_warm or not Net.is_server() or not has_rounds(): return
	_vote_warm = true
	for path: String in Registry.MAPS.values() + Registry.MODES.values():
		if not ResourceLoader.has_cached(path): ResourceLoader.load_threaded_request(path)

func on_start() -> void:
	_warm_vote_scripts()
	phase = Phase.WARMUP
	start()
	rv = RoundVariants.make(self)
	if rv != null: rv.begin()
	mx.begin()
	if has_rounds(): _enter(Phase.WARMUP)
	else: set_phase(Phase.PLAY, -1.0)

func on_player_join(p: PlayerInfo) -> void:
	joined(p); if rv != null: rv.joined(p)
	_event("player_joined", {"peer": p.id})
func on_player_leave(p: PlayerInfo) -> void:
	votes.erase(p.id); mutator_votes.erase(p.id); mx.ballot.votes.erase(p.id); mx.awards.votes.erase(p.id); mx.gm.player_left(p); left(p); if rv != null: rv.left(p)
	_event("player_left", {"peer": p.id})
func on_player_spawned(p: PlayerInfo) -> void:
	spawned(p); mx.spawned(p); _event("player_spawned", {"peer": p.id})
	var secs := respawn_protect_for(p) if phase == Phase.PLAY else 0.0
	if secs > 0.0:
		p.meta["prot"] = Time.get_ticks_msec() / 1000.0 + secs
		Net.send(p.id, PUtil.GG_PROTECT, [secs])
func on_player_killed(vic: PlayerInfo, att: PlayerInfo, cause: String) -> void:
	_runs[vic.id] = 0; _death_at[vic.id] = round_elapsed()
	if att != null and att != vic:
		_runs[att.id] = int(_runs.get(att.id, 0)) + 1
		_best_runs[att.id] = maxi(int(_best_runs.get(att.id, 0)), _runs[att.id])
		if cause == "punt" and Net.is_server(): _punt_record(att, vic)
	killed(vic, att, cause)
	if rv != null: rv.killed(vic, att, cause)
	_event("player_killed", {"victim": vic.id, "attacker": att.id if att else 0, "cause": cause})

func add_score(p: PlayerInfo, n: int) -> void:
	super(p, n); _event("score", {"peer": p.id, "score": p.score})

func set_phase(p: int, seconds: float) -> void:
	if phase_log.is_empty() or phase_log.back() != PHASE_NAMES[p]: phase_log.append(PHASE_NAMES[p])
	_phase_len = seconds; _last_play_sec = -1
	super(p, seconds)
	_event("phase", {"phase": p, "time": time_left})

func end_round(res: Dictionary, seconds := END_SECONDS) -> void:
	if phase == Phase.END: return
	if not res.has("winners"): res["winners"] = []
	if has_rounds() and Net.is_server(): _report_results(res)
	if has_rounds(): _make_vote()
	if Net.is_server(): seconds = mx.round_ended(res, seconds)
	_took_part = members().map(func(p: PlayerInfo) -> int: return p.id)   # who was in the round: a late joiner or a spectator gets no chip
	if has_rounds(): objective = ""   # the banner no longer tells how to play a round that is over: the result panel is the message
	super(res, seconds)
	_event("round_end", {"result": res})
	for p: PlayerInfo in members():
		_sfx("round_win" if p.id in res.winners else "round_lose", p.id)

func state() -> Dictionary:
	var s := super()
	if phase == Phase.END: s["took_part"] = _took_part
	if has_rounds() and phase == Phase.END and not vote_options.is_empty():
		s["vote"] = {"options": vote_options, "counts": vote_counts()}
		if not mutator_options.is_empty(): s["vote"]["mutators"] = {"options": mutator_options.map(func(id: String): return [id, Mutators.title(id), Mutators.blurb(id)]), "counts": mutator_counts()}
	s["mx"] = mx.state() if Net.is_server() else {}
	s["rv"] = rv.state() if rv != null and Net.is_server() else {}
	return s

# --- methods a trusted script (world.logic) may call ---------------------------------------
func set_time(seconds: float) -> void:
	time_left = seconds if seconds >= 0.0 else -1.0
	push_state()
func force_phase(p: int) -> void:
	if p == Phase.END: end_round_now("")
	else: _enter(p)
func end_round_now(text: String) -> void:
	end_round({"title": "Round over", "text": text, "winners": []})
func set_team_score(team: int, n: int) -> void:
	if team >= 0 and team < team_scores.size(): team_scores[team] = n; push_state()

# --- flow ------------------------------------------------------------------------------------------
func _enter(p: int) -> void:
	match p:
		Phase.WARMUP:
			_counting = false; _last_sec = -1
			objective = "Waiting for players (%d/%d), invite friends" % [members().size(), min_players()]
			set_phase(Phase.WARMUP, -1.0)
		Phase.BUILD:
			set_phase(Phase.BUILD, build_seconds()); build_started()
			if rv != null: rv.build_started()
		Phase.PLAY:
			_runs.clear(); _best_runs.clear(); _death_at.clear()
			set_phase(Phase.PLAY, play_seconds()); play_started()
			if rv != null: rv.play_started()
			mx.play_started()

func on_phase_end(p: int) -> void:
	match p:
		Phase.WARMUP:
			solo = decide_solo()
			if solo: solo_setup()
			_sfx("round_start")
			_announce_go()
			_enter(Phase.BUILD if build_seconds() > 0.0 else Phase.PLAY)
		Phase.BUILD:
			_sfx("round_start"); Game.announce(build_end_text(), Color(1, 0.6, 0.3), 2.5); _enter(Phase.PLAY)
		Phase.PLAY: time_up()
		Phase.END: _finish_vote()

func _announce_go() -> void:   # 2.5 s is priority 2 on the screen: a later message waits for it
	if not split_go():
		if go_text() != "": Game.announce(go_text(), Color(0.5, 1, 0.5), 2.5)   # "" = the mode's first step announces itself
		return
	for p: PlayerInfo in members(): Game.announce(go_text_for(p), Color(0.5, 1, 0.5), 2.5, p.id)

func on_tick(dt: float) -> void:
	if has_rounds() and phase == Phase.WARMUP: _warmup_tick()
	_countdown_sounds()
	mx.tick(dt)
	tick(dt)
	if rv != null: rv.tick(dt)

func _warmup_tick() -> void:
	var n := members().size()
	var ok := n >= min_players() or (supports_solo() and n >= 1)
	if ok and not _counting:
		_counting = true
		objective = "Solo practice" if n < min_players() else "Get ready"
		set_phase(Phase.WARMUP, WARMUP_QUICK if Game.players.size() >= 2 or Game.session_number() > 1 else WARMUP_FRESH)
	elif ok and _counting:
		# somebody joined (or left) during the countdown: the card follows (only the two words this function writes are replaced)
		var o := "Solo practice" if n < min_players() else "Get ready"
		if o != objective and objective in ["Solo practice", "Get ready"]: objective = o; push_state()
	elif not ok and _counting:
		_enter(Phase.WARMUP)
	elif not ok:
		var o := "Waiting for players (%d/%d), invite friends" % [n, min_players()]
		if o != objective: objective = o; push_state()

func _countdown_sounds() -> void:
	_last_ten()
	var counting := (phase == Phase.WARMUP and _counting) or (phase == Phase.BUILD and build_seconds() > 5.0)
	if not counting or time_left < 0.0: _last_sec = -1; return
	var sec := ceili(time_left / Config.rule_scale)
	if sec == _last_sec: return
	_last_sec = sec
	if sec in [10, 5, 3, 2, 1]:
		Game.announce(str(sec), Color(1, 0.9, 0.4) if sec > 3 else Color(1, 0.5, 0.3), 1.0)
		if sec <= 3: _sfx("countdown")

## A round with winners and losers ends with "You win" or "You lose" for the local player (modes/round_result.gd); ones without (a
## survival that simply ends, a draw: result.quiet; a co-op loss has no winners and says "lost": true, so it shows "You lose") show none, nor does it for someone who was not in the round (state.took_part).
func _result_chip(s: Dictionary) -> void:
	var res: Dictionary = s.get("result", {})
	var w: Array = res.get("winners", [])
	var me := Game.me()
	if int(s.get("phase", 0)) != Phase.END or (w.is_empty() and not bool(res.get("lost", false))) or bool(res.get("quiet", false)) or me == null or not me.ready: return
	if s.has("took_part") and not me.id in s.took_part: return
	var win: bool = me.id in w
	if RoundResult.shown() != ("You win" if win else "You lose"): RoundResult.show_chip(win)

## Gate item 92. The last ten seconds of a timed play phase: a tick at ten, then every second from five, a number on the screen for the last
## three (in the colour of the countdown at the start, so the two read as one family). Short steps (a reveal of 8 s) stay quiet.
func _last_ten() -> void:
	if phase != Phase.PLAY or time_left <= 0.0 or _phase_len < 25.0: return
	var sec := ceili(time_left / Config.rule_scale)
	if sec > 10 or sec == _last_play_sec: return
	_last_play_sec = sec
	if sec == 10 and last_ten_text() != "": Game.announce(last_ten_text(), Color(1, 0.75, 0.35), 2.0)   # 1.8 s or more is a normal message on the screen queue: a flavour one is stale after 1.5 s in the line
	elif sec <= 3: Game.announce(str(sec), Color(1, 0.5, 0.3), 0.9)
	if sec == 10 or sec <= 5: _sfx("countdown")

func _sfx(name: String, peer := 0, pos := Vector3.ZERO) -> void:
	sfx_log.append(name)   # tests/pl1m_cues.gd reads what a round sent
	if sfx_log.size() > 200: sfx_log = sfx_log.slice(100)
	if peer == 0: Net.broadcast(EMsg.SFX, [name, pos])
	else: Net.send(peer, EMsg.SFX, [name, pos])

func sc(seconds: float) -> float: return seconds * Config.rule_scale

# --- records and Tonight (connect/records.gd) ------------------------------------------------------------
## Seconds into the PLAY phase, at normal speed (tests shorten phases with --rule-scale).
func round_elapsed() -> float:
	if time_left < 0.0 or phase != Phase.PLAY: return 0.0
	return maxf(0.0, sc(play_seconds()) - time_left) / Config.rule_scale

func _report_results(res: Dictionary) -> void:
	var svc: Services = Game.services
	var ms := members()
	if ms.size() >= 2:
		svc.records.add_round(ms.map(func(p: PlayerInfo): return [p.alias, p.score, p.id in res.winners]))
	match id:
		"skystack":
			var hs: Variant = get("heights")
			if hs is Dictionary:
				for p: PlayerInfo in ms: if float(hs.get(p.id, 0.0)) >= 1.0: svc.submit_record("height", [p], float(hs[p.id]))
		"brawl":
			if not solo: for p: PlayerInfo in ms: if int(_best_runs.get(p.id, 0)) >= 3: svc.submit_record("kill_run", [p], float(_best_runs[p.id]))
		"fortwars":
			if not solo and str(res.get("text", "")) == "Core destroyed":
				svc.submit_record("core_time", ms.filter(func(p: PlayerInfo): return p.id in res.winners), round_elapsed())
		"prophunt":
			if not solo:
				for p: PlayerInfo in members(1):
					var t: float = _death_at.get(p.id, round_elapsed())
					if t >= 10.0: svc.submit_record("hide_time", [p], t)
	svc.broadcast_standing()

func _punt_record(att: PlayerInfo, vic: PlayerInfo) -> void:
	var d := att.position.distance_to(vic.position)
	if d >= 5.0: Game.services.submit_record("punt", [att], d)

# --- voting -------------------------------------------------------------------------------------------
## Maps a vote never offers (a host picks them from the list; as the map being played they stay the rematch). Custom Course is the player's own course: without one it is a demo chute.
const NOT_VOTED_MAPS := ["surf_custom"]

func _make_vote() -> void:
	vote_options = []; votes.clear(); _voted_out = false
	mutator_options = []; mutator_votes.clear()
	var maps := {}
	for m: String in Registry.MAPS: maps[m] = Registry.new_map(m)
	# Option 0 is always the rematch and is what everybody who does not vote gets.
	vote_options.append([Game.map_id, id, "Rematch: " + _label(id, Game.map_id, maps)])
	var other_maps: Array = Registry.maps_for(id).filter(func(m: String) -> bool: return m != Game.map_id and not m in NOT_VOTED_MAPS)
	if not other_maps.is_empty():
		var m2: String = other_maps.pick_random()
		vote_options.append([m2, id, _label(id, m2, maps)])
	var others: Array = Registry.MODES.keys().filter(func(m: String): return m != id and ModeRules.votable(m))   # front and second row only; a host picks any other mode in the full list
	others = ModeRules.vote_order(others.filter(_playable_now))   # random, two front-row modes to every second-row one (ui/mode_rules.gd)
	for m: String in others:
		if vote_options.size() >= 3: break
		var ms: Array = Registry.maps_for(m).filter(func(x: String) -> bool: return not x in NOT_VOTED_MAPS and (not maps.has(x) or not (maps[x] as MapDef).is_variant()))
		var map_id: String = ms.pick_random() if not ms.is_empty() else Game.map_id
		vote_options.append([map_id, m, _label(m, map_id, maps)])
	if not MxNight.active: vote_options = V4Variants.augment(vote_options, id, _playable_now)   # the variants of Turncoat, Last Stand, Barricade and Last Zone
	var alt := RoundVariants.vote_option(self, func(m: String, map_id: String) -> String: return _label(m, map_id, maps))
	if MxNight.active:   # the night decides what comes next; only the twist is left to chance
		var nxt: Array = MxNight.playlist[MxNight.index + 1] if MxNight.index + 1 < MxNight.ROUNDS else MxNight.origin
		vote_options = [[nxt[0], nxt[1], "Next: " + MxNight.label(MxNight.index + 1) if MxNight.index + 1 < MxNight.ROUNDS else "Back to where you were"]]
	elif bool(Config.sv("mutators", true)):
		# Modes without twists (the party modes) stay in the choice; Mutators.draw ignores them and take_for gives them no twist.
		# "No twist" is always the last choice and what nobody voting, a tie or a vote for it all give: a round has the normal rules unless players chose a twist.
		if not Mutators.allowed(id).is_empty():
			var modes := []
			for o: Array in vote_options: if o[1] not in modes: modes.append(o[1])
			mutator_options = Mutators.draw(modes, 3)
			if not mutator_options.is_empty(): mutator_options.append(Mutators.NONE)
	if not alt.is_empty() and not MxNight.active: vote_options.append(alt)   # V3: the rematch with the variant switched the other way

## False for a mode that needs more players than are here and has no solo practice (Turncoat for one player).
func _playable_now(mode_id: String) -> bool:
	var m := Registry.new_mode(mode_id)
	var ok := true
	if m is RoundMode: ok = (m as RoundMode).supports_solo() or members().size() >= m.min_players()
	m.free()
	return ok

## Votes per option; a player who has not chosen counts for the rematch (option 0).
func vote_counts() -> Array:
	var counts := []
	counts.resize(vote_options.size()); counts.fill(0)
	for p: PlayerInfo in members(): counts[votes.get(p.id, 0)] += 1
	return counts

## Votes per twist option; only players who chose one count (an untouched vote leaves it to chance).
func mutator_counts() -> Array:
	var counts := []
	counts.resize(mutator_options.size()); counts.fill(0)
	for peer: int in mutator_votes: if Game.is_ready(peer) and int(mutator_votes[peer]) < counts.size(): counts[mutator_votes[peer]] += 1
	return counts

func _label(mode_id: String, map_id: String, maps: Dictionary) -> String:
	var m := Registry.new_mode(mode_id)
	var t := "%s on %s" % [m.title(), (maps[map_id] as MapDef).title()]
	m.free()
	return t

func client_vote(i: int) -> void: Net.to_server(EMsg.VOTE, [i])

func _sv_vote(peer: int, d: Array) -> void:
	if phase != Phase.END or d[0] < 0 or d[0] >= vote_options.size(): return
	votes[peer] = d[0]
	push_state()

func _finish_vote() -> void:
	if _voted_out or vote_options.is_empty(): return
	_voted_out = true
	if MxNight.active:
		var nxt: Array = MxNight.advance(mx)
		Game.switch_session.call_deferred(nxt[0], nxt[1]); return
	var counts := vote_counts()
	var best: int = counts.max()
	var winners := []
	for i in counts.size(): if counts[i] == best: winners.append(i)
	var pick := 0   # a tie with the rematch goes to the rematch
	if counts[0] < best: pick = winners.pick_random()
	var o: Array = vote_options[pick]
	RoundVariants.apply_vote(o)
	V4Variants.apply_vote(o)
	var twist := _twist_winner()
	Mutators.queue = [twist] if twist != Mutators.NONE else []
	Mutators.chain = false   # no forced twist after a round: only a challenge night (mx_night.gd) chains one
	Game.switch_session.call_deferred(o[0], o[1])

## The twist for the next round: the one twist with more votes than every other choice. Nobody voting, a tie or "No twist" ahead is "" (the normal rules).
func _twist_winner() -> String:
	if mutator_options.is_empty(): return Mutators.NONE
	var counts := mutator_counts()
	var best: int = counts.max()
	if best <= 0: return Mutators.NONE
	var top := []
	for i in counts.size(): if counts[i] == best: top.append(mutator_options[i])
	return str(top[0]) if top.size() == 1 else Mutators.NONE

func _sv_mut_vote(peer: int, i: int) -> void:
	if phase != Phase.END or i < 0 or i >= mutator_options.size() or mx.gm.is_gm(Game.players.get(peer)): return
	mutator_votes[peer] = i
	push_state()

func client_mutator_vote(i: int) -> void: Net.to_server(MxMsg.MUT_VOTE, [i])

func members(team := -1) -> Array:
	var all := super(team)
	return all if MxGm.peer == 0 else all.filter(func(p: PlayerInfo): return p.id != MxGm.peer)

func _mx_setup() -> void:
	mx = MxRules.new(self)
	Net.on_server(MxMsg.MUT_VOTE, func(peer: int, d: Array): _sv_mut_vote(peer, d[0]), [Proto.I], 4.0)
	Net.on_server(MxMsg.BALLOT_VOTE, func(peer: int, d: Array): mx.ballot.vote(peer, d[0]), [Proto.I], 4.0)
	Net.on_server(MxMsg.GM_ACT, func(peer: int, d: Array): mx.gm.act(peer, d[0], d[1]), [Proto.S, Proto.S], 6.0)
	Net.on_server(MxMsg.AWARD_VOTE, func(peer: int, d: Array): mx.awards.vote(peer, d[0]), [Proto.I], 4.0)
	tree_exiting.connect(mx.finish)
	tree_exiting.connect(func(): if rv != null: rv.finish())
	if not Net.is_dedicated(): MxClient.attach(self)

# --- helpers for subclasses ---------------------------------------------------------------------------
func winners_of(team: int) -> Array: return members(team).map(func(p: PlayerInfo): return p.id)

func announce_to(p: PlayerInfo, text: String, color := Color.WHITE, seconds := 3.0) -> void:
	Game.announce(text, color, seconds, p.id)
