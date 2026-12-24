extends Node
## POLISH gate, probes that need no window: flight, jump forgiveness, click buffering, volume, music ducking, and a few
## readings of the settings code. Headless listen server with the scripted player (LocalController.bot):
##   ./gd run -- --host --map=flatgrass --port=P --no-ui --no-save --out=<dir> [--quick] --test=res://tests/gate/gate_probe.gd
## Writes <out>/values.probe.json and <out>/md.probes.md. Items: 7, 48, 50, 51, 52, 57, 58, 60 (default), 70, 72, 95.
const B := preload("res://tests/b_util.gd")
var out := ""
var quick := false
var w: World
var l: LocalController
var values := {}
var notes := PackedStringArray()
var _cam_sampling := false
var _cam_worst := 0.0         ## the largest distance of the camera from the eye of the body seen in _process (metres)
var _home := Vector3.ZERO     ## where the player starts: open ground (the flight and fall tests end in a pit)

func _ready() -> void:
	out = str(Config.args.get("out", ""))
	quick = Config.args.has("quick")
	process_priority = 1000
	get_tree().create_timer(170.0).timeout.connect(func() -> void: printerr("[gate_probe] timeout"); _finish())
	await get_tree().create_timer(4.0).timeout
	w = Game.world; l = w.players.local
	_home = l.global_position
	_static()
	await _volume()
	await _ducking()
	await _flight()
	await _jump_forgiveness()
	await _click_buffer()
	await _leave_flight()
	await _uncrouch()
	await _body_camera()
	await _comfort()   # before the falls: those leave the player standing in a hole
	await GateVehicle.run(w, values, notes, _home)   # item 62 and the wheels (tests/gate/gate_vehicle.gd); before the falls, which leave the player in a hole
	await _falls()
	_finish()

func _process(_dt: float) -> void:
	if not _cam_sampling: return
	var rest := l.cam.global_position - (l._prev.lerp(l._cur, Engine.get_physics_interpolation_fraction()) + Vector3.UP * l._eye_h)
	_cam_worst = maxf(_cam_worst, rest.length())

func _phys(n: int) -> void:
	for i in n: await get_tree().physics_frame

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _grounded() -> void:
	l.bot = {"move": Vector2.ZERO}
	for i in 240:
		await get_tree().physics_frame
		if l.is_on_floor(): break
	await _phys(10)

# --- readings of the code ---------------------------------------------------------------------------------
func _read(path: String) -> String: return FileAccess.get_file_as_string(path)

func _static() -> void:
	# readings of the code, kept for the table of notes only: item 95 is judged by what the settings DO (_comfort below)
	var text := ""
	for f in ["res://comfort/comfort.gd", "res://comfort/comfort_page.gd", "res://ui/settings_panel.gd"]: text += _read(f) + "\n"
	var low := text.to_lower()
	values["static.comfort_shake"] = 1 if low.contains("shake_level") else 0
	values["static.comfort_flash"] = 1 if low.contains("flash_level") else 0
	values["static.comfort_bob"] = 1 if low.contains("view_bob") else 0
	values["static.comfort_reduced_motion"] = 1 if low.contains("reduced_motion") else 0
	# every default field of view written in the game
	var re := RegEx.create_from_string("setting\\(\\s*\"fov\"\\s*,\\s*([A-Za-z_.0-9]+)\\s*\\)")
	var defaults := {}
	for f in ["res://player/local_controller.gd", "res://combat/weapons.gd", "res://combat/viewmodel.gd", "res://modes/s_fx.gd", "res://ui/settings_panel.gd"]:
		for m in re.search_all(_read(f)): defaults[m.get_string(1)] = true
	var spd := RegEx.create_from_string("DEFAULT_FOV\\s*:?=\\s*([0-9.]+)").search(_read("res://ui/settings_panel.gd"))
	var nums := {}
	for k: String in defaults:
		if k == "SettingsPanel.DEFAULT_FOV" or k == "DEFAULT_FOV": nums[str(float(spd.get_string(1))) if spd else "?"] = true
		else: nums[str(float(k))] = true
	values["static.fov_distinct_defaults"] = nums.size()
	notes.append("Readings of the code (information only; item 95 is judged by behaviour): settings keys found in comfort and settings files: shake %d, flash %d, bob %d, reduced motion %d. Distinct default field-of-view values: %s." % [values["static.comfort_shake"], values["static.comfort_flash"], values["static.comfort_bob"], values["static.comfort_reduced_motion"], ", ".join(nums.keys())])

