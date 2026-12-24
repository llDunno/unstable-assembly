extends Node
## Refining wave 2, true round rules (docs/finish/README.md section 1 point 3). One round mode on a listen host with fake players ("bots", the
## same server calls a real peer ends in: Game._enter, Combat.damage), played to the end and into the next round, three times in a row:
##   1. the vote offers front-row and second-row modes only (kept modes stay in the full list, a host may pick them), the rematch is option 0,
##   2. a round has the normal rules unless players voted for a twist: no vote or a tie is "No twist", and no ballot opens in the middle of a round,
##   3. the respawn rule: far from living enemies, not in their sight, never in a wall, a short protection that ends with the first shot,
##   4. the ending names the winner the scores say (and no number the round never reached).
##   APPDATA=<scratch folder> ./gd run -- --host --map=arena --mode=brawl --port=35760 --no-save --no-first-run --rule-scale=0.15 --test=res://tests/rf_rounds.gd
## --section=vote|respawn|rounds|all (default all), --rounds=3 (default). Prints "[rf] ok / FAIL ...", ends with "[rf] PASS" or "[rf] FAIL".
const FRONT_ROW := ["gungame", "brawl", "skystack", "prophunt", "barricade", "racecircuit"]
const SECOND_ROW := ["koth", "laststand", "hideseek", "telephone", "timeloop", "lastzone", "slipstream", "racedownhill", "deadlands", "traitor"]
const KEPT := ["fortwars", "heist", "flood", "racerelay", "robots", "millrace"]
const NO_COVER_MAPS := ["flatgrass"]   ## nothing to hide behind: a respawn is in sight whatever the rule does
const RULE_MODES := ["brawl", "koth", "gungame"]   ## the modes that respawn the dead during a round and so use the one respawn rule
var fails := 0
var mode: RoundMode
var bots: Array[PlayerInfo] = []
var _bot_t := 0.0
var _fight := false
var _ballot_seen := false
var _world: World
var _twist_seen := {}   ## round number -> mutators active at the start of play

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[rf] ", "ok   " if ok else "FAIL ", what)

func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func _until(cond: Callable, seconds: float) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("rf-limit", 280.0))).timeout.connect(func() -> void:
		print("[rf] FAIL timeout, phase ", mode.phase if mode != null else -1); get_tree().quit(1))
	if not "scratch" in OS.get_user_data_dir(): print("[rf] FAIL not an isolated data folder, refusing to go on"); get_tree().quit(1); return
	_run.call_deferred()

func _wait_world() -> void:
	while Game.world == null or Game.world == _world or Game.me() == null or not Game.me().ready or Game.world.players.local == null: await get_tree().process_frame
	_world = Game.world
	mode = Game.world.mode as RoundMode

func _add_bots(total := 0) -> void:
	var names := ["Ada", "Bolt", "Cleo", "Dax", "Eli", "Fay", "Gus"]
	var want := mini(7, maxi(bots.size(), total if total > 0 else maxi(4, mode.min_players()) - 1))
	for i in want:
		var p: PlayerInfo
		if i < bots.size(): p = bots[i]
		else:
			p = PlayerInfo.new()
			p.id = 3001 + i; p.name = names[i % names.size()]; p.uid = "rfbot%d" % i; p.alias = "rfalias%d" % i; p.ping = 30
			bots.append(p)
		Game.players[p.id] = p
		Game._enter(p)

func _run() -> void:
	await _wait_world()
	var sec := str(Config.args.get("section", "all"))
	var id := mode.id
	check(mode != null and mode.has_rounds(), "%s has rounds" % id)
	await get_tree().create_timer(0.5).timeout
	_add_bots()
	await _frames(10)
	if sec in ["all", "vote"]: await _vote_checks()
	if sec in ["all", "respawn"] and id in RULE_MODES: await _respawn_checks()
	if sec in ["all", "rounds"]: await _rounds(int(Config.args.get("rounds", 3)))
	print("[rf] ", "PASS" if fails == 0 else "FAIL (%d)" % fails, " ", id)
	get_tree().quit(0 if fails == 0 else 1)

