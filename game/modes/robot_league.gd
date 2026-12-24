class_name RobotLeague
extends RoundMode
## OWNER P3. Robot League (docs/VISION.md moonshot 7): machines fight with nobody driving, only their chips. Everyone gets a garage
## bay and four minutes to build a robot (wheels, welds, a chip, sensors) and enter it at the screen of the bay (E). Then the entries are
## sorted into weight classes, each class plays a knockout bracket, and the audience watches from the tiers. A robot is out when it leaves the
## platform or lies on its back for four seconds. Every chip gets the same fixed budget. With fewer than four entries the house robots
## (Rammer, Dodger, Hunter) join, so a lone builder always has somebody to fight. Messages 513-514.
const MSG_PANEL := 513       ## S->C [session, title, lines, can_submit, can_withdraw]
const MSG_ACT := 514         ## C->S [action] "submit" or "withdraw"
const BUILD_TIME := 240.0
const INTRO_TIME := 5.0
const FIGHT_TIME := 75.0
const RESULT_TIME := 4.0
const MIN_FIELD := 4         ## the house fills the field up to this many robots
const LOADOUT := ["tool:physgun", "tool:weld", "tool:axis", "tool:rope", "tool:wire", "tool:remover", "tool:paint", "tool:blueprint"]
const TOOLS := ["physgun", "weld", "axis", "rope", "wire", "remover", "paint", "blueprint", "gravgun"]

var entries := {}            ## entry id -> {id, owner (peer or 0), owner_name, name, bp, mass, klass, klass_name, summary, house, wins}
var pools: Array = []        ## [{name, ids: Array, bracket: RobotBracket}]
var sub := "build"           ## build | intro | fight | result | done
var sub_t := 0.0
var banner := ""
var current := {}            ## {pool, round, index, a, b} of the match that is on
var match_: RobotMatch
var terms := {}              ## bay index -> terminal prop id
var _next_entry := 1
var _next_robot := 1
var _redo := false
var _screen_t := 0.0
var _early := false
var _last := {}
# client
var _hud: RobotHud
var _panel: RobotPanel

func title() -> String: return "Robot League"
func description() -> String: return "Build a robot in your garage and enter it. Robots fight with nobody driving: only their chips. Knockout brackets by weight class."
func min_players() -> int: return 1
func supports_solo() -> bool: return true
func decide_solo() -> bool: return false
func build_seconds() -> float: return BUILD_TIME
func play_seconds() -> float: return 1800.0
func uses_teams() -> bool: return false
func rule_max_props() -> int: return RobotRules.MAX_PARTS
func rule_can_damage(_att: PlayerInfo, _vic: PlayerInfo) -> bool: return false
func rule_can_use_weapon(_p: PlayerInfo) -> bool: return false
func rule_respawn_delay(_p: PlayerInfo) -> float: return 1.5
func rule_loadout(_p: PlayerInfo) -> Array: return LOADOUT if phase == Phase.BUILD else []
func rule_can_edit_block(_p: PlayerInfo, _cell: Vector3i, _id: int) -> bool: return false
func rule_can_use_tool(_p: PlayerInfo, tool: String, _prop: Node) -> bool: return phase == Phase.BUILD and tool in TOOLS

func rule_can_spawn_prop(p: PlayerInfo, prop_id: String, pos: Vector3) -> bool:
	if phase != Phase.BUILD or not RobotRules.part_allowed(prop_id): return false
	var bay := int(p.meta.get("bay", -1))
	return bay >= 0 and RobotArena.bay_box(bay).grow(0.4).has_point(pos)

func setup_client() -> void:
	if Net.is_dedicated(): return
	_hud = RobotHud.new(); _hud.mode = self; world.add_child(_hud)
	_panel = RobotPanel.new(); _panel.mode = self; world.add_child(_panel)
	Net.on_client(MSG_PANEL, func(d: Array): if d[0] == world.session: _panel.open(d))

func client_state(s: Dictionary) -> void:
	if _hud != null: _hud.update_state(s)

# --- setup and players -------------------------------------------------------------------------------------
func start() -> void:
	Net.on_server(MSG_ACT, _sv_act, [Proto.S], 4.0)
	var tags: Dictionary = world.get_meta("robot_terms", {})
	for i in RobotArena.BAYS: if tags.has("term_%d" % i): terms[i] = tags["term_%d" % i]
	objective = "Build a robot in your garage"

func joined(p: PlayerInfo) -> void:
	var used := {}
	for o: PlayerInfo in Game.players.values(): if o != p and o.meta.has("bay"): used[int(o.meta.bay)] = true
	for i in RobotArena.BAYS:
		if not used.has(i): p.meta["bay"] = i; break
	if not p.meta.has("bay") and world.ping != null:
		world.ping.notify(p.id, "All %d garages are taken, so you watch the fights. You get a garage when somebody leaves." % RobotArena.BAYS)

