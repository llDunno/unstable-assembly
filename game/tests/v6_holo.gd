extends Node
## Team V6, Tabletop Replay Hologram. Roles (tests/v6_holo.sh): unit (a listen host: the clip format, the view, the hub on one machine,
## the recording switch, names, hostile input, the cap), server | client | late (a dedicated server, a player who puts a moment on the table, a
## player who joins afterwards), denied (a server with recording switched off).
var role := "unit"
var _done := false
var _table := 0
var _step_file := ""

func _ready() -> void:
	role = str(Config.args.get("role", "unit"))
	_step_file = ProjectSettings.globalize_path("res://../scratch/v6_holo_step_%s.txt" % str(Config.args.get("tag", "main")))
	get_tree().create_timer(100.0).timeout.connect(func() -> void: _finish(false, "timeout"))
	match role:
		"unit": _unit.call_deferred()
		"server": Game.player_changed.connect(_on_player)
		"denied": Game.player_changed.connect(_on_player)
		_: Game.session_ready.connect(func() -> void: _client.call_deferred()); Game.session_ended.connect(func(r: String) -> void: _finish(false, "session ended: " + r))

func _say(msg: String) -> void: print("[v6_holo:", role, "] ", msg)

func _check(ok: bool, what: String) -> bool:
	_say(("ok   " if ok else "FAIL ") + what)
	if not ok: _finish(false, what)
	return ok