# --- volume (72) and music ducking (70) -----------------------------------------------------------------
func _volume() -> void:
	var worst0 := -200.0; var err_half := 0.0
	for bus in [["Master", "vol_master"], ["SFX", "vol_sfx"], ["Music", "vol_music"]]:
		var i := AudioServer.get_bus_index(bus[0])
		Config.set_setting(bus[1], 0.0)
		worst0 = maxf(worst0, AudioServer.get_bus_volume_db(i))
		Config.set_setting(bus[1], 0.5)
		err_half = maxf(err_half, absf(AudioServer.get_bus_volume_db(i) - linear_to_db(0.5)))
		Config.set_setting(bus[1], 1.0 if bus[1] != "vol_music" else 0.4)
	values["volume.zero_db_max"] = snappedf(worst0, 0.1)
	values["volume.half_error_db"] = snappedf(err_half, 0.01)
	notes.append("Volume sliders: set to 0 the loudest bus reads %.0f dB at once (same frame), set to 0.5 the largest error from -6.02 dB is %.2f dB." % [worst0, err_half])

func _ducking() -> void:
	Config.set_setting("music_on", true)
	await _wait(0.4)
	var mb := AudioServer.get_bus_index("Music")
	var base_bus := AudioServer.get_bus_volume_db(mb)
	var base_pl: float = Sfx._music.volume_db
	var lowest := 0.0
	Sfx.play("round_win")
	for i in 40:
		await get_tree().process_frame
		lowest = minf(lowest, minf(AudioServer.get_bus_volume_db(mb) - base_bus, Sfx._music.volume_db - base_pl))
	Config.set_setting("music_on", false)
	values["audio.music_duck_db"] = snappedf(absf(lowest), 0.1)
	notes.append("Music under a stinger (round_win): the music dips by at most %.1f dB." % absf(lowest))

# --- flight (48, 50) ----------------------------------------------------------------------------------------
func _flight() -> void:
	await _grounded()
	# 50: enter flight while running
	l.bot = {"move": Vector2(0, -1), "sprint": true, "yaw": 0.0}
	await _phys(50)
	var v_run := Vector2(l.velocity.x, l.velocity.z).length()
	l.toggle_noclip()
	var v_after := l.velocity.length()
	values["flight.enter_speed_kept"] = snappedf(v_after / maxf(v_run, 0.01), 0.01)
	values["flight.run_speed"] = snappedf(v_run, 0.1)
	# 48: let go at full speed, time to rest
	l.bot = {"move": Vector2(0, -1), "yaw": 0.0, "pitch": 0.0}
	await _phys(75)
	var v_top := l.velocity.length()
	l.bot = {"move": Vector2.ZERO, "yaw": 0.0, "pitch": 0.0}
	var frames := 0
	for i in 240:
		await get_tree().physics_frame
		frames += 1
		if l.velocity.length() < v_top * 0.05: break
	values["flight.glide_s"] = snappedf(frames / 60.0, 0.01)
	values["flight.top_speed"] = snappedf(v_top, 0.1)
	l.toggle_noclip()
	notes.append("Flight: entering at %.1f m/s keeps %.0f %% of the speed; from %.1f m/s the glide to 5 %% takes %.2f s." % [v_run, values["flight.enter_speed_kept"] * 100.0, v_top, frames / 60.0])
	await _grounded()

