extends Node
## POLISH gate, RESPONSE: how many drawn frames after a real input event does the hand, the crosshair or a sound change?
## Run through tools/polish_gate.sh (a dedicated server, then one windowed client on the invisible desktop):
##   server: ./gd run -- --server --map=flatgrass --port=P --no-save --lag=<ms> --test=res://tests/gate/gate_response.gd
##   client: ./gd shot 150 -- --no-ui --no-save --no-vsync --connect=127.0.0.1:P --lag=<ms> --out=<dir> [--quick] --test=...
## --lag=<ms> pretends that much round trip: every server handler and every client handler waits half of it.
## The client presses each action with a real input event on frame F (input map events, Input.parse_input_event), then samples every
## drawn frame: "hand" = the first-person nodes under the camera (transforms, visibility, a new or gone node), "crosshair" = the
## 2D picture around the screen centre (the 3D world is switched off while measuring, so only interface pixels count), "sound" =
## an audio player that starts a sound. Frame 0 is the frame the event arrived in. Place-a-block and release-the-physgun happen
## when the button comes up, so those are counted from the release.
## Writes <out>/values.response.<lag>.json and <out>/md.response.<lag>.md (and the matrix of tools when not --quick).
const CENTER := 60                ## half size of the crosshair window in pixels
const GROUPS := ["primary", "secondary", "reload", "other"]
var lag := 0.0
var quick := false
var ids: PackedStringArray = []    ## --ids=grab,release,use runs only these actions (a quick look at one part)
var out := ""
var w: World
var l: LocalController
var cam: Camera3D
var rows: Array = []             ## per action: {id, group, label, from, trials: [...]}
var values := {}
var _noise := 0.0
var _npc_pos := Vector3.ZERO
var _tag := ""

func _ready() -> void:
	lag = float(Config.args.get("lag", 0)) * 0.001
	quick = Config.args.has("quick")
	if str(Config.args.get("ids", "")) != "": ids = str(Config.args.ids).split(",")
	out = str(Config.args.get("out", ""))
	_tag = "lag%d" % int(lag * 1000.0 + 0.5)
	if Config.is_dedicated():
		_server()
		return
	get_tree().create_timer(430.0).timeout.connect(func() -> void: printerr("[gate_response] timeout"); get_tree().quit(2))
	Game.session_ready.connect(_go, CONNECT_ONE_SHOT)

# --- server --------------------------------------------------------------------------------------
func _server() -> void:
	if lag > 0.0:
		for msg: int in Net._server_h.keys():
			var orig: Callable = Net._server_h[msg][0]
			Net._server_h[msg][0] = func(peer: int, d: Array) -> void:
				await get_tree().create_timer(lag * 0.5).timeout
				if orig.is_valid(): orig.call(peer, d)
	# a target for the "hit" action, placed once the first player stands in the world
	while true:
		await get_tree().create_timer(0.5).timeout
		var wd := Game.world
		if wd == null: continue
		for p: PlayerInfo in Game.players.values():
			if p.ready and p.alive and p.id > 1:
				var at := p.position + Vector3(0, 0, -9)
				wd.npcs.spawn("walker", at, {"hp": 1.0e7, "speed": 0.0, "target": "point", "point": at, "idle": true})
				print("[gate_response] server placed a target at ", at)
				return

# --- helpers --------------------------------------------------------------------------------------
func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ev(action: String, pressed: bool) -> InputEvent:
	var evs := InputMap.action_get_events(action)
	var e: InputEvent = (evs[0] as InputEvent).duplicate()
	if e is InputEventKey: e.pressed = pressed
	elif e is InputEventMouseButton:
		e.pressed = pressed; e.position = get_viewport().get_visible_rect().size / 2.0
	return e

## Press or release the input bound to `action`; returns the microseconds the event took to handle. parse_input_event only queues
## the event (accumulated input is on and the handlers run at the start of the next frame), so the queue is flushed inside the
## timed part: the time is what the handlers need, a slow handler shows up here (item 9).
func _send(action: String, pressed: bool) -> int:
	var e := _ev(action, pressed)
	var t0 := Time.get_ticks_usec()
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	return Time.get_ticks_usec() - t0

func _aim_at(pt: Vector3) -> void:
	var d := (pt - l.eye_pos()).normalized()
	l.yaw = atan2(-d.x, -d.z); l.pitch = asin(d.y)

func _slot(item: String) -> void:
	Game.set_slot(0, item); Game.select(0)
	await _wait(0.9)       # the equip motion of the hand

func _spawn_prop(def: String, pos: Vector3, frozen := true) -> Prop:
	var before := w.props.props.keys()
	w.props.request_spawn(def, pos, 0.0, frozen)
	for i in 30:
		await _wait(0.1)
		for pid: int in w.props.props.keys():
			if not before.has(pid): return w.props.props[pid]
	return null

## The first-person hand: every transform and visibility under the camera, as one list of numbers.
func _hand() -> PackedFloat32Array:
	var v := PackedFloat32Array()
	if cam == null or not is_instance_valid(cam): return v
	_walk(cam, v, 0)
	return v

func _walk(n: Node, v: PackedFloat32Array, depth: int) -> void:
	for c in n.get_children():
		if c is Node3D:
			var t: Transform3D = c.transform
			v.append(1.0 if c.visible else 0.0)
			v.append_array([t.origin.x, t.origin.y, t.origin.z, t.basis.x.x, t.basis.x.y, t.basis.x.z, t.basis.y.x, t.basis.y.y, t.basis.y.z, t.basis.z.x, t.basis.z.y, t.basis.z.z])
			if c is Light3D: v.append(c.light_energy)
			if depth < 8: _walk(c, v, depth + 1)

