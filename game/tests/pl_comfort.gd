extends Node
## Polish wave A part two (docs/POLISH.md items 57, 58, 81, 95, 96, 97, 98, 100): comfort settings, noise-based shake that does not depend on the
## frame rate, at most 3 full-screen flashes a second, the pool of effect lights (none on Low, 8 at most elsewhere), nodes back to baseline.
## ./gd run -- --host --map=void --port=34060 --no-ui --no-save --test=res://tests/pl_comfort.gd      (set APPDATA to a scratch folder first)
const T := preload("res://tests/b_util.gd")
var w: World
var l: LocalController

func _ready() -> void:
	get_tree().create_timer(170.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "pl_comfort"))
	await get_tree().process_frame
	w = Game.world
	T.add_floor(w)
	T.player(1, Vector3(0, 0.05, 0))
	l = w.players.local
	await wait(0.3)
	print("[pl] user data folder: ", OS.get_user_data_dir())
	_settings()
	_shake()
	await _flash_rate()
	_page()
	_sites()
	await _shapes()
	await _lights_and_particles()
	await _storm()
	reset()
	T.finish(get_tree(), "pl_comfort")

func wait(s: float) -> void:
	for i in maxi(1, roundi(s * 60.0)): await get_tree().physics_frame

func reset() -> void:
	for k in ["ui_scale", "flash_level", "reduce_shake", "shake_level", "view_bob", "reduced_motion", "quality"]:
		if Config.settings.has_section_key("user", k): Config.settings.erase_section_key("user", k)
	Comfort.clock_override = -1.0

# --- item 95 and the settings --------------------------------------------------------------------------------------------------

func _settings() -> void:
	reset()
	T.ok(Comfort.shake() == 1.0 and Comfort.bob() == 1.0 and Comfort.recoil() == 1.0 and Comfort.fov_kick() == 1.0 and not Comfort.reduced_motion(), "defaults: everything on")
	Config.set_setting("reduce_shake", true)
	T.ok(Comfort.shake_level() == 0.0 and Comfort.shake() == 0.0, "an old save with reduced shake on reads as 0 %")
	Config.set_setting("reduce_shake", false)
	T.ok(Comfort.shake_level() == 100.0 and Comfort.shake() == 1.0, "an old save with it off reads as 100 %")
	Config.set_setting("reduce_shake", true); Config.set_setting("shake_level", 60.0)
	T.ok(is_equal_approx(Comfort.shake(), 0.6), "once the slider has been moved it wins over the old key (%.2f)" % Comfort.shake())
	Config.set_setting("shake_level", 400.0)
	T.ok(Comfort.shake() == 1.0, "the slider is clamped to 100 %")
	Config.set_setting("shake_level", 100.0)
	Config.set_setting("view_bob", false)
	T.ok(Comfort.bob() == 0.0 and Comfort.shake() == 1.0 and Comfort.fov_kick() == 1.0, "view bob off changes the bob only")
	Config.set_setting("view_bob", true)
	Config.set_setting("reduced_motion", true)
	T.ok(Comfort.reduced_motion() and Comfort.shake() == 0.0 and Comfort.bob() == 0.0 and Comfort.fov_kick() == 0.0 and is_equal_approx(Comfort.recoil(), Comfort.RECOIL_CALM), "reduced motion: no shake, no bob, no fov kick, quarter recoil")
	reset()
	Config.set_setting("ui_scale", 10.0)
	T.ok(is_equal_approx(Comfort.ui_scale(), 0.75), "interface size goes down to 75 %")

# --- item 57: noise, small, the same at every frame rate ------------------------------------------------------------------------------

## Runs the real camera code for `secs` at `fps` and returns the largest turn per axis and the turns at multiples of 1/6 s.
func sim_shake(fps: int, secs: float, trauma := 1.0) -> Dictionary:
	l.kick = 0.0; l.shake = trauma; l._shake_t = 0.0
	var look := Basis.from_euler(Vector3(l.pitch, l.yaw, 0.0))
	var dt := 1.0 / fps
	var peak := Vector3.ZERO
	var at := {}
	var sq := 0.0
	var n := roundi(secs * fps)
	for i in n:
		l._process(dt)
		var e := (look.inverse() * l.cam.global_transform.basis).get_euler()
		peak = peak.max(e.abs()); sq += e.length_squared()
		var t6 := (i + 1) * dt * 6.0
		if absf(t6 - roundf(t6)) < 1e-4: at[roundi(t6)] = e
	return {"peak": peak, "at": at, "rms": sqrt(sq / n)}

