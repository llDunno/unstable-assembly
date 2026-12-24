extends Node
## The Base Turns On You over the network: a dedicated server with three real clients and a late one on the Bunker. The console panel opens only for the
## saboteur; lights out, a locked door and armed turrets are seen identically by every client (the late joiner too).
## Role by --role=server | client | late. Run through tests/v4_base_net.sh.
var role := "server"
var _done := false
var _t := 0.0
var _stage := 0
var _stage_t := 0.0
var _fp_t := 0.0
var _opened := false
var _sent := false
var _walked := false
var _away := false
var _walk_t := 0.0

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(float(Config.args.get("limit", 85))).timeout.connect(func(): _finish(false, "timeout (stage %d)" % _stage))
	if role != "server": Game.session_ended.connect(func(r: String): _finish(false, "session ended: " + r))

func _say(msg: String) -> void: print("[v4_basenet:", role, "] ", msg)

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	_say(("PASS " if ok else "FAIL ") + why)
	get_tree().quit(0 if ok else 1)

func _fingerprint(w: World, st: Dictionary) -> String:
	var el := w.sim.electric
	var lit := 0
	for pr: Prop in w.props.props.values(): if pr.def_id == "gadget_lamp" and el.is_live(pr.pid): lit += 1
	var grid: Dictionary = (st.get("tc", {}) as Dictionary).get("grid", {})
	var locked := 0
	for d: Dictionary in w.map.layout().doors: if w.voxels.get_block(d.lo) != 0: locked += 1
	return "lit=%d breaker=%s armed=%s locked_doors=%d turrets=%d" % [lit, str(grid.get("breaker", "?")), str(grid.get("armed", "?")), locked, (grid.get("turrets", []) as Array).size()]

func _physics_process(dt: float) -> void:
	_t += dt; _stage_t += dt; _fp_t += dt
	var w := Game.world
	if w == null or w.mode == null: return
	if role == "server": _server(w.mode, w)
	else: _client(w.mode, w)

func _client(m: Node, w: World) -> void:
	var view := w.find_child("V4BaseView", true, false)
	var me := Game.me()
	if view != null and me != null and m.get("my_role") == "saboteur" and not _opened and view.get("_console") != Vector3.ZERO:
		me.position = (view.get("_console") as Vector3) + Vector3(-1.0, 0.1, -1.0)   # this headless client has no body: its player stands at the console
	elif view != null and me != null and _opened and not _away:
		if not _walked: _walked = true; me.position = (view.get("_console") as Vector3) + Vector3(30.0, 0.0, 0.0); _walk_t = _t
		elif not view.get("_open"): _away = true; _say("CONSOLE_CLOSED_FAR in %.1f s" % (_t - _walk_t))
	if view != null and view.get("_open") and not _opened:
		_opened = true
		_say("CONSOLE_OPEN my role %s" % str(m.get("my_role")))
	if _fp_t > 2.0 and m.get("my_role") != null:
		_fp_t = 0.0
		_say("FP " + _fingerprint(w, Game.mode_state))
	if _t > float(Config.args.get("report_at", 50)): _finish(true, "client done")

func _server(m: Node, w: World) -> void:
	var ready := 0
	var late := false
	for p: PlayerInfo in Game.players.values():
		if p.ready: ready += 1
		if p.name == "Late" and p.ready: late = true
	var b: V4Base = m.base
	if _stage == 0 and ready >= 3 and m.phase == GameMode.Phase.PLAY and m.get("inspector_id") != null and m.role_of(Game.players.values()[0]) != "":
		_stage = 1; _stage_t = 0.0
		var sab: PlayerInfo = null
		for p: PlayerInfo in m.members(): if m.role_of(p) == "saboteur": sab = p
		_say("round on, saboteur is %s" % (sab.name if sab != null else "?"))
		if sab != null: w.players.teleport(sab, Transform3D(Basis(), b.console_at + Vector3(-1.0, 0.1, -1.0)))   # the client panel closes when its player walks away from the console
	elif _stage == 1 and _stage_t > 0.8 and not _sent:
		_sent = true
		for p: PlayerInfo in m.members(): if m.role_of(p) == "saboteur": b.send_console(p)
	elif _stage == 1 and _stage_t > 2.0:
		var sab2: PlayerInfo = null
		for p: PlayerInfo in m.members(): if m.role_of(p) == "saboteur": sab2 = p
		sab2.position = b.console_at
		b.last_act = -99.0
		b._run("lights"); b._run("doors")
		_stage = 2; _stage_t = 0.0
		_say("lights out and doors locked")
	elif _stage == 2 and late:
		_stage = 3; _stage_t = 0.0
	if _stage >= 2 and ready >= 4 and _fp_t > 2.0:
		_fp_t = 0.0
		var st: Dictionary = m.state()
		_say("FP " + _fingerprint(w, st))
	if _stage == 3 and _stage_t > 24.0: _finish(true, "server done")
	elif _stage == 2 or _stage == 3:
		b.until["lights"] = b.clock + 9999.0   # the effects hold until the test is over
		b.until["doors"] = b.clock + 9999.0
