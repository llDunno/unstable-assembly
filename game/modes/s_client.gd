class_name SClient
extends Node
## OWNER S. The client half of Slipstream: attaches the surf driver to the local player, sends events and record logs to the
## server, keeps personal bests and ghosts, runs the HUD, the speed effects, practice mode and spectating.
const KEYS := {"surf_restart": KEY_R, "surf_practice": KEY_P, "surf_save": KEY_X, "surf_load": KEY_Z, "surf_ghosts": KEY_G,
	"surf_spectate": KEY_F, "surf_next": KEY_N, "surf_prev": KEY_B}
const PB_PATH := "user://surf_pb.cfg"
const GHOST_DIR := "user://surf_ghosts/"

var mode: RoundMode
var course: SCourse
var driver: SurfDriver
var hud: SHud
var fx: SFx
var ghosts: SGhosts
var goal: GoalMark                  ## wave 8: the gate of the stage, on the screen
var guide: SGuide                   ## wave 8: chevrons over the path of a stage that has no personal best yet
var accent := Color(0.3, 0.8, 1.0)
var info := {}
var pb := {"map": 0, "stages": []}
var rec := {}                       ## stage -> {ticks, name, log}
var verified := 0                   ## results accepted by the server this session (tests read it)
var rejected := 0
var last_result := {}
var started_at := 0                 ## msec of the last start of a run (the clock pops for a moment)
var _spec := 0
var _spec_speed := 0.0
var _spec_prev := Vector3.ZERO
var _own_logs := {}                 ## stage -> packed log of the personal best (ghost)
var _prev := {}                     ## stage -> the best time before this run's (the split of a stage you just beat is against that, not against itself)

static func ensure_input() -> void:
	for a: String in KEYS: InputSetup.bind_key(a, int(Config.setting("bind_" + a, KEYS[a])))
	InputSetup.bind_key("surf_restart", int(Config.setting("bind_surf_restart", KEY_R)))
	if InputMap.has_action("surf_restart_map"): InputMap.action_erase_events("surf_restart_map")
	else: InputMap.add_action("surf_restart_map")
	var e := InputEventKey.new(); e.physical_keycode = KEY_R; e.shift_pressed = true; InputMap.action_add_event("surf_restart_map", e)

func _ready() -> void:
	process_priority = 101
	course = mode.course
	accent = course.accent
	ensure_input()
	Net.on_client(SurfMsg.INFO, _cl_info)
	Net.on_client(SurfMsg.REC, _cl_rec)
	var layer := CanvasLayer.new(); layer.layer = 9; layer.name = "SurfHud"
	guide = SGuide.new(); guide.client = self; layer.add_child(guide)   # the arrows under the goal mark, both under the panels of the hud
	goal = GoalMark.new(); layer.add_child(goal)   # under the panels of the hud, over the world
	hud = SHud.new(); hud.client = self; layer.add_child(hud); add_child(layer)
	fx = SFx.new(); fx.client = self; add_child(fx)
	ghosts = SGhosts.new(); ghosts.course = course; add_child(ghosts)
	_load_pb()
	mode.world.players.local_spawned.connect(_on_spawn)

func local() -> LocalController: return mode.world.players.local

func spectating() -> bool: return _spec != 0
func spec_speed() -> float: return _spec_speed
func spec_name() -> String:
	var p: PlayerInfo = Game.players.get(_spec)
	return p.name if p != null else ""

func pb_stage(i: int) -> int: return int(pb.stages[i]) if i < pb.stages.size() else 0
## What the split of stage i is measured against in this run: the best before it, else the record.
func split_ref(i: int) -> int:
	if _prev.has(i): return int(_prev[i])
	return pb_stage(i) if pb_stage(i) > 0 else int(stage_wr(i)[0])
func stage_wr(i: int) -> Array:
	var a: Array = info.get("wr_stages", [])
	return a[i] if i < a.size() else [0, ""]

# --- spawn ---------------------------------------------------------------------------------
func _on_spawn() -> void:
	var c := local()
	if c == null: return
	if driver == null:
		driver = SurfDriver.new(course)
		driver.event.connect(_on_event)
	var stage := course.stage_at(c.global_position)
	driver.sim.reset_run(stage)
	driver.reset_logs(); driver.expect_corr = 0
	driver.hold = false
	c.surf = driver
	c.yaw = course.start_xf(stage).basis.get_euler().y
	c.third = false
	_spec = 0
	_begin_ghosts(stage)

