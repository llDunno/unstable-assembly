extends Node
## POLISH gate, THE SERVER'S ANSWERS AND THE STEPS (items 34, 54, 55): one listen-server process, no window, the real managers.
##   ./gd run -- --host --map=void --port=P --no-ui --no-save --out=<dir> --test=res://tests/gate/gate_world.gd
## 34: every refusal a player can run into is sent to the server and the notice that comes back is read: a refusal that gives no text is silent.
##     Block edits (out of reach, protected, taken, a player in the way), prop spawns (limit, too far), tool requests (a prop of another
##     player, a prop another player holds, frozen, too far for the gravity gun, the same prop twice, out of range).
## 54: footsteps on five grounds: the sound family follows the ground, the file belongs to the family, and 16 steps in a row on one ground
##     never repeat the same file, pitch and volume.
## 55: a remote player walking is heard: a voice starts for each stride, loud enough at 5 m and 20 m, none beyond the reach, none crouching.
## Writes <out>/values.world.json.
const T := preload("res://tests/b_util.gd")
const O := Vector3(64, 0, 64)
const OI := Vector3i(64, 0, 64)
var w: World
var me: PlayerInfo
var notes: Array[String] = []
var values := {}

func _wait(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(s * 1000.0): await get_tree().process_frame

func _ready() -> void:
	get_tree().create_timer(80.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "gate_world"))
	await get_tree().process_frame
	await _wait(1.0)
	w = Game.world
	T.add_floor(w)
	me = T.player(1, O + Vector3(0, 0.05, 0))
	w.ping.noticed.connect(func(t: String, _k: int, _p: Vector3): notes.append(t))
	var cam := Camera3D.new(); cam.current = true; w.add_child(cam); cam.global_position = O + Vector3(0, 2, 0)
	await _denials()
	await _steps()
	await _others()
	var out := str(Config.args.get("out", ""))
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
		FileAccess.open(out.path_join("values.world.json"), FileAccess.WRITE).store_string(JSON.stringify(values, " "))
	T.finish(get_tree(), "gate_world")

# --- 34 -------------------------------------------------------------------------------------------------------------
var _cases := []   ## [name, text or ""]

## Runs `act`, waits for the server's answer and records the notice text (or nothing).
func _case(name: String, act: Callable) -> void:
	notes.clear()
	await act.call()
	await _wait(0.12)
	var text: String = notes.back() if not notes.is_empty() else ""
	_cases.append([name, text])
	print("[gate_world] refusal '%s' -> '%s'" % [name, text])

