extends Node
## POLISH gate, WHAT THE PLAYER SEES AND HEARS (items 13, 43, 47, 96): one listen-server process with the real interface in the
## window of the invisible desktop (the same way as the response test), real input events, pictures read from the viewport.
##   ./gd shot 150 -- --host --map=flatgrass --mode=sandbox --port=P --no-save --no-first-run --no-vsync --out=<dir> [--part=far,victim,flash,ammo] --test=res://tests/gate/gate_feel.gd
## far:    item 13, gravity gun on a prop of your own too far away (the tool says "too far") against a frozen prop (it says "not allowed"):
##         the ring round the crosshair, the sound and the words of the two answers must differ.
## victim: item 47, a hit from the east, north, west and south: the arrow on the screen points the right way, the hurt sound plays and the
##         edge of the screen flashes, all within 3 frames of the message.
## flash:  item 96, the worst the game can do to the whole screen (explosions at the player's feet, hits, a rapid gun) for 6 s each; the
##         mean brightness of every drawn frame is read and the opposing changes of 10 % or more are counted in every second (WCAG 2.3.1:
##         at most 3 flashes). The same with the limiter off shows what it holds back.
## ammo:   item 43, in Barricade (ammo): fire while the gun reloads; in Robot League (no guns allowed): fire. A standard answer is a reaction
##         of the hand, the crosshair or a sound within 3 frames (the plan: a click for "not ready", the error answer for "not allowed").
## Writes <out>/values.feel.json and <out>/md.feel.md (--tag=name: values.name.json, md.name.md).
var out := ""
var parts: PackedStringArray = []
var w: World
var l: LocalController
var cam: Camera3D
var values := {}
var md := PackedStringArray()
var _notes: Array[String] = []

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ready() -> void:
	out = str(Config.args.get("out", ""))
	parts = str(Config.args.get("part", "far,victim,flash,ammo")).split(",")
	get_tree().create_timer(170.0).timeout.connect(func() -> void: printerr("[gate_feel] timeout"); _finish())
	Game.session_ready.connect(_start, CONNECT_ONE_SHOT)
	if Game.world != null and Game.me() != null and Game.me().alive: _start.call_deferred()

var _started := false
func _start() -> void:
	if _started: return
	_started = true
	_go()

func _finish() -> void:
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
		var tag := str(Config.args.get("tag", "feel"))   # the ammo part runs in its own process and file
		FileAccess.open(out.path_join("values.%s.json" % tag), FileAccess.WRITE).store_string(JSON.stringify(values, " "))
		FileAccess.open(out.path_join("md.%s.md" % tag), FileAccess.WRITE).store_string("\n".join(md) + "\n")
	print("[gate_feel] RESULT DONE")
	get_tree().quit(0)

func _go() -> void:
	await _wait(3.0)
	_bind()
	Engine.max_fps = 60
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _wait(1.0)
	if parts.has("far"): await _far()
	if parts.has("victim"): await _victim()
	if parts.has("flash"): await _flash()
	if parts.has("ammo"): await _ammo()
	_finish()

func _bind() -> void:
	w = Game.world; l = w.players.local; cam = w.players.camera()
	if not w.ping.noticed.is_connected(_on_notice): w.ping.noticed.connect(_on_notice)

func _on_notice(t: String, _k: int, _p: Vector3) -> void: _notes.append(t)

# --- helpers (the response test's way of seeing) ----------------------------------------------------------------------
func _ev(action: String, pressed: bool) -> InputEvent:
	var e: InputEvent = (InputMap.action_get_events(action)[0] as InputEvent).duplicate()
	if e is InputEventKey: e.pressed = pressed
	elif e is InputEventMouseButton: e.pressed = pressed; e.position = get_viewport().get_visible_rect().size / 2.0
	return e

func _send(action: String, pressed: bool) -> void:
	Input.parse_input_event(_ev(action, pressed)); Input.flush_buffered_events()

## A press that lasts a few drawn frames (the controller reads the buttons once a frame, so a press and release in the same frame is lost).
func _tap(action: String, frames := 4) -> void:
	_send(action, true)
	for i in frames: await get_tree().process_frame
	_send(action, false)