# --- 1. the vote ---------------------------------------------------------------------------------------------------------------------
func _vote_checks() -> void:
	var seen := {}
	for i in 150:
		mode._make_vote()
		for o: Array in mode.vote_options: seen[o[1]] = true
	var bad := seen.keys().filter(func(m: String) -> bool: return m != mode.id and not (m in FRONT_ROW or m in SECOND_ROW))
	check(bad.is_empty(), "150 votes offer front-row and second-row modes only (and the rematch), not %s; offered: %s" % [bad, seen.keys()])
	check(seen.keys().any(func(m: String) -> bool: return m in SECOND_ROW) and seen.keys().any(func(m: String) -> bool: return m in FRONT_ROW and m != mode.id), "both rows come up in 150 votes")
	check(mode.vote_options[0][1] == mode.id, "option 0 is the rematch of %s" % mode.id)
	var custom := 0
	for i in 400:
		mode._make_vote()
		for k in range(1, mode.vote_options.size()): if mode.vote_options[k][0] == "surf_custom": custom += 1
	check(custom == 0, "Custom Course (surf_custom) is never offered by the vote, only as the rematch when it is being played (%d of 400 votes)" % custom)
	check(mode.vote_options.size() >= 2 and mode.vote_options.size() <= 4, "the vote has 2 to 4 options (%d)" % mode.vote_options.size())
	for k: String in KEPT:
		check(Registry.MODES.has(k), "the kept mode %s is still in the full list" % k)
	# the twist vote: "No twist" is a visible choice, nobody voting or a tie is no twist, a clear winner is the twist
	if not Mutators.allowed(mode.id).is_empty():
		check("" in mode.mutator_options, "the twist vote has a visible 'No twist' (%s)" % [mode.mutator_options])
		var ids: Array = mode.mutator_options.filter(func(t: String) -> bool: return t != "")
		mode.mutator_votes.clear()
		check(mode._twist_winner() == "", "nobody voted for a twist: no twist (got '%s')" % mode._twist_winner())
		if ids.size() >= 2:
			var a: int = mode.mutator_options.find(ids[0]); var b: int = mode.mutator_options.find(ids[1])
			mode.mutator_votes = {3001: a, 3002: b}
			check(mode._twist_winner() == "", "a tie between two twists: no twist (got '%s')" % mode._twist_winner())
			mode.mutator_votes = {3001: a, 3002: a, 3003: b}
			check(mode._twist_winner() == ids[0], "two votes against one: that twist wins (got '%s')" % mode._twist_winner())
			var none: int = mode.mutator_options.find("")
			mode.mutator_votes = {3001: a, 3002: none, 3003: none}
			check(mode._twist_winner() == "", "'No twist' with the most votes: no twist (got '%s')" % mode._twist_winner())
		mode.mutator_votes.clear()
	check(not mode.mx.ballot.enabled(), "the mid-round ballot is off unless the host turns it on")
	mode.vote_options = []; mode.mutator_options = []; mode.votes.clear()