func _shake() -> void:
	reset()
	var cap := deg_to_rad(Comfort.SHAKE_DEG) + 1e-4
	var runs := {}
	for fps: int in [30, 60, 144]:
		runs[fps] = sim_shake(fps, 1.0)
		var p: Vector3 = runs[fps].peak
		print("[pl] shake at %d fps: peak pitch %.3f yaw %.3f roll %.3f deg, rms %.3f deg" % [fps, rad_to_deg(p.x), rad_to_deg(p.y), rad_to_deg(p.z), rad_to_deg(runs[fps].rms)])
		T.ok(p.x <= cap and p.y <= cap and p.z <= cap * 0.5 and p.x > 0.0, "%d fps: it shakes, and no axis turns more than %.1f degrees (roll half)" % [fps, Comfort.SHAKE_DEG])
	var worst := 0.0
	for k: int in runs[60].at:
		for fps: int in [30, 144]:
			worst = maxf(worst, ((runs[fps].at[k] as Vector3) - (runs[60].at[k] as Vector3)).length())
	T.ok(runs[30].at.size() >= 5 and worst < 1e-4, "the same turns at the same moments at 30, 60 and 144 fps (%d moments, largest difference %.6f rad)" % [runs[60].at.size(), worst])
	T.ok(absf(float(runs[30].rms) - float(runs[144].rms)) < deg_to_rad(0.1), "and the same strength overall (rms %.3f against %.3f degrees)" % [rad_to_deg(runs[30].rms), rad_to_deg(runs[144].rms)])
	# it is noise: it moves smoothly (no frame jumps by more than a small share of the cap) and does not stand still
	var a := Comfort.shake_angles(0.50, 1.0); var b := Comfort.shake_angles(0.50 + 1.0 / 144.0, 1.0)
	T.ok((a - b).length() < deg_to_rad(Comfort.SHAKE_DEG) * 0.5 and not a.is_equal_approx(Comfort.shake_angles(0.9, 1.0)), "smooth from frame to frame at 144 fps, different later")
	T.ok(Comfort.shake_angles(0.3, 0.0) == Vector3.ZERO and Comfort.shake_angles(0.3, 0.5).length() < Comfort.shake_angles(0.3, 1.0).length() + 1e-9, "no trauma, no shake; half the trauma is a quarter of the turn")
	# decays: after 1/1.2 s the blast is over
	var r := sim_shake(60, 1.0, 1.0)
	T.ok(l.shake <= 0.17 + 1e-3, "the blast fades in about a second (trauma %.2f left after 1 s)" % l.shake)
	# a huge blast value is capped at trauma 1
	var big := sim_shake(60, 0.2, 5.0)
	T.ok((big.peak as Vector3).x <= cap and (big.peak as Vector3).y <= cap, "a blast of 5 still turns the camera at most %.1f degrees" % Comfort.SHAKE_DEG)
	# held at full trauma it reaches the cap and stays under it
	l.kick = 0.0; l._shake_t = 0.0
	var sustained := Vector3.ZERO
	var look := Basis.from_euler(Vector3(l.pitch, l.yaw, 0.0))
	for i in 240:
		l.shake = 1.0
		l._process(1.0 / 120.0)
		sustained = sustained.max(((look.inverse() * l.cam.global_transform.basis).get_euler()).abs())
	T.ok(rad_to_deg(sustained.x) > 1.0 and sustained.x <= cap and sustained.y <= cap and sustained.z <= cap * 0.5, "held at the biggest blast for 2 s: pitch %.2f, yaw %.2f, roll %.2f degrees at most (cap %.1f)" % [rad_to_deg(sustained.x), rad_to_deg(sustained.y), rad_to_deg(sustained.z), Comfort.SHAKE_DEG])
	# 0 % removes it for real
	Config.set_setting("shake_level", 0.0)
	var none := sim_shake(60, 0.5)
	T.ok((none.peak as Vector3).length() < 1e-6, "the slider at 0 %% removes it: the camera sits on the view direction (peak %.7f)" % (none.peak as Vector3).length())
	Config.set_setting("shake_level", 50.0)
	var half := sim_shake(60, 0.2)
	var full_run := (runs[60].peak as Vector3)
	T.ok((half.peak as Vector3).x < full_run.x * 0.99 + 1e-6 and (half.peak as Vector3).x > 0.0, "50 % shakes less than 100 %")
	reset()
	Config.set_setting("reduced_motion", true)
	T.ok(((sim_shake(60, 0.5)).peak as Vector3).length() < 1e-6, "reduced motion: no shake")
	l.shake = 0.0
	reset()