# --- jump forgiveness (51) --------------------------------------------------------------------------------------
func _jump_forgiveness() -> void:
	await _grounded()
	# a plain jump: how long in the air
	l.bot = {"move": Vector2.ZERO, "jump": true}
	await _phys(1)
	l.bot = {"move": Vector2.ZERO, "jump": false}
	var air := 0
	for i in 200:
		await get_tree().physics_frame
		air += 1
		if i > 5 and l.is_on_floor(): break
	var t_air := air / 60.0
	await _phys(30)
	# buffer: jump again 0.1 s before landing
	l.bot = {"move": Vector2.ZERO, "jump": true}
	await _phys(1)
	l.bot = {"move": Vector2.ZERO, "jump": false}
	await _phys(maxi(int((t_air - 0.1) * 60.0), 1))
	l.bot = {"move": Vector2.ZERO, "jump": true}
	await _phys(2)
	l.bot = {"move": Vector2.ZERO, "jump": false}
	var rebounded := false
	for i in 30:
		await get_tree().physics_frame
		if l.velocity.y > 3.0: rebounded = true; break
	values["jump.air_s"] = snappedf(t_air, 0.01)
	values["jump.buffer_0_1s"] = 1 if rebounded else 0
	await _grounded()
	# coyote: take the ground away, then jump 0.1 s after the feet left it
	var p := l.global_position
	var cx := floori(p.x); var cz := floori(p.z); var cy := floori(p.y - 0.1)
	for dx in range(-1, 2):
		for dz in range(-1, 2): w.voxels.request_block(Vector3i(cx + dx, cy, cz + dz), 0)
	var left := -1
	for i in 120:
		await get_tree().physics_frame
		if not l.is_on_floor() and left < 0: left = i; break
	var jumped := false
	if left >= 0:
		await _phys(6)
		l.bot = {"move": Vector2.ZERO, "jump": true}
		await _phys(2)
		l.bot = {"move": Vector2.ZERO, "jump": false}
		for i in 6:
			await get_tree().physics_frame
			if l.velocity.y > 2.0: jumped = true
		values["jump.coyote_0_1s"] = 1 if jumped else 0
	else:
		notes.append("Coyote probe: the ground did not give way (not measured).")
	notes.append("Jump forgiveness: a jump lasts %.2f s; a press 0.1 s before landing %s; a press 0.1 s after walking off an edge %s." % [t_air, "jumps again" if rebounded else "is lost", ("jumps" if jumped else "is lost") if left >= 0 else "not measured"])
	await _grounded()

# --- click buffering (7) ---------------------------------------------------------------------------------------------
func _click_buffer() -> void:
	Game.set_slot(0, "weapon:blaster"); Game.select(0)
	await _wait(1.0)
	l.bot = {"move": Vector2.ZERO, "pitch": 0.9, "yaw": 0.0}
	await _wait(0.4)
	var h: Variant = w.handler_for("weapon:blaster")
	var shots := 0
	var prev: float = h.get("_cd")
	var cd := 0.28
	var t := 0.0
	var phase := 0
	# first click at 0, second click at 0.18 s (0.10 s before the gun is ready)
	l.bot["primary"] = true
	for i in 70:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		var c: float = h.get("_cd")
		if c > prev + 0.05: shots += 1
		prev = c
		if i == 3: l.bot["primary"] = false
		if i == 11: l.bot["primary"] = true
		if i == 14: l.bot["primary"] = false
	values["click.shots_with_early_second_click"] = shots
	notes.append("Click buffering: two clicks 0.18 s apart with a 0.28 s reload gap fired %d shot(s) in 1.1 s (2 means the early click was kept)." % shots)
	l.bot = {"move": Vector2.ZERO}
	Game.set_slot(0, "block:grass")

# --- leaving flight (49) ----------------------------------------------------------------------------------------------
## Flies up and forward at full speed, lets go in the air, and watches the server: a correction (the corr id the server counts) is the player
## stopped in mid air; a jump of the body between two physics steps would be one too.
func _leave_flight() -> void:
	await _grounded()
	var corr0 := l.corr_echo
	var centre := Vector3(w.voxels.size) * 0.5 - l.global_position
	l.toggle_noclip()
	l.bot = {"move": Vector2(0, -1), "jump": true, "sprint": true, "yaw": atan2(-centre.x, -centre.z), "pitch": 0.0}
	await _phys(60)
	var v_leave := l.velocity
	l.toggle_noclip()
	l.bot = {"move": Vector2.ZERO}
	var step_max := 0.0; var prev := l.global_position
	for i in 300:
		await get_tree().physics_frame
		step_max = maxf(step_max, l.global_position.distance_to(prev)); prev = l.global_position
		if l.is_on_floor(): break
	await _wait(0.5)
	values["flight.leave_corrections"] = l.corr_echo - corr0
	values["flight.leave_speed"] = snappedf(v_leave.length(), 0.1)
	values["flight.leave_max_step_m"] = snappedf(step_max, 0.01)
	notes.append("Leaving flight at %.1f m/s (%.1f up): %d corrections by the server, largest step of the body %.2f m." % [v_leave.length(), v_leave.y, l.corr_echo - corr0, step_max])
	await _grounded()

