extends Node
## Soak test: a dedicated server and several bots that use every client request at random.
## Run through tests/int_soak.sh. The server reports tick time and memory and fails when it is too slow;
## bots compare their world and prop table with the server at the end.
## The comparison is quiescent: at `dur` the server tells every bot to stop (repeatedly, so late joiners hear it too),
## waits until nobody has edited for QUIET seconds and the session has not changed, and only then takes its hash.
## A bot's own clock must never decide when the editing ends: bots become ready at different times.
var DUMP := "res://../scratch/soak_server_%s.vox" % _port()   # the server's blocks (one file per port, runs may be parallel), so a bot that differs can say where
const REPORT := 139   # test-only message: server -> bot [content hash, prop count, session number]
const STOP := 137     # test-only message: server -> bot, stop editing
const QUIET := 8.0
const EDIT_QUIET := 2.0   ## the server takes its hash only after this long without a block change of its own (zombies tearing boards, debris, scripts)
const EDIT_CAP := 40.0    ## ...but no later than this long after the quiet time: then it says so
var _stop := false
var _sess_t := 0.0
var _sess := 0
var dur := 45.0
var chaos := false   ## --chaos: the bots carry the fire starter, the bucket, sand, planks and a blaster and use them all the time
var hist_on := false   ## --hist (or chaos): every block change is written down per cell, the server's into scratch/soak_writes_<port>.txt, a bot prints its own for a cell that differs
var t := 0.0
var _edits := 0   ## server: block changes in the session that is compared (0 = the comparison proves nothing)
var _last_edit := 0.0   ## server: the time of the last block change in the world
var _late: Array[Vector3i] = []   ## server: cells changed after the hash was taken (a bot that differs there has the newer block)
var _ticks := PackedFloat32Array()
var _act := 0.0
var _mem0 := 0.0
var _end := false
var _prof: Node = null   ## --prof: who uses the time of a tick (tests/tick_prof.gd)
var _bw := ""
var _act_sum := 0.0      ## the physics server's awake bodies and contact pairs, summed over the measured ticks (mean in the report)
var _pair_sum := 0.0
var _step_us := PackedFloat32Array()   ## the real time between the starts of two physics ticks of this server, in ms (a tick that ran late shows here)
var _last_us := 0
var rng := RandomNumberGenerator.new()

## The port of this run (the server's own, or the one a bot dials), so parallel runs keep their files apart.
func _port() -> String:
	if Config.args.has("port"): return str(Config.args.port)
	return str(Config.args.get("connect", ":0")).get_slice(":", 1)

func _ready() -> void:
	dur = float(Config.args.get("dur", 45))
	chaos = Config.args.has("chaos"); hist_on = chaos or Config.args.has("hist")
	rng.seed = hash(Game.player_name())
	Net.on_client(REPORT, _cl_report)
	Net.on_client(STOP, func(_d: Array) -> void: _stop = true)
	Game.session_ended.connect(func(r): if not _end: _finish(false, "session ended: " + r))

func _physics_process(dt: float) -> void:
	if Config.is_dedicated(): _server(dt)
	elif Game.me() != null and Game.me().ready: _bot(dt)

var _hist := {}   ## chaos runs: cell -> the last writes the server made there

## Every block change of the server's world: remembers when it was, and (with --hist) what it was.
func _on_edit(c: Vector3i, old: int, new: int, by: int) -> void:
	_last_edit = t; _edits += 1
	if _end: _late.append(c)
	if hist_on: _log_write(c, old, new, by)

func _log_write(c: Vector3i, old: int, new: int, by: int) -> void:
	var h: Array = _hist.get_or_add(c, [])
	h.append("%.2f %s>%s by %d" % [t, Registry.block(old).name, Registry.block(new).name, by])
	if h.size() > 8: h.pop_front()