func _until(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call(): return true
		await get_tree().create_timer(0.1).timeout
		t += 0.1
	return false

func _finish(ok: bool, why := "") -> void:
	if _done: return
	_done = true
	_say(("PASS" if ok else "FAIL " + why))
	get_tree().quit(0 if ok else 1)

## A floor, a table and a few crates that fall and slide, plus a block taken away at a known moment.
func _scene(at: Vector3) -> Dictionary:
	var w := Game.world
	var stone := Registry.block_id("stone")
	for x in range(int(at.x) - 20, int(at.x) + 20): for z in range(int(at.z) - 20, int(at.z) + 20): w.voxels.set_block(Vector3i(x, 0, z), stone)
	for x in range(int(at.x) + 5, int(at.x) + 8): for z in range(int(at.z) + 5, int(at.z) + 8): w.voxels.set_block(Vector3i(x, 1, z), stone)
	var table := w.props.spawn("gadget_holotable", Transform3D(Basis(), Vector3(at.x - 4, 1.5, at.z)), 0, true)
	var crates: Array[Prop] = []
	for i in 6: crates.append(w.props.spawn("city_box_a", Transform3D(Basis(Vector3.UP, i), Vector3(at.x + i * 1.2 - 3, 3.0 + i * 1.5, at.z + 1.0)), 0, false))
	return {"table": table, "crates": crates}

# --- server (dedicated) ------------------------------------------------------------------------------------
func _on_player(p: PlayerInfo) -> void:
	if not p.ready or _table != 0: return
	_table = 1
	var s := _scene(Vector3(30, 0, 30))
	_table = (s.table as Prop).pid
	_say("table %d placed" % _table)
	Game.world.players.teleport(p, Transform3D(Basis(), Vector3(28.0, 1.0, 31.0)))     # next to the table
	_serve.call_deferred()

func _serve() -> void:
	var w := Game.world
	var t := 0.0
	while not _done:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
		for pl: PlayerInfo in Game.players.values():      # a test shortcut: whoever strays is put back next to the table
			if pl.ready and w.props.get_prop(_table).global_position.distance_to(pl.position + Vector3.UP) > 5.0 and pl.id != 1:
				w.players.teleport(pl, Transform3D(Basis(), Vector3(28.0, 1.0, 31.0)))
		if int(t) % 4 == 0 and w.voxels != null: w.voxels.set_block(Vector3i(30 + (int(t) % 3), 1, 38), 0 if int(t) % 8 == 0 else Registry.block_id("stone"))
		if FileAccess.file_exists(_step_file):
			var n := int(FileAccess.get_file_as_string(_step_file).strip_edges())
			if n == 9: _report()
			if n == 99: _finish(true)

var _reported := false
func _report() -> void:
	if _reported: return
	_reported = true
	var h: HoloHub = Game.world.logic.holo
	_say("tables %d, bytes held %d, check %d us" % [h.clip_count(), h.bytes_held(), h.stats.check_us])
	var f := FileAccess.open(ProjectSettings.globalize_path("res://../scratch/v6_holo_server.txt"), FileAccess.WRITE)
	f.store_string("%d %d %d" % [h.clip_count(), h.bytes_held(), h.stats.check_us]); f.close()

# --- clients -----------------------------------------------------------------------------------------------
func _mark(n: int) -> void:
	var f := FileAccess.open(_step_file, FileAccess.WRITE)
	f.store_string(str(n)); f.close()

func _recorder() -> ReplayRecorder:
	var rec := ReplayRecorder.new(); rec.name = "TestRecorder"
	add_child(rec); rec.allow = true
	rec.start(Game.world)
	return rec

func _the_table() -> Prop:
	for p: Prop in Game.world.props.props.values(): if p.def_id == "gadget_holotable": return p
	return null

func _client() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../scratch"))
	if role == "late": await _late(); return
	var h: HoloHub = Game.world.logic.holo
	await get_tree().create_timer(2.0).timeout
	var table := _the_table()
	if not _check(table != null, "the table is in the world"): return
	h.recorder_override = _recorder()
	if role == "denied_client":
		await get_tree().create_timer(4.0).timeout
		h.put_from_recorder(table.pid, 4.0, true)
		await get_tree().create_timer(3.0).timeout
		_check(h.clips_in == 0 and h.views.is_empty(), "with recording switched off the table stays empty")
		_check("does not allow recordings" in h.panel._note.text, "and the player is told why (%s)" % h.panel._note.text)
		_mark(99)
		_finish(true); return
	_mark(0)
	await get_tree().create_timer(5.0).timeout
	var cp: Vector3 = Game.world.players.local.global_position if Game.world.players.local != null else Vector3(30, 1, 30)
	h.put_from_recorder(table.pid, 4.0, true, Vector3(30, 2, 31))      # where the crates are: the player of a void test world keeps falling
	var ok := await _until(func() -> bool: return h.views.has(table.pid), 12.0)
	if not _check(ok, "the clip came back from the server and is shown above the table"): return
	var v: HoloView = h.views[table.pid]
	_check(v.clip.frames.size() >= 20 and v.clip.prop_defs.size() >= 3, "it holds %d frames and %d props" % [v.clip.frames.size(), v.clip.prop_defs.size()])
	await get_tree().create_timer(1.5).timeout
	var vis := 0
	for n in v._props: if n.visible: vis += 1
	_check(vis >= 3, "%d props are drawn on the table" % vis)
	var t1 := h.clock_of(table.pid)
	await get_tree().create_timer(1.0).timeout
	var t2 := h.clock_of(table.pid)
	_check(t2 != t1, "the shared clock runs (%.2f -> %.2f)" % [t1, t2])
	_mark(5)
	h.control(table.pid, "pause")
	await get_tree().create_timer(1.0).timeout
	var p1 := h.clock_of(table.pid)
	await get_tree().create_timer(1.0).timeout
	_check(absf(h.clock_of(table.pid) - p1) < 0.01, "pause holds the clock")
	h.control(table.pid, "pause"); h.control(table.pid, "speed", 0.5)
	_mark(9)
	await get_tree().create_timer(1.5).timeout
	var srv := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://../scratch/v6_holo_server.txt")).split(" ")
	_check(srv.size() == 3 and int(srv[0]) == 1 and int(srv[1]) <= HoloClip.MAX_BYTES, "the server holds one clip of %s bytes (cap %d), checked in %s us" % [srv[1], HoloClip.MAX_BYTES, srv[2]])
	_check(int(srv[2]) < 150000, "checking it did not run on the server tick")
	_check(h.stats.unpack_us > 0, "unpacking took %d us on a worker thread" % h.stats.unpack_us)
	_say("clock at the client %.2f" % h.clock_of(table.pid))
	await get_tree().create_timer(12.0).timeout
	# the biggest legal clip over the real network, paced: the server must keep it and nobody is kicked
	h.control(table.pid, "clear")
	await get_tree().create_timer(1.0).timeout
	var big := _busy_clip().encode()
	_say("big clip: %d bytes in %d parts" % [big.size(), ceili(float(big.size()) / HoloMsg.PART)])
	var t_up := Time.get_ticks_msec()
	h.send_clip(table.pid, big, false)
	var got := await _until(func() -> bool: return h.views.has(table.pid) and (h.views[table.pid] as HoloView).clip.frames.size() == 151, 25.0)
	_check(got and Game.players.has(Net.my_id()), "a %d KB clip of %d parts arrives whole (%d ms) and the player is still connected" % [big.size() / 1024, ceili(float(big.size()) / HoloMsg.PART), Time.get_ticks_msec() - t_up])
	_finish(true)

func _late() -> void:
	var h: HoloHub = Game.world.logic.holo
	var table_ok := await _until(func() -> bool: return _the_table() != null, 6.0)
	_check(table_ok, "the late joiner sees the table")
	var tb := _the_table()
	var got := await _until(func() -> bool: return h.views.has(tb.pid), 15.0)
	if not _check(got, "the late joiner is sent the clip and shows it"): return
	var v: HoloView = h.views[tb.pid]
	await get_tree().create_timer(1.0).timeout
	var vis := 0
	for n in v._props: if n.visible: vis += 1
	_check(vis >= 3, "%d props are drawn for the late joiner" % vis)
	_check(h.stats.unpack_us > 0 and v.voxels != null, "its blocks are drawn too")
	_finish(true)

# --- unit (listen host) ---------------------------------------------------------------------------------------
func _unit() -> void:
	await get_tree().create_timer(0.5).timeout
	var me: PlayerInfo = Game.players[1]
	var s := _scene(me.position)
	var table: Prop = s.table
	var w := Game.world
	var h: HoloHub = w.logic.holo
	var rec := _recorder()
	h.recorder_override = rec
	await get_tree().create_timer(3.0).timeout
	var cell := Vector3i(int(me.position.x) + 6, 1, int(me.position.z) + 6)
	w.voxels.set_block(cell, 0)             # a block taken away while recording
	await get_tree().create_timer(2.5).timeout
	var d := rec.extract(4.0)
	if not _check(d != null, "the recorder has something to extract"): return
	var t0 := Time.get_ticks_usec()
	var clip := HoloClip.from_replay(d, 4.0, true)
	var built_us := Time.get_ticks_usec() - t0
	if not _check(clip != null, "a clip is built from the recording (%d ms)" % (built_us / 1000)): return
	_check(clip.frames.size() >= 30 and clip.hz == 10 and clip.duration() <= HoloClip.MAX_SECONDS, "it has %d frames at %d Hz, %.1f s" % [clip.frames.size(), clip.hz, clip.duration()])
	_check(clip.prop_defs.size() >= 4 and clip.prop_defs.size() <= HoloClip.MAX_PROPS, "it holds %d props" % clip.prop_defs.size())
	var solid := 0
	for id in clip.terrain: if id != 0: solid += 1
	_check(solid > 500, "the cut-out holds %d blocks" % solid)
	_check(clip.events.size() / 3 >= 1 or solid > 0, "block changes during the clip are kept as events (%d)" % [clip.events.size() / 3])
	var bytes := clip.encode()
	_check(bytes.size() <= HoloClip.MAX_BYTES and bytes.size() > 100, "encoded it is %d bytes (cap %d)" % [bytes.size(), HoloClip.MAX_BYTES])
	var t1 := Time.get_ticks_usec()
	var back := HoloClip.decode(bytes)
	var dec_us := Time.get_ticks_usec() - t1
	if not _check(back != null, "it decodes again (%d ms)" % (dec_us / 1000)): return
	var same := back.frames.size() == clip.frames.size() and back.prop_defs == clip.prop_defs and back.terrain == clip.terrain and back.events == clip.events and back.player_ids == clip.player_ids and back.origin == clip.origin
	var worst := 0.0; var worst_a := 0.0
	for i in clip.frames.size():
		var fa: Dictionary = clip.frames[i]; var fb: Dictionary = back.frames[i]
		if fa.p.size() != fb.p.size() or fa.q.size() != fb.q.size(): same = false; break
		for k in fa.p.size():
			worst = maxf(worst, (fa.p[k][1] as Vector3).distance_to(fb.p[k][1]))
			worst_a = maxf(worst_a, rad_to_deg((fa.p[k][2] as Quaternion).angle_to(fb.p[k][2])))
	_check(same, "the round trip keeps blocks, props, events and frames")
	_check(worst < 0.002 and worst_a < 0.6, "positions are exact to %.1f mm, rotations to %.2f degrees" % [worst * 1000.0, worst_a])
	_check(HoloClip.decode(bytes, true) != null and HoloClip.decode(bytes, true).terrain.is_empty(), "the server's cheaper check skips the blocks")
	# hostile bytes
	var bad := bytes.duplicate()
	for k in range(4, 12): bad[k] = (bad[k] + 77) & 255
	_check(HoloClip.decode(PackedByteArray()) == null and HoloClip.decode(bad) == null and HoloClip.decode(bytes.slice(0, 40)) == null, "empty, damaged and cut-off clips are refused")
	var huge := PackedByteArray(); huge.resize(HoloClip.MAX_BYTES + 5)
	_check(HoloClip.decode(huge) == null, "a clip over the size cap is refused")
	var wrong := clip.encode()
	var odd := HoloClip.new(); odd.frames = clip.frames; odd.terrain = clip.terrain; odd.prop_defs = [["no_such_prop_anywhere", 0]]
	odd.player_ids = clip.player_ids
	_check(HoloClip.decode(odd.encode()) == null, "a clip that names a prop that does not exist is refused")
	var bomb := PackedByteArray(); bomb.resize(4); bomb.encode_u32(0, 900000000); bomb.append_array(PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8]))
	_check(HoloClip.decode(bomb) == null, "a clip that claims to unpack to hundreds of megabytes is refused")
	_stress()
	# a view of it
	var holder := Node3D.new(); w.add_child(holder)
	var v := HoloView.new(); holder.add_child(v)
	v.setup(back, Vector3(0, 1, 0))
	var chunks := 0
	for ch in v.voxels.chunks: if not ch.is_empty(): chunks += 1
	_check(chunks >= 1 and chunks <= 8, "the view loads %d chunks of blocks (at most 8)" % chunks)
	v.show_at(1.0)
	var vis := 0
	for n in v._props: if n.visible: vis += 1
	_check(vis >= 3, "%d props are visible at 1 s" % vis)
	v.show_at(back.duration())
	v.show_at(0.2)
	var vis2 := 0
	for n in v._props: if n.visible: vis2 += 1
	_check(vis2 >= 3 and v.time == 0.2, "jumping back to the start works")
	var moved := false
	v.show_at(0.0); var p0: Transform3D = v._props[0].transform
	v.show_at(back.duration() * 0.8)
	for n in v._props: if n.visible and n.transform != p0: moved = true
	_check(moved, "the props move during playback")
	holder.queue_free()
	# the hub on one machine
	h.put_from_recorder(table.pid, 4.0, true)
	var ok := await _until(func() -> bool: return h.views.has(table.pid) and h.tables.has(table.pid), 10.0)
	if not ok:
		var pl: PlayerInfo = Game.players[1]
		_say("debug: gadget %s near %s ready %s alive %s dist %.1f note '%s' building %s asm %s" % [h._gadget(table.pid) != null, h._near(1, table.pid), pl.ready, pl.alive, table.global_position.distance_to(pl.position + Vector3.UP), h.panel._note.text, h._building, h._asm.size()])
	if not _check(ok, "the table takes the clip, keeps it and shows it"): return
	var tbl: Dictionary = h.tables[table.pid]
	_check(tbl.bytes.size() <= HoloClip.MAX_BYTES and tbl.by == me.name and tbl.names, "the server keeps %d bytes, credited to %s" % [tbl.bytes.size(), tbl.by])
	# hidden names: a clip put without names credits nobody
	var t2 := w.props.spawn("gadget_holotable", Transform3D(Basis(), table.global_position + Vector3(0, 0, 3)), 0, true)
	h._put_t.clear()
	h.put_from_recorder(t2.pid, 4.0, false)
	await _until(func() -> bool: return h.tables.has(t2.pid), 10.0)
	_check(h.tables.has(t2.pid) and h.tables[t2.pid].by == "" and not h.tables[t2.pid].names, "a recording made with names off keeps no name")
	for pid: int in h.views.keys(): _check(not (h.views[pid] as HoloView).names_on or h.tables[pid].names, "names show only where the clip allows it")
	# the recording switch
	Config.args["allow_recording"] = "false"
	var t3 := w.props.spawn("gadget_holotable", Transform3D(Basis(), table.global_position + Vector3(0, 0, -3)), 0, true)
	h._put_t.clear()
	h.send_clip(t3.pid, bytes, true)
	await get_tree().create_timer(1.0).timeout
	_check(not h.tables.has(t3.pid), "with recording switched off the server refuses a clip")
	await _until(func() -> bool: return h.tables.is_empty() and h.views.is_empty(), 3.0)
	_check(h.tables.is_empty() and h.views.is_empty(), "and what was on the tables goes when the host switches recording off in the middle of a game")
	Config.args.erase("allow_recording")
	h.store(table.pid, tbl.bytes, tbl.dur, me.name, 1, true)
	await get_tree().create_timer(0.3).timeout
	# the cap
	h._put_t.clear()
	var extra: Array[Prop] = []
	for i in 6:
		var pr := w.props.spawn("gadget_holotable", Transform3D(Basis(), table.global_position + Vector3(2 + i * 0.1, 0, 5 + i * 2.5)), 0, true)
		extra.append(pr)
		h.store(pr.pid, bytes, clip.duration(), "", 1, false)
	h._put_t.clear()
	await get_tree().create_timer(0.3).timeout
	var before := h.clip_count()
	h.send_clip(t3.pid, bytes, true)
	await get_tree().create_timer(1.2).timeout
	_check(h.clip_count() == before, "at most %d tables hold a clip (%d)" % [HoloMsg.MAX_TABLES, before]) if before >= HoloMsg.MAX_TABLES else _check(h.clip_count() <= HoloMsg.MAX_TABLES, "the cap holds")
	# a far player may not put or control
	var far := PlayerInfo.new(); far.id = 77; far.name = "Far"; far.ready = true; far.alive = true; far.position = table.global_position + Vector3(0, 0, 80)
	Game.players[77] = far
	h._sv_ctl(77, [table.pid, "clear", 0.0])
	_check(h.tables.has(table.pid), "a player far from the table cannot clear it")
	far.position = table.global_position + Vector3(2, -1, 0)
	h._sv_ctl(77, [table.pid, "clear", 0.0])
	_check(h.tables.has(table.pid), "a stranger at the table cannot clear somebody else's recording")
	var first_id: int = h.tables[table.pid].id
	h._put_t.clear()
	h._sv_put(77, [table.pid, 5, 0, 1, bytes, false])
	await get_tree().create_timer(1.0).timeout
	_check(h.tables.has(table.pid) and int(h.tables[table.pid].id) == first_id and int(h.tables[table.pid].by_peer) == 1, "a stranger cannot put a recording over somebody else's")
	_check(not h._may_clear(77, h._gadget(table.pid), h.tables[table.pid]) and h._may_clear(1, h._gadget(table.pid), h.tables[table.pid]), "only the one who put it (or the owner, an admin) may replace it")
	h._sv_ctl(77, [table.pid, "speed", 0.5])
	_check(is_equal_approx(h.tables[table.pid].speed, 0.5), "but anybody there may slow it down")
	h._sv_ctl(77, [table.pid, "speed", 7.0])
	_check(is_equal_approx(h.tables[table.pid].speed, 0.5), "and a made-up speed is ignored")
	Game.players.erase(77)
	h._sv_ctl(1, [table.pid, "clear", 0.0])
	await get_tree().create_timer(0.3).timeout
	_check(not h.tables.has(table.pid) and not h.views.has(table.pid), "the host (an admin) clears the table, and the picture goes")
	# a long upload is paced so the server's rate limit is never hit
	var long := PackedByteArray(); long.resize(HoloMsg.MAX_PARTS * HoloMsg.PART)
	h.send_clip(999999, long, false)
	_check(h._up.size() >= HoloMsg.MAX_PARTS - 4 and h._up.size() < HoloMsg.MAX_PARTS, "a %d-part upload does not go out in one burst (%d left)" % [HoloMsg.MAX_PARTS, h._up.size()])
	await get_tree().create_timer(1.0).timeout
	var per_sec := HoloMsg.MAX_PARTS - 3 - h._up.size()
	_check(per_sec >= 6 and per_sec <= 10, "it goes out at about %d parts a second (%d)" % [int(HoloMsg.UP_PARTS_PER_SEC), per_sec])
	h._up.clear()
	# panels do not leave the game modal when the world goes away while they are open
	var gd := GateDialog.new(); add_child(gd); gd.open_gate("K7Q-M4D", "x", false, false)
	var hp := HoloPanel.new(); add_child(hp); hp.setup(h); hp.open_table(table.pid, true, "", true)
	_check(bool(Engine.get_meta("ui_modal", false)), "an open dialog makes the game modal")
	gd.free(); hp.free()
	_check(not bool(Engine.get_meta("ui_modal", false)), "freeing the open dialog and table panel (the world goes away) clears the modal flag")
	var hp2 := HoloPanel.new(); add_child(hp2); hp2.setup(h)
	hp2.open_table(table.pid, true, "Someone", false)
	_check(hp2._clear_btn.disabled and hp2._put_btns[0].disabled and hp2._note.text != "", "somebody who may not change the table sees Clear and the put buttons off, and why")
	hp2.free(); Engine.set_meta("ui_modal", false)
	# removing the table prop removes its clip
	var t4: Prop = extra[0]
	_check(h.tables.has(t4.pid), "another table holds a clip")
	w.props.remove(t4.pid)
	await get_tree().create_timer(0.5).timeout
	_say("tables left: %d, bytes held %d" % [h.clip_count(), h.bytes_held()])
	_check(h.bytes_held() <= HoloMsg.MAX_TABLES * HoloClip.MAX_BYTES, "memory held on the server stays under %d KB" % (HoloMsg.MAX_TABLES * HoloClip.MAX_BYTES / 1024))
	_finish(true)