# --- blocked uncrouch (56) --------------------------------------------------------------------------------------------
func _uncrouch() -> void:
	await _grounded()
	l.bot = {"move": Vector2.ZERO, "crouch": true}
	await _wait(0.4)
	var ceil_body := StaticBody3D.new()   # a ceiling 1.6 m over the feet: higher than a crouched body, lower than a standing one
	ceil_body.collision_layer = Layers.WORLD; ceil_body.collision_mask = 0
	var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(4, 0.2, 4); cs.shape = bs; ceil_body.add_child(cs)
	w.add_child(ceil_body); ceil_body.global_position = l.global_position + Vector3(0, 1.7, 0)
	await _wait(0.2)
	var n0: int = l.uncrouch_refused
	l.bot = {"move": Vector2.ZERO, "crouch": false}
	await _wait(0.6)
	var stayed: bool = l.crouching
	var refused: int = l.uncrouch_refused - n0
	ceil_body.queue_free()
	await _wait(0.4)
	values["uncrouch.refused"] = refused
	values["uncrouch.stayed_low"] = 1 if stayed else 0
	values["uncrouch.stands_when_free"] = 1 if not l.crouching else 0
	notes.append("Blocked uncrouch: the key let go under a ceiling: stays low %s, %d refusal(s) given; stands up when the ceiling is gone: %s." % [stayed, refused, not l.crouching])
	await _grounded()

# --- camera: translation (59), death and respawn (63) --------------------------------------------------------------------
## How far the camera is from the eye of the body (the eye height eases on its own when crouching, the dip is a landing): standing, walking,
## sprinting, a big shake, a gun kick. Shake and kick turn the view; they must not move it.
func _body_camera() -> void:
	await _grounded()
	l.global_position = _home + Vector3(0, 0.3, 0); l.velocity = Vector3.ZERO
	await _grounded()
	await _free_direction()
	var worst := 0.0
	var cases := [["stand", {"move": Vector2.ZERO}], ["walk", {"move": Vector2(0, -1), "yaw": _yaw}], ["sprint", {"move": Vector2(0, -1), "sprint": true, "yaw": _yaw}]]
	for c: Array in cases:
		l.bot = c[1]
		await _wait(0.4)
		_cam_worst = 0.0; _cam_sampling = true   # sampled in _process, after the controller moved the camera in the same frame
		for i in 40:
			await get_tree().process_frame
			if c[0] == "stand" and i == 10: l.shake = 1.0; l.kick = 0.05
		_cam_sampling = false
		worst = maxf(worst, _cam_worst)
	l.bot = {"move": Vector2.ZERO}
	values["comfort.cam_translation_cm"] = snappedf(worst * 100.0, 0.01)
	notes.append("Camera translation (first person; standing with a full shake and a gun kick, walking, sprinting): the camera is never more than %.2f cm from the eye of the body." % (worst * 100.0))
	# death: the view eases out, never cuts; the respawn comes up under a veil that lifts in under a second
	await _grounded()
	var cam_prev := l.cam.global_position
	var step_max := 0.0
	l.die()
	var cover := 0.0; var inside := 0
	for i in 90:
		await get_tree().process_frame
		step_max = maxf(step_max, l.cam.global_position.distance_to(cam_prev)); cam_prev = l.cam.global_position
		cover = maxf(cover, B.avatar_cover(l))
		if l.avatar.visible and l._boom < 0.7: inside += 1   # the own body drawn with the lens still in the head: the back of a head fills the view
	values["probe.death_cam_step_cm"] = snappedf(step_max * 100.0, 0.1)
	values["probe.death_body_inside_lens"] = inside
	values["probe.death_body_cover_pct"] = snappedf(cover * 100.0, 1.0)
	var corr: int = l.corr_echo
	l.respawn(_home, 0.0, corr)
	var a0: float = l._fade_a
	var t0 := Time.get_ticks_msec()
	while l._fade_a > 0.001 and Time.get_ticks_msec() - t0 < 3000: await get_tree().process_frame
	values["probe.respawn_veil_start"] = snappedf(a0, 0.01)
	values["probe.respawn_veil_s"] = snappedf((Time.get_ticks_msec() - t0) / 1000.0, 0.01)
	notes.append("Death and respawn: the camera moved at most %.1f cm in one frame while easing out, the own body was drawn with the lens inside it in %d frames and at most %.0f %% of the picture was its bounding rectangle; the respawn starts under a veil of %.2f that lifts in %.2f s." % [step_max * 100.0, inside, cover * 100.0, a0, values["probe.respawn_veil_s"]])
	await _grounded()