# --- 2. the respawn rule ---------------------------------------------------------------------------------------------------------------
func _respawn_checks() -> void:
	var w := Game.world
	await _until(func() -> bool: return mode.phase == GameMode.Phase.PLAY, 40.0)
	var spots: Array = []
	for t in [0, 1, 2]: for xf: Transform3D in w.map.spawns(t): spots.append(xf.origin)
	var ss := w.get_world_3d().direct_space_state
	var seen_by := func(from: Vector3, spot: Vector3) -> bool:
		var q := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 1.6, spot + Vector3.UP * 1.6, Layers.WORLD | Layers.PROPS)
		return ss.intersect_ray(q).is_empty()
	_add_bots(7)   # eight players in all: the host's own player and seven bots
	await _frames(5)
	var victim: PlayerInfo = bots[0]
	var n_all := 0; var worst := 999.0; var near := 0; var viewed := 0; var walled := 0; var far_missed := 0; var unseen_missed := 0
	var me_alive := Game.me().alive
	Game.me().alive = false   # the host's own player is not one of the enemies of this series
	var hill_r := 0.0   # King of the Hill keeps respawns away from the hill itself
	var hill: Vector3 = Vector3.ZERO
	if mode.id == "koth":
		hill = mode.zone; hill_r = mode.ZONE_R + 6.0
		spots = spots.filter(func(s: Vector3) -> bool: return PUtil.hdist(s, hill) >= hill_r)
	var cands := spots.filter(func(s: Vector3) -> bool: return w.spot_free(s))
	# where people fight: free ground within 32 m of the middle of the spawn points (not the spawn points themselves)
	var mid := Vector3.ZERO
	for t in [0, 1, 2]: for xf: Transform3D in w.map.spawns(t): mid += xf.origin
	mid /= maxf(1.0, float(w.map.spawns(0).size() + w.map.spawns(1).size() + w.map.spawns(2).size()))
	var play: Array[Vector3] = []
	for i in 3000:
		var x := mid + Vector3(randf_range(-32, 32), 0, randf_range(-32, 32))
		var hit := ss.intersect_ray(PhysicsRayQueryParameters3D.create(x + Vector3.UP * 3.0, x + Vector3.DOWN * 6.0, Layers.WORLD))
		if hit.is_empty(): continue
		var g: Vector3 = hit.position + Vector3.UP * 0.05
		if w.spot_free(g): play.append(g)
		if play.size() >= 300: break
	check(play.size() >= 50, "%d free ground spots to put enemies on (%s)" % [play.size(), Game.map_id])
	var everyone: Array = mode.members()
	var enemy_counts := {}
	for k in [2, 4, 8]:
		for trial in 100:
			victim = everyone[randi() % everyone.size()]
			if victim == Game.me(): continue
			var foes: Array = everyone.filter(func(o: PlayerInfo) -> bool: return o != victim and o != Game.me() and (not mode.uses_teams() or victim.team == 0 or o.team != victim.team))
			foes.shuffle()
			foes = foes.slice(0, (k - 1) if not mode.uses_teams() else k / 2)
			for o: PlayerInfo in everyone: o.alive = false
			for e: PlayerInfo in foes: e.alive = true; e.position = play.pick_random()
			enemy_counts[foes.size()] = int(enemy_counts.get(foes.size(), 0)) + 1
			var xf := mode.pick_spawn(victim)
			var d := 999.0; var seen := false
			for e: PlayerInfo in foes:
				d = minf(d, e.position.distance_to(xf.origin))
				if seen_by.call(e.position, xf.origin): seen = true
			n_all += 1; worst = minf(worst, d)
			if d < 15.0: near += 1
			if seen: viewed += 1
			if not w.spot_free(xf.origin): walled += 1
			var far_exists := false; var unseen_exists := false
			var mine: Array = cands
			if mode.uses_teams() and victim.team > 0:   # with teams the map's points of his own side are the ones in play
				var own: Array = w.map.spawns(victim.team).map(func(t: Transform3D) -> Vector3: return t.origin)
				mine = cands.filter(func(c: Vector3) -> bool: return c in own)
			for c: Vector3 in mine:
				var cd := 999.0; var cs := false
				for e: PlayerInfo in foes:
					cd = minf(cd, e.position.distance_to(c))
					if seen_by.call(e.position, c): cs = true
				if cd >= 15.0 and not cs: far_exists = true
				if not cs: unseen_exists = true
			if far_exists and (d < 15.0 or seen): far_missed += 1
			elif unseen_exists and seen: unseen_missed += 1
	for o: PlayerInfo in everyone: o.alive = true
	victim = bots[0]
	for b: PlayerInfo in bots: b.alive = true
	Game.me().alive = me_alive
	print("[rf] respawn on %s in %s (teams %s, %d players): %d picks with 2, 4 and 8 players, enemies per pick %s, nearest enemy %.1f m at worst, %d within 15 m, %d in sight, %d inside a wall" % [mode.id, Game.map_id, mode.uses_teams(), everyone.size(), n_all, enemy_counts, worst, near, viewed, walled])
	check(near == 0, "no respawn within 15 m of a living enemy (%d of %d, nearest %.1f m)" % [near, n_all, worst])
	if Game.map_id in NO_COVER_MAPS: print("[rf] %s has no cover at all: %d of %d respawns in sight cannot be helped, only the distance counts there" % [Game.map_id, viewed, n_all])
	else: check(viewed * 20 <= n_all, "at most 5 %% of the respawns in an enemy's sight (%d of %d; the plan asks for under 50 %%)" % [viewed, n_all])
	check(walled == 0, "no respawn inside a wall or prop (%d of %d)" % [walled, n_all])
	check(far_missed == 0, "whenever a spot 15 m or more from every enemy and out of their sight exists, it is the one taken (%d misses of %d)" % [far_missed, n_all])
	check(unseen_missed == 0, "whenever a spot out of every enemy's sight exists, nobody respawns in sight (%d misses of %d)" % [unseen_missed, n_all])
	# protection: a short one after a respawn that ends with the first shot
	var att: PlayerInfo = bots[1]
	att.alive = true; victim.alive = false
	Game.world.players.spawn(victim)
	await _frames(2)
	check(not mode.can_damage(att, victim), "a player who has just respawned cannot be hurt by an enemy")
	check(mode.can_damage(victim, att) or att.meta.get("prot", 0.0) > 0.0, "...but can shoot")
	mode.on_shot(victim, {}, null)
	check(mode.can_damage(att, victim), "the first shot ends the protection")
	Game.world.players.spawn(victim)
	await get_tree().create_timer(1.8 * Config.rule_scale + 1.6).timeout
	check(mode.can_damage(att, victim), "the protection is over after 1.5 s")
	await _weapon_checks()
	for b: PlayerInfo in bots: if not b.alive: Game.world.players.spawn(b)