func _server(dt: float) -> void:
	if Game.players.is_empty(): return
	if not Game.world.voxels.block_changed.is_connected(_on_edit): Game.world.voxels.block_changed.connect(_on_edit)
	t += dt
	if Game.session_number() != _sess: _sess = Game.session_number(); _sess_t = t; _edits = 0    # a round change restarts the quiet time
	if t < 8.0:
		_mem0 = OS.get_static_memory_usage() / 1048576.0
		_bytes(true)
		return
	if Config.args.has("freeze_all") and Engine.get_physics_frames() % 30 == 0:   # EXPERIMENT: what does the physics of the props cost?
		for pr: Prop in Game.world.props.props.values(): if not pr.freeze: pr.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC; pr.freeze = true
	if Config.args.has("no_chips") and Engine.get_physics_frames() % 60 == 0:
		for g: Gadget in Game.world.logic.gadgets.values(): if g.kind == "chip" and g.state == Gadget.S_RUN: Game.world.logic.stop_chip(g)
	if _prof == null and Config.args.has("prof"): _prof = preload("res://tests/tick_prof.gd").new(); add_child(_prof)
	if Config.args.has("hudchip") and not _hud_done: _hud_chip()
	if not _end:
		_ticks.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0 + Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		if Config.args.has("trace") and Engine.get_physics_frames() % 60 == 0:
			var awake := 0
			for pr: Prop in Game.world.props.props.values(): if not pr.sleeping and not pr.freeze: awake += 1
			print("[trace] t %.0f engine max-of-second %.1f ms (physics %.1f + process %.1f); awake props %d of %d; chips %d" % [t, _ticks[-1], Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, awake, Game.world.props.props.size(), Game.world.logic.gadgets.size()])
		_act_sum += Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS); _pair_sum += Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS)
		var now := Time.get_ticks_usec()
		if _last_us > 0: _step_us.append(float(now - _last_us) / 1000.0)
		_last_us = now
	if t > dur and _bw == "":   # the bytes of the active phase only, before the quiet one
		var sent_recv := _bytes(false)
		var secs := dur - 8.0
		_bw = "[soak] sim at the end of the active phase: %s\n" % Game.world.sim.load_text()
		_bw += "[soak] bandwidth: server sends %.1f KB/s in total (%.2f KB/s per player), receives %.1f KB/s" % [sent_recv.x / 1024.0 / secs, sent_recv.x / 1024.0 / secs / maxi(1, Game.players.size()), sent_recv.y / 1024.0 / secs]
	if t > dur and Engine.get_physics_frames() % 30 == 0:
		for id in Net.peers(): Net.send(id, STOP, [])
	if t > dur + 3.0 and not Game.world.sim.frozen: Game.world.sim.set_frozen(true, "soak")   # sand, water and fire have to stand still for the comparison
	if t > dur + 3.0 and Game.world.npcs.process_mode != Node.PROCESS_MODE_DISABLED: Game.world.npcs.process_mode = Node.PROCESS_MODE_DISABLED   # zombies tear boards on their own: they stand still for the comparison too
	var settled := t - _last_edit > EDIT_QUIET or t > dur + QUIET + EDIT_CAP
	if t > dur + QUIET and t - _sess_t > QUIET and settled and not _end:
		_end = true
		if t - _last_edit <= EDIT_QUIET: print("[soak] WARNING the world was still changing when the hash was taken (last change %.1f s ago)" % (t - _last_edit))
		print("[soak] block changes in the compared session: %d%s" % [_edits, "" if _edits > 0 else "  WARNING nothing changed, equal blocks prove nothing"])
		Game.world.voxels.save_to(DUMP)
		if hist_on:
			var f := FileAccess.open("res://../scratch/soak_writes_%s.txt" % _port(), FileAccess.WRITE)
			for c: Vector3i in _hist: f.store_line("%s: %s" % [c, " | ".join(_hist[c])])
		for id in Net.peers(): Net.send(id, REPORT, [Game.world.voxels.content_hash(), Game.world.props.props.size(), Game.session_number(), _column_hashes()])
		_ticks.sort()
		var p95 := _ticks[int(_ticks.size() * 0.95)]; var p99 := _ticks[int(_ticks.size() * 0.99)]
		var mem := OS.get_static_memory_usage() / 1048576.0
		print(_bw)
		if _prof != null: _prof.report()
		_step_us.sort()
		var n := maxi(1, _ticks.size())
		if not _step_us.is_empty(): print("[soak] real time between ticks (what a player feels): p50 %.1f ms, p95 %.1f ms, p99 %.1f ms; engine mean of per-second maxima %.1f ms; awake bodies %.0f, contact pairs %.0f (means)" % [_step_us[_step_us.size() / 2], _step_us[int(_step_us.size() * 0.95)], _step_us[int(_step_us.size() * 0.99)], _mean(_ticks), _act_sum / n, _pair_sum / n])
		print("[soak] tick p50 %.1f ms, p95 %.1f ms, p99 %.1f ms; memory %.0f -> %.0f MB; props %d; players %d" % [_ticks[_ticks.size() / 2], p95, p99, _mem0, mem, Game.world.props.props.size(), Game.players.size()])
		await get_tree().create_timer(4.0).timeout
		if not _late.is_empty(): print("[soak] the server changed %d block(s) after its hash, first at %s: a bot that differs there is not a lost broadcast" % [_late.size(), _late[0]])
		_finish(p95 < 16.6, "server p95 %.1f ms" % p95)