# --- events from the simulation ----------------------------------------------------------------
func _send(kind: int, stage: int, idx: int, pos: Vector3, expect := true) -> void:
	if expect: driver.sent_event()
	Net.to_server(SurfMsg.EVENT, [kind, stage, idx, pos])

func _on_event(e: Dictionary) -> void:
	var c := local()
	if c == null: return
	var sim := driver.sim
	match e.k:
		SSim.START:
			if e.stage == 0 and sim.map_ticks <= 1: Sfx.play("countdown", null, 1.0, 1.6); started_at = Time.get_ticks_msec()   # the run begins: a high beep and the clock pops
			else: Sfx.play("click")
		SSim.GATE:
			_send(SurfMsg.E_GATE, e.stage, 0, c.global_position)
			_stage_done(e.stage, e.stage_ticks)
			_teleported(c); _begin_ghosts(sim.stage)
		SSim.FINISH:
			_send(SurfMsg.E_FINISH, e.stage, 0, c.global_position, false)
			_stage_done(e.stage, e.stage_ticks)
			_map_done(e.map_ticks, sim.st.pos)
		SSim.FALL:
			_send(SurfMsg.E_FALL, e.stage, e.cp, c.global_position)
			_teleported(c)
			if e.reset: _begin_ghosts(e.stage)
			Sfx.play("error")
		SSim.RESTART_STAGE:
			_prev.erase(e.stage)
			_send(SurfMsg.E_RESTART_STAGE, e.stage, 0, c.global_position)
			_teleported(c); _begin_ghosts(e.stage)
		SSim.RESTART_MAP:
			_prev.clear()
			_send(SurfMsg.E_RESTART_MAP, 0, 0, c.global_position)
			_teleported(c); _begin_ghosts(0)
			c.yaw = course.start_xf(0).basis.get_euler().y

## The body jumped: do not smear the camera across the map.
func _teleported(c: LocalController) -> void:
	c._prev = driver.sim.st.pos; c._cur = driver.sim.st.pos

# --- times, personal bests, submissions -----------------------------------------------------------------
func _stage_done(stage: int, ticks: int) -> void:
	var best := pb_stage(stage)
	_prev[stage] = best if best > 0 else int(stage_wr(stage)[0])
	var better := best == 0 or ticks < best
	var txt := "Stage %d  %s" % [stage + 1, SHud.fmt(ticks)]
	if better:
		if best > 0: txt += "   %s" % SHud.fmt(ticks - best, true)
		else: txt += "   first time"
	elif best > 0: txt += "   %s" % SHud.fmt(ticks - best, true)
	hud.toast(txt, Color(0.5, 1.0, 0.7) if better else Color(1, 1, 1, 0.9), 3.5)
	Sfx.play("coin"); Sfx.hush("coin", 0.5)   # the server's own coin for this gate is the same sound
	if driver.practice or driver.tainted or not better: return
	_set_pb_stage(stage, ticks, driver.stage_log)
	_submit(1, stage, ticks, driver.sim.st.pos, driver.stage_log)

func _map_done(ticks: int, pos: Vector3) -> void:
	var best: bool = not driver.practice and not driver.tainted and (pb.map == 0 or ticks < pb.map)
	hud.toast("FINISHED  %s%s" % [SHud.fmt(ticks), "   new personal best" if best else ("   %s" % SHud.fmt(ticks - pb.map, true) if pb.map > 0 and not driver.practice else "")], Color(0.5, 1.0, 0.7) if best else Color(1.0, 0.9, 0.5), 5.0)   # one line: the time and how it compares
	Sfx.play("round_win")
	if driver.practice or driver.tainted: return
	if best:
		pb.map = ticks; _save_pb()
		_submit(0, 0, ticks, pos, driver.map_log)

func _submit(kind: int, stage: int, ticks: int, pos: Vector3, lg: PackedByteArray) -> void:
	if lg.is_empty() or lg.size() > SLog.MAX_BYTES: return
	var bytes := SLog.pack(lg)
	var total := ceili(bytes.size() / float(SlipstreamConst.CHUNK))
	for i in total:
		Net.to_server(SurfMsg.SUBMIT, [kind, stage, i, total, ticks, pos, bytes.slice(i * SlipstreamConst.CHUNK, (i + 1) * SlipstreamConst.CHUNK)])

func _set_pb_stage(stage: int, ticks: int, lg: PackedByteArray) -> void:
	while pb.stages.size() <= stage: pb.stages.append(0)
	pb.stages[stage] = ticks
	_own_logs[stage] = SLog.pack(lg)
	_save_pb()
	if not Config.args.has("no-save"):
		DirAccess.make_dir_recursive_absolute(GHOST_DIR)
		var f := FileAccess.open(_ghost_path(stage), FileAccess.WRITE)
		if f: f.store_buffer(_own_logs[stage])