func left(p: PlayerInfo) -> void:
	p.meta.erase("bay")
	for o: PlayerInfo in Game.players.values():       # a watcher takes the free garage
		if o != p and not o.meta.has("bay"): joined(o); if o.meta.has("bay"): break
	push_state()   # the clients mark the garage of the player who got it

func spawned(p: PlayerInfo) -> void:
	Game.set_loadout(p, rule_loadout(p))

func pick_spawn(p: PlayerInfo) -> Transform3D:
	if phase <= Phase.BUILD and p.meta.has("bay"): return RobotArena.bay_spawn(int(p.meta.bay))
	return free_spawn(world.map.spawns(0), p)

func build_started() -> void:
	sub = "build"; sub_t = sc(BUILD_TIME); _early = false
	for p: PlayerInfo in members():
		Game.set_loadout(p, rule_loadout(p))
		if p.meta.has("bay"): world.players.teleport(p, RobotArena.bay_spawn(int(p.meta.bay)))
	objective = "Build a robot, then press {use} on the screen in your garage to enter it"
	Game.announce("Build your robot!", Color(0.6, 0.9, 1.0), 2.5)
	_draw_terminals(); push_state()

# --- terminals and the panel -------------------------------------------------------------------------------------
func on_use(p: PlayerInfo, hit: Dictionary) -> bool:
	if hit.get("kind", "") != "prop": return false
	for i: int in terms:
		if terms[i] == int(hit.get("ref", 0)):
			if int(p.meta.get("bay", -1)) != i:
				world.ping.notify(p.id, "That is garage %d. Yours is garage %d." % [i + 1, int(p.meta.get("bay", 0)) + 1]); return true
			_send_panel(p); return true
	return false

func entry_of(peer: int) -> Dictionary:
	for e: Dictionary in entries.values(): if e.owner == peer and not e.house: return e
	return {}

func _send_panel(p: PlayerInfo, problems: Array = []) -> void:
	var lines: Array = []
	var e := entry_of(p.id)
	if not e.is_empty(): lines.append("Entered: %s, %s." % [e.name, e.summary])
	else: lines.append("No robot entered yet.")
	if not problems.is_empty():
		lines.append("Your machine cannot enter yet:")
		for t in problems: lines.append("  - %s" % t)
	lines.append_array(["", "The rules", "  Classes: Feather up to %d kg, Middle up to %d kg, Heavy up to %d kg." % [RobotRules.CLASSES[0].max, RobotRules.CLASSES[1].max, RobotRules.CLASSES[2].max],
		"  At most %d parts, %d chips, one box of %.1f x %.1f x %.1f m." % [RobotRules.MAX_PARTS, RobotRules.MAX_CHIPS, RobotRules.MAX_BOX.x, RobotRules.MAX_BOX.y, RobotRules.MAX_BOX.z],
		"  Every chip gets %d instructions per tick step and %d per second." % [RobotRules.CHIP_OPS_EVENT, RobotRules.CHIP_OPS_SECOND],
		"  Out: off the platform, or on its back for %d seconds." % int(RobotMatch.FLIP_SECONDS),
		"  Keep the machine inside your garage, welded or hinged into one piece."])
	Net.send(p.id, MSG_PANEL, [world.session, "Garage %d" % (int(p.meta.get("bay", 0)) + 1), lines, phase == Phase.BUILD, not e.is_empty() and phase == Phase.BUILD])

func _sv_act(peer: int, d: Array) -> void:
	var p: PlayerInfo = Game.players.get(peer)
	if p == null or not p.alive or phase != Phase.BUILD or not p.meta.has("bay"): return
	match str(d[0]):
		"submit": submit(p)
		"withdraw":
			var e := entry_of(peer)
			if not e.is_empty(): entries.erase(e.id); world.ping.notify(peer, "Your robot is withdrawn.")
			_draw_terminals(); _send_panel(p)