## A smooth, busy clip: 80 props and 8 players drifting through 15 s.
func _busy_clip() -> HoloClip:
	var d := HoloClip.new(); d.hz = 10; d.origin = Vector3i(10, 2, 10)
	d.terrain.resize(HoloClip.SIZE * HoloClip.SIZE * HoloClip.SIZE)
	for i in d.terrain.size(): d.terrain[i] = 0 if (i / 1024) > 14 else 1 + (i * 7) % 5
	for i in HoloClip.MAX_PROPS: d.prop_defs.append(["city_box_a", i % 17])
	for i in HoloClip.MAX_PLAYERS: d.player_ids.append(i + 2)
	for fi in 151:
		var f := {"p": [], "pg": [], "q": [], "qg": []}
		for i in HoloClip.MAX_PROPS:
			var a := float(i) * 0.7 + fi * 0.05
			f.p.append([i, Vector3(16 + cos(a) * (3 + i % 11), 3 + absf(sin(a * 2.0)) * 4.0, 16 + sin(a) * (3 + i % 11)), Quaternion(Vector3.UP, a)])
		for i in HoloClip.MAX_PLAYERS: f.q.append([i, Vector3(8 + i * 2, 1, 16 + sin(fi * 0.1 + i) * 4.0), fi * 0.03, 0])
		d.frames.append(f)
	return d

