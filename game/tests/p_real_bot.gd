extends Node
## Bot client of the party-mode tests: records the phases it sees and every message it receives, votes at the
## end of the round and reports to the server (message 219) before the session changes.
## ./gd run -- --no-ui --connect=127.0.0.1:PORT --name=PBot1 --test=res://tests/p_real_bot.gd [--leave_after=8]
const REPORT := 219
var phases: Array[String] = []
var rec: Array = []
var chat: Array = []
var reported := false
var sessions := 0
var said := false
var t := 0.0
var voted := false
var counts := {}

func _ready() -> void:
	Game.session_started.connect(_on_session)
	Game.mode_state_changed.connect(_on_state)
	Game.session_ended.connect(func(r: String): print("[bot] session ended: ", r); _quit(0))
	Game.services.chat_received.connect(func(who: String, text: String, _c: Color): chat.append([who, text]))
	get_tree().create_timer(98.0).timeout.connect(func(): print("[bot] timeout"); get_tree().quit(2))

func _on_session() -> void:
	sessions += 1
	if sessions >= 2:
		print("[bot] new session started, phases seen: ", phases)
		_quit(0 if "Play" in phases and "Round over" in phases else 1)
		return
	for id: int in Net._client_h.keys():
		var orig: Callable = Net._client_h[id]
		Net._client_h[id] = func(d: Array):
			if id < 20 or id > 24:
				counts[id] = counts.get(id, 0) + 1
				if counts[id] <= 60: rec.append([id, var_to_str(d).substr(0, 240), (int(d[0].get("phase", -1)) if id == Proto.MODE_STATE else int(Game.mode_state.get("phase", -1)))])
			orig.call(d)

func _on_state(s: Dictionary) -> void:
	var nm: String = GameMode.PHASE_NAMES[clampi(int(s.phase), 0, 3)]
	if phases.is_empty() or phases.back() != nm: phases.append(nm)
	if s.phase == GameMode.Phase.END and not reported:
		reported = true
		_report()
	if s.phase == GameMode.Phase.END and s.has("vote") and not voted:
		voted = true
		await get_tree().create_timer(0.4).timeout
		if Game.world != null: Game.world.mode.client_vote(1)

func _report() -> void:
	var m = Game.world.mode if Game.world else null
	var known := {}
	if m != null and m.has_method("known_roles"): known = m.known_roles()
	var team_ok := true
	for p: PlayerInfo in Game.players.values(): if p.team != 0: team_ok = false
	var flagged := []
	for e: Array in rec:
		var text: String = String(e[1]).to_lower()
		for w in ["saboteur", "inspector", "crew"]:
			if text.contains(w): flagged.append([e[0], String(e[1]).substr(0, 120), e[2]]); break
	var d := {"id": Net.my_id(), "name": Game.player_name(), "known": known, "flagged": flagged.slice(0, 12), "chat": chat.slice(0, 8), "team_ok": team_ok, "phases": phases,
		"role_msgs": rec.filter(func(e: Array): return e[0] == PUtil.TR_ROLE).size()}
	var txt := var_to_str(d)
	var k := 0
	while k < txt.length():
		Net.to_server(REPORT, [txt.substr(k, 400)]); k += 400
	Net.to_server(REPORT, ["\u0001"])

func _physics_process(dt: float) -> void:
	t += dt
	var me := Game.me()
	if Config.args.has("leave_after") and t > float(Config.args.leave_after) and Game.world != null:
		print("[bot] leaving"); _quit(0); return
	if me != null and me.ready and not me.alive and not said and Game.mode_id == "traitor" and int(Game.mode_state.get("phase", 0)) == GameMode.Phase.PLAY:
		said = true
		Game.services.say("psst from %d" % Net.my_id())

var _quitting := false

func _quit(code: int) -> void:
	if _quitting: return
	_quitting = true
	Game.leave("", false)
	await get_tree().create_timer(0.3).timeout
	get_tree().quit(code)