# --- item 96: no more than three full-screen flashes a second ------------------------------------------------------------------------

func _allowed(kind: String, times: Array) -> Array:
	var out := []
	for t: float in times:
		Comfort.clock_override = t
		if Comfort.flash_gate(kind): out.append(t)
	Comfort.clock_override = -1.0
	return out

func _max_in_second(times: Array) -> int:
	var best := 0
	for i in times.size():
		var n := 0
		for j in range(i, times.size()):
			if float(times[j]) - float(times[i]) < 1.0: n += 1
		best = maxi(best, n)
	return best

func _flash_rate() -> void:   # async: waits for the lights of the first part to burn out
	reset()
	var storm := []
	for i in 400: storm.append(1.0 + i * 0.0125)   # 80 attempts a second for 5 s
	var ok_s := _allowed("screen", storm)
	var ok_e := _allowed("edge", storm)
	T.ok(_max_in_second(ok_s) <= 3 and ok_s.size() >= 14, "the screen gate lets %d of 400 attempts through, at most %d in any second" % [ok_s.size(), _max_in_second(ok_s)])
	T.ok(_max_in_second(ok_e) <= 3 and ok_e.size() >= 14, "the edge (hurt) gate the same: %d, at most %d a second" % [ok_e.size(), _max_in_second(ok_e)])
	# the real explosion path: 80 explosions next to the camera, 25 a second
	var cam := w.players.camera()
	var pos := cam.global_position + Vector3(0, 0, -6)
	var times := []
	var started_before := _flashes_started()
	var marks := []
	for i in 80:
		Comfort.clock_override = 100.0 + i * 0.04
		Fx.explosion(w, pos, 3.0)
		marks.append([100.0 + i * 0.04, _flashes_started() - started_before])
	Comfort.clock_override = -1.0
	var worst := 0
	for i in marks.size():
		for j in range(i, marks.size()):
			if float(marks[j][0]) - float(marks[i][0]) < 1.0:
				worst = maxi(worst, int(marks[j][1]) - (int(marks[i - 1][1]) if i > 0 else 0))
	T.ok(int(marks.back()[1]) >= 3 and worst <= 3, "80 explosions at 25 a second beside the camera start %d lights in all, at most %d in any second" % [int(marks.back()[1]), worst])
	# an explosion far away does not use up the gate
	await wait(1.5)
	var far_before := _flashes_started()
	Comfort.clock_override = 200.0
	for i in 5: Fx.explosion(w, cam.global_position + Vector3(0, 0, -60 - i * 5), 3.0)
	Comfort.clock_override = -1.0
	T.ok(_flashes_started() - far_before >= 1, "far explosions are not held back by the gate")

func _flashes_started() -> int:
	var n := 0
	for v: Variant in Fx._lights:
		if is_instance_valid(v): n += int((v as Node).get_meta("gen", 0))
	return n

# --- the page and the sites ----------------------------------------------------------------------------------------------------------