func _ghost_path(stage: int) -> String:
	return GHOST_DIR + course.name.validate_filename().replace(" ", "_") + "_s%d.bin" % stage

func _load_pb() -> void:
	if Config.args.has("no-save"): return
	var cf := ConfigFile.new()
	if cf.load(PB_PATH) != OK: return
	pb.map = int(cf.get_value(course.name, "map", 0))
	for i in course.stage_count():
		pb.stages.append(int(cf.get_value(course.name, "s%d" % i, 0)))
		var path := _ghost_path(i)
		if FileAccess.file_exists(path): _own_logs[i] = FileAccess.get_file_as_bytes(path)

func _save_pb() -> void:
	if Config.args.has("no-save"): return
	var cf := ConfigFile.new()
	cf.load(PB_PATH)
	cf.set_value(course.name, "map", pb.map)
	for i in pb.stages.size(): cf.set_value(course.name, "s%d" % i, pb.stages[i])
	cf.save(PB_PATH)

# --- messages from the server ---------------------------------------------------------------------------------
func _cl_info(d: Array) -> void:
	var m: Dictionary = d[0]
	if m.has("result"):
		last_result = m.result
		if m.result.ok:
			verified += 1
			# no message for an accepted time: the stage or finish line above has the time and the mode announces a server record to everybody ("New record: ..."),
			# so the same event was said three times, over the speed readout (a refusal below is still said)
		else:
			rejected += 1
			hud.toast("Run not accepted: %s" % m.result.why, Color(1.0, 0.55, 0.5), 5.0)
		return
	info = m
	var spb: Dictionary = m.get("pb", {})
	if int(spb.get("map", 0)) > 0 and (pb.map == 0 or int(spb.map) < pb.map): pb.map = int(spb.map)
	for i in (spb.get("stages", []) as Array).size():
		if int(spb.stages[i]) > 0 and (pb_stage(i) == 0): _set_pb_stage_ticks_only(i, int(spb.stages[i]))

func _set_pb_stage_ticks_only(stage: int, ticks: int) -> void:
	while pb.stages.size() <= stage: pb.stages.append(0)
	pb.stages[stage] = ticks

func _cl_rec(d: Array) -> void:
	rec[int(d[0])] = {"ticks": int(d[1]), "name": d[2], "log": SLog.unpack(d[3])}
	if driver != null and int(d[0]) == driver.sim.stage and driver.sim.attempt_ticks < 30: _begin_ghosts(driver.sim.stage)

# --- ghosts -----------------------------------------------------------------------------------------------------
func _begin_ghosts(stage: int) -> void:
	var logs := []
	if _own_logs.has(stage): logs.append({"log": SLog.unpack(_own_logs[stage]), "color": Color(0.35, 0.85, 1.0), "name": "BEST", "ticks": pb_stage(stage)})
	if rec.has(stage):
		var r: Dictionary = rec[stage]
		if r.ticks < pb_stage(stage) or pb_stage(stage) == 0 or not _own_logs.has(stage):
			logs.append({"log": r.log, "color": Color(1.0, 0.8, 0.3), "name": "REC " + str(r.name), "ticks": r.ticks})
	ghosts.begin(stage, logs)

func _physics_process(_dt: float) -> void:
	if driver == null: return
	ghosts.sync_to(driver.sim.attempt_ticks)

# --- input: practice, ghosts, spectating ---------------------------------------------------------------------
func _unhandled_input(e: InputEvent) -> void:
	if driver == null or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or not (e is InputEventKey or e is InputEventMouseButton): return
	var c := local()
	if c == null: return
	if e.is_action_pressed("surf_practice", false, true): _toggle_practice(c)
	elif e.is_action_pressed("surf_ghosts", false, true):
		ghosts.visible_on = not ghosts.visible_on; hud.toast("Ghosts " + ("on" if ghosts.visible_on else "off"), Color(1, 1, 1, 0.8), 1.5)
	elif e.is_action_pressed("surf_spectate", false, true): _spectate_next()
	elif spectating() and (e.is_action_pressed("surf_restart", false, true) or e.is_action_pressed("jump", false, true)): _stop_spectate()
	elif driver.practice:
		if e.is_action_pressed("surf_save", false, true): driver.save_spot(c); hud.toast("Position %d saved" % driver.saves.size(), Color(1.0, 0.85, 0.4), 1.5)
		elif e.is_action_pressed("surf_load", false, true): load_spot(c)
		elif e.is_action_pressed("surf_next", false, true): jump_stage(c, driver.sim.stage + 1)
		elif e.is_action_pressed("surf_prev", false, true): jump_stage(c, driver.sim.stage - 1)