## Every weapon type through the real server call WeaponNet.fire: the first attack ends the respawn protection, so a player cannot hurt others from safety.
func _weapon_checks() -> void:
	var w := Game.world
	var a: PlayerInfo = bots[0]; var v: PlayerInfo = bots[1]; var foe: PlayerInfo = bots[2]
	for key: String in ["blaster", "launcher", "grenade", "bat", "knife"]:
		for b: PlayerInfo in bots: b.alive = true; b.health = 100
		a.alive = false; w.players.spawn(a)
		await _frames(2)
		a.meta["loadout_w"] = [key]
		v.meta["prot"] = 0.0; foe.meta["prot"] = 0.0
		check(mode.spawn_protected(a), "%s: the attacker is protected after his respawn" % key)
		w.players.teleport(v, Transform3D(Basis(), a.position + Vector3(0, 0, -1) * (1.6 if key in ["bat", "knife"] else 6.0)))
		await _frames(3)
		w.players.server_player(a.id).fire_ready = 0.0
		w.combat.weapons.fire(a.id, w.players.eye(a), (v.position + Vector3.UP - w.players.eye(a)).normalized(), int(Registry.weapons[key].id))
		await _frames(30)
		check(not mode.spawn_protected(a), "%s: attacking ends the protection" % key)
		var h0 := a.health
		w.combat.damage(a, 30, foe, "blaster")
		check(h0 - a.health == 30, "%s: an enemy's shot now hurts him (%d damage)" % [key, h0 - a.health])
	for b: PlayerInfo in bots: b.alive = true; b.health = 100

# --- 3. rounds with bots, to the end and into the next -----------------------------------------------------------------------
func _rounds(n: int) -> void:
	var vote_twist := ""
	for r in range(1, n + 1):
		if r > 1: await _wait_world(); _add_bots()
		print("[rf] ---- round ", r, " of ", mode.id, " on ", Game.map_id)
		_ballot_seen = false; _fight = true
		check(await _until(func() -> bool: return mode.phase == GameMode.Phase.PLAY, 60.0), "round %d: play starts" % r)
		_twist_seen[r] = mode.mx.active.duplicate()
		if r == 1 or vote_twist == "": check(mode.mx.active.is_empty(), "round %d: normal rules, no twist in force (%s)" % [r, mode.mx.active])
		else: check(mode.mx.active == [vote_twist] or not Mutators.is_allowed(mode.id, vote_twist), "round %d: the voted twist %s is in force (%s)" % [r, vote_twist, mode.mx.active])
		var forced := r == 2 and await _force_ending()
		if not forced:
			check(await _until(func() -> bool: return mode.phase == GameMode.Phase.END, 150.0), "round %d: the round ends by itself" % r)
		await _frames(2)
		check(not _ballot_seen, "round %d: no ballot opened in the middle of the round" % r)
		_check_ending(mode)
		# the vote at the end: bots vote for a twist in round 2, nobody in the others
		var s0 := Game.session_number()
		vote_twist = ""
		if r == 2 and mode.mutator_options.size() > 1:
			var i := mode.mutator_options.find(mode.mutator_options.filter(func(t: String) -> bool: return t != "")[0])
			for b: PlayerInfo in bots: mode._sv_mut_vote(b.id, i)
			vote_twist = mode.mutator_options[i]
		check(mode.vote_options.all(func(o: Array) -> bool: return o[1] == mode.id or o[1] in FRONT_ROW or o[1] in SECOND_ROW), "round %d: the vote %s" % [r, mode.vote_options.map(func(o: Array) -> String: return str(o[1]))])
		_fight = false
		if r == n: break
		check(await _until(func() -> bool: return Game.session_number() != s0 and Game.world != null, 60.0), "round %d: the next round comes" % r)
	_fight = false
	print("[rf] twists in force at each start: ", _twist_seen)