func _page() -> void:
	reset()
	var page := VBoxContainer.new(); add_child(page)
	ComfortPage.build(page)
	var checks := page.find_children("*", "CheckButton", true, false)
	var sliders := page.find_children("*", "HSlider", true, false)
	var by_text := {}
	for c: CheckButton in checks: by_text[c.text.get_slice(" (", 0)] = c
	T.ok(by_text.has("Reduced motion") and by_text.has("View bob") and sliders.size() == 3, "the page has the reduced motion and view bob switches and three sliders (%d)" % sliders.size())
	(by_text["Reduced motion"] as CheckButton).button_pressed = true
	T.ok(Comfort.reduced_motion(), "the switch sets reduced motion")
	(by_text["View bob"] as CheckButton).button_pressed = false
	T.ok(bool(Config.setting("view_bob", true)) == false, "and view bob")
	(sliders[1] as HSlider).value = 35.0
	T.ok(is_equal_approx(Comfort.shake_level(), 35.0), "the second slider is the camera shake in percent")
	(sliders[0] as HSlider).value = 75.0
	T.ok(is_equal_approx(Comfort.ui_scale(), 0.75) and (sliders[0] as HSlider).min_value == 75.0, "the first goes down to 75 % interface size")
	page.queue_free()
	reset()

## Every site that moves the view or the interface asks Comfort (a new one that forgets is found here). Counts of the words in the file.
func _sites() -> void:
	var sites := {"res://player/local_controller.gd": ["Comfort.shake_angles", "Comfort.fov_kick"], "res://gfx/gun_view.gd": ["Comfort.bob", "Comfort.reduced_motion"], "res://gfx/block_view.gd": ["Comfort.bob"],
		"res://sim/sim_tool_view.gd": ["Comfort.bob"], "res://modes/s_fx.gd": ["Comfort.fov_kick"], "res://combat/weapons.gd": ["Comfort.recoil", "Comfort.reduced_motion"], "res://combat/combat.gd": ["Comfort.shake"],
		"res://tools_game/tool_feedback.gd": ["Comfort.shake"], "res://ui/hud.gd": ["Comfort.flash_gate"], "res://ui/motion.gd": ["Comfort.reduced_motion"], "res://ui/screen.gd": ["Motion.calm"], "res://ui/notice_view.gd": ["Comfort.shake"], "res://ui/use_prompt.gd": ["Comfort.reduced_motion"],
		"res://ui/menu_scene.gd": ["Comfort.reduced_motion"], "res://ui/menu_backdrop.gd": ["Comfort.reduced_motion"], "res://combat/hit_marker.gd": ["Comfort.reduced_motion"],
		"res://combat/fx.gd": ["Comfort.flash_gate"], "res://sim/electric_view.gd": ["Comfort.flash_gate"], "res://logic/gadget_view.gd": ["Comfort.FLASH_GAP"]}
	var missing := []
	for path: String in sites:
		var src := FileAccess.get_file_as_string(path)
		for word: String in sites[path]:
			if not src.contains(word): missing.append("%s: %s" % [path, word])
	T.ok(missing.is_empty(), "every camera and interface motion site asks Comfort %s" % str(missing))
	_scan_tweens()

## The list above only knows the files somebody wrote down. This walks every script of the game (not the tests) and finds the ones that tween a position, scale,
## size, rotation or field of view; each has to ask Comfort or Motion somewhere (a new tween in a file nobody listed is found here). Files that move things in the
## world, not the camera or the interface, are named with the reason.
func _scan_tweens() -> void:
	var rx := RegEx.create_from_string("tween_property\\(\\s*[^,]+,\\s*\"(position|scale|rotation|size|offset\\w*|global_position|fov|custom_minimum_size|rotation_degrees|pivot_offset|anchor\\w*)(:[xyz])?\"")
	var asks := RegEx.create_from_string("Comfort\\.|Motion\\.|calm\\(\\)|reduced_motion")
	var world_only := {"res://items/item_manager.gd": "a dropped item slides to the player in the world"}
	var files: Array[String] = []
	_gd_files("res://", files)
	var bad := []
	var found := 0
	for path: String in files:
		var src := FileAccess.get_file_as_string(path)
		if rx.search(src) == null: continue
		found += 1
		if asks.search(src) == null and not world_only.has(path): bad.append(path)
	T.ok(found >= 6 and bad.is_empty(), "no script tweens a position, scale, size, rotation or field of view without asking Comfort or Motion (%d scripts do tween, without: %s)" % [found, str(bad)])

