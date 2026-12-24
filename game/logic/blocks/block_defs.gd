class_name BlockDefs
extends RefCounted
## The block table (docs/plans/BLOCK_CODING.md 5.3): one row per block the palette offers. Row ids never reach a player's file, so a row
## can be renamed freely. Everything a row says about Lua is checked by tests/f_blocks_edit.gd: its template parses, it is read back as its
## own block, and every function it names exists.
##   id      short name
##   group   heading in the palette
##   label   what the palette says (our words, no player text)
##   lua     the Lua name shown beside the label
##   tmpl    the text that is put into the program ("\n" lines, two spaces per level)
##   word    the first word the block shows once it is in the program (BlockRows), checked by a test
##   needs   "" or "trusted"
##   top     true: only at the top level of the program
##   once    the event function it defines; a second one is never made, the first is selected instead
##   ports   "inputs"/"outputs": the PORTS line, at the top of the program, once
##   branch  "else" / "elseif": goes onto the if block that is selected
##   retired true: still read, no longer offered
##   words   more words the search finds it by
const GROUPS := ["Events", "Ports and state", "Timers", "Decide and loop", "Values and functions", "Console", "World", "Game (needs trust)"]
const ROWS := [
	{"id": "ev_input", "group": "Events", "label": "when input changes", "lua": "on_input", "tmpl": "function on_input(name, value)\nend", "word": "WHEN INPUT CHANGES", "top": true, "once": "on_input", "words": "event button signal wire changed"},
	{"id": "ev_tick", "group": "Events", "label": "every tick", "lua": "on_tick", "tmpl": "function on_tick(dt)\nend", "word": "EVERY TICK", "top": true, "once": "on_tick", "words": "event frame update loop twenty times a second"},
	{"id": "ev_use", "group": "Events", "label": "when used", "lua": "on_use", "tmpl": "function on_use(player)\nend", "word": "WHEN USED", "top": true, "once": "on_use", "words": "event press e interact click"},
	{"id": "ev_timer", "group": "Events", "label": "when timer fires", "lua": "on_timer", "tmpl": "function on_timer(name)\nend", "word": "WHEN TIMER FIRES", "top": true, "once": "on_timer", "words": "event alarm after delay"},
	{"id": "ev_game", "group": "Events", "label": "on game event", "lua": "on_game", "tmpl": "function on_game(name, data)\nend", "word": "ON GAME EVENT", "top": true, "once": "on_game", "needs": "trusted", "words": "event round kill death trusted"},
	{"id": "ports_in", "group": "Ports and state", "label": "ports in (inputs)", "lua": "--@inputs", "tmpl": "--@inputs A B", "word": "PORTS IN", "ports": "inputs", "words": "inputs wire connect declare"},
	{"id": "ports_out", "group": "Ports and state", "label": "ports out (outputs)", "lua": "--@outputs", "tmpl": "--@outputs Out", "word": "PORTS OUT", "ports": "outputs", "words": "outputs wire connect declare"},
	{"id": "set_out", "group": "Ports and state", "label": "set output", "lua": "outputs.Name = value", "tmpl": "outputs.Out = 1", "word": "SET OUTPUT", "words": "write signal send turn on off"},
	{"id": "remember", "group": "Ports and state", "label": "remember", "lua": "state.name = value", "tmpl": "state.value = 0", "word": "REMEMBER", "words": "store save variable state memory"},
	{"id": "start_value", "group": "Ports and state", "label": "start value", "lua": "state.name = state.name or value", "tmpl": "state.count = state.count or 0", "word": "START VALUE", "words": "default first initial state"},
	{"id": "change_by", "group": "Ports and state", "label": "change by", "lua": "state.name = (state.name or 0) + n", "tmpl": "state.count = (state.count or 0) + 1", "word": "CHANGE", "words": "add increase count plus minus"},
	{"id": "tm_start", "group": "Timers", "label": "start timer", "lua": "timer(name, seconds)", "tmpl": "timer(\"name\", 1, false)", "word": "START TIMER", "words": "delay wait after later"},
	{"id": "tm_repeat", "group": "Timers", "label": "repeat every", "lua": "timer(name, seconds, true)", "tmpl": "timer(\"tick\", 1, true)", "word": "REPEAT EVERY", "words": "interval loop clock every second"},
	{"id": "tm_stop", "group": "Timers", "label": "stop timer", "lua": "timer_stop(name)", "tmpl": "timer_stop(\"name\")", "word": "STOP TIMER", "words": "cancel end clear"},
	{"id": "if", "group": "Decide and loop", "label": "if", "lua": "if .. then .. end", "tmpl": "if inputs.A ~= 0 then\nend", "word": "IF", "words": "when condition decide check test"},
	{"id": "if_else", "group": "Decide and loop", "label": "if, else", "lua": "if .. then .. else .. end", "tmpl": "if inputs.A ~= 0 then\nelse\nend", "word": "IF", "words": "otherwise either or"},
	{"id": "else_if", "group": "Decide and loop", "label": "else if (on the selected if)", "lua": "elseif .. then", "tmpl": "", "word": "ELSE IF", "branch": "elseif", "words": "otherwise another case"},
	{"id": "else", "group": "Decide and loop", "label": "else (on the selected if)", "lua": "else", "tmpl": "", "word": "ELSE", "branch": "else", "words": "otherwise"},
	{"id": "while", "group": "Decide and loop", "label": "while", "lua": "while .. do .. end", "tmpl": "while (state.n or 0) < 3 do\n  state.n = (state.n or 0) + 1\nend", "word": "WHILE", "words": "loop as long as keep going"},
	{"id": "repeat", "group": "Decide and loop", "label": "repeat until", "lua": "repeat .. until ..", "tmpl": "repeat\n  state.n = (state.n or 0) + 1\nuntil state.n >= 3", "word": "REPEAT", "words": "loop do while"},
	{"id": "count", "group": "Decide and loop", "label": "count", "lua": "for i = a, b do", "tmpl": "for i = 1, 3 do\nend", "word": "COUNT", "words": "repeat times for loop number"},
	{"id": "each_item", "group": "Decide and loop", "label": "for each item", "lua": "for i, v in ipairs(t) do", "tmpl": "for i, v in ipairs({1, 2, 3}) do\nend", "word": "FOR EACH", "words": "list loop every array"},
	{"id": "each_key", "group": "Decide and loop", "label": "for each key", "lua": "for k, v in pairs(t) do", "tmpl": "for k, v in pairs(state) do\nend", "word": "FOR EACH", "words": "table loop every dictionary"},
	{"id": "stop_loop", "group": "Decide and loop", "label": "stop loop", "lua": "break", "tmpl": "break", "word": "STOP LOOP", "words": "break leave exit"},
	{"id": "return", "group": "Decide and loop", "label": "return", "lua": "return", "tmpl": "return", "word": "RETURN", "words": "give back finish leave function"},
	{"id": "local", "group": "Values and functions", "label": "local", "lua": "local a = value", "tmpl": "local x = 0", "word": "LOCAL", "words": "variable new name make"},
	{"id": "set", "group": "Values and functions", "label": "set", "lua": "a = value", "tmpl": "x = 0", "word": "SET", "words": "assign variable change store"},
	{"id": "call", "group": "Values and functions", "label": "call", "lua": "name(args)", "tmpl": "math.floor(1.5)", "word": "CALL", "words": "function run use math string table"},
	{"id": "function", "group": "Values and functions", "label": "function", "lua": "function name() .. end", "tmpl": "local function my_function()\nend", "word": "LOCAL FUNCTION", "top": true, "words": "define procedure make own"},
	{"id": "do", "group": "Values and functions", "label": "do block", "lua": "do .. end", "tmpl": "do\nend", "word": "DO", "words": "group scope"},
	{"id": "comment", "group": "Values and functions", "label": "comment", "lua": "-- text", "tmpl": "-- note", "word": "COMMENT", "words": "note remark explain"},
	{"id": "print", "group": "Console", "label": "print", "lua": "print(...)", "tmpl": "print(\"hello\")", "word": "PRINT", "words": "console log show debug say"},
	{"id": "world_set", "group": "World", "label": "set block", "lua": "blocks.set(x, y, z, name)", "tmpl": "blocks.set(chip.x, chip.y + 1, chip.z, \"stone\")", "word": "CALL", "words": "build place world voxel"},
	{"id": "world_get", "group": "World", "label": "read block", "lua": "blocks.get(x, y, z)", "tmpl": "local here = blocks.get(chip.x, chip.y + 1, chip.z)", "word": "LOCAL", "words": "look world voxel what is"},
	{"id": "g_players", "group": "Game (needs trust)", "label": "for each player", "lua": "game.players()", "tmpl": "for _, p in ipairs(game.players()) do\nend", "word": "FOR EACH", "needs": "trusted", "words": "everyone all loop"},
	{"id": "g_announce", "group": "Game (needs trust)", "label": "announce", "lua": "game.announce", "tmpl": "game.announce(\"Hello!\", 1, 0.85, 0.2, 3)", "word": "CALL", "needs": "trusted", "words": "banner message big text everyone"},
	{"id": "g_chat", "group": "Game (needs trust)", "label": "chat", "lua": "game.chat", "tmpl": "game.chat(\"Hello!\")", "word": "CALL", "needs": "trusted", "words": "say message"},
	{"id": "g_hud", "group": "Game (needs trust)", "label": "screen text", "lua": "game.hud", "tmpl": "game.hud(\"score\", \"Score: 0\")", "word": "CALL", "needs": "trusted", "words": "hud show label"},
	{"id": "g_timer", "group": "Game (needs trust)", "label": "countdown on screen", "lua": "game.timer", "tmpl": "game.timer(60, \"Time left\")", "word": "CALL", "needs": "trusted", "words": "clock round time"},
	{"id": "g_score", "group": "Game (needs trust)", "label": "set score", "lua": "game.set_score", "tmpl": "game.set_score(p, 0)", "word": "CALL", "needs": "trusted", "words": "points player"},
	{"id": "g_team", "group": "Game (needs trust)", "label": "team score", "lua": "game.team_score", "tmpl": "game.team_score(1, 0)", "word": "CALL", "needs": "trusted", "words": "points teams"},
	{"id": "g_end", "group": "Game (needs trust)", "label": "end round", "lua": "game.end_round", "tmpl": "game.end_round(\"Round over\", \"Well played\", {})", "word": "CALL", "needs": "trusted", "words": "finish win"},
	{"id": "g_tp", "group": "Game (needs trust)", "label": "teleport", "lua": "game.teleport", "tmpl": "game.teleport(p, chip.x, chip.y + 2, chip.z, 0)", "word": "CALL", "needs": "trusted", "words": "move player send"},
	{"id": "g_damage", "group": "Game (needs trust)", "label": "damage", "lua": "game.damage", "tmpl": "game.damage(p, 10)", "word": "CALL", "needs": "trusted", "words": "hurt hit health"},
	{"id": "g_heal", "group": "Game (needs trust)", "label": "heal", "lua": "game.heal", "tmpl": "game.heal(p, 10)", "word": "CALL", "needs": "trusted", "words": "health restore"},
	{"id": "g_kill", "group": "Game (needs trust)", "label": "kill", "lua": "game.kill", "tmpl": "game.kill(p, \"script\")", "word": "CALL", "needs": "trusted", "words": "die eliminate"},
	{"id": "g_set_team", "group": "Game (needs trust)", "label": "set team", "lua": "game.set_team", "tmpl": "game.set_team(p, 1)", "word": "CALL", "needs": "trusted", "words": "join side"},
	{"id": "g_respawn", "group": "Game (needs trust)", "label": "respawn", "lua": "game.respawn", "tmpl": "game.respawn(p)", "word": "CALL", "needs": "trusted", "words": "revive spawn player"},
	{"id": "g_freeze", "group": "Game (needs trust)", "label": "freeze", "lua": "game.freeze", "tmpl": "game.freeze(p, true)", "word": "CALL", "needs": "trusted", "words": "hold still stop move"},
	{"id": "g_prop", "group": "Game (needs trust)", "label": "spawn prop", "lua": "game.spawn_prop", "tmpl": "game.spawn_prop(1, chip.x, chip.y + 2, chip.z, 0, false)", "word": "CALL", "needs": "trusted", "words": "create item object"},
	{"id": "g_block", "group": "Game (needs trust)", "label": "set block anywhere", "lua": "game.set_block", "tmpl": "game.set_block(chip.x, chip.y + 1, chip.z, \"stone\")", "word": "CALL", "needs": "trusted", "words": "build place world"},
	{"id": "g_explode", "group": "Game (needs trust)", "label": "explode", "lua": "game.explode", "tmpl": "game.explode(chip.x, chip.y + 3, chip.z, 3, 10)", "word": "CALL", "needs": "trusted", "words": "boom blast bomb"},
]