func _dist(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	if a.size() != b.size(): return 1.0e9
	var s := 0.0
	for i in a.size(): s += absf(a[i] - b[i])
	return s

## Script time of the frame that was just drawn (process plus physics), in microseconds.
func _frame_cost() -> float:
	return (Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1.0e6

func _shot() -> Image:
	var img := get_viewport().get_texture().get_image()
	var c := img.get_size() / 2
	return img.get_region(Rect2i(c.x - CENTER, c.y - CENTER, CENTER * 2, CENTER * 2))

func _pix_diff(a: Image, b: Image) -> int:
	var n := 0
	var da := a.get_data(); var db := b.get_data()
	if da.size() != db.size(): return 99999
	var step := 4 if a.get_format() == Image.FORMAT_RGBA8 else 3
	for i in range(0, da.size() - 2, step):
		if absi(da[i] - db[i]) + absi(da[i + 1] - db[i + 1]) + absi(da[i + 2] - db[i + 2]) > 12: n += 1
	return n

func _players() -> Array:
	var a := get_tree().root.find_children("*", "AudioStreamPlayer", true, false)
	a.append_array(get_tree().root.find_children("*", "AudioStreamPlayer3D", true, false))
	return a

func _looped(s: AudioStream) -> bool:
	if s is AudioStreamWAV: return s.loop_mode != AudioStreamWAV.LOOP_DISABLED
	if s is AudioStreamOggVorbis: return s.loop
	return false

func _sound_state() -> Dictionary:
	var d := {}
	for p: Node in _players():
		d[p.get_instance_id()] = [p.playing, p.stream.get_instance_id() if p.stream != null else 0, p.get_playback_position() if p.playing else 0.0, p]
	return d

## [name, pitch, volume] of the sounds that started since `before`.
func _started(before: Dictionary, now: Dictionary, keep_mat := true) -> Array:
	var names: Array = []
	for id: int in now:
		var n: Array = now[id]
		if not n[0]: continue
		var s: AudioStream = (n[3] as Node).stream
		var b: Array = before.get(id, [false, 0, 0.0, null])
		var fresh: bool = not b[0] or b[1] != n[1] or (n[2] < b[2] - 0.02 and not _looped(s))
		if fresh:
			var nm := s.resource_path.get_file() if s != null and s.resource_path != "" else "(generated)"
			if not nm.begins_with("n_z"): names.append([nm, snappedf((n[3] as Node).pitch_scale, 0.001), snappedf((n[3] as Node).volume_db, 0.1)])   # the target of the "hit" action groans now and then
	return names

# --- one trial ---------------------------------------------------------------------------------------
## spec: down (action id string, or Callable), up (action string or ""), from_release, window (frames), hold (frames).
## Returns {first, hand, cross, sound, view, sounds: [[frame, name]], press_us, confirm}.
func _trial(spec: Dictionary) -> Dictionary:
	var window: int = spec.get("window", 24 if lag <= 0.0 else 40)
	var down: String = spec.get("down", "")
	var up: String = spec.get("up", "")
	var from_release: bool = spec.get("from_release", false)
	var motion: Vector2 = spec.get("motion", Vector2.ZERO)
	var press_us := 0
	# calm frames: the noise of the hand when nothing happens
	var prev_hand := _hand(); var noise := 0.0
	var base_img: Image = null
	var costs: Array = []
	for i in 8:
		await RenderingServer.frame_post_draw
		var h := _hand(); noise = maxf(noise, _dist(prev_hand, h)); prev_hand = h
		base_img = _shot()
		costs.append(_frame_cost())
	var base_view := cam.global_transform
	var start_sounds := _sound_state()
	var fx0 := _fx_count() if spec.get("light", false) else -1   # the baseline is taken BEFORE the press: the instant muzzle light of the shot itself has to be counted (item 39)
	await get_tree().process_frame
	if from_release:
		if down != "": _send(down, true)
		for i in 5: await RenderingServer.frame_post_draw
		prev_hand = _hand(); noise = 0.0
		for i in 4:
			await RenderingServer.frame_post_draw
			var h := _hand(); noise = maxf(noise, _dist(prev_hand, h)); prev_hand = h
		base_img = _shot(); start_sounds = _sound_state()
		if fx0 >= 0: fx0 = _fx_count()   # a release: the thing to count starts at the release
		await get_tree().process_frame
		press_us = _send(up, false)
	else:
		if motion != Vector2.ZERO:
			var m := InputEventMouseMotion.new(); m.relative = motion; m.position = get_viewport().get_visible_rect().size / 2.0
			var t0 := Time.get_ticks_usec(); Input.parse_input_event(m); Input.flush_buffered_events(); press_us = Time.get_ticks_usec() - t0
		elif down != "": press_us = _send(down, true)
	var thr := maxf(noise * 4.0, 0.0004)
	costs.sort()
	var calm: float = costs[costs.size() / 2]
	var r := {"first": -1, "hand": -1, "cross": -1, "sound": -1, "view": -1, "light": -1, "sounds": [], "press_us": press_us, "confirm": -1, "extra_us": 0.0, "tilt": -1, "rsound": -1}
	var confirm: String = spec.get("confirm", "")
	var released := from_release
	var last_sounds := start_sounds
	for i in window:
		await RenderingServer.frame_post_draw
		if i <= 1: r.extra_us = maxf(r.extra_us, _frame_cost() - calm)
		if i == int(spec.get("hold", 8)) and not released and up != "":
			released = true
			_send(up, false)
		if r.hand < 0 and _dist(prev_hand, _hand()) > thr: r.hand = i
		if r.cross < 0 and _pix_diff(base_img, _shot()) > 6: r.cross = i
		if r.view < 0 and not base_view.is_equal_approx(cam.global_transform): r.view = i
		if fx0 >= 0 and r.light < 0 and _fx_count() > fx0: r.light = i
		if spec.has("tilt") and r.tilt < 0 and (spec.tilt as Callable).call(): r.tilt = i   # the gun's own reload tilt (item 3: the arms start at once, the gun waits for the server)
		var now := _sound_state()
		for st: Array in _started(last_sounds, now):
			var nm: String = st[0]
			r.sounds.append([i, nm, st[1], st[2]])
			if r.sound < 0: r.sound = i
			if r.rsound < 0 and nm.begins_with("reload"): r.rsound = i
			if confirm != "" and r.confirm < 0 and nm.begins_with(confirm): r.confirm = i
		last_sounds = now
		prev_hand = prev_hand if r.hand >= 0 else prev_hand
	if not released and up != "": _send(up, false)
	var chans: Array = [r.hand, r.cross, r.sound]
	if spec.get("count_view", false): chans.append(r.view)
	var first := -1
	for c: int in chans: if c >= 0 and (first < 0 or c < first): first = c
	r.first = first
	return r

## Item 3: R with a magazine that is one short, in a mode with ammo (Last Stand): the hand and the sound have to answer at once, not after the server's RELOADING.
## Run as `--only=reload` against a server in that mode; it writes values.response.ammo<lag>.json with the keys of the row reload_gun (the report merges them).
func _reload_ammo(n: int) -> void:
	l.yaw = 0.0; l.pitch = 0.0
	await _slot("weapon:blaster")
	var wd: Dictionary = Registry.weapons["blaster"]
	var wn := w.combat.weapons
	await _action("reload_gun", "reload", "Reload the gun (R, blaster, in a mode with ammo)", "press", n, {"down": "reload", "up": "reload", "hold": 3},
		func(_t: int) -> void:
			wn.state[int(wd.id)] = [int(wd.mag) - 3, 40, int(wd.mag)]
			l.pitch = 0.0; await _wait(0.5),
		func(_t: int) -> void: await _wait(2.0))   # the server answers a magazine that is really full with nothing: the pose goes back after 1.5 s

## Runs an action `n` times; `setup` is called before each trial, `cleanup` after.
func _action(id: String, group: String, label: String, from: String, n: int, spec: Dictionary, setup: Callable, cleanup := Callable()) -> void:
	if not ids.is_empty() and not ids.has(id): return
	var trials: Array = []
	for t in n:
		await setup.call(t)
		trials.append(await _trial(spec))
		if cleanup.is_valid(): await cleanup.call(t)
		await _wait(0.3)
	rows.append({"id": id, "group": group, "label": label, "from": from, "trials": trials})
	var firsts: Array = trials.map(func(x: Dictionary) -> int: return x.first)
	print("[gate_response] %s %s: first reaction frames %s, hand %s cross %s sound %s" % [_tag, id, firsts, trials.map(func(x): return x.hand), trials.map(func(x): return x.cross), trials.map(func(x): return x.sound)])

# --- the session ---------------------------------------------------------------------------------------
func _go() -> void:
	await _wait(2.5)
	w = Game.world; l = w.players.local; cam = w.players.camera()
	Engine.max_fps = 60
	if lag > 0.0:
		for msg: int in Net._client_h.keys():
			var orig: Callable = Net._client_h[msg]
			Net._client_h[msg] = func(d: Array) -> void:
				await get_tree().create_timer(lag * 0.5).timeout
				if orig.is_valid(): orig.call(d)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _wait(2.0)
	cam = w.players.camera()
	get_viewport().disable_3d = true            # only interface pixels are compared at the crosshair
	var n := 1 if quick else (3 if lag > 0.0 else 4)
	var only := str(Config.args.get("only", ""))
	if only == "extras": await _extras(); _finish(); return
	if only == "matrix": await _matrix(); _finish(); return
	if only == "reload": await _reload_ammo(n); _finish(); return
	var here := l.global_position
	print("[gate_response] client ready at ", here, " lag ", int(lag * 1000.0), " ms, ", n, " trials per action, user dir ", OS.get_user_data_dir())
	if str(Config.args.get("only", "")) == "reload_real": await _reload_real(maxi(n, 3)); _finish(); return   # items 3 and 6 (tools/polish_gate_steps.sh, step reload_real)
	l.yaw = 0.0; l.pitch = 0.0
	var fwd := Vector3(0, 0, -1)
	# --- jump -----------------------------------------------------------------------------------
	await _slot("tool:physgun")
	await _action("jump", "other", "Step, jump, land (jump key)", "press", n, {"down": "jump", "up": "jump", "hold": 6},
		func(_t: int) -> void: l.pitch = 0.0; await _wait(0.5))
	# --- place a block (RMB, counted from the release) ------------------------------------------------
	await _slot("block:planks")
	var placed: Array = []
	await _action("place_block", "secondary", "Place a block (RMB up)", "release", n, {"down": "secondary", "up": "secondary", "from_release": true},
		func(t: int) -> void:
			l.yaw = float(t) * 0.55; l.pitch = -0.7; await _wait(0.4),
		func(_t: int) -> void:
			var hit := w.aim(l.eye_pos(), -cam.global_transform.basis.z, 6.0, Layers.WORLD)
			if hit.get("kind", "") == "block": placed.append(hit.cell)   # the block this trial just put down
			await _wait(0.2))
	for c: Vector3i in placed: w.voxels.request_block(c, 0)   # take them away again: a block between the hand and the box hides the box from the physgun
	await _wait(0.8)
	# --- break a block (LMB) ---------------------------------------------------------------------------
	await _action("break_block", "primary", "Break a block (LMB)", "press", n, {"down": "primary", "up": "primary", "hold": 3},
		func(t: int) -> void:
			l.yaw = float(t) * 0.55 + 3.2; l.pitch = -0.7
			var hit := w.aim(l.eye_pos(), -cam.global_transform.basis.z, 6.0, Layers.WORLD)
			if not hit.is_empty() and hit.has("place"):
				w.voxels.request_block(hit.place, Registry.block_id("planks"))
				await _wait(0.6)
				l.pitch = -0.7
				_aim_at(Vector3(hit.place) + Vector3(0.5, 0.5, 0.5))
				await _wait(0.4))
	# --- physgun: grab, throw (release) -------------------------------------------------------------
	await _slot("tool:physgun")
	l.yaw = 0.0; l.pitch = 0.0
	var box := await _spawn_prop("proto_box_a", l.eye_pos() + fwd * 5.0 + Vector3(0, -0.6, 0))
	await _wait(1.0)
	# the box settles after each let-go (it drops from where it was held): wait first, then aim at where it lies, or the ray misses it
	await _action("grab", "primary", "Grab with the physgun (LMB)", "press", n, {"down": "primary", "up": "primary", "hold": 14},
		func(_t: int) -> void: await _wait(0.8); _aim_at(box.global_position); await _wait(0.4))
	await _action("release", "primary", "Let go of a held prop (LMB up)", "release", n, {"down": "primary", "up": "primary", "from_release": true},
		func(_t: int) -> void: await _wait(0.8); _aim_at(box.global_position); await _wait(0.4))
	# --- gravity gun punt ---------------------------------------------------------------------------------
	await _slot("tool:gravgun")
	await _action("punt", "primary", "Punt with the gravity gun (LMB)", "press", n, {"down": "primary", "up": "primary", "hold": 5},
		func(_t: int) -> void:
			var b2 := box if is_instance_valid(box) else await _spawn_prop("proto_box_a", l.eye_pos() + fwd * 3.5, true)
			_aim_at(b2.global_position); await _wait(0.9))
	# --- weld: first click ----------------------------------------------------------------------------------
	await _slot("tool:weld")
	await _action("weld_first", "primary", "Weld tool, first click (LMB)", "press", n, {"down": "primary", "up": "primary", "hold": 5},
		func(_t: int) -> void: _aim_at(box.global_position); await _wait(0.5),
		func(_t: int) -> void: _send("reload", true); _send("reload", false); await _wait(0.2))
	# --- spawn a prop ---------------------------------------------------------------------------------------------
	await _slot("prop:proto_box_a")
	await _action("spawn_prop", "primary", "Spawn a prop (LMB)", "press", n, {"down": "primary", "up": "primary", "hold": 5, "confirm": "spawn"},
		func(t: int) -> void:
			l.yaw = float(t) * 0.7 + 1.0; l.pitch = -0.6; await _wait(0.6))
	await _action("rotate_prop", "other", "Rotate the prop ghost (R)", "press", n, {"down": "reload", "up": "reload", "hold": 4},
		func(_t: int) -> void: l.pitch = -0.6; await _wait(0.4))
	# --- guns ------------------------------------------------------------------------------------------------------------
	await _slot("weapon:blaster")
	await _action("fire", "primary", "Fire a gun (LMB, blaster, into the sky)", "press", n, {"down": "primary", "up": "primary", "hold": 4},
		func(_t: int) -> void: l.pitch = 0.9; l.yaw = 0.0; await _wait(0.4))
	# the reload of a gun is measured in a mode with ammo (only=reload, below): in this mode there is nothing to reload and R only gives a small chime
	var target := _find_npc()
	if target != Vector3.INF:
		await _action("hit", "primary", "Shoot a target (hit confirmed by the server)", "press", n, {"down": "primary", "up": "primary", "hold": 4, "confirm": "hit", "window": 50},
			func(_t: int) -> void: _aim_at(_find_npc() + Vector3(0, 1.1, 0)); await _wait(0.5))
	else:
		print("[gate_response] no target arrived from the server; hit not measured")
	# --- use (E) ------------------------------------------------------------------------------------------------------------
	await _slot("tool:physgun")
	l.yaw = 0.0; l.pitch = 0.0
	var chair := await _spawn_prop("furniture_chair_a", l.global_position + fwd * 1.6, true)
	await _wait(1.0)
	await _action("use", "other", "Use (E) on a chair", "press", n, {"down": "use", "up": "use", "hold": 3, "window": 40},
		func(_t: int) -> void: l.pitch = 0.0; l.yaw = 0.0; _aim_at(chair.global_position + Vector3(0, 0.3, 0)); await _wait(0.6),
		func(_t: int) -> void:
			await _wait(0.8)
			if l.seat != null: _send("use", true); _send("use", false); await _wait(1.2))
	# --- the extras: look, hotbar -------------------------------------------------------------------------
	l.yaw = 0.0; l.pitch = 0.0
	await _slot("tool:physgun")
	Game.set_slot(1, "tool:gravgun")
	await _action("look", "other", "Mouse look (mouse motion)", "press", n, {"motion": Vector2(30, 0), "count_view": true, "window": 10},
		func(_t: int) -> void: await _wait(0.4))
	await _action("hotbar", "other", "Hotbar switch (key 2)", "press", n, {"down": "slot_2", "up": "slot_2", "hold": 3, "window": 24},
		func(t: int) -> void:
			Game.select(0); await _wait(0.9),
		func(_t: int) -> void: Game.select(0); await _wait(0.2))
	if not quick and lag <= 0.0 and ids.is_empty():
		await _extras()
		await _matrix()
	_finish()

## Items 10, 11, 17: every tool x LMB, RMB, R x a prop, a block, the sky. Records whether hand and sound answered.
const MATRIX_TOOLS := ["physgun", "gravgun", "weld", "rope", "axis", "thruster", "remover", "paint", "wire", "bucket", "flint", "belt", "seeds"]
func _matrix() -> void:
	var btn := {"lmb": "primary", "rmb": "secondary", "r": "reload"}
	var sky_sig := {}
	var cells := 0; var both := 0
	var silent: Array = []
	l.yaw = 0.0
	for tool: String in MATRIX_TOOLS:
		await _slot("tool:" + tool)
		for b: String in btn:
			for target: String in ["prop", "block", "sky"]:
				var prop := _fresh_prop()
				if prop == null or not is_instance_valid(prop): prop = await _spawn_prop("proto_box_a", Vector3(l.global_position.x, l.global_position.y + 1.0, l.global_position.z - 4.0))
				match target:
					"prop": _aim_at(prop.global_position)
					"block": l.yaw = 0.0; l.pitch = -0.5
					"sky": l.yaw = 0.0; l.pitch = 1.0
				await _wait(0.2)
				var r := await _trial({"down": btn[b], "up": btn[b], "hold": 3, "window": 8})
				var key := "matrix.%s.%s.%s." % [tool, b, target]
				values[key + "hand"] = 1 if r.hand >= 0 else 0
				values[key + "sound"] = 1 if r.sound >= 0 else 0
				values[key + "cross"] = 1 if r.cross >= 0 else 0
				cells += 1
				if r.hand >= 0 and r.sound >= 0: both += 1
				else: silent.append("%s %s on %s (%s%s)" % [tool, b, target, "" if r.hand >= 0 else "no hand", "" if r.sound >= 0 else (" no sound" if r.hand >= 0 else ", no sound")])
				if b == "lmb" and target == "sky":
					var names := {}
					for sn: Array in r.sounds:
						if not _is_mat(str(sn[1])): names[sn[1]] = true
					var ks := names.keys(); ks.sort()
					sky_sig[tool] = "hand %d cross %d sound %s" % [1 if r.hand >= 0 else 0, 1 if r.cross >= 0 else 0, ",".join(ks)]
				# a pending first click of a link tool is cancelled again
				_send("reload", true); _send("reload", false)
				await _wait(0.15)
	var sigs := {}
	for t: String in sky_sig: sigs[sky_sig[t]] = true
	values["matrix.cells"] = cells; values["matrix.cells_with_hand_and_sound"] = both; values["matrix.cells_missing"] = cells - both
	values["matrix.nothing_signatures"] = sigs.size()
	# item 17: cancelling a two-click tool
	for tool: String in ["weld", "rope", "axis"]:
		await _slot("tool:" + tool)
		var prop := _fresh_prop()
		if prop == null: prop = await _spawn_prop("proto_box_a", l.global_position + Vector3(0, 1.0, -4.0))
		_aim_at(prop.global_position); await _wait(0.3)
		_send("primary", true); _send("primary", false)
		await _wait(0.4)
		var r := await _trial({"down": "reload", "up": "reload", "hold": 3, "window": 8})
		values["cancel.%s.sound" % tool] = 1 if r.sound >= 0 else 0
	var md := PackedStringArray()
	md.append("\n#### Tool matrix (items 10, 11, 17): %d cells, hand and sound both answered in %d\n" % [cells, both])
	md.append("Cells without both (first 40 of %d): %s\n" % [silent.size(), "; ".join(silent.slice(0, 40))])
	md.append("\"Nothing there\" (LMB at the sky), one line per tool; %d different answers among %d tools:\n" % [sigs.size(), sky_sig.size()])
	for t: String in sky_sig: md.append("- %s: %s" % [t, sky_sig[t]])
	_matrix_md = "\n".join(md) + "\n"


## True while the blaster in hand is tilted for a reload (the viewmodel's own reload value, set when the server's RELOADING arrives).
func _tilting() -> bool:
	var h: WeaponHandler = w.handler_for("weapon:blaster")
	return h != null and is_instance_valid(h._vm) and h._vm.reload > 0.01

## Items 3 and 6: a real reload. The server runs an ammo mode (Barricade: ./gd run -- --server --map=town --mode=barricade ...), the blaster is shot twice
## so that the magazine is not full, then R is pressed. Sandbox has no ammo (the blaster only gives a check sound there), so the row measured in Sandbox
## says nothing about whether a real reload reacts before the server does. Keys: response.<lag>.reload.reload_real.*
func _reload_real(n: int) -> void:
	l.yaw = 0.0; l.pitch = 0.9
	await _slot("weapon:blaster")
	if not w.mode.uses_ammo(): print("[gate_response] RELOAD NOT MEASURED: the mode has no ammo (%s)" % w.mode.id); return
	var cd := float(WeaponNet.def_key("blaster").get("cd", 0.3))
	var shots := func() -> void:    # two shots into the sky, so that the magazine is not full (a press lasts a few frames: the controller reads the buttons once a frame)
		l.pitch = 0.9
		for i in 2:
			_send("primary", true)
			for f in 4: await get_tree().process_frame
			_send("primary", false); await _wait(maxf(cd, 0.3) + 0.15)
	# the first reload of a session is slower for reasons that are not the reload (the hand is still settling): one that is not counted
	await shots.call()
	_send("reload", true); for f in 4: await get_tree().process_frame
	_send("reload", false)
	await _wait(2.5 + lag * 2.0)
	await _action("reload_real", "reload", "Reload the gun with ammo (R, blaster, %s)" % w.mode.id, "press", n, {"down": "reload", "up": "reload", "hold": 3, "window": 40, "tilt": _tilting},
		func(_t: int) -> void:
			await shots.call()
			print("[gate_response] before the reload: ammo ", w.combat.weapons.state.get(1))
			await _wait(0.8 + lag * 2.0),
		func(_t: int) -> void: await _wait(2.4 + lag * 2.0))   # the reload takes its time before the next trial

## Items 8, 24, 25, 39, 41, 45, 52, 53, 57, 58, 60, 83: one-off probes that need the windowed client.
func _extras() -> void:
	l.yaw = 0.0; l.pitch = 0.0
	await _slot("tool:physgun")
	var fwd := Vector3(0, 0, -1)
	var box := _fresh_prop()
	if box == null: box = await _spawn_prop("proto_box_a", l.eye_pos() + fwd * 5.0 + Vector3(0, -0.6, 0))
	await _wait(0.8)
	# 8: the wheel while holding; 24: the hum while holding; 25: turning the held prop
	_aim_at(box.global_position); await _wait(0.4)
	await _action("wheel", "other", "Physgun wheel while holding (wheel up)", "press", 3, {"down": "wheel_up", "up": "", "window": 14},
		func(_t: int) -> void:
			box = await _need_box()
			_aim_at(box.global_position); await _wait(0.3); _send("primary", true); await _wait(0.9),
		func(_t: int) -> void: _send("primary", false); await _wait(0.5))
	box = await _need_box()
	_aim_at(box.global_position); await _wait(0.5)
	_send("primary", true); await _wait(0.9)
	var hum := false
	for k: String in Sfx._loops:
		var p: Variant = Sfx._loops[k]
		if k.contains("hum") and is_instance_valid(p) and (p as Node).is_inside_tree() and p.playing: hum = true
	values["probe.hum_while_holding"] = 1 if hum else 0
	_loops_seen = ", ".join(Sfx._loops.keys())
	var q0 := box.global_transform.basis.get_rotation_quaternion()
	_send("reload", true)
	for i in 12:
		var m := InputEventMouseMotion.new(); m.relative = Vector2(25, 0); m.position = get_viewport().get_visible_rect().size / 2.0
		Input.parse_input_event(m)
		await get_tree().process_frame
	_send("reload", false)
	await _wait(0.7)
	var turned := rad_to_deg(q0.angle_to(box.global_transform.basis.get_rotation_quaternion()))
	values["probe.held_prop_turned_deg"] = snappedf(turned, 0.1)
	_send("primary", false); await _wait(0.6)
	# 39, 45: every weapon
	var wj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons.json"))
	var wkeys: Array = wj.keys()
	var wrows: Array = []
	var identical := 0
	for key: String in wkeys:
		await _slot("weapon:" + key)
		l.pitch = 0.9; l.yaw = 0.0
		var cd: float = float(wj[key].get("cd", 0.3))
		var trials: Array = []
		for t in 3:
			await _wait(maxf(cd + 0.2, 0.45))
			var r := await _trial({"down": "primary", "up": "primary", "hold": 3, "window": 12, "light": true})
			trials.append(r)
		var hs: Array = trials.map(func(x: Dictionary) -> int: return 999 if x.hand < 0 else x.hand)
		var ss: Array = trials.map(func(x: Dictionary) -> int: return 999 if x.sound < 0 else x.sound)
		var ls: Array = trials.map(func(x: Dictionary) -> int: return 999 if x.light < 0 else x.light)
		var rep := 0
		for t in range(1, trials.size()):
			var a: Array = trials[t - 1].sounds.filter(func(e: Array) -> bool: return e[0] <= 3)
			var b: Array = trials[t].sounds.filter(func(e: Array) -> bool: return e[0] <= 3)
			if not a.is_empty() and not b.is_empty() and a[0].slice(1) == b[0].slice(1) and a[0][1] == b[0][1]: rep += 1
		var kk := "weapon.%s." % key
		values[kk + "hand_max"] = hs.max(); values[kk + "sound_max"] = ss.max(); values[kk + "repeats"] = rep
		if str(wj[key].get("type", "gun")) in ["gun", "projectile"]: values[kk + "light_max"] = ls.max()   # a knife has no light or particles to show
		identical += rep
		wrows.append("| %s | %s | %s | %s | %d of %d |" % [key, "-" if hs.max() >= 999 else str(hs.max()), "-" if ss.max() >= 999 else str(ss.max()), "-" if ls.max() >= 999 else str(ls.max()), rep, trials.size() - 1])
	values["weapon.identical_repeats"] = identical
	_weapons_md = "\n#### Every weapon, one shot at the sky (items 39, 45): frames until hand, sound and effect (light, particles, tracer); shots whose sound repeated the last one exactly (name, pitch, volume)\n\n| Weapon | Hand | Sound | Effect | Repeats |\n|---|---|---|---|---|\n" + "\n".join(wrows) + "\n"
	# 41: a kill against a hit
	await _slot("weapon:blaster")
	await _wait(0.5)
	var snaps := {}
	for killed: bool in [false, true]:
		await get_tree().process_frame
		var s0 := _sound_state()
		await RenderingServer.frame_post_draw
		var plain := _shot()
		w.combat._cl_hit_confirm([killed, 10])
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		snaps[killed] = {"img": _shot(), "base": plain, "sounds": _started(s0, _sound_state())}
		await _wait(0.8)
	var sa: Array = snaps[false].sounds.map(func(e: Array) -> String: return e[0] + "@" + str(e[1]))
	var sb: Array = snaps[true].sounds.map(func(e: Array) -> String: return e[0] + "@" + str(e[1]))
	values["probe.kill_sound_differs"] = 1 if sa != sb else 0
	var m_hit := _changed_mask(snaps[false].base, snaps[false].img)
	var m_kill := _changed_mask(snaps[true].base, snaps[true].img)
	var diff := 0; var on := 0
	for i in m_hit.size():
		if m_hit[i] != m_kill[i]: diff += 1
		if m_kill[i]: on += 1
	values["probe.kill_marker_pixels"] = on
	values["probe.kill_shape_differs_pixels"] = diff
	# 53, 52: falling, by flying up and switching flight off
	await _slot("tool:physgun")
	var land_ms: Array = []
	await _wait(0.5)
	var rest: Array = []
	for i in 12:
		await RenderingServer.frame_post_draw
		rest.append(cam.global_position.y - (l.global_position.y + l._eye_h))
	var rest_mean := 0.0
	for v: float in rest: rest_mean += v / rest.size()
	var rest_noise := 0.0
	for v: float in rest: rest_noise = maxf(rest_noise, absf(v - rest_mean))
	values["probe.cam_rest_noise_cm"] = snappedf(rest_noise * 100.0, 0.1)
	for h: float in [0.8, 1.6, 6.0]:
		var last0 := int(Sfx._last.get("land", -1))
		var y0 := l.global_position.y
		l.toggle_noclip(); await _wait(0.3)
		l.bot = {"jump": true}
		for i in 400:
			await get_tree().process_frame
			if l.global_position.y >= y0 + h: break
		l.bot = {"move": Vector2.ZERO}
		l.velocity = Vector3.ZERO
		await get_tree().process_frame
		l.velocity = Vector3.ZERO
		l.toggle_noclip()
		l.bot = {}
		var dip := 0.0
		var air := false
		for i in 120:
			await RenderingServer.frame_post_draw
			if not l.is_on_floor(): air = true
			var off: float = cam.global_position.y - (l.global_position.y + l._eye_h) - rest_mean
			dip = minf(dip, off)
			if air and l.is_on_floor(): 
				for j in 15:
					await RenderingServer.frame_post_draw
					dip = minf(dip, cam.global_position.y - (l.global_position.y + l._eye_h) - rest_mean)
				break
		await _wait(0.5)
		var played := int(Sfx._last.get("land", -1)) != last0
		values["probe.fall_%d_cm.land_sound" % int(h * 100.0)] = 1 if played else 0
		values["probe.fall_%d_cm.camera_dip_cm" % int(h * 100.0)] = snappedf(maxf(-dip * 100.0, 0.0), 0.1)
		land_ms.append("%.1f m: sound %s, camera dip %.1f cm" % [h, "yes" if played else "no", maxf(-dip * 100.0, 0.0)])
	_fall_md = "\nSound loops alive while holding a prop: %s\n" % _loops_seen + "\nFalls (items 52, 53; camera at rest moves by up to %.1f cm on its own): " % values["probe.cam_rest_noise_cm"] + "; ".join(land_ms) + "\n"
	# 57, 58 (camera shake) and 95 (the comfort settings) are measured in gate_probe.gd with the real camera code at fixed steps
	Engine.max_fps = 240
	# 60: the field of view eases
	await _wait(0.5)
	var f0 := cam.fov
	Config.set_setting("fov", f0 + 20.0)
	await get_tree().process_frame
	await get_tree().process_frame
	values["probe.fov_first_frame_share"] = snappedf((cam.fov - f0) / 20.0, 0.01)
	await _wait(1.0)
	Config.set_setting("fov", f0)
	await _wait(0.8)
	# 83: a prop flying about is drawn on every frame (144 frames a second against 60 physics ticks)
	Engine.max_fps = 144
	await _slot("tool:gravgun")
	l.pitch = 0.0
	for attempt in 3:
		var ball := await _spawn_prop("proto_box_a", l.eye_pos() + fwd * 3.0 + Vector3(0, -0.3, 0), false)
		await _wait(1.2)
		_aim_at(ball.global_position); await _wait(0.4)
		_send("primary", true)
		for i in 4: await get_tree().process_frame
		_send("primary", false)
		var changes: Array = []          # per frame: did the prop move since the frame before
		var errs: Array = []             # per frame: metres between the drawn pose and where the snapshots put the prop at the start of that frame
		var t_start := Time.get_ticks_usec(); var prev := ball.global_position
		while Time.get_ticks_usec() - t_start < 900000:
			await get_tree().process_frame
			var t_frame := Time.get_ticks_usec() * 0.000001
			await RenderingServer.frame_post_draw   # the pose of the frame just drawn (a sample at the start of the next frame would see the physics tick's pose twice)
			if not is_instance_valid(ball): break
			var p := ball.global_position
			changes.append(p != prev); prev = p
			errs.append(_mirror_error(ball, t_frame))
		var first := changes.find(true); var last := changes.rfind(true)
		var fps := changes.size() / ((Time.get_ticks_usec() - t_start) / 1.0e6)
		values["probe.mirror_fps"] = snappedf(fps, 1.0)
		if fps >= 100.0 and first >= 0 and last - first >= 20:
			var moved := 0
			for i in range(first, last + 1): if changes[i]: moved += 1
			values["probe.mirror_changed_share"] = snappedf(float(moved) / (last - first + 1), 0.01)
			var e: Array = errs.slice(first, last + 1); e.sort()
			values["probe.mirror_err_p95_cm"] = snappedf(e[int(e.size() * 0.95)] * 100.0, 0.01)   # item 83, how far a drawn frame is from where the prop is at that moment
			break
		await _wait(0.5)
	Engine.max_fps = 60

## How far `p` (a mirror) was drawn from the pose its snapshots give for the time `t` (the start of the frame it was drawn in), in metres.
func _mirror_error(p: Prop, t: float) -> float:
	var drawn := p.global_transform; var keep_t := p._posed_t; var snap := p.snap_xf
	var us := Prop.mirror_us; var n := Prop.mirror_poses
	p.mirror_pose(t)
	var d := drawn.origin.distance_to(p.global_transform.origin)
	p._posed_t = keep_t; Prop.mirror_us = us; Prop.mirror_poses = n; p.snap_xf = snap; p.global_transform = drawn
	return d

func _fx_count() -> int:
	var n := 0
	for c: Node in w.get_children(): if not (c is Node3D and not (c as Node3D).visible): n += 1   # pooled effect nodes (gfx/fx_pool.gd) stay in the tree, hidden, between uses
	for t in ["CPUParticles3D", "GPUParticles3D", "Decal"]:
		for x: Node3D in get_tree().root.find_children("*", t, true, false): if x.visible: n += 1
	for t in ["OmniLight3D", "SpotLight3D"]:
		for x: Light3D in get_tree().root.find_children("*", t, true, false):
			if x.light_energy > 0.01 and x.is_visible_in_tree(): n += 1
	return n

## Which pixels of `after` differ from `before` (the marker the call drew), as 0/1 bytes.
func _changed_mask(before: Image, after: Image) -> PackedByteArray:
	var da := before.get_data(); var db := after.get_data()
	var step := 4 if before.get_format() == Image.FORMAT_RGBA8 else 3
	var m := PackedByteArray()
	for i in range(0, mini(da.size(), db.size()) - 2, step):
		m.append(1 if absi(da[i] - db[i]) + absi(da[i + 1] - db[i + 1]) + absi(da[i + 2] - db[i + 2]) > 60 else 0)
	return m

func _mask_diff(a: Image, b: Image) -> int:
	var da := a.get_data(); var db := b.get_data()
	var step := 4 if a.get_format() == Image.FORMAT_RGBA8 else 3
	var n := 0
	for i in range(0, mini(da.size(), db.size()) - 2, step):
		var ma := da[i] + da[i + 1] + da[i + 2] > 90
		var mb := db[i] + db[i + 1] + db[i + 2] > 90
		if ma != mb: n += 1
	return n

func _rms(a: Array) -> float:
	var s := 0.0
	for v: float in a: s += v * v
	return sqrt(s / maxf(a.size(), 1))

func _autocorr(a: Array) -> float:
	var mean := 0.0
	for v: float in a: mean += v
	mean /= a.size()
	var num := 0.0; var den := 0.0
	for i in a.size():
		den += (a[i] - mean) * (a[i] - mean)
		if i > 0: num += (a[i] - mean) * (a[i - 1] - mean)
	return num / den if den > 1.0e-12 else 0.0

var _weapons_md := ""
var _loops_seen := ""
var _fall_md := ""

var _matrix_md := ""

## Material sounds (props knocking about) are not the tool's answer.
func _is_mat(nm: String) -> bool:
	return nm.get_slice("_", 0) in ["wood", "soft", "metal", "glass", "stone", "dirt", "plastic", "liquid"]

## A box about five metres ahead, spawned when there is none.
func _need_box() -> Prop:
	var b := _fresh_prop()
	if b == null: b = await _spawn_prop("proto_box_a", Vector3(l.global_position.x, l.global_position.y + 1.0, l.global_position.z - 5.0))
	await _wait(0.5)
	return b

func _fresh_prop() -> Prop:
	var best: Prop = null
	for p: Prop in w.props.props.values():
		if is_instance_valid(p) and p.def_id == "proto_box_a" and p.global_position.distance_to(l.global_position) < 8.0: best = p
	return best

func _find_npc() -> Vector3:
	var views: Dictionary = w.npcs._views
	for v: Node in views.values():
		if is_instance_valid(v): return (v as Node3D).global_position
	return Vector3.INF

# --- results ---------------------------------------------------------------------------------------------------
func _summ(a: Array) -> Array:
	var s := a.duplicate(); s.sort()
	return [s[0], s[s.size() / 2], s[s.size() - 1]]

func _finish() -> void:
	var md := PackedStringArray()
	md.append("### Response with %d ms of pretended round trip (frames at 60 per second; budget 3)\n" % int(lag * 1000.0 + 0.5))
	md.append("| Action | Counted from | Trials | First reaction, frames (median / worst) | Hand | Crosshair | Sound | Click cost, ms (median) |")
	md.append("|---|---|---|---|---|---|---|---|")
	var notes := PackedStringArray()
	for r: Dictionary in rows:
		var key := "response.%s.%s.%s." % [_tag, r.group, r.id]
		var tr: Array = r.trials
		var firsts: Array = tr.map(func(x: Dictionary) -> int: return 999 if x.first < 0 else x.first)
		var hands: Array = tr.map(func(x: Dictionary) -> int: return 999 if x.hand < 0 else x.hand)
		var crosses: Array = tr.map(func(x: Dictionary) -> int: return 999 if x.cross < 0 else x.cross)
		var sounds: Array = tr.map(func(x: Dictionary) -> int: return 999 if x.sound < 0 else x.sound)
		var us: Array = tr.map(func(x: Dictionary) -> int: return int(x.press_us + x.extra_us))
		var f := _summ(firsts); var h := _summ(hands); var c := _summ(crosses); var s := _summ(sounds); var u := _summ(us)
		values[key + "first_med"] = f[1]; values[key + "first_max"] = f[2]
		values[key + "hand_max"] = h[2]; values[key + "cross_max"] = c[2]; values[key + "sound_max"] = s[2]
		values[key + "hand_med"] = h[1]; values[key + "sound_med"] = s[1]; values[key + "cross_med"] = c[1]
		values[key + "click_us_med"] = u[1]; values[key + "click_us_max"] = u[2]
		if r.id == "reload_real":   # the three parts of a reload apart: the arms (local), the gun's tilt and the reload sound (both wait for the server's answer)
			var tl := _summ(tr.map(func(x: Dictionary) -> int: return 999 if x.tilt < 0 else x.tilt))
			var rs := _summ(tr.map(func(x: Dictionary) -> int: return 999 if x.rsound < 0 else x.rsound))
			values[key + "tilt_med"] = tl[1]; values[key + "tilt_max"] = tl[2]; values[key + "rsound_med"] = rs[1]; values[key + "rsound_max"] = rs[2]
			values[key + "trials"] = tr.size()
			notes.append("Real reload, frames after the key: arms %s, gun tilt %s, reload sound %s (median / worst of %d trials; the budget of item 3 is 3 frames for each)\n" % [h[1], tl[1], rs[1], tr.size()])
		if r.id in ["look", "hotbar"]:
			var vv := _summ(tr.map(func(x: Dictionary) -> int: return 999 if x.view < 0 else x.view))
			values[key + "view_max"] = vv[2]
		var confirms: Array = tr.map(func(x: Dictionary) -> int: return 999 if x.confirm < 0 else x.confirm)
		if r.id in ["hit", "spawn_prop"]:
			var cf := _summ(confirms); values[key + "confirm_med"] = cf[1]; values[key + "confirm_max"] = cf[2]
		var names := {}
		for x: Dictionary in tr: for sn: Array in x.sounds: names[sn[1]] = true
		var show := func(v: int) -> String: return "-" if v >= 999 else str(v)
		md.append("| %s | %s | %d | %s / %s | %s | %s | %s | %.2f |" % [r.label, r.from, tr.size(), show.call(f[1]), show.call(f[2]), show.call(h[1]), show.call(c[1]), "%s %s" % [show.call(s[1]), ", ".join(names.keys().slice(0, 3))], float(u[1]) / 1000.0])
	var ammo_run := str(Config.args.get("only", "")) == "reload"   # a run of its own with its own files: the keys are the ones of the row, the main run no longer has it
	var file_tag := _tag.replace("lag", "ammo") if ammo_run else _tag
	if not notes.is_empty(): md.append("\n" + "\n".join(notes))
	if not ammo_run: values["response.%s.%s" % [_tag, "trials" if str(Config.args.get("only", "")) == "" else "trials_" + str(Config.args.only)]] = rows.size()   # a run of one part must not overwrite the count of the main run
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
		FileAccess.open(out.path_join("values.response.%s.json" % file_tag), FileAccess.WRITE).store_string(JSON.stringify(values, " "))
		FileAccess.open(out.path_join("md.response.%s.md" % file_tag), FileAccess.WRITE).store_string("\n".join(md) + "\n" + _weapons_md + _fall_md + _matrix_md)
	print("\n".join(md))
	print("[gate_response] RESULT DONE ", _tag)
	get_tree().quit(0)