func _gd_files(dir: String, out: Array[String]) -> void:
	for d in DirAccess.get_directories_at(dir):
		if d.begins_with(".") or d in ["tests", "addons", "assets", "tools_dev"]: continue
		_gd_files(dir.path_join(d), out)
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"): out.append(dir.path_join(f))

# --- item 97: shape or text next to the colour ------------------------------------------------------------------------------------

func _shapes() -> void:
	var U := preload("res://tests/u_util.gd")
	# wires: solid, dashed, dotted
	var wv := WireView.new(); add_child(wv)
	var drawn := {}
	var uv2 := {}
	for t: String in ["number", "string", "vector"]:
		wv._mesh.clear_surfaces(); wv._drawn = 0
		wv._mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		wv._ribbon(Vector3.ZERO, Vector3(3, 0, 0), Color.WHITE, Vector3(1.5, 2, 5), WireView.PATTERNS[t])
		wv._mesh.surface_end()
		drawn[t] = wv._drawn
		var arrays := wv._mesh.surface_get_arrays(0)
		var u2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var u1: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		uv2[t] = [u2[0], u1[u1.size() - 1].x]   # [on, period] the shader reads, and the metres along the wire at the far end
	print("[pl] wire pieces drawn on 3 m: ", drawn, " pattern the shader gets: ", uv2)
	# the gaps are cut by the shader (wire_view.gd): the ribbon carries on / period in UV2 and the distance in UV.x
	T.ok(uv2.number[0] == Vector2(1, 1) and uv2.string[0] == Vector2(4, 6) and uv2.vector[0] == Vector2(1, 3) and absf(uv2.string[1] - 3.0) < 0.01 and WireView.SHADER.contains("discard"), "wires of numbers, strings and vectors differ in shape: solid, dashed (4 on, 2 off), dotted (1 on, 2 off), cut by the shader")
	wv.queue_free()
	# the prop ghost out of reach gets its cross
	var cam := w.players.camera()
	var h := w.handler_for("prop:proto_box_a") as PropHandler
	h.select("prop:proto_box_a")
	h.aim_override = {"from": Vector3(0, 1.6, 0), "dir": Vector3(0, -1.6 / 14.0, -1.0)}   # the floor 14 m away, reach is 12
	h.tick(0.016, {})
	var far_bad: bool = is_instance_valid(h._bad) and h._bad.visible and not h._valid
	h.aim_override = {"from": Vector3(0, 1.6, 0), "dir": Vector3(0, -1.0, -0.3)}
	h.tick(0.016, {})
	T.ok(far_bad and h._valid and is_instance_valid(h._bad) and not h._bad.visible, "the prop ghost shows a cross only while it cannot be placed")
	h.deselect()
	T.ok(h._bad == null, "and the cross goes with the ghost")
	# a breaker says CLOSED or OPEN in words
	var br := U.prop(w, "gadget_breaker", Vector3(3, 0.4, -3), 0.0)
	await wait(1.0)
	var v: GadgetView = w.logic.client.views.get(br.pid) if w.logic != null and w.logic.client != null else null
	T.ok(v != null and v._tag != null and v._tag.text in ["CLOSED", "OPEN"], "a breaker names its state over the LED: %s" % (v._tag.text if v != null and v._tag != null else "(no view)"))
	# the kill marker is a different shape
	var hm := HitMarker.new(); add_child(hm)
	hm.flash(true); hm._box.queue_redraw()
	await get_tree().process_frame
	T.ok(FileAccess.get_file_as_string("res://combat/hit_marker.gd").contains("draw_arc"), "the kill marker adds a ring to the X")
	hm.queue_free()

# --- items 98 and 100 -----------------------------------------------------------------------------------------------------------------

## Particles that are being emitted (the effects are pooled now: a burst reuses a node, so counting new nodes would count none).
func _emitting() -> int:
	var n := 0
	for p: Node in w.find_children("*", "CPUParticles3D", true, false): if (p as CPUParticles3D).emitting and (p as CPUParticles3D).visible: n += (p as CPUParticles3D).amount
	return n

func _particles_of(fn: Callable) -> int:
	var before := _emitting()
	fn.call()
	return _emitting() - before