# --- falls (52) ---------------------------------------------------------------------------------------------------------
func _falls() -> void:
	await _grounded()
	var rows: Array = []
	for h: float in [0.6, 1.5]:
		var y0 := l.global_position.y
		var last0 := int(Sfx._last.get("land", -1))
		l.toggle_noclip(); await _phys(10)
		l.bot = {"jump": true}
		for i in 300:
			await get_tree().physics_frame
			if l.global_position.y >= y0 + h: break
		l.bot = {"move": Vector2.ZERO}
		l.velocity = Vector3.ZERO
		await _phys(1)
		l.velocity = Vector3.ZERO
		l.toggle_noclip()
		for i in 120:
			await get_tree().physics_frame
			if i > 5 and l.is_on_floor(): break
		await _wait(0.3)
		var played := int(Sfx._last.get("land", -1)) != last0
		values["fall.%d_cm.land_sound" % int(h * 100.0)] = 1 if played else 0
		rows.append("%.1f m: %s" % [h, "land sound" if played else "silent"])
		await _grounded()
	notes.append("Falls: " + ", ".join(rows) + ".")

# --- comfort settings (57, 58, 95): each control of the Comfort page is used, and what it should change is measured ----------------
func _autocorr(a: Array) -> float:
	var mean := 0.0
	for v: float in a: mean += v
	mean /= a.size()
	var num := 0.0; var den := 0.0
	for i in a.size():
		den += (a[i] - mean) * (a[i] - mean)
		if i > 0: num += (a[i] - mean) * (a[i - 1] - mean)
	return num / den if den > 1.0e-12 else 0.0

func _rms(a: Array) -> float:
	var s := 0.0
	for v: float in a: s += v * v
	return sqrt(s / maxf(a.size(), 1))

## The camera tilt (pitch away from the view) of the real camera code at fixed steps: the same at any real frame rate.
func _sim_tilt(fps: int, n: int) -> Array:
	l.kick = 0.0; l._shake_t = 0.0
	var look := Basis.from_euler(Vector3(l.pitch, l.yaw, 0.0))
	var out_a: Array = []
	for i in n:
		l.shake = 1.8
		l._process(1.0 / fps)
		out_a.append((look.inverse() * l.cam.global_transform.basis).get_euler().x)
	l.shake = 0.0
	return out_a

## The control of the Comfort page whose row starts with `text`: the slider of a row, or the switch itself.
func _control(page: Control, text: String) -> Control:
	for c: Node in page.get_children():
		if c is CheckButton and (c as CheckButton).text.begins_with(text): return c
		if c is HBoxContainer and c.get_child_count() >= 2 and c.get_child(0) is Label and (c.get_child(0) as Label).text == text: return c.get_child(1)
	return null

func _hand(cam: Node3D) -> PackedFloat32Array:
	var v := PackedFloat32Array()
	var todo: Array = [cam]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		for c in n.get_children():
			if c is Node3D:
				var t: Transform3D = c.transform
				v.append_array([t.origin.x, t.origin.y, t.origin.z, t.basis.x.x, t.basis.y.y, t.basis.z.z])
				todo.append(c)
	return v

