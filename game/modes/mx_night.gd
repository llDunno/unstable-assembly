class_name MxNight
extends RefCounted
## Challenge night (docs/LOOP_AND_CLIPS.md A4): /night starts a playlist of six rounds across the round modes, a twist in every
## round, points 5/3/2/1 for the first four of each round. When the last round ends the end screen becomes a podium with the
## three best highlights, and the server returns to where it was; its Sandbox then carries a dated plaque for the night.
## Nothing is lost by missing a round: points are kept by the server's name for each player, not by who is online.
const ROUNDS := 6
const POINTS := [5, 3, 2, 1]
const FINAL_SECONDS := 22.0
const PLAQUE_FILE := "plaques.json"
const MAX_PLAQUES := 12
const SKIP := ["sandbox", "slipstream", "millrace", "timeloop", "telephone", "heist"]
static var active := false
static var index := 0                 ## the round in progress (0-based)
static var playlist: Array = []       ## [[map, mode], ...]
static var points := {}               ## alias -> {name, pts}
static var best: Array = []           ## [[score, text, mode title]] collected after every round
static var origin: Array = ["meadow", "sandbox"]
static var final := {}                ## podium data from the end of the last round until the server is back in Sandbox
static var plaque_text := ""
static var _plaques_mem: Array = []   ## plaques of this process when nothing may be saved

static func reset() -> void:
	active = false; index = 0; playlist = []; points = {}; best = []; final = {}; plaque_text = ""

## Rounds of about 3 to 9 minutes that can start with the players there are.
static func eligible(players: int) -> Array:
	var out := []
	for id: String in Registry.MODES:
		if id in SKIP: continue
		var m: RoundMode = Registry.new_mode(id)
		var ok := m.has_rounds() and m.play_seconds() > 0.0 and m.play_seconds() + m.build_seconds() <= 500.0 and (m.min_players() <= players or m.supports_solo())
		m.free()
		if ok and not Registry.maps_for(id).is_empty(): out.append(id)
	return out

## The maps a challenge night may draw for a mode: a variant (Vault Row by day) is only ever picked by a host or a vote, never at random.
static func random_maps(id: String) -> Array:
	return Registry.maps_for(id).filter(func(m: String) -> bool: return not Registry.new_map(m).is_variant())

## Server: begin a night from the world that is running now. Returns "" or what is wrong.
static func start(players: int) -> String:
	if active: return "A challenge night is already running (/night stop ends it)."
	var modes := eligible(players)
	if modes.is_empty(): return "No mode can start with %d players." % players
	modes.shuffle()
	playlist = []
	for i in ROUNDS:
		var id: String = modes[i % modes.size()]
		var maps: Array = random_maps(id)
		playlist.append([maps[(i / modes.size() + randi()) % maps.size()], id])
	reset_scores()
	active = true; index = 0
	origin = [Game.map_id, Game.mode_id]
	Mutators.queue = []; Mutators.chain = true
	Game.services.system_message("Challenge night! %d rounds, a twist every round, points 5/3/2/1. First: %s." % [ROUNDS, label(0)])
	Game.switch_session.call_deferred(playlist[0][0], playlist[0][1])
	return ""

static func reset_scores() -> void:
	points = {}; best = []; final = {}; plaque_text = ""

static func stop() -> void:
	if not active: return
	active = false; final = {}
	Mutators.chain = false
	Game.services.system_message("The challenge night was ended.")

static func label(i: int) -> String:
	if i >= playlist.size(): return ""
	var m := Registry.new_mode(playlist[i][1])
	var t := "%s on %s" % [m.title(), Registry.new_map(playlist[i][0]).title()]
	m.free()
	return t

## The map and mode of the next world once this round's end screen is over.
static func advance(mx: MxRules) -> Array:
	collect(mx)
	index += 1
	if index >= ROUNDS: return finish()
	Mutators.queue = []; Mutators.chain = true
	return playlist[index]

static func finish() -> Array:
	active = false; final = {}
	if plaque_text != "": _plaques().append(plaque_text); _save_plaques()
	Mutators.chain = false
	return origin

## Server, when a round of the night ends: points for the first four.
static func round_ended(mx: MxRules, res: Dictionary) -> void:
	var mode := mx.mode
	var ranked: Array = mode.members()
	ranked.sort_custom(func(a: PlayerInfo, b: PlayerInfo) -> bool:
		var wa: bool = a.id in res.get("winners", []); var wb: bool = b.id in res.get("winners", [])
		if wa != wb: return wa
		if a.score != b.score: return a.score > b.score
		return a.kills > b.kills)
	for i in mini(ranked.size(), POINTS.size()):
		var p: PlayerInfo = ranked[i]
		var key := p.alias if p.alias != "" else p.name
		var e: Dictionary = points.get_or_add(key, {"name": p.name, "pts": 0})
		e.name = p.name; e.pts = int(e.pts) + POINTS[i]
	if index + 1 >= ROUNDS: _build_final(mx)