## --hudchip: a trusted chip whose panel for everybody (a bar, a timer and four texts) and game.hud lines change on every one of its 20 ticks a second:
## what a round cartridge does to the server's tick time with every bot watching (docs/plans/SCRIPT_UI.md section 9).
const HUD_CART := """
local n = 0
local hud = ui.panel("round", {title = "Soak", slot = "right", to = "all"})
hud:timer("left", 180, {label = "Time"})
hud:bar("team", 0.4, {label = "Basket", color = "green", text = "0"})
for i = 1, 4 do hud:text("t" .. i, "") end
function on_tick(dt)
  n = n + 1
  hud:set("team", (n % 100) / 100)
  for i = 1, 4 do hud:set("t" .. i, "Line " .. i .. ": " .. (n * i)) end
  game.hud("score", "Score " .. n)
end
"""
var _hud_done := false
func _hud_chip() -> void:
	_hud_done = true
	Game.world.factory.pause_unwatched = false
	var pr := Game.world.props.spawn("gadget_chip", Transform3D(Basis(), Vector3(0, 6, 0)), 0, true)
	var g: Gadget = Game.world.logic.gadgets[pr.pid]
	g.scratch["cart_trust"] = true; g.author_name = "Soak"
	print("[soak] hud chip uploaded: '%s'" % Game.world.logic.upload_code(g, HUD_CART))

func _mean(a: PackedFloat32Array) -> float:
	var s := 0.0
	for v in a: s += v
	return s / maxf(1.0, float(a.size()))

## The bytes the server's ENet host sent and received since the last call (x sent, y received).
func _bytes(reset: bool) -> Vector2:
	var peer := Net.multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer == null or peer.host == null: return Vector2.ZERO
	var out := Vector2(peer.host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA), peer.host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA))
	return Vector2.ZERO if reset else out

func _bot(dt: float) -> void:
	t += dt; _act -= dt
	var w := Game.world; var l = w.players.local
	if hist_on and w != null and not w.voxels.block_changed.is_connected(_log_write): w.voxels.block_changed.connect(_log_write)
	if l == null: return
	if _stop:    # quiet phase before the comparison
		l.bot = {"move": Vector2.ZERO, "primary": false, "secondary": false, "jump": false}
		return
	if _act > 0.0: return
	_act = rng.randf_range(0.15, 0.5)
	if chaos:
		_chaos(l)
		return
	l.bot = {"move": Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)), "yaw": rng.randf_range(-PI, PI), "pitch": rng.randf_range(-0.7, 0.2),
		"primary": rng.randf() < 0.4, "secondary": rng.randf() < 0.2, "jump": rng.randf() < 0.2}
	match rng.randi() % 8:
		0: Game.select(rng.randi() % 9)
		1:
			var id: String = Registry.prop_ids[rng.randi() % Registry.prop_ids.size()]
			w.props.request_spawn(id, l.global_position + Vector3(rng.randf_range(-6, 6), 3, rng.randf_range(-6, 6)), rng.randf() * TAU)
		2: w.props.request_undo()
		3:
			var c := Vector3i(l.global_position.floor()) + Vector3i(rng.randi_range(-3, 3), rng.randi_range(-1, 3), rng.randi_range(-3, 3))
			if w.voxels.in_bounds(c): w.voxels.request_block(c, 0 if w.voxels.is_solid(c) else 1 + rng.randi() % 27)
		4: Game.set_slot(rng.randi() % 9, "tool:" + Registry.TOOLS.keys()[rng.randi() % Registry.TOOLS.size()])
		5: if rng.randf() < 0.2: Game.services.say("hello %d" % rng.randi())