## How far the first-person hand travels in 1.5 s of walking.
var _walked := 0.0
var _yaw := 0.0
## The way to walk: the first of four directions that is not blocked (the tests before may have left the player against something).
func _free_direction() -> void:
	for y: float in [0.0, PI * 0.5, PI, -PI * 0.5]:
		var from := l.global_position
		l.bot = {"move": Vector2(0, -1), "yaw": y, "pitch": 0.0}
		await _wait(0.5)
		var d := l.global_position.distance_to(from)
		l.bot = {"move": Vector2.ZERO, "yaw": y, "pitch": 0.0}
		await _wait(0.4)
		if d > 1.5: _yaw = y; return
	_yaw = 0.0

func _hand_travel() -> float:
	l.bot = {"move": Vector2(0, -1), "yaw": _yaw, "pitch": 0.0}
	await _wait(0.5)
	var from := l.global_position
	var prev := _hand(l.cam); var total := 0.0
	for i in 90:   # one look per physics step: a headless run draws frames far faster than the game moves
		await get_tree().physics_frame
		var h := _hand(l.cam)
		if h.size() == prev.size(): for j in h.size(): total += absf(h[j] - prev[j])
		prev = h
	_walked = l.global_position.distance_to(from)
	l.bot = {"move": Vector2.ZERO}
	await _wait(0.3)
	return total

func _fov_after_sprint() -> float:
	l.bot = {"move": Vector2(0, -1), "sprint": true, "yaw": _yaw, "pitch": 0.0}
	await _wait(1.2)
	var f := l.cam.fov
	l.bot = {"move": Vector2.ZERO}
	await _wait(0.8)
	return f

