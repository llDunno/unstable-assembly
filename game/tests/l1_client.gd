extends Node
## L1 client for the real-network tests: joins, then waits until the mode state it receives shows what --expect says
## (comma list: twist ids, "gm" for a Game Master badge, "ballot", "night", "podium", "awards") and that the movement numbers
## match. Prints "[l1c] OK ..." and quits 0, or "[l1c] FAIL" after --limit seconds. --act=<action> makes it send a Game Master action
## once it sees itself as the GM; --vote=<n> votes in a ballot or the twist vote; --award-vote=<name> votes for the best build.
var _expect: Array = []
var _done := false
var _acted := false
var _t := 0.0
var _last_print := -1

func _ready() -> void:
	_expect = str(Config.args.get("expect", "")).split(",", false)
	get_tree().create_timer(float(Config.args.get("limit", 60))).timeout.connect(func(): _finish(false, "timeout, saw " + str(_seen())))

func _seen() -> Dictionary:
	var mx: Dictionary = Game.mode_state.get("mx", {})
	return {"mut": mx.get("mut", []), "mods": [PMsg.gravity_scale, PMsg.jump_scale, PMsg.speed_scale, PMsg.grip_scale], "gm": mx.get("gm", {}).get("name", ""),
		"ballot": mx.has("ballot"), "night": mx.get("night", {}).get("round", 0), "final": mx.get("night", {}).get("final", false), "awards": mx.get("awards", {}).get("lines", []),
		"mode": Game.mode_id, "phase": Game.mode_state.get("phase", -1), "twists": Game.mode_state.get("vote", {}).get("mutators", {}).get("options", []).size()}

func _finish(ok: bool, what: String) -> void:
	if _done: return
	_done = true
	print("[l1c] ", "OK " if ok else "FAIL ", what)
	if ok and Config.args.has("stay"): return
	get_tree().quit(0 if ok else 1)

var _was_in := false

func _physics_process(dt: float) -> void:
	_t += dt
	if _was_in and not Net.active:   # the server is gone: leave the way a player would
		if not _done: print("[l1c] FAIL the server ended first, saw ", _seen())
		get_tree().quit(0 if _done else 1)
		return
	if Net.active and Game.world != null: _was_in = true
	if Game.world == null or Game.me() == null: return
	var s := _seen()
	var mx: Dictionary = Game.mode_state.get("mx", {})
	if Config.args.has("act") and not _acted and mx.get("gm", {}).get("peer", 0) == Net.my_id():
		_acted = true
		Net.to_server(MxMsg.GM_ACT, [str(Config.args.act), "Hello from the Game Master"])
	if Config.args.has("vote") and mx.has("ballot") and not Config.args.has("voted"):
		Config.args["voted"] = true
		Net.to_server(MxMsg.BALLOT_VOTE, [int(Config.args.vote)])
	if Config.args.has("twist") and s.twists > 0 and not Config.args.has("twisted"):
		Config.args["twisted"] = true
		Net.to_server(MxMsg.MUT_VOTE, [int(Config.args.twist)])
	if int(_t) % 5 == 0 and int(_t) != _last_print: _last_print = int(_t); print("[l1c] t=", int(_t), " ", s)
	if Config.args.has("avote") and mx.get("awards", {}).get("voting", false) and not Config.args.has("avoted"):
		for p: PlayerInfo in Game.players.values():
			if p.name == str(Config.args.avote): Config.args["avoted"] = true; Net.to_server(MxMsg.AWARD_VOTE, [p.id])
	if _expect.is_empty(): return
	var ok := true
	for e: String in _expect:
		match e:
			"low_gravity": ok = ok and "low_gravity" in s.mut and is_equal_approx(PMsg.gravity_scale, 0.4)
			"no_jumping": ok = ok and "no_jumping" in s.mut and PMsg.jump_scale == 0.0
			"double_speed": ok = ok and "double_speed" in s.mut and is_equal_approx(PMsg.speed_scale, 2.0)
			"slippery": ok = ok and "slippery" in s.mut and PMsg.grip_scale < 0.2
			"gm": ok = ok and s.gm != ""
			"ballot": ok = ok and s.ballot
			"night": ok = ok and s.night > 0
			"podium": ok = ok and s.final
			"awards": ok = ok and not s.awards.is_empty()
			"none": ok = ok and s.mut.is_empty() and PMsg.gravity_scale == 1.0
			_: ok = ok and e in s.mut
	if ok: _finish(true, str(s))