func _aim_at(pt: Vector3) -> void:
	var d := (pt - l.eye_pos()).normalized()
	l.yaw = atan2(-d.x, -d.z); l.pitch = asin(d.y)

func _slot(item: String) -> void:
	Game.set_slot(0, item); Game.select(0)
	await _wait(0.9)

func _spawn(def: String, pos: Vector3, owner := 1, frozen := false) -> Prop:
	var p := w.props.spawn(def, Transform3D(Basis(), pos), owner, frozen)
	await _wait(0.5)
	return p

func _img() -> Image: return get_viewport().get_texture().get_image()

func _crop(img: Image, half: int) -> Image:
	var c := img.get_size() / 2
	return img.get_region(Rect2i(c.x - half, c.y - half, half * 2, half * 2))

func _changed(a: Image, b: Image, thr := 40) -> PackedByteArray:
	var da := a.get_data(); var db := b.get_data()
	var step := 4 if a.get_format() == Image.FORMAT_RGBA8 else 3
	var m := PackedByteArray()
	for i in range(0, mini(da.size(), db.size()) - 2, step):
		m.append(1 if absi(da[i] - db[i]) + absi(da[i + 1] - db[i + 1]) + absi(da[i + 2] - db[i + 2]) > thr else 0)
	return m

func _count(m: PackedByteArray) -> int:
	var n := 0
	for v in m: n += v
	return n

func _differ(a: PackedByteArray, b: PackedByteArray) -> int:
	var n := 0
	for i in mini(a.size(), b.size()): if a[i] != b[i]: n += 1
	return n

func _players() -> Array:
	var a := get_tree().root.find_children("*", "AudioStreamPlayer", true, false)
	a.append_array(get_tree().root.find_children("*", "AudioStreamPlayer3D", true, false))
	return a

func _sound_state() -> Dictionary:
	var d := {}
	for p: Node in _players(): d[p.get_instance_id()] = [p.playing, p.stream.get_instance_id() if p.stream != null else 0, p.get_playback_position() if p.playing else 0.0, p]
	return d

func _sounds_since(before: Dictionary) -> Array:
	var names: Array = []
	var now := _sound_state()
	for id: int in now:
		var n: Array = now[id]
		if not n[0]: continue
		var b: Array = before.get(id, [false, 0, 0.0, null])
		if not b[0] or b[1] != n[1] or n[2] < b[2] - 0.02:
			var s: AudioStream = (n[3] as Node).stream
			names.append(s.resource_path.get_file() if s != null and s.resource_path != "" else "(generated)")
	return names

## The first-person hand as one list of numbers (every transform under the camera), as in the response test.
func _hand() -> PackedFloat32Array:
	var v := PackedFloat32Array()
	if cam != null and is_instance_valid(cam): _walk(cam, v, 0)
	return v

func _walk(n: Node, v: PackedFloat32Array, depth: int) -> void:
	for c in n.get_children():
		if c is Node3D:
			var t: Transform3D = c.transform
			v.append(1.0 if c.visible else 0.0)
			v.append_array([t.origin.x, t.origin.y, t.origin.z, t.basis.x.x, t.basis.x.y, t.basis.x.z, t.basis.y.x, t.basis.y.y, t.basis.y.z, t.basis.z.x, t.basis.z.y, t.basis.z.z])
			if depth < 8: _walk(c, v, depth + 1)