func _comfort() -> void:
	for k in ["flash_level", "reduce_shake", "shake_level", "view_bob", "reduced_motion"]:
		if Config.settings.has_section_key("user", k): Config.settings.erase_section_key("user", k)
	var page := VBoxContainer.new(); add_child(page)
	ComfortPage.build(page)
	var s_shake := _control(page, "Camera shake") as HSlider
	var s_flash := _control(page, "Flash intensity") as HSlider
	var t_bob := _control(page, "View bob") as CheckButton
	var t_calm := _control(page, "Reduced motion") as CheckButton
	values["comfort.controls_found"] = (1 if s_shake != null else 0) + (1 if s_flash != null else 0) + (1 if t_bob != null else 0) + (1 if t_calm != null else 0)
	if values["comfort.controls_found"] < 4: page.queue_free(); return
	await _grounded()
	l.global_position = _home + Vector3(0, 0.3, 0); l.velocity = Vector3.ZERO
	await _grounded()
	await _free_direction()
	# camera shake, 57 and 58: smooth in time, the same at any frame rate, and the control removes it
	var s240 := _sim_tilt(240, 240)
	var s60 := _sim_tilt(60, 120)
	var rms240 := _rms(s240); var rms60 := _rms(s60.slice(0, 60))
	values["probe.shake_autocorr"] = snappedf(_autocorr(s240), 0.01)
	values["probe.shake_autocorr_60"] = snappedf(_autocorr(s60), 0.01)
	values["probe.shake_rms_deg"] = snappedf(rad_to_deg(rms240), 0.001)
	values["probe.shake_rate_ratio"] = snappedf(rms60 / maxf(rms240, 1.0e-9), 0.01)
	Config.set_setting("reduce_shake", true)   # the old on/off key, while the slider was never touched
	values["probe.shake_off_rms_deg"] = snappedf(rad_to_deg(_rms(_sim_tilt(60, 60))), 0.0001)
	Config.settings.erase_section_key("user", "reduce_shake")
	s_shake.value = 0.0
	values["probe.shake_level0_rms_deg"] = snappedf(rad_to_deg(_rms(_sim_tilt(60, 60))), 0.0001)
	s_shake.value = 50.0
	values["probe.shake_half_ratio"] = snappedf(_rms(_sim_tilt(240, 240)) / maxf(rms240, 1.0e-9), 0.01)
	s_shake.value = 100.0
	t_calm.button_pressed = true
	values["probe.shake_reduced_rms_deg"] = snappedf(rad_to_deg(_rms(_sim_tilt(60, 60))), 0.0001)
	t_calm.button_pressed = false
	# flash: the hurt vignette of the real HUD
	Comfort.gate_off = true
	var hud := Hud.new(); add_child(hud)
	hud._on_hurt(40, Vector3.ZERO); var f_on: float = hud._flash
	s_flash.value = 0.0
	hud._flash = 0.0; hud._on_hurt(40, Vector3.ZERO); var f_off: float = hud._flash
	s_flash.value = 50.0
	hud._flash = 0.0; hud._on_hurt(40, Vector3.ZERO); var f_half: float = hud._flash
	s_flash.value = 100.0
	hud.queue_free(); Comfort.gate_off = false
	values["comfort.flash_on"] = snappedf(f_on, 0.01); values["comfort.flash_off"] = snappedf(f_off, 0.001); values["comfort.flash_half_ratio"] = snappedf(f_half / maxf(f_on, 1.0e-9), 0.01)
	# view bob: the hand under the camera while walking
	Game.set_slot(0, "weapon:blaster"); Game.select(0); await _wait(1.2)
	var bob_on := await _hand_travel()
	values["comfort.walk_m"] = snappedf(_walked, 0.1)
	t_bob.button_pressed = false
	var bob_off := await _hand_travel()
	t_bob.button_pressed = true
	values["comfort.hand_nodes"] = _hand(l.cam).size() / 6
	values["comfort.hand_travel_bob_on"] = snappedf(bob_on, 0.001); values["comfort.hand_travel_bob_off"] = snappedf(bob_off, 0.001)
	values["comfort.bob_off_ratio"] = snappedf(bob_off / maxf(bob_on, 1.0e-9), 0.01)
	# reduced motion: the widening of the view while sprinting, and the hand
	var fov_normal := await _fov_after_sprint()
	t_calm.button_pressed = true
	var fov_calm := await _fov_after_sprint()
	var calm_hand := await _hand_travel()
	t_calm.button_pressed = false
	values["comfort.sprint_fov_widening_deg"] = snappedf(fov_normal - fov_calm, 0.1)
	values["comfort.calm_hand_ratio"] = snappedf(calm_hand / maxf(bob_on, 1.0e-9), 0.01)
	notes.append("Comfort settings, each driven through its control on the Comfort page: shake rms %.2f deg (autocorrelation %.2f at 240 steps a second, %.2f at 60; size at 60 against 240: %.2f); with the slider at 0 %% %.4f deg, at 50 %% %.2f of the size, with reduced motion %.4f deg. Hurt flash %.2f at 100 %%, %.2f at 0 %%, %.2f of it at 50 %%. Hand travel while walking: %.3f with view bob, %.3f without. Sprint widens the view by %.1f deg, with reduced motion no more than that; hand travel with reduced motion %.2f of normal." % [values["probe.shake_rms_deg"], values["probe.shake_autocorr"], values["probe.shake_autocorr_60"], values["probe.shake_rate_ratio"], values["probe.shake_level0_rms_deg"], values["probe.shake_half_ratio"], values["probe.shake_reduced_rms_deg"], values["comfort.flash_on"], values["comfort.flash_off"], values["comfort.flash_half_ratio"], bob_on, bob_off, values["comfort.sprint_fov_widening_deg"], values["comfort.calm_hand_ratio"]])
	for k in ["flash_level", "reduce_shake", "shake_level", "view_bob", "reduced_motion"]:
		if Config.settings.has_section_key("user", k): Config.settings.erase_section_key("user", k)
	page.queue_free()

func _finish() -> void:
	l.bot = {}
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
		FileAccess.open(out.path_join("values.probe.json"), FileAccess.WRITE).store_string(JSON.stringify(values, " "))
		var md := PackedStringArray(["### Probes without a window\n"])
		for n in notes: md.append("- " + n)
		FileAccess.open(out.path_join("md.probes.md"), FileAccess.WRITE).store_string("\n".join(md) + "\n")
	print("[gate_probe] ", JSON.stringify(values))
	print("[gate_probe] RESULT DONE")
	get_tree().quit(0)