## Takes the machine in the player's bay as their entry. Returns {ok, problems, entry}.
func submit(p: PlayerInfo) -> Dictionary:
	var bay := int(p.meta.get("bay", -1))
	if bay < 0: return {"ok": false, "problems": ["You have no garage."]}
	var box := RobotArena.bay_box(bay).grow(0.4)
	var best: Array = []
	for pr: Prop in world.props.props.values():
		if pr.owner_peer != p.id or not box.has_point(pr.global_position) or world.logic.kind_of_prop(pr) != "chip": continue
		var group: Array = world.constraints.connected_props(pr.pid)
		if group.size() > best.size(): best = group
	if best.is_empty():
		var why := ["Put a chip with a program on your machine first: nothing in your garage has one."]
		_send_panel(p, why); return {"ok": false, "problems": why}
	var outside := 0
	for pid: int in best:
		var q := world.props.get_prop(pid)
		if q == null or not box.has_point(q.global_position): outside += 1
	if outside > 0:
		var why := ["%d part(s) of the machine are outside your garage." % outside]
		_send_panel(p, why); return {"ok": false, "problems": why}
	var cap := Blueprint.capture(world, best, Blueprint.NO_BOX[0], Blueprint.NO_BOX[1], p.id)
	if not cap.ok:
		_send_panel(p, [cap.text]); return {"ok": false, "problems": [cap.text]}
	var bp: Dictionary = cap.bp
	bp.name = "%s's robot" % p.name
	var info := RobotRules.inspect(bp)
	if not info.ok:
		_send_panel(p, info.problems); return {"ok": false, "problems": info.problems}
	var old := entry_of(p.id)
	var id: int = old.id if not old.is_empty() else _next_entry
	if old.is_empty(): _next_entry += 1
	var e := {"id": id, "owner": p.id, "owner_name": p.name, "name": bp.name, "bp": bp, "mass": info.mass, "klass": info.klass.id, "klass_name": info.klass.name,
		"summary": info.summary, "house": false, "wins": 0}
	entries[id] = e
	world.ping.notify(p.id, "Entered: %s." % info.summary)
	_draw_terminals(); _send_panel(p)
	return {"ok": true, "problems": [], "entry": e}

func _draw_terminals() -> void:
	for i: int in terms:
		var buf := world.logic.arcade.canvas(terms[i])
		if buf == null: continue
		buf.clear(0)
		buf.rect(0, 0, 32, 7, 5)
		buf.text(2, 1, "BAY %d" % (i + 1), 7)
		var owner: PlayerInfo = null
		for o: PlayerInfo in Game.players.values(): if int(o.meta.get("bay", -1)) == i: owner = o
		var e := entry_of(owner.id) if owner != null else {}
		if owner == null:
			buf.text(2, 12, "EMPTY", 5)
		elif e.is_empty():
			buf.text(2, 11, str(owner.name).substr(0, 7), 6)
			buf.text(2, 18, "NO ROBOT", 8); buf.text(2, 25, "PRESS E", 10)
		else:
			buf.text(2, 11, str(owner.name).substr(0, 7), 6)
			buf.text(2, 18, str(e.klass_name).to_upper(), 11)
			buf.text(2, 25, "%d KG" % int(e.mass), 7)

# --- tick ------------------------------------------------------------------------------------------------------------
func tick(dt: float) -> void:
	match phase:
		Phase.BUILD: _build_tick(dt)
		Phase.PLAY: _play_tick(dt)

func _build_tick(dt: float) -> void:
	sub_t = maxf(0.0, sub_t - dt)
	_screen_t += dt
	if _screen_t > 2.0: _screen_t = 0.0; _draw_terminals()
	if not _early and time_left > 20.0 and not members().is_empty():
		var all_in := true
		for p: PlayerInfo in members(): if entry_of(p.id).is_empty(): all_in = false
		if all_in:
			_early = true
			set_time(15.0)
			Game.announce("Everybody has entered: starting in 15 seconds", Color(0.6, 1.0, 0.6), 3.0)

func start_text() -> String: return ""   # build_started() says "Build your robot!"
func build_end_text() -> String: return "The tournament begins!"   # the fights start with their own "FIGHT!"
func last_ten_text() -> String: return ""              # the clock of the play phase is the whole tournament; the fights count down themselves

func play_started() -> void:
	for p: PlayerInfo in members():
		world.tools.release(p.id)
		Game.set_loadout(p, [])
		world.players.teleport(p, pick_spawn(p))
	_fill_house()
	var list: Array = []
	for e: Dictionary in entries.values(): list.append({"id": e.id, "klass": e.klass})
	pools = []
	for pl: Dictionary in RobotRules.pools(list):
		var ids: Array = pl.entries.map(func(x: Dictionary) -> int: return int(x.id))
		ids.shuffle()
		pools.append({"name": pl.name, "ids": ids, "bracket": RobotBracket.make(ids, pl.name)})
	objective = "The tournament"
	_next_match()

## House robots fill the field up to MIN_FIELD entries (all three when nobody entered).
func _fill_house() -> void:
	var cx := RobotArena.CX; var cz := RobotArena.CZ
	for id: String in RobotExamples.IDS:
		if entries.size() >= MIN_FIELD: break
		var bp := RobotExamples.blueprint(id, cx, cz)
		var info := RobotRules.inspect(bp)
		var eid := _next_entry; _next_entry += 1
		entries[eid] = {"id": eid, "owner": 0, "owner_name": "House", "name": RobotExamples.NAMES[id], "bp": bp, "mass": info.mass, "klass": info.klass.id,
			"klass_name": info.klass.name, "summary": info.summary, "house": true, "wins": 0}