## One chaos decision: a tool in hand, a direction low enough to hit the ground, the button held.
func _chaos(l) -> void:
	if Game.hotbar[0] != "tool:flint":
		for i in 6: Game.set_slot(i, ["tool:flint", "tool:bucket", "block:sand", "block:planks", "weapon:blaster", "tool:physgun"][i])
	Game.select(rng.randi() % 6)
	l.bot = {"move": Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 0.3)) * 0.6, "yaw": rng.randf_range(-PI, PI), "pitch": rng.randf_range(-0.9, 0.1),
		"primary": rng.randf() < 0.85, "secondary": rng.randf() < 0.1, "jump": rng.randf() < 0.1}

## Streamed worlds: the hash of every column in memory (a client holds only the ones near it, so whole-world hashes cannot match).
func _column_hashes() -> Dictionary:
	var v := Game.world.voxels
	var out := {}
	if not v.streaming: return out
	for ck: int in v.streamer.cols.keys(): out[ck] = v.column_hash(ck)
	return out

func _cl_report(d: Array) -> void:
	await get_tree().create_timer(0.5).timeout
	var w := Game.world
	var v := w.voxels
	var blocks_equal := false
	var blocks_text := ""
	if v.streaming:
		var theirs: Dictionary = d[3]
		var same_cols := 0; var differ := 0; var gone := 0
		for ck: int in v.streamer.cols.keys():
			if not theirs.has(ck): gone += 1
			elif theirs[ck] == v.column_hash(ck): same_cols += 1
			else: differ += 1
		blocks_equal = differ == 0 and same_cols > 0
		blocks_text = "%s (%d columns equal, %d differ, %d no longer on the server)" % ["equal" if blocks_equal else "DIFFER", same_cols, differ, gone]
	else:
		var h := v.content_hash()
		if h != d[0]: _where_differs()
		blocks_equal = h == d[0]
		blocks_text = "equal" if blocks_equal else "DIFFER"
	var same: bool = blocks_equal and w.props.props.size() == d[1] and w.session == d[2]
	_finish(same, "blocks %s, props %d/%d, session %d/%d" % [blocks_text, w.props.props.size(), d[1], w.session, d[2]])

## Prints the first cells where this bot's blocks differ from the server's dump.
func _cell_of(v: VoxelWorld, chunk: int, index: int) -> Vector3i:
	for x in range(0, v.SIZE.x, VoxelWorld.CS): for y in range(0, v.SIZE.y, VoxelWorld.CS): for z in range(0, v.SIZE.z, VoxelWorld.CS):
		if v.chunk_index(Vector3i(x, y, z)) != chunk: continue
		for lx in VoxelWorld.CS: for ly in VoxelWorld.CS: for lz in VoxelWorld.CS:
			var c := Vector3i(x + lx, y + ly, z + lz)
			if v.cell_index(c) == index: return c
	return Vector3i(-1, -1, -1)

func _where_differs() -> void:
	var v := Game.world.voxels
	var r := VoxelCodec.read_file(DUMP, v.SIZE)
	if r.has("error"): print("[soak] no dump to compare with"); return
	var shown := 0
	var total := 0
	for i in v.COUNT:
		var mine: PackedByteArray = v._chunks[i].data
		var theirs: PackedByteArray = r.chunks[i]
		if mine == theirs: continue
		for j in VoxelCodec.CHUNK_BYTES:
			var a := 0 if mine.is_empty() else mine[j]
			var b := 0 if theirs.is_empty() else theirs[j]
			if a == b: continue
			total += 1
			if shown < 8:
				shown += 1
				var cell := _cell_of(v, i, j)
				print("[soak] differs at %s: bot has %s, server has %s; this bot saw %s; me %d" % [cell, Registry.block(a).name, Registry.block(b).name, str(_hist.get(cell, "no write" if hist_on else "nothing written down, run with --hist")), Net.my_id()])
				for n: Vector3i in [Vector3i(0, 0, 1), Vector3i(0, 0, -1), Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0)]:
					if _hist.has(cell + n): print("[soak]   next to it ", cell + n, ": ", _hist[cell + n])
	print("[soak] %d cells differ" % total)

func _finish(ok: bool, why: String) -> void:
	_end = true
	print("[soak] ", "PASS " if ok else "FAIL ", why)
	get_tree().quit(0 if ok else 1)