func _lights_and_particles() -> void:
	reset()
	await wait(1.5)   # the lights of the flash test burn out
	var cam := w.players.camera()
	var pos := cam.global_position + Vector3(0, 0, -30)   # outside the gate's reach
	var counts := {}
	for q: int in [0, 1, 2]:
		Config.set_setting("quality", q)
		counts[q] = _particles_of(func() -> void: Fx.explosion(w, pos, 3.0))
		print("[pl] explosion particles on %s: %d, live effect lights %d" % [Quality.NAMES[q], counts[q], Fx.live_lights()])
		if q == 0: T.ok(Fx.live_lights() == 0, "Low: an explosion shows no effect light")
		else: T.ok(Fx.live_lights() >= 1, "%s: an explosion makes its light" % Quality.NAMES[q])
		await wait(0.1)
	T.ok(int(counts[0]) * 2 <= int(counts[2]), "Low has at most half the particles of High (%d against %d)" % [counts[0], counts[2]])
	T.ok(int(counts[1]) < int(counts[2]), "Medium has fewer than High (%d against %d)" % [counts[1], counts[2]])
	# an impact and the light of a tool click: none on Low
	Config.set_setting("quality", 0)
	var before := Fx.live_lights()
	Fx._flash(w, pos, Color.WHITE, 5.0, 3.0, 0.1)
	T.ok(Fx.live_lights() == before, "Low: a tool flash makes no light either")
	Config.set_setting("quality", 2)
	await wait(0.2)

## The node count of the whole tree without the scorch marks and bullet holes (they are capped and fade by themselves after 10 to 25 s).
func _nodes_without_decals() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) - w.find_children("*", "Decal", true, false).size()

func _storm() -> void:
	reset()
	Config.set_setting("quality", 2)
	await wait(5.0)   # let the lights of the earlier tests go
	var cam := w.players.camera()
	var base0 := _nodes_without_decals()
	var peak_live := 0
	var peak_group := 0
	for f in 90:
		var p := cam.global_position + Vector3(randf_range(-12, 12), 0, -30 - randf() * 15)   # beyond the gate's reach, so every light is asked for
		Fx.explosion(w, p, 3.0)
		for i in 3: Fx.impact(w, p + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4)), Vector3.UP)
		peak_live = maxi(peak_live, Fx.live_lights())
		var g := 0
		for n in get_tree().get_nodes_in_group("effect_light"): if (n as Node3D).visible: g += 1
		peak_group = maxi(peak_group, g)
		await get_tree().physics_frame
	var at_end := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	print("[pl] storm: 90 explosions and 270 impacts in 1.5 s; peak live effect lights %d (group %d); nodes %d before, %d at the end" % [peak_live, peak_group, base0, at_end])
	T.ok(peak_live == 8 and peak_group <= Fx.MAX_LIGHTS, "the storm asked for far more than 8 lights and never got more than %d live (peak %d)" % [Fx.MAX_LIGHTS, peak_live])
	await wait(6.0)
	var after6 := _nodes_without_decals()
	var decals := w.find_children("*", "Decal", true, false).size()
	print("[pl] 6 s after the storm: %d nodes besides decals (baseline %d); %d decals (they stay up to 25 s by design, at most %d)" % [after6, base0, decals, Fx.MAX_DECALS])
	T.ok(after6 <= base0, "6 s after the storm every node but the decals is gone (%d against a baseline of %d)" % [after6, base0])
	T.ok(decals <= Fx.MAX_DECALS, "the decals are capped at %d (%d)" % [Fx.MAX_DECALS, decals])
	await wait(26.0)
	var after32 := _nodes_without_decals()   # the decal ring is pooled (48 hidden nodes stay), the marks themselves have faded
	print("[pl] 32 s after the storm: nodes %d in all (baseline besides decals %d), decals %d, effect lights alive %d" % [after32, base0, w.find_children("*", "Decal", true, false).size(), get_tree().get_nodes_in_group("effect_light").size()])
	T.ok(after32 <= base0, "after the decals have faded the whole node count is back at the baseline (%d against %d)" % [after32, base0])
	T.ok(get_tree().get_nodes_in_group("effect_light").is_empty() and Fx.live_lights() == 0, "and the pool of lights has been freed again")