func _process(_dt: float) -> void:
	if mode != null and is_instance_valid(mode) and mode.is_inside_tree() and mode.mx != null and mode.mx.ballot.open: _ballot_seen = true

func _physics_process(dt: float) -> void:
	if not _fight or mode == null or not is_instance_valid(mode) or not mode.is_inside_tree() or mode.phase != GameMode.Phase.PLAY: return
	_bot_t += dt
	if _bot_t < 0.35: return
	_bot_t = 0.0
	var ms := mode.members()
	for b: PlayerInfo in bots:
		if not b.alive or not Game.players.has(b.id): continue
		var foes := ms.filter(func(o: PlayerInfo) -> bool: return o != b and o.alive and (o.team != b.team or b.team == 0))
		if mode.id == "koth" and b == bots[0] and "zone" in mode:
			Game.world.players.teleport(b, Transform3D(Basis(), mode.zone + Vector3.UP * 0.3))
		if foes.is_empty(): continue
		var tgt: PlayerInfo = foes.pick_random()
		if mode.id in ["gungame", "brawl", "koth"] or tgt.team != b.team:
			if mode.has_method("on_shot"): mode.on_shot(b, {}, tgt)
			Game.world.combat.damage(tgt, 34, b, "blaster")

# --- 4. endings -----------------------------------------------------------------------------------------------------------------------
## Scores for the ending a round is forced into in round 2 (a table of endings: target, time, draw...). True when the mode took it.
func _force_ending() -> bool:
	var id := mode.id
	var ms := mode.members()
	_fight = false
	match id:
		"brawl", "koth":
			if id == "koth" and mode.teams_on:
				mode.team_scores = [0, 40, 10]
			else:
				for i in ms.size(): ms[i].score = [40, 10, 10, 0, 0, 0, 0, 0][i]
			mode.time_left = 0.0; mode.time_up(); return true
		"gungame":
			for i in ms.size(): ms[i].meta["gg"] = [6, 3, 3, 1, 1, 1, 1, 1][i]
			mode.time_up(); return true
		"racecircuit":
			# a racer who crossed the line first with a penalty is slower than the one behind him: 60.0 s total against 58.0 s
			await _until(func() -> bool: return mode.phase == GameMode.Phase.PLAY and mode.go, 30.0)
			mode._finish(bots[1], 60.0); mode._finish(bots[0], 58.0)
			mode._end_race("")
			return true
		"hideseek", "prophunt":
			mode.time_up(); return true   # time is up: the hiders still alive win, or the seekers when none is left
	_fight = true
	return false