func _denials() -> void:
	var stone := Registry.block_id("stone")
	me.admin = false
	var c0 := OI + Vector3i(-3, 1, 2)
	await _case("block: out of reach", func() -> void: w.voxels.request_block(OI + Vector3i(40, 1, 40), stone))
	w.voxels.request_block(c0, stone); await _wait(0.1)
	await _case("block: cell already taken", func() -> void: w.voxels.request_block(c0, Registry.block_id("glass")))
	var prot := 0
	for id in range(1, BlockTable.count): if BlockTable.protected_[id] == 1: prot = id; break
	if prot != 0:
		var pc := OI + Vector3i(0, 2, 3)
		w.voxels.set_block(pc, prot)
		await _case("block: protected block", func() -> void: w.voxels.request_block(pc, 0))
	await _case("block: inside the player", func() -> void: w.voxels.request_block(OI + Vector3i(0, 1, 0), stone))
	await _case("prop: too far to place", func() -> void: Net.to_server(PropNet.SPAWN_REQ, ["proto_box_a", O + Vector3(0, 0.6, 200), 0.0, false]))
	var old: Variant = Config.args.get("max_props_per_player")
	Config.args["max_props_per_player"] = str(w.props.count_for(1))
	await _case("prop: own limit reached", func() -> void: Net.to_server(PropNet.SPAWN_REQ, ["proto_box_a", O + Vector3(0, 0.6, 7), 0.0, false]))
	if old == null: Config.args.erase("max_props_per_player")
	else: Config.args["max_props_per_player"] = old
	# tools: props of another player (peer 77)
	var foe := PlayerInfo.new(); foe.id = 77; foe.name = "Other"; foe.alive = true; foe.ready = true; Game.players[77] = foe
	var theirs := w.props.spawn("proto_box_a", Transform3D(Basis(), O + Vector3(0, 0.6, -4)), 77, false)
	var near := w.props.spawn("proto_box_a", Transform3D(Basis(), O + Vector3(3, 0.6, -3)), 1, false)
	await _wait(0.3)
	var req := func(tool: String, action: String, pr: Prop) -> void:
		Net.to_server(PropNet.TOOL_REQ, [tool, action, pr.pid, pr.global_position, Vector3.UP, 1.0])
	await _case("tool: a prop of another player", func() -> void: req.call("physgun", "primary", theirs))
	theirs.owner_peer = 1; theirs.held_by = 77
	await _case("tool: a prop another player holds", func() -> void: req.call("physgun", "primary", theirs))
	theirs.held_by = 0
	near.user_frozen = true
	await _case("tool: gravity gun on a frozen prop", func() -> void: req.call("gravgun", "primary", near))
	near.user_frozen = false
	var far_prop := w.props.spawn("proto_box_a", Transform3D(Basis(), O + Vector3(0, 0.6, -14)), 1, false)
	await _wait(0.2)
	await _case("tool: gravity gun punt beyond its reach", func() -> void: req.call("gravgun", "primary", far_prop))
	await _case("tool: weld the same prop twice", func() -> void:
		req.call("weld", "primary", near); await _wait(0.1); req.call("weld", "primary", near))
	await _case("tool: physgun out of range", func() -> void:
		var fp := w.props.spawn("proto_box_a", Transform3D(Basis(), O + Vector3(0, 0.6, -90)), 1, false)
		await _wait(0.2)
		Net.to_server(PropNet.TOOL_REQ, ["physgun", "primary", fp.pid, fp.global_position, Vector3.UP, 1.0]))
	var silent: Array = _cases.filter(func(c: Array) -> bool: return c[1] == "")
	var generic: Array = _cases.filter(func(c: Array) -> bool: return c[1] == "Not allowed" or c[1] == "Cannot place that")
	values["denials.cases"] = _cases.size()
	values["denials.silent"] = silent.size()
	values["denials.generic_only"] = generic.size()
	T.ok(silent.is_empty(), "every refusal says something (%d cases, silent: %s)" % [_cases.size(), ", ".join(silent.map(func(c: Array) -> String: return c[0]))])
	# an edit outside the world and a prop request for a prop that does not exist are not a player's doing; listed, not counted
	notes.clear()
	Net.to_server(PropNet.SPAWN_REQ, ["proto_box_a", Vector3(5000, 5, 5000), 0.0, false]); await _wait(0.12)
	values["denials.edge_outside_world_silent"] = 1 if notes.is_empty() else 0
	Game.players.erase(77)
	me.admin = true

# --- 54 -------------------------------------------------------------------------------------------------------------
func _heard(fs: Footsteps, pos: Vector3) -> Array:
	MatSound._last.clear()
	for p: AudioStreamPlayer3D in MatSound._players: p.stop()
	fs.step(pos)
	for p: AudioStreamPlayer3D in MatSound._players:
		if p.playing and p.global_position.is_equal_approx(pos):
			return [p.stream.resource_path.get_file().get_basename() if p.stream != null else "(generated)", snappedf(p.pitch_scale, 0.001), snappedf(p.volume_db, 0.01)]
	return []

