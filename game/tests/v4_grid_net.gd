extends Node
## Keep The Lights On over the network: a dedicated server, two clients and a late client on the Bunker. The server starts the generator and cuts
## one cable; every client (the late one too) must show the same lit lamps, the same live rows and the same gap list as the server.
## Role by --role=server | client | late. Run through tests/v4_grid_net.sh.
var role := "server"
var _done := false
var _t := 0.0
var _stage := 0
var _stage_t := 0.0
var _fp_t := 0.0

func _ready() -> void:
	role = str(Config.args.get("role", "server"))
	get_tree().create_timer(float(Config.args.get("limit", 70))).timeout.connect(func(): _finish(false, "timeout (stage %d)" % _stage))
	if role != "server": Game.session_ended.connect(func(r: String): _finish(false, "session ended: " + r))

func _say(msg: String) -> void: print("[v4_gridnet:", role, "] ", msg)

func _finish(ok: bool, why: String) -> void:
	if _done: return
	_done = true
	_say(("PASS " if ok else "FAIL ") + why)
	get_tree().quit(0 if ok else 1)

func _physics_process(dt: float) -> void:
	_t += dt; _stage_t += dt; _fp_t += dt
	var w := Game.world
	if w == null or w.mode == null: return
	if role == "server": _server(w.mode, w)
	elif _fp_t > 2.0 and w.mode.get("variant_on") != null: _fp_t = 0.0; _say("FP " + _fingerprint(w))
	if role != "server" and _t > float(Config.args.get("report_at", 40)): _finish(true, "client done")

func _fingerprint(w: World) -> String:
	var st: Dictionary = w.mode.state() if role == "server" else Game.mode_state
	var el := w.sim.electric
	var lit := []
	for pr: Prop in w.props.props.values(): if pr.def_id == "gadget_lamp" and el.is_live(pr.pid): lit.append(pr.pid)
	lit.sort()
	var grid: Dictionary = (st.get("ls", {}) as Dictionary).get("grid", {})
	var gaps := []
	for g: Array in grid.get("gaps", []): gaps.append(g[0])
	gaps.sort()
	return "lit=%d:%d gaps=%s live_cells=%d gen=%s lamps_state=%s" % [lit.size(), hash(lit), str(gaps), el.live.size(), str(grid.get("gen", "?")), str(grid.get("lamps", "?"))]

func _server(m: Node, w: World) -> void:
	var ready := 0
	var late := false
	for p: PlayerInfo in Game.players.values():
		if p.ready: ready += 1
		if p.name == "Late" and p.ready: late = true
	if _stage == 0 and ready >= 2 and m.phase == GameMode.Phase.PLAY and m.sub == "intro":
		m.sub_t = 9999.0
		_stage = 1; _stage_t = 0.0
		_say("two clients are in, the intro is held")
	elif _stage == 1 and _stage_t > 1.0:
		var sw: Gadget = w.logic.gadgets[m._switch]
		w.logic.set_out(sw, "Out", 1.0)
		_stage = 2; _stage_t = 0.0
		_say("switch on")
	elif _stage == 2 and _stage_t > 3.0:
		var g: V4Grid = m.grid
		var first := -1
		for s: Dictionary in g.slots: if s.room == "mess" and s.up >= 0 and g.slots[s.up].room == "hall": first = s.idx
		w.props.damage(w.props.get_prop(g.slots[first].pid), 9999.0, 0)
		_stage = 3; _stage_t = 0.0
		_say("cable %d cut: generator %s, %d lamps lit" % [first, str(g.generator_on()), g.lamps_on()])
	elif _stage == 3 and late:
		_stage = 4; _stage_t = 0.0
	if _stage >= 3 and ready >= 3 and _fp_t > 2.0: _fp_t = 0.0; _say("FP " + _fingerprint(w))
	if _stage == 4 and _stage_t > 22.0: _finish(true, "server done")