func _check_ending(m: RoundMode) -> void:
	var res: Dictionary = m.result
	var win: Array = res.get("winners", [])
	var title := str(res.get("title", "")); var text := str(res.get("text", ""))
	print("[rf] ending of %s: '%s' / '%s' winners %s scores %s" % [m.id, title, text, win, m.members().map(func(p: PlayerInfo) -> String: return "%s:%d" % [p.name, p.score])])
	check(m.phase == GameMode.Phase.END and title != "", "%s: the round ended with a title" % m.id)
	var ms := m.members()
	match m.id:
		"brawl", "skystack":
			var top := 0
			for p: PlayerInfo in ms: top = maxi(top, p.score)
			var want := ms.filter(func(p: PlayerInfo) -> bool: return top > 0 and p.score == top).map(func(p: PlayerInfo) -> int: return p.id)
			check(_same(win, want), "%s: the winners are the top scorers %s (got %s)" % [m.id, want, win])
			for i: int in win: check(title.contains(Game.players[i].name), "%s: the title names %s ('%s')" % [m.id, Game.players[i].name, title])
		"gungame":
			var best: PlayerInfo = null
			var top_lvl := 0
			for p: PlayerInfo in ms: top_lvl = maxi(top_lvl, m.level_of(p))
			for p: PlayerInfo in ms:
				if best == null or m.level_of(p) > m.level_of(best) or (m.level_of(p) == m.level_of(best) and p.meta.get("gg_at", 0) < best.meta.get("gg_at", 0)): best = p
			check(win.size() <= 1 and not win.is_empty(), "gungame: one winner (%s)" % [win])
			if win.size() == 1:
				if text.begins_with("Won with") or text.begins_with("Cleared"): check(m.level_of(Game.players[win[0]]) == top_lvl, "gungame: the one who won with the knife is at the top level")
				else: check(win[0] == best.id, "gungame: on time the highest level wins, the earlier arrival on a tie (%s, wanted %s)" % [win, best.id])
				check(title.contains(Game.players[win[0]].name), "gungame: the title names the winner ('%s')" % title)
		"koth":
			var top := 0
			for p: PlayerInfo in ms: top = maxi(top, p.score)
			if m.teams_on:
				var a: int = m.team_scores[1]; var b: int = m.team_scores[2]
				var wt := 1 if a > b else (2 if b > a else 0)
				var want := m.winners_of(wt) if wt != 0 else []
				check(_same(win, want), "koth: the winning side is the one with more points (%d to %d)" % [a, b])
				check(a >= m.WIN_SCORE or b >= m.WIN_SCORE or not text.contains(str(m.WIN_SCORE)), "koth: the text does not say '%d points' when nobody reached them: '%s'" % [m.WIN_SCORE, text])
			else:
				var want := ms.filter(func(p: PlayerInfo) -> bool: return top > 0 and p.score == top).map(func(p: PlayerInfo) -> int: return p.id)
				check(_same(win, want), "koth: the winners are the top scorers %s (got %s)" % [want, win])
				check(top >= m.WIN_SCORE or not text.contains(str(m.WIN_SCORE)), "koth: the text does not say '%d points' when the top score is %d: '%s'" % [m.WIN_SCORE, top, text])
				for i: int in win: check(title.contains(Game.players[i].name), "koth: the title names %s ('%s')" % [Game.players[i].name, title])
		"hideseek", "prophunt":
			var hiders := ms.filter(func(p: PlayerInfo) -> bool: return p.team == 1 and p.alive)
			if title == "Hiders win!": check(hiders.size() > 0 and _same(win, hiders.map(func(p: PlayerInfo) -> int: return p.id)), "%s: hiders win and these are the ones still hiding" % m.id)
			elif title == "Seekers win!": check(hiders.is_empty() or m.id == "hideseek", "%s: seekers win only when no hider is left (%d left)" % [m.id, hiders.size()])
		"barricade":
			check((not win.is_empty()) == (title == "The Beacon holds!"), "barricade: winners exactly when the Beacon holds")
		"laststand":
			check(win.is_empty() and bool(res.get("lost", false)), "laststand: a co-op ending has no winner and says it was lost")
		"racecircuit":
			var done := ms.filter(func(p: PlayerInfo) -> bool: return m._is_finished(p))
			done.sort_custom(func(a: PlayerInfo, b: PlayerInfo) -> bool: return float(m.rs(a).fin) < float(m.rs(b).fin))
			if done.is_empty(): check(win.is_empty(), "racecircuit: nobody finished, nobody wins")
			else:
				check(win == [done[0].id], "racecircuit: the winner is the lowest total time with penalties (%s, wanted %s)" % [win, done[0].id])
				check(title.contains(done[0].name), "racecircuit: the title names the winner ('%s')" % title)
				for i in done.size():
					check(int(m.rs(done[i]).place) == i + 1, "racecircuit: %s is placed %d by time (place %d)" % [done[i].name, i + 1, int(m.rs(done[i]).place)])
					check(done[i].score == (m.PLACE_POINTS[i] if i < m.PLACE_POINTS.size() else 0), "racecircuit: %s has the points of place %d (%d)" % [done[i].name, i + 1, done[i].score])

func _same(a: Array, b: Array) -> bool:
	var x := a.duplicate(); var y := b.duplicate(); x.sort(); y.sort()
	return x == y