func _steps() -> void:
	await _wait(0.5)
	var fs := w.players.local.get_node_or_null("Footsteps") as Footsteps if w.players.local != null else null
	if fs == null:
		fs = Footsteps.new(); fs.world = w; fs.voices = w.ping.client.voices; w.players.local.add_child(fs)
	var grounds := {"stone": OI + Vector3i(6, 0, 6), "planks": OI + Vector3i(8, 0, 6), "glass": OI + Vector3i(10, 0, 6), "grass": OI + Vector3i(12, 0, 6), "water": OI + Vector3i(14, 0, 6)}
	for k: String in grounds: w.voxels.set_block(grounds[k], Registry.block_id(k))
	await _wait(0.4)
	var fams := {}
	var follow := 0
	var rows: Array = []
	var repeats := 0; var files := {}; var pitches := []
	for k: String in grounds:
		var c: Vector3i = grounds[k]
		var feet := Vector3(c.x + 0.5, 1.0 if k != "water" else 0.0, c.z + 0.5)
		var fam := Footsteps.family_at(w, feet)
		fams[fam] = true
		var last: Array = []
		var got_files := {}
		for i in 16:
			await _wait(0.06)
			var h := _heard(fs, feet)
			if h.is_empty(): continue
			if not last.is_empty() and h == last: repeats += 1
			last = h
			got_files[h[0]] = true; pitches.append(h[1])
			if i == 0 and str(h[0]).begins_with(fam + "_step"): follow += 1
		for f: String in got_files: files[f] = true
		rows.append("%s -> %s (%d files)" % [k, fam, got_files.size()])
	pitches.sort()
	values["steps.families"] = fams.size()
	values["steps.follow_ground"] = follow
	values["steps.grounds"] = grounds.size()
	values["steps.identical_in_a_row"] = repeats
	values["steps.files_used"] = files.size()
	values["steps.pitch_spread_pct"] = snappedf((pitches.back() - pitches.front()) * 100.0, 0.1) if not pitches.is_empty() else 0.0
	print("[gate_world] steps: ", "; ".join(rows), " | repeats ", repeats, " files ", files.size(), " pitch spread ", values["steps.pitch_spread_pct"], " %")

# --- 55 -------------------------------------------------------------------------------------------------------------
func _others() -> void:
	var rp := RemotePlayer.new(77); w.players.add_child(rp)
	var listener := O + Vector3(0, 1.0, 0)
	var f := Footsteps.new(); f.world = w; f.voices = w.ping.client.voices; rp.add_child(f)
	var stats := {}
	for d: float in [5.0, 20.0, 45.0]:
		rp.position = O + Vector3(d, 0, 0)
		rp.flags = PMsg.F_GROUND | PMsg.F_ALIVE
		rp.vel = Vector3(0, 0, 4)
		MatSound._last.clear()
		var before := f.steps_played
		var best := -999.0; var started := 0
		for i in 150:
			await get_tree().physics_frame
			for p: AudioStreamPlayer3D in MatSound._players:
				if p.playing and p.global_position.distance_to(rp.global_position) < 0.5:
					# what reaches the listener: the voice's own level, less the fall-off of the distance (unit size, inverse distance), 0 beyond max distance
					var dist := p.global_position.distance_to(listener)
					var gain_db := 20.0 * log(minf(1.0, p.unit_size / maxf(dist, 0.01))) / log(10.0) if dist < p.max_distance else -200.0
					if p.volume_db + gain_db > best: best = p.volume_db + gain_db
			started = f.steps_played - before
		stats[d] = [started, best]
		values["steps.other.%dm.steps" % int(d)] = started
		values["steps.other.%dm.level_db" % int(d)] = snappedf(best, 0.1)
	rp.flags = PMsg.F_GROUND | PMsg.F_ALIVE | PMsg.F_CROUCH
	rp.position = O + Vector3(5, 0, 0)
	var b := f.steps_played
	for i in 120: await get_tree().physics_frame
	values["steps.other.crouched_steps"] = f.steps_played - b
	print("[gate_world] other player's steps (count, best level dB at the listener): ", stats, " crouched ", values["steps.other.crouched_steps"])
	rp.queue_free()