func _dist(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	if a.size() != b.size(): return 1.0e9
	var s := 0.0
	for i in a.size(): s += absf(a[i] - b[i])
	return s

## Presses `action`, watches `window` drawn frames: [first frame of a change of the hand, of the picture in the middle, of a sound (-1 = none)] and the sounds heard.
func _answer(action: String, window := 14, use_hand := true) -> Dictionary:
	var prev := _hand(); var noise := 0.0
	var base := _crop(_img(), 60)
	for i in 6:
		await RenderingServer.frame_post_draw
		var h := _hand(); noise = maxf(noise, _dist(prev, h)); prev = h
		base = _crop(_img(), 60)
	var s0 := _sound_state()
	await get_tree().process_frame
	_send(action, true)
	var r := {"hand": -1, "cross": -1, "sound": -1, "sounds": []}
	var thr := maxf(noise * 4.0, 0.0004)
	for i in window:
		await RenderingServer.frame_post_draw
		if i == 3: _send(action, false)
		if r.hand < 0 and _dist(prev, _hand()) > thr: r.hand = i
		if r.cross < 0 and _count(_changed(base, _crop(_img(), 60))) > 6: r.cross = i
		var sn := _sounds_since(s0)
		if r.sound < 0 and not sn.is_empty(): r.sound = i; r.sounds = sn
	_send(action, false)
	var first := -1
	for c: int in [r.hand if use_hand else -1, r.cross, r.sound]: if c >= 0 and (first < 0 or c < first): first = c   # while a gun reloads its hand always moves: only picture and sound count there
	r["first"] = first
	return r

# --- 13 -------------------------------------------------------------------------------------------------------------------
func _far() -> void:
	var me := Game.me()
	me.admin = false
	get_viewport().disable_3d = true            # only interface pixels are compared
	await _slot("tool:gravgun")
	l.yaw = 0.0; l.pitch = 0.0
	var fwd := Vector3(0, 0, -1)
	var sky_base: Image
	l.pitch = 1.0; await _wait(0.6); sky_base = _crop(_img(), 60); l.pitch = 0.0
	get_viewport().disable_3d = false
	var far := await _spawn("proto_box_a", l.eye_pos() + fwd * 12.0 + Vector3(0, -0.4, 0), 1, false)
	var frozen := await _spawn("proto_box_a", l.eye_pos() + fwd * 4.0 + Vector3(2.5, -0.4, 0), 1, true)
	var sigs := {}
	for case_name: String in ["far", "denied"]:
		var prop: Prop = far if case_name == "far" else frozen
		get_viewport().disable_3d = false
		_aim_at(prop.global_position); await _wait(0.5)
		get_viewport().disable_3d = true
		await _wait(0.3)
		var hover := _changed(sky_base, _crop(_img(), 60))      # the ring before any click: what a click would do
		_notes.clear()
		var fb := w.tools.feedback
		var r := await _answer("primary", 16)
		await _wait(0.25)
		sigs[case_name] = {"hover": hover, "outcome": fb.clicked, "sounds": r.sounds.filter(func(n: String) -> bool: return not n.begins_with("n_z")), "text": _notes.back() if not _notes.is_empty() else "", "first": r.first}
		values["feel.%s.outcome" % case_name] = int(fb.clicked)
		values["feel.%s.hover_pixels" % case_name] = _count(hover)
		values["feel.%s.first_frames" % case_name] = r.first if r.first >= 0 else 999
		print("[gate_feel] %s: outcome %d, ring pixels %d, sounds %s, text '%s'" % [case_name, fb.clicked, _count(hover), str(sigs[case_name].sounds), sigs[case_name].text])
		get_viewport().disable_3d = false
		await _wait(0.3)
		await _tap("reload")
	var a: Dictionary = sigs.far; var b: Dictionary = sigs.denied
	values["feel.far_vs_denied.outcome_differs"] = 1 if a.outcome != b.outcome and a.outcome >= 0 else 0
	values["feel.far_vs_denied.ring_differs_pixels"] = _differ(a.hover, b.hover)
	values["feel.far_vs_denied.sound_differs"] = 1 if str(a.sounds) != str(b.sounds) else 0
	values["feel.far_vs_denied.text_differs"] = 1 if a.text != "" and b.text != "" and a.text != b.text else 0
	md.append("\n#### Too far against not allowed (item 13), gravity gun\n")
	md.append("| Case | Outcome | Ring pixels | Sounds | Words |\n|---|---|---|---|---|")
	for k: String in sigs: md.append("| %s | %d | %d | %s | %s |" % [k, sigs[k].outcome, _count(sigs[k].hover), ", ".join(sigs[k].sounds), sigs[k].text])
	me.admin = true
	w.props.remove(far.pid); w.props.remove(frozen.pid)

# --- 47 -------------------------------------------------------------------------------------------------------------------
func _victim() -> void:
	var me := Game.me()
	await _slot("tool:physgun")
	l.yaw = 0.0; l.pitch = 0.0
	await _wait(0.5)
	get_viewport().disable_3d = true
	var hud: Node = get_tree().get_first_node_in_group("ui_root").get("hud") if get_tree().get_first_node_in_group("ui_root") != null else null
	if hud == null: print("[gate_feel] no HUD found, victim not measured"); get_viewport().disable_3d = false; return
	var dirs := {"front": Vector3(0, 0, -1), "right": Vector3(1, 0, 0), "back": Vector3(0, 0, 1), "left": Vector3(-1, 0, 0)}   # where the shot came FROM; the camera looks along -z
	var worst := 0.0; var firsts: Array = []; var snd_ok := 0; var flash_ok := 0; var arrow_ok := 0
	for k: String in dirs:
		await _wait(1.8)          # the last arrow and the vignette are gone (and the limiter has refilled)
		me.health = 100
		var base := _img()
		await RenderingServer.frame_post_draw
		var s0 := _sound_state()
		var hurt0: int = Sfx._last.get("hurt", -1)
		var from: Vector3 = dirs[k]
		# the server's message to the victim: the amount and the direction the shot travelled (from the source toward the victim)
		w.combat._cl_damage([15, -from])
		var first_arrow := -1; var first_flash := -1; var first_sound := -1
		var best_arrow := 0.0
		var img_arrow: Image = null
		for i in 10:
			await RenderingServer.frame_post_draw
			var cur := _img()
			var size := cur.get_size()
			var m := _changed(base, cur, 60)
			# the arrow (the wedge of ui/crosshair.gd and its pointer): changed pixels in a band round its radius; the flash: changed pixels at the very border
			var sx := float(size.x); var sy := float(size.y)
			var cx := 0.0; var cy := 0.0; var n := 0; var edge := 0
			var wedge_r := clampf(sy * 0.26, 150.0, 320.0)   # the radius ui/crosshair.gd draws the hit wedge at; the band covers its width and the pointer
			for y in range(0, size.y, 2):
				for x in range(0, size.x, 2):
					if m[y * size.x + x] == 0: continue
					var dx := x - sx * 0.5; var dy := y - sy * 0.5
					var r := sqrt(dx * dx + dy * dy)
					if r > wedge_r - 22.0 and r < wedge_r + 42.0 and x > 20 and x < size.x - 20 and y > 20 and y < size.y - 20: cx += dx; cy += dy; n += 1
					if x < 8 or y < 8 or x > size.x - 9 or y > size.y - 9: edge += 1
			if first_arrow < 0 and n >= 30:
				first_arrow = i; best_arrow = rad_to_deg(atan2(cy / n, cx / n)); img_arrow = cur
			if first_flash < 0 and edge >= 40: first_flash = i
			if first_sound < 0 and (int(Sfx._last.get("hurt", -1)) != hurt0 or not _sounds_since(s0).is_empty()): first_sound = i
		# screen angle of the arrow: 0 = right, 90 = down (y grows downward); "front" (source ahead) points up = -90
		var want: float = {"front": -90.0, "right": 0.0, "back": 90.0, "left": 180.0}[k]
		var err := absf(wrapf(best_arrow - want + 180.0, 0.0, 360.0) - 180.0) if first_arrow >= 0 else 180.0
		worst = maxf(worst, err)
		if first_arrow >= 0 and err <= 25.0: arrow_ok += 1
		if first_flash >= 0: flash_ok += 1
		if first_sound >= 0: snd_ok += 1
		firsts.append(maxi(first_arrow, maxi(first_flash, first_sound)) if first_arrow >= 0 and first_flash >= 0 and first_sound >= 0 else 999)
		print("[gate_feel] victim from the %s: arrow at frame %d (angle %.0f, wanted %.0f), edge flash at frame %d, sound at frame %d" % [k, first_arrow, best_arrow, want, first_flash, first_sound])
	values["feel.victim.directions"] = dirs.size()
	values["feel.victim.arrow_right_way"] = arrow_ok
	values["feel.victim.arrow_worst_error_deg"] = snappedf(worst, 1.0)
	values["feel.victim.sound"] = snd_ok
	values["feel.victim.edge_flash"] = flash_ok
	values["feel.victim.all_three_within_frames"] = firsts.max()
	get_viewport().disable_3d = false
	me.health = 100
	md.append("\n#### The victim of a hit (item 47)\n\nFour directions: the arrow points the right way in %d of 4 (worst error %.0f degrees), the hurt sound plays in %d, the edge of the screen flashes in %d; slowest of the three: %s frames.\n" % [arrow_ok, worst, snd_ok, flash_ok, str(firsts.max())])

# --- 96 -------------------------------------------------------------------------------------------------------------------
var _lum: Array = []     ## [msec, mean luminance] per drawn frame

func _luminance() -> float:
	var im := _img()
	im.resize(48, 27, Image.INTERPOLATE_BILINEAR)
	var s := 0.0
	var d := im.get_data()
	var step := 4 if im.get_format() == Image.FORMAT_RGBA8 else 3
	var n := 0
	for i in range(0, d.size() - 2, step):
		var r := pow(d[i] / 255.0, 2.2); var g := pow(d[i + 1] / 255.0, 2.2); var b := pow(d[i + 2] / 255.0, 2.2)
		s += 0.2126 * r + 0.7152 * g + 0.0722 * b; n += 1
	return s / maxf(n, 1)

## Flashes per second (WCAG 2.3.1): a flash is a pair of opposing changes of at least 10 % relative luminance, the darker state below 0.8.
## Returns [the most flashes in any one second, the largest swing].
func _flashes(series: Array) -> Array:
	var events: Array = []     ## msec of every change of direction that is 0.1 or more
	var ref: float = series[0][1]; var dir := 0
	var lo := ref; var hi := ref
	for s: Array in series:
		var v: float = s[1]
		lo = minf(lo, v); hi = maxf(hi, v)
		if dir == 0:
			if absf(v - ref) >= 0.1: dir = 1 if v > ref else -1; events.append(s[0]); ref = v
		elif dir == 1:
			if v > ref: ref = v
			elif ref - v >= 0.1: dir = -1; events.append(s[0]); ref = v
		else:
			if v < ref: ref = v
			elif v - ref >= 0.1: dir = 1; events.append(s[0]); ref = v
	var most := 0
	for i in events.size():
		var n := 0
		for j in range(i, events.size()):
			if events[j] - events[i] < 1000: n += 1
		most = maxi(most, n / 2)   # two opposing changes make one flash
	return [most, hi - lo]

func _stim_run(kind: String, seconds: float) -> Array:
	_lum = []
	var t_end := Time.get_ticks_msec() + int(seconds * 1000.0)
	var next := 0
	var here := l.global_position
	var me := Game.me()
	if kind == "gun":
		await _slot("weapon:smg")
		l.pitch = -0.2
		_send("primary", true)
	while Time.get_ticks_msec() < t_end:
		await RenderingServer.frame_post_draw
		_lum.append([Time.get_ticks_msec(), _luminance()])
		if Time.get_ticks_msec() >= next:
			match kind:
				"explosions":
					next = Time.get_ticks_msec() + 100
					Fx.explosion(w, here + Vector3(randf_range(-2, 2), 0, randf_range(-3.5, -1.5)), 4.0)   # close to the lens: the light reaches the whole view
				"hits":
					next = Time.get_ticks_msec() + 100
					me.health = 100
					w.combat._cl_damage([20, Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()])
				"both":
					next = Time.get_ticks_msec() + 120
					me.health = 100
					w.combat._cl_damage([20, Vector3.RIGHT]); Fx.explosion(w, here + Vector3(randf_range(-2, 2), 0, -4), 2.5)
				"gun": next = Time.get_ticks_msec() + 1000000
	if kind == "gun": _send("primary", false)
	return _flashes(_lum)

func _flash() -> void:
	l.yaw = 0.0; l.pitch = 0.0
	await _slot("tool:physgun")
	await _wait(0.5)
	var worst := 0; var swing := 0.0
	var rows: Array = []
	for gated: bool in [true, false]:
		Comfort.gate_off = not gated
		for kind: String in ["explosions", "hits", "both", "gun"]:
			await _wait(1.2)
			var r: Array = await _stim_run(kind, 6.0)
			var key := "flash.%s.%s." % ["limited" if gated else "unlimited", kind]
			values[key + "per_second"] = r[0]; values[key + "swing"] = snappedf(r[1], 0.01)
			if gated: worst = maxi(worst, r[0])
			swing = maxf(swing, r[1])
			rows.append("| %s | %s | %d | %.2f |" % ["limiter on" if gated else "limiter off", kind, r[0], r[1]])
			print("[gate_flash] ", rows.back())
	Comfort.gate_off = false
	values["flash.worst_per_second"] = worst
	values["flash.largest_swing"] = snappedf(swing, 0.01)
	md.append("\n#### Full-screen flashes (item 96): the most flashes in one second over 6 s of the worst the game does, and the largest swing of the mean brightness (0 to 1)\n")
	md.append("| Limiter | Stimulus | Flashes in the worst second | Largest swing |\n|---|---|---|---|")
	md.append_array(rows)

# --- 43 -------------------------------------------------------------------------------------------------------------------
func _switch(map: String, mode: String) -> bool:
	Game.change_session(map, mode)
	for i in 150:
		await _wait(0.1)
		if Game.world != null and Game.world.players.local != null and Game.me() != null and Game.me().alive and Game.world.mode.id == mode: break
	await _wait(3.0)
	if Game.world == null or Game.world.mode.id != mode: print("[gate_feel] could not enter ", mode); return false
	_bind()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	return true

func _ammo() -> void:
	var rows: Array = []
	if await _switch("town", "barricade"):
		await _slot("weapon:blaster")
		l.yaw = 0.0; l.pitch = 0.9
		await _tap("primary"); await _wait(0.7)
		await _tap("reload")
		await _wait(0.25)      # the reload has begun on the host (no pretended delay here)
		var wh: Object = w.handler_for("weapon:blaster")
		print("[gate_feel] before firing: ammo ", w.combat.weapons.state.get(1), " reloading ", Time.get_ticks_msec() / 1000.0 < float(wh.get("_reload_end")), " reload_total ", wh.get("_reload_total"))
		get_viewport().disable_3d = true      # the interface only: the world of a wave mode moves by itself and the crosshair picture must not read that
		await _wait(0.2)
		var r := await _answer("primary", 14, false)
		get_viewport().disable_3d = false
		values["feel.fire_reloading.first_frames"] = r.first if r.first >= 0 else 999
		rows.append("| Fire while the gun reloads (Barricade) | %s | %s |" % ["silent" if r.first < 0 else str(r.first), ", ".join(r.sounds)])
		print("[gate_feel] fire while reloading: ", r)
		await _wait(2.5)
	if await _switch("robot_arena", "robots"):
		await _slot("weapon:blaster")
		l.yaw = 0.0; l.pitch = 0.9
		var r := await _answer("primary", 14)
		values["feel.fire_forbidden.first_frames"] = r.first if r.first >= 0 else 999
		values["feel.fire_forbidden.mode_forbids"] = 0 if Game.world.mode.can_use_weapon(Game.me()) else 1
		rows.append("| Fire where the mode forbids guns (Robot League) | %s | %s |" % ["silent" if r.first < 0 else str(r.first), ", ".join(r.sounds)])
		print("[gate_feel] fire where forbidden: ", r)
	md.append("\n#### Firing when it cannot fire (item 43): frames until the hand, the crosshair or a sound answers\n")
	md.append("| Case | First answer, frames | Sounds |\n|---|---|---|")
	md.append_array(rows)