static func all() -> Array:
	var out: Array = []
	for r in ROWS:
		if not r.get("retired", false): out.append(r)
	return out

static func by_id(id: String) -> Dictionary:
	for r in ROWS:
		if r.id == id: return r
	return {}

## The rows that match what was typed: every typed word must start a word of the label, the Lua name or the search words.
static func search(q: String, trusted_only_last := true) -> Array:
	var words := q.strip_edges().to_lower().replace("_", " ").replace(".", " ").split(" ", false)
	var out: Array = []
	for r in all():
		var hay: String = (r.label + " " + r.lua + " " + r.group + " " + r.get("words", "")).to_lower()
		var hw := hay.replace(".", " ").replace("(", " ").replace(")", " ").replace(",", " ").replace("=", " ").replace("_", " ").split(" ", false)
		var ok := true
		for w in words:
			var hit := false
			for h in hw:
				if String(h).begins_with(w): hit = true; break
			if not hit: ok = false; break
		if ok: out.append(r)
	return out

static func _strip_defs(t: String) -> String:
	var rx := RegEx.new()
	rx.compile("function\\s+[A-Za-z_][A-Za-z0-9_.:]*")
	return rx.sub(t, "function", true)

## The first function name a template calls, for the test that every name exists ("game.announce", "timer", ...).
static func called_names(tmpl: String) -> Array:
	tmpl = _strip_defs(tmpl)
	var rx := RegEx.new()
	rx.compile("([A-Za-z_][A-Za-z0-9_]*(?:\\.[A-Za-z_][A-Za-z0-9_]*)*)\\s*\\(")
	var out: Array = []
	for m in rx.search_all(tmpl):
		var n: String = m.get_string(1)
		if n in ["function", "if", "while", "until", "for"]: continue
		if not out.has(n): out.append(n)
	return out