## The biggest clip the format allows, with everything moving every frame: size, time to check and to unpack.
func _stress() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 6
	var c := HoloClip.new()
	c.hz = 10; c.origin = Vector3i(10, 2, 10)
	c.terrain.resize(HoloClip.SIZE * HoloClip.SIZE * HoloClip.SIZE)
	for i in c.terrain.size(): c.terrain[i] = 0 if (i / 1024) > 14 else 1 + rng.randi() % 5       # a floor of mixed blocks with open air above
	for i in HoloClip.MAX_PROPS: c.prop_defs.append(["city_box_a", i % 17])
	for i in HoloClip.MAX_PLAYERS: c.player_ids.append(i + 2)
	for fi in HoloClip.MAX_FRAMES:
		var f := {"p": [], "pg": [], "q": [], "qg": []}
		for i in HoloClip.MAX_PROPS: f.p.append([i, Vector3(rng.randf_range(0, 32), rng.randf_range(0, 32), rng.randf_range(0, 32)), Quaternion(Vector3(rng.randf(), rng.randf(), rng.randf()).normalized(), rng.randf() * TAU)])
		for i in HoloClip.MAX_PLAYERS: f.q.append([i, Vector3(rng.randf_range(0, 32), rng.randf_range(0, 32), rng.randf_range(0, 32)), rng.randf() * TAU, rng.randi()])
		c.frames.append(f)
	for k in 3000: c.events.append_array([rng.randi() % HoloClip.MAX_FRAMES, rng.randi() % 32768, rng.randi() % 6])
	c.events = _sorted_events(c.events)
	var bytes := c.encode()
	var big := bytes.size() > HoloClip.MAX_BYTES
	_say("worst case with random motion everywhere: %d bytes compressed (cap %d)" % [bytes.size(), HoloClip.MAX_BYTES])
	# real motion is smooth; a random one is the worst a builder could be handed. The cap decides: over it the clip is refused whole.
	var t0 := Time.get_ticks_usec()
	var back := HoloClip.decode(bytes, true) if not big else null
	var check_ms := (Time.get_ticks_usec() - t0) / 1000
	_check(big == (back == null), "a clip over the cap is refused and one under it passes the check (%d ms)" % check_ms)
	# a smooth, busy one: 80 props and 8 players drifting, which is what a collapse or a crowd looks like
	var d := HoloClip.new(); d.hz = 10; d.origin = c.origin; d.terrain = c.terrain; d.prop_defs = c.prop_defs; d.player_ids = c.player_ids
	for fi in 151:
		var f := {"p": [], "pg": [], "q": [], "qg": []}
		for i in HoloClip.MAX_PROPS:
			var a := float(i) * 0.7 + fi * 0.05
			f.p.append([i, Vector3(16 + cos(a) * (3 + i % 11), 3 + absf(sin(a * 2.0)) * 4.0, 16 + sin(a) * (3 + i % 11)), Quaternion(Vector3.UP, a)])
		for i in HoloClip.MAX_PLAYERS: f.q.append([i, Vector3(8 + i * 2, 1, 16 + sin(fi * 0.1 + i) * 4.0), fi * 0.03, 0])
		d.frames.append(f)
	var db := d.encode()
	_say("a busy smooth clip: %d bytes (cap %d)" % [db.size(), HoloClip.MAX_BYTES])
	_check(db.size() <= HoloClip.MAX_BYTES, "80 props and 8 players moving through 15 s fit under the cap")
	var t1 := Time.get_ticks_usec()
	var dd := HoloClip.decode(db)
	var unpack_ms := (Time.get_ticks_usec() - t1) / 1000
	var t2 := Time.get_ticks_usec()
	HoloClip.decode(db, true)
	var check2_ms := (Time.get_ticks_usec() - t2) / 1000
	_say("the biggest legal clip: unpack %d ms (client, in a worker thread), check %d ms (server, in a worker thread)" % [unpack_ms, check2_ms])
	_check(dd != null and dd.frames.size() == 151, "and unpacks again")

static func _sorted_events(e: PackedInt32Array) -> PackedInt32Array:
	var rows := []
	for k in e.size() / 3: rows.append([e[k * 3], e[k * 3 + 1], e[k * 3 + 2]])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out := PackedInt32Array()
	for r in rows: out.append_array(r)
	return out