func _next_match() -> void:
	for i in pools.size():
		var m: Dictionary = (pools[i].bracket as RobotBracket).next_match()
		if m.is_empty(): continue
		current = {"pool": i, "round": m.round, "index": m.index, "a": m.a, "b": m.b}
		_start_match()
		return
	_finish()

func _start_match() -> void:
	var pair: Array = [entries[current.a], entries[current.b]]
	if randi() % 2 == 0: pair.reverse()
	var a: Dictionary = pair[0]; var b: Dictionary = pair[1]
	match_ = RobotMatch.create(world, a, b, _next_robot); _next_robot += 2
	var br: RobotBracket = pools[current.pool].bracket
	banner = "%s: %s" % [br.round_name(current.round), pools[current.pool].name]
	sub = "intro"; sub_t = sc(INTRO_TIME)
	Game.announce("Get ready!", Color(1, 0.9, 0.5), 2.0)   # the pairing and the countdown are on the board under the banner: say them once
	_sfx("countdown")
	push_state()

func _play_tick(dt: float) -> void:
	if sub == "done" or match_ == null: return
	sub_t = maxf(0.0, sub_t - dt)
	match sub:
		"intro":
			if sub_t <= 0.0:
				match_.start(); sub = "fight"; sub_t = sc(FIGHT_TIME)
				Game.announce("FIGHT!", Color(1, 0.5, 0.3), 1.2); _sfx("round_start"); push_state()
		"fight":
			var r := match_.check(dt)
			if match_.shrink(1.0 - sub_t / sc(FIGHT_TIME)):
				Game.announce("The platform is crumbling!", Color(1, 0.6, 0.3), 2.0); _sfx("countdown")
			if r.is_empty() and sub_t <= 0.0: r = match_.timeout_winner()
			if not r.is_empty(): _settle(r)
		"result":
			if sub_t <= 0.0:
				match_.cleanup(); match_ = null
				_next_match()

func _settle(r: Dictionary) -> void:
	if int(r.winner) < 0 and not _redo:
		_redo = true
		Game.announce("Both robots are out: fight again!", Color(1, 0.8, 0.4), 2.5)
		match_.cleanup(); match_ = null
		_start_match(); return
	var w: int = int(r.winner) if int(r.winner) >= 0 else randi() % 2
	_redo = false
	var win_entry: Dictionary = match_.slots[w].entry
	var br: RobotBracket = pools[current.pool].bracket
	br.report(current.round, current.index, win_entry.id)
	entries[win_entry.id].wins += 1
	var owner: PlayerInfo = Game.players.get(int(win_entry.owner))
	if owner != null: add_score(owner, 1)
	_last = {"winner": win_entry.name, "reason": str(r.reason)}
	Game.announce("%s wins\n%s" % [win_entry.name, r.reason], Color(0.6, 1.0, 0.6), RESULT_TIME)
	_sfx("round_win")
	sub = "result"; sub_t = sc(RESULT_TIME)
	push_state()

func _finish() -> void:
	sub = "done"
	var champs: Array = []
	var names: Array = []
	var peers: Array = []
	for pl: Dictionary in pools:
		var c: int = (pl.bracket as RobotBracket).champion()
		if c < 0: continue
		var e: Dictionary = entries[c]
		champs.append(e); names.append("%s (%s)" % [e.name, str(pl.name).get_slice(" class", 0)])
		if e.owner != 0: peers.append(e.owner)
	banner = "Champions"
	end_round({"title": "Champions: " + ", ".join(names), "text": "", "winners": peers})

# --- state for the clients ------------------------------------------------------------------------------------------------
func state() -> Dictionary:
	var s := super()
	var es := {}
	for id: int in entries: var e: Dictionary = entries[id]; es[id] = [e.name, e.klass_name, e.owner_name, e.house, int(e.mass)]
	var ps: Array = []
	for pl: Dictionary in pools: ps.append({"name": pl.name, "rounds": (pl.bracket as RobotBracket).to_state()})
	var bays := {}; for o: PlayerInfo in Game.players.values(): if o.meta.has("bay"): bays[o.id] = int(o.meta.bay)   # each client marks its own garage and knows whether its robot is entered
	var owners: Array = entries.values().filter(func(x: Dictionary) -> bool: return not x.house).map(func(x: Dictionary) -> int: return int(x.owner))
	s["robots"] = {"sub": sub, "t": sub_t, "banner": banner, "entries": es, "bays": bays, "owners": owners, "pools": ps, "cur": [int(current.get("a", -1)), int(current.get("b", -1))], "last": _last}
	return s