func _toggle_practice(c: LocalController) -> void:
	set_practice(c, not driver.practice)

func set_practice(c: LocalController, on: bool) -> void:
	driver.set_practice(on, c)
	Net.to_server(SurfMsg.CTRL, [SurfMsg.C_PRACTICE, 1 if on else 0])
	if on: hud.toast("Practice: times are not recorded", Color(1.0, 0.85, 0.4), 3.0)
	else:
		_teleported(c); _begin_ghosts(0)
		_send(SurfMsg.E_RESTART_MAP, 0, 0, c.global_position)
		hud.toast("Back to racing", Color(0.6, 0.95, 1.0), 2.0)

func load_spot(c: LocalController) -> void:
	if not driver.load_spot(c): hud.toast("No saved position yet: press %s to save one" % KeyNames.action("surf_save"), Color(1, 0.6, 0.5), 2.0); return
	_teleported(c)
	_send(SurfMsg.E_PRACTICE_LOAD, driver.sim.stage, 0, driver.sim.st.pos)

func jump_stage(c: LocalController, stage: int) -> void:
	stage = clampi(stage, 0, course.stage_count() - 1)
	driver.sim.reset_run(stage)
	c.global_position = driver.sim.st.pos; c.velocity = Vector3.ZERO
	c.yaw = course.start_xf(stage).basis.get_euler().y
	_teleported(c); _begin_ghosts(stage)
	_send(SurfMsg.E_PRACTICE_LOAD, stage, 0, driver.sim.st.pos)

func _spectate_next() -> void:
	var others: Array = Game.players.values().filter(func(p: PlayerInfo): return p.id != Net.my_id() and p.ready and p.alive)
	if others.is_empty():
		hud.toast("Nobody to watch", Color(1, 1, 1, 0.7), 2.0); _stop_spectate(); return
	others.sort_custom(func(a: PlayerInfo, b: PlayerInfo): return a.id < b.id)
	var next: PlayerInfo = others[0]
	var found := false
	for p: PlayerInfo in others:
		if found: next = p; found = false; break
		if p.id == _spec: found = true
	if found: _stop_spectate(); return   # cycled past the last runner
	spectate(next.id)

func spectate(peer: int) -> void:
	_spec = peer
	driver.hold = true

func _stop_spectate() -> void:
	_spec = 0
	if driver != null: driver.hold = false

## The goal mark over the gate of the stage being run, and the chevrons of the line to follow while the stage has no personal best.
func _marks() -> void:
	var d := driver
	var on := d != null and not spectating() and not d.sim.finished and Game.me() != null
	goal.on = on
	if on:
		goal.target = course.stages[d.sim.stage].gate.p
		goal.word = "Gate" if d.sim.stage < course.stage_count() - 1 else "Finish"
	guide.on = on and pb_stage(d.sim.stage) == 0

## Runners that share the start pad stand where your eyes are: their head would fill the view, so a runner whose head is within this of the camera is not drawn.
const HEAD_CLEAR := 1.2

func _clear_heads() -> void:
	var c := local()
	if c == null or c.cam == null: return
	for id: int in Game.players:
		var r := mode.world.players.node_of(id) as RemotePlayer
		if r != null and r.avatar != null: r.avatar.visible = c.cam.global_position.distance_to(r.global_position + Vector3(0, 1.6, 0)) > HEAD_CLEAR

func _process(dt: float) -> void:
	_clear_heads()
	_marks()
	if _spec == 0: return
	var n: Node3D = mode.world.players.node_of(_spec)
	var c := local()
	if n == null or c == null or not Game.players.has(_spec): _stop_spectate(); return
	var r := n as RemotePlayer
	var pos: Vector3 = r.pos if r != null else n.global_position
	_spec_speed = lerpf(_spec_speed, (r.vel.length() if r != null else 0.0), minf(dt * 8.0, 1.0))
	var yaw: float = r.yaw if r != null else 0.0
	var back := Basis(Vector3.UP, yaw) * Vector3(0, 0, 1)
	var from := pos + Vector3(0, 1.6, 0) + back * 4.2 + Vector3(0, 1.2, 0)
	var xf := Transform3D(Basis.looking_at((pos + Vector3(0, 1.2, 0)) - from, Vector3.UP), from)
	c.cam.global_transform = xf