static func standings() -> Array:
	var rows := points.values()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.pts) > int(b.pts))
	return rows.map(func(e: Dictionary) -> Array: return [e.name, int(e.pts)])

## The best moment of the round that just ended, from the replay watcher of the world.
static func collect(mx: MxRules) -> void:
	var rs := mx.world.get_node_or_null("ReplayServer") as ReplayServer if mx.world != null else null
	if rs == null: return
	var top: Array = []
	for e: Array in rs.sent: if e.size() >= 4 and (top.is_empty() or int(e[2]) > int(top[2])): top = e
	if not top.is_empty(): best.append([int(top[2]), str(top[3]), mx.mode.title()])

static func _highlights(mx: MxRules) -> Array:
	var all := best.duplicate()
	var rs := mx.world.get_node_or_null("ReplayServer") as ReplayServer if mx.world != null else null
	if rs != null:
		var top: Array = []
		for e: Array in rs.sent: if e.size() >= 4 and (top.is_empty() or int(e[2]) > int(top[2])): top = e
		if not top.is_empty() and not all.any(func(b): return b[1] == str(top[3])): all.append([int(top[2]), str(top[3]), mx.mode.title()])
	all.sort_custom(func(a, b): return int(a[0]) > int(b[0]))
	return all.slice(0, 3).map(func(b: Array) -> String: return "%s (%s)" % [b[1], b[2]])

static func _build_final(mx: MxRules) -> void:
	var rows := standings()
	final = {"standings": rows}
	var lines := ["CHALLENGE NIGHT", Time.get_date_string_from_system()]
	for i in mini(3, rows.size()): lines.append("%d. %s  %d" % [i + 1, rows[i][0], rows[i][1]])
	plaque_text = "\n".join(lines)

static func state(mode: RoundMode) -> Dictionary:
	if not active and final.is_empty(): return {}
	var s := {"on": active, "round": mini(index + 1, ROUNDS), "of": ROUNDS, "standings": standings().slice(0, 6)}
	if active and index + 1 < ROUNDS: s["next"] = label(index + 1)
	if not final.is_empty() and mode.phase == GameMode.Phase.END and mode.mx != null:
		s["final"] = true; s["best"] = _highlights(mode.mx); s["plaque"] = plaque_text
	return s

# --- plaques in the Sandbox -----------------------------------------------------------------------------------
static func _plaque_path() -> String: return Game.services.data_dir().path_join(PLAQUE_FILE)

static func _plaques() -> Array:
	if _plaques_mem.is_empty() and not Config.args.has("no-save") and FileAccess.file_exists(_plaque_path()):
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(_plaque_path()))
		if v is Array: _plaques_mem = v
	return _plaques_mem

static func _save_plaques() -> void:
	while _plaques_mem.size() > MAX_PLAQUES: _plaques_mem.pop_front()
	if Config.args.has("no-save"): return
	var f := FileAccess.open(_plaque_path(), FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(_plaques_mem))

## Server, when a world starts: a new Sandbox shows every plaque of this server near the spawn.
static func world_started(mx: MxRules) -> void:
	var w := mx.world
	if mx.mode.id != "sandbox" or w == null: return
	final = {}
	var list := _plaques()
	if list.is_empty(): return
	var c := Vector3.ZERO
	var spawns: Array = w.map.spawns(0)
	for xf: Transform3D in spawns: c += xf.origin
	c /= maxf(1.0, float(spawns.size()))
	for i in list.size():
		var at := Vector3(c.x - 3.75 + 2.5 * (i % 4), 0.0, c.z - 7.0 - 1.6 * (i / 4))
		at.y = float(w.voxels.height_at(floori(at.x), floori(at.z)))
		for pr: Prop in w.props.props.values():   # a saved world already holds this plaque without its text
			if is_instance_valid(pr) and pr.def_id == "gadget_screen" and pr.global_position.distance_to(at) < 0.8: w.props.remove(pr.pid)
		var plaque := w.props.spawn("gadget_screen", MapUtil.prop_xf("gadget_screen", at, PI), 0, true)
		var g: Gadget = w.logic.gadgets.get(plaque.pid) if plaque != null else null
		if g != null: w.logic.deliver(g, "Text", str(list[i]), "string", 0)
