class_name ClipEditor
extends Control
## OWNER H. The clip editor: preview, timeline (trim, slow motion, highlight markers, camera keys), camera choice,
## caption, watermark, format, render, and what to do with the finished file. One screen.
signal closed
const PANEL_W := 470.0

var hub: ReplayHub
var id := ""
var data: ReplayData
var spec := {}
var preview: ClipPreview
var timeline: ClipTimeline
var _t := 0.0                          ## playhead, clip time
var _playing := false
var _flying := false
var _info: Label
var _time_label: Label
var _play_btn: Button
var _cam_box: VBoxContainer
var _target_opt: OptionButton
var _keys_label: Label
var _status: Label
var _bar: ProgressBar
var _render_btn: Button
var _cancel_btn: Button
var _result: VBoxContainer
var _out_file := ""
var _share_btn: Button
var _updating := false
var _site_pending := ""
var _targets: Array = []               ## [[kind, id, label]]
var _caption_edit: LineEdit
var _preset_opt: OptionButton
var _names_chk: CheckButton
var _wm_chk: CheckButton
var _slow_chk: CheckButton
var _slow_opt: OptionButton

func _init() -> void:
	UIKit.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP

func open(clip_id: String, h: ReplayHub) -> bool:
	hub = h; id = clip_id
	data = ClipStore.load_replay(id)
	if data == null: return false
	spec = ClipSpec.normalise(ClipStore.spec(id), data)
	_t = float(spec["in"])
	_build()
	_after_open.call_deferred()
	return true

func _after_open() -> void:
	preview.setup(data, spec)
	preview.position = Vector2.ZERO
	_fill_targets()
	_sync_controls()
	_changed()
	hub.render.progress.connect(_on_progress)
	hub.render.finished.connect(_on_finished)
	var info := ClipStore.info(id)
	if hub.render.busy():
		if hub.render.id == id:
			_render_btn.disabled = true; _bar.visible = true; _cancel_btn.visible = true
			_status.text = "Rendering in the background. You can close this and keep playing."
		else:
			_render_btn.disabled = true; _status.text = "Another clip is rendering. Wait for it to finish."
	elif str(info.get("output", "")) != "" and FileAccess.file_exists(str(info.output)):
		_out_file = str(info.output); _show_result("Your last render is ready.")

func _exit_tree() -> void:
	if hub != null and is_instance_valid(hub.render):
		if hub.render.progress.is_connected(_on_progress): hub.render.progress.disconnect(_on_progress)
		if hub.render.finished.is_connected(_on_finished): hub.render.finished.disconnect(_on_finished)

# --- layout ----------------------------------------------------------------------------------------------------------------
func _build() -> void:
	var dim := ColorRect.new(); dim.color = Color(0.02, 0.03, 0.05, 0.92); UIKit.full_rect(dim); add_child(dim)
	var root := UIKit.panel(); root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 28); add_child(root)
	var cols := UIKit.hbox(22); root.add_child(cols)
	# left: preview and timeline
	var left := UIKit.vbox(10); left.size_flags_horizontal = Control.SIZE_EXPAND_FILL; cols.add_child(left)
	var head := UIKit.hbox(12); left.add_child(head)
	head.add_child(UIKit.label("Clip editor", 34, BYTheme.TEXT, "Display"))
	var info := ClipStore.info(id)
	head.add_child(UIKit.label("%s  -  %s" % [UIKit.map_title(str(info.get("map", data.meta.get("map", "")))), UIKit.mode_title(str(info.get("mode", data.meta.get("mode", ""))))], 20, BYTheme.MUTED))
	head.add_child(UIKit.spacer())
	head.add_child(UIKit.button("Close", "", _close))
	var stage_box := CenterContainer.new(); stage_box.custom_minimum_size = Vector2(ClipPreview.BOX.x, ClipPreview.BOX.y + 6.0)
	stage_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(stage_box)
	var bg := PanelContainer.new(); bg.theme_type_variation = "Dark"; stage_box.add_child(bg)
	preview = ClipPreview.new(); bg.add_child(preview)
	preview.gui_input.connect(_preview_input)
	preview.mouse_filter = Control.MOUSE_FILTER_STOP
	var tr := UIKit.hbox(10); left.add_child(tr)
	_play_btn = UIKit.button("Play", "Primary", _toggle_play); _play_btn.custom_minimum_size = Vector2(110, 46); tr.add_child(_play_btn)
	_time_label = UIKit.label("0:00.0", 24, BYTheme.AMBER); tr.add_child(_time_label)
	tr.add_child(UIKit.spacer())
	_info = UIKit.label("", 18, BYTheme.MUTED); tr.add_child(_info)
	timeline = ClipTimeline.new(); left.add_child(timeline)
	timeline.t0 = data.t_start(); timeline.t1 = data.t_end(); timeline.t_in = float(spec["in"]); timeline.t_out = float(spec["out"]); timeline.head = _t
	for e: Array in data.events: if e[1] == "hl": timeline.marks.append([e[0], e[4]])
	timeline.scrubbed.connect(_scrub); timeline.trimmed.connect(_trim)
	left.add_child(UIKit.muted("Drag the amber handles to trim (3 to 30 s). Click the bar to move the playhead. Green marks are highlights.", 16))
	# right: options
	var sc := ScrollContainer.new(); sc.custom_minimum_size.x = PANEL_W; sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cols.add_child(sc)
	var side := UIKit.vbox(10); side.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sc.add_child(side)
	_section(side, "Camera")
	var cam_opt := UIKit.option(ClipSpec.CAMERAS.map(func(c: String) -> String: return ClipSpec.CAMERA_LABELS[c]), maxi(0, ClipSpec.CAMERAS.find(str(spec.camera))))
	cam_opt.item_selected.connect(func(i: int) -> void: spec.camera = ClipSpec.CAMERAS[i]; _camera_ui(); _changed())
	side.add_child(cam_opt)
	_cam_box = UIKit.vbox(8); side.add_child(_cam_box)
	_section(side, "Speed")
	_slow_chk = UIKit.toggle("Slow motion section", bool(spec.slow.on)); side.add_child(_slow_chk)
	_slow_chk.toggled.connect(func(on: bool) -> void:
		if _updating: return
		spec.slow.on = on
		if on and float(spec.slow.t1) - float(spec.slow.t0) < 0.5:
			spec.slow.t0 = clampf(_t, float(spec["in"]), float(spec["out"]) - 1.0); spec.slow.t1 = minf(float(spec.slow.t0) + 2.0, float(spec["out"]))
		_changed())
	var sr := UIKit.hbox(8); side.add_child(sr)
	_slow_opt = UIKit.option(["0.5x speed", "0.25x speed"], 0 if float(spec.slow.factor) > 0.4 else 1); sr.add_child(_slow_opt)
	_slow_opt.item_selected.connect(func(i: int) -> void: spec.slow.factor = 0.5 if i == 0 else 0.25; _changed())
	sr.add_child(UIKit.button("Start here", "", func() -> void: _mark_slow(true)))
	sr.add_child(UIKit.button("End here", "", func() -> void: _mark_slow(false)))
	_section(side, "Caption")
	_caption_edit = UIKit.line_edit("Up to 80 characters", str(spec.caption), ClipSpec.CAPTION_MAX); side.add_child(_caption_edit)
	_caption_edit.text_changed.connect(func(s: String) -> void: spec.caption = s; _changed())
	var cp := UIKit.option(["Caption at the bottom", "Caption at the top"], 0 if spec.caption_pos == "bottom" else 1); side.add_child(cp)
	cp.item_selected.connect(func(i: int) -> void: spec.caption_pos = "bottom" if i == 0 else "top"; _changed())
	_section(side, "Format")
	_preset_opt = UIKit.option(ClipSpec.PRESETS.keys().map(func(k: String) -> String: return ClipSpec.PRESETS[k][0]), maxi(0, ClipSpec.PRESETS.keys().find(str(spec.preset))))
	side.add_child(_preset_opt)
	_preset_opt.item_selected.connect(func(i: int) -> void: ClipSpec.apply_preset(spec, ClipSpec.PRESETS.keys()[i]); _changed(true))
	_wm_chk = UIKit.toggle("Watermark (%s)" % BYTheme.game_name(), bool(spec.watermark)); side.add_child(_wm_chk)
	_wm_chk.toggled.connect(func(on: bool) -> void: if not _updating: spec.watermark = on; _changed())
	_names_chk = UIKit.toggle("Hide other players' names", bool(spec.hide_names)); side.add_child(_names_chk)
	_names_chk.toggled.connect(func(on: bool) -> void: if not _updating: spec.hide_names = on; _changed())
	var kf := UIKit.toggle("Show the kill feed", bool(spec.killfeed)); side.add_child(kf)
	kf.toggled.connect(func(on: bool) -> void: spec.killfeed = on; _changed())
	side.add_child(UIKit.muted("Sound: game effects only. No voices, no menu sounds.", 16))
	_section(side, "Make the video")
	_render_btn = UIKit.button("Render video", "Primary", _render); _render_btn.custom_minimum_size.y = 56; side.add_child(_render_btn)
	_cancel_btn = UIKit.button("Cancel render", "Danger", _cancel); _cancel_btn.visible = false; side.add_child(_cancel_btn)
	_bar = ProgressBar.new(); _bar.max_value = 1.0; _bar.show_percentage = false; _bar.visible = false; _bar.custom_minimum_size.y = 14; side.add_child(_bar)
	_status = UIKit.muted("", 17); side.add_child(_status)
	_result = UIKit.vbox(8); side.add_child(_result)
	if not Ffmpeg.available(): side.add_child(UIKit.muted("FFmpeg was not found next to the game, so videos will stay AVI files.", 16))
	_camera_ui()

func _section(parent: Control, text: String) -> void:
	parent.add_child(UIKit.caps(text, BYTheme.AMBER))

func _sync_controls() -> void:
	_updating = true
	_slow_chk.button_pressed = bool(spec.slow.on)
	_updating = false

# --- camera controls -------------------------------------------------------------------------------------------------------
func _fill_targets() -> void:
	_targets.clear()
	for pid: int in preview.stage.player_ids(): _targets.append(["player", pid, preview.stage.display_name(pid) + (" (you)" if pid == preview.stage.me else "")])
	# props that moved most
	var moved := {}
	for fr in data.frames:
		for e: Array in ReplayData.decode_frame(fr).props: moved[e[0]] = int(moved.get(e[0], 0)) + 1
	var ids: Array = moved.keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return moved[a] > moved[b])
	for i in mini(10, ids.size()):
		var p: Prop = preview.stage._props.get(ids[i])
		_targets.append(["prop", ids[i], "%s #%d" % [(p.def.get("name", "prop") if p != null else "prop"), ids[i]]])
	if spec.target == 0:
		var best: Array = []
		for e: Array in data.events: if e[1] == "hl": best = e
		if not best.is_empty() and spec.camera == "orbit":
			var p: Vector3 = best[5]; spec.orbit.center = [p.x, p.y, p.z]
	_camera_ui()

func _camera_ui() -> void:
	for c in _cam_box.get_children(): c.queue_free()
	match str(spec.camera):
		"mine": _cam_box.add_child(UIKit.muted("What you saw, with your own camera.", 16))
		"follow_player", "follow_prop":
			var kind := "player" if spec.camera == "follow_player" else "prop"
			var items := _targets.filter(func(t: Array) -> bool: return t[0] == kind)
			var sel := 0
			for i in items.size(): if int(items[i][1]) == int(spec.target): sel = i
			if items.is_empty(): _cam_box.add_child(UIKit.muted("Nothing to follow in this clip.", 16)); return
			_target_opt = UIKit.option(items.map(func(t: Array) -> String: return t[2]), sel)
			_cam_box.add_child(_target_opt)
			if int(spec.target) == 0 or sel == 0 and int(items[0][1]) != int(spec.target): spec.target = int(items[sel][1])
			_target_opt.item_selected.connect(func(i: int) -> void: spec.target = int(items[i][1]); _changed())
		"orbit":
			_cam_box.add_child(UIKit.slider_row("Distance", 3, 30, 1, float(spec.orbit.radius), func(v: float) -> void: spec.orbit.radius = v; _changed(), "%.0f m"))
			_cam_box.add_child(UIKit.slider_row("Height", 0, 20, 0.5, float(spec.orbit.height), func(v: float) -> void: spec.orbit.height = v; _changed(), "%.1f m"))
			_cam_box.add_child(UIKit.slider_row("Turn speed", -60, 60, 2, float(spec.orbit.speed), func(v: float) -> void: spec.orbit.speed = v; _changed(), "%.0f deg/s"))
			_cam_box.add_child(UIKit.button("Orbit around the player now", "", func() -> void:
				var p := preview.stage.player_pos(preview.stage.me)
				spec.orbit.center = [p.x, p.y, p.z]; _changed()))
		"free":
			_cam_box.add_child(UIKit.muted("Hold the right mouse button over the preview and move with W A S D, Q E and Shift. Pause where you want a camera position and add a keyframe (up to 4); the camera glides between them.", 16))
			var row := UIKit.hbox(8); _cam_box.add_child(row)
			row.add_child(UIKit.button("Add keyframe here", "Primary", _add_key))
			row.add_child(UIKit.button("Clear", "", func() -> void: spec.keys = []; _changed()))
			_keys_label = UIKit.muted("", 16); _cam_box.add_child(_keys_label)
	_update_keys_label()

func _update_keys_label() -> void:
	if _keys_label != null and is_instance_valid(_keys_label):
		_keys_label.text = "%d of %d keyframes" % [(spec.keys as Array).size(), ClipSpec.MAX_KEYS]

func _add_key() -> void:
	var keys: Array = spec.keys
	if keys.size() >= ClipSpec.MAX_KEYS: _status.text = "Four keyframes is the maximum. Clear to start again."; return
	var f := preview.fly
	if not f.on:
		var c := preview.rig.evaluate(spec, preview.stage, _t, 0.016) if spec.camera != "free" else {"xf": preview.stage.cam.global_transform, "fov": 75.0}
		var xf: Transform3D = c.xf
		f.pos = xf.origin; f.yaw = xf.basis.get_euler().y; f.pitch = xf.basis.get_euler().x
	var rel := _t - float(spec["in"])
	keys.append({"t": rel, "pos": [f.pos.x, f.pos.y, f.pos.z], "yaw": f.yaw, "pitch": f.pitch, "fov": f.fov})
	keys.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.t) < float(b.t))
	_flying = false; f.on = false
	_changed()

func _mark_slow(start: bool) -> void:
	var sl: Dictionary = spec.slow
	if start: sl.t0 = _t; sl.t1 = maxf(float(sl.t1), _t + 0.5)
	else: sl.t1 = _t; sl.t0 = minf(float(sl.t0), _t - 0.5)
	sl.t0 = clampf(float(sl.t0), float(spec["in"]), float(spec["out"])); sl.t1 = clampf(float(sl.t1), float(sl.t0), float(spec["out"]))
	sl.on = float(sl.t1) - float(sl.t0) >= 0.3
	_changed()

# --- state changes ---------------------------------------------------------------------------------------------------------
func _changed(resize := false) -> void:
	spec = ClipSpec.normalise(spec, data)
	preview.spec = spec
	preview.apply_spec()
	timeline.t_in = float(spec["in"]); timeline.t_out = float(spec["out"]); timeline.slow = spec.slow
	timeline.keys = (spec.keys as Array).map(func(k: Dictionary) -> float: return float(spec["in"]) + float(k.t))
	_t = clampf(_t, float(spec["in"]), float(spec["out"]))
	timeline.head = _t
	timeline.queue_redraw()
	_update_keys_label()
	var dur := ClipSpec.out_duration(spec)
	var size_ := ClipSpec.size(spec)
	_info.text = "%.1f s  -  %dx%d  -  about %.0f MB" % [dur, size_.x, size_.y, float(spec.mbit) * dur / 8.0 + 0.016 * dur]
	if resize: _show_time(0.0)
	_save_spec()

func _save_spec() -> void:
	ClipStore.save_meta(id, ClipStore.info(id), spec)

func _scrub(t: float) -> void:
	_t = t; _playing = false; _play_btn.text = "Play"
	preview.seek(t)

func _trim(a: float, b: float) -> void:
	spec["in"] = a; spec["out"] = b
	_changed()
	preview.seek(_t)

func _toggle_play() -> void:
	_playing = not _playing
	_play_btn.text = "Pause" if _playing else "Play"
	if _playing:
		if _t >= float(spec["out"]) - 0.05: _t = float(spec["in"]); preview.seek(_t)

func _show_time(dt: float) -> void:
	preview.show_time(_t, dt, _flying)
	timeline.head = _t; timeline.queue_redraw()
	_time_label.text = "%d:%04.1f" % [int(_t - float(spec["in"])) / 60, fmod(maxf(_t - float(spec["in"]), 0.0), 60.0)]

func _process(dt: float) -> void:
	if preview == null or preview.stage == null: return
	if _playing:
		var s := ClipSpec.out_time(spec, _t) + dt
		var nt := ClipSpec.clip_time(spec, s)
		if nt >= float(spec["out"]) - 0.001: nt = float(spec["in"]); preview.seek(nt)
		_t = nt
	if _flying:
		var v := Vector3.ZERO
		if Input.is_physical_key_pressed(KEY_W): v.z += 1
		if Input.is_physical_key_pressed(KEY_S): v.z -= 1
		if Input.is_physical_key_pressed(KEY_D): v.x += 1
		if Input.is_physical_key_pressed(KEY_A): v.x -= 1
		if Input.is_physical_key_pressed(KEY_E): v.y += 1
		if Input.is_physical_key_pressed(KEY_Q): v.y -= 1
		preview.fly_step(dt, v, Input.is_physical_key_pressed(KEY_SHIFT))
	_show_time(dt)

func _preview_input(e: InputEvent) -> void:
	if str(spec.camera) != "free": return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT:
		_flying = e.pressed
		if _flying and not preview.fly.on:
			var xf := preview.stage.cam.global_transform
			preview.fly.pos = xf.origin; preview.fly.yaw = xf.basis.get_euler().y; preview.fly.pitch = xf.basis.get_euler().x
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _flying else Input.MOUSE_MODE_VISIBLE
		if _flying: _playing = false; _play_btn.text = "Play"
	elif e is InputEventMouseMotion and _flying: preview.fly_look(e.relative)

func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE: _close(); get_viewport().set_input_as_handled()
		elif e.keycode == KEY_SPACE and not (get_viewport().gui_get_focus_owner() is LineEdit): _toggle_play(); get_viewport().set_input_as_handled()

func _close() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_save_spec()
	closed.emit()

# --- rendering and results -------------------------------------------------------------------------------------------------
func _render(suffix := "", site := "") -> void:
	_site_pending = site
	var s := spec.duplicate(true)
	if site != "":
		var d: Dictionary = ClipShare.SITES[site]
		ClipSpec.apply_preset(s, str(d.preset)); s.watermark = bool(d.watermark)
	_save_spec()
	_result.visible = false
	_bar.visible = true; _bar.value = 0.0; _cancel_btn.visible = true; _render_btn.disabled = true
	_status.text = "Rendering in the background. You can close this and keep playing; it runs at low priority."
	if not hub.render.start(id, s, suffix):
		_render_btn.disabled = false; _bar.visible = false; _cancel_btn.visible = false

func _cancel() -> void:
	hub.render.cancel()
	_render_btn.disabled = false; _bar.visible = false; _cancel_btn.visible = false
	_status.text = "Render cancelled."

func _on_progress(f: float, text: String) -> void:
	if hub.render.id != id: return
	_bar.value = f; _status.text = text

func _on_finished(ok: bool, file: String, msg: String) -> void:
	if hub.render.id != id: return   # a render of another clip (the hub stores its output)
	_render_btn.disabled = false; _bar.visible = false; _cancel_btn.visible = false
	if not ok: _status.text = msg; return
	_out_file = file
	var secs := hub.render.render_seconds
	_show_result("Done in %d s.%s" % [roundi(secs), (" " + msg) if msg != "" else ""])
	if _site_pending != "":
		_result.add_child(UIKit.button("Open the folder and the %s upload page" % ClipShare.SITES[_site_pending].label, "Primary", func() -> void:
			ClipShare.show_in_folder(file); ClipShare.open_site(_site_pending)))

func _show_result(text: String) -> void:
	_status.text = text
	_result.visible = true
	for c in _result.get_children(): c.queue_free()
	var size_mb := float(ClipShare.file_size(_out_file)) / 1048576.0
	_result.add_child(UIKit.label("%s   %.1f MB" % [_out_file.get_file(), size_mb], 18, BYTheme.TEXT))
	var r1 := UIKit.hbox(8); _result.add_child(r1)
	r1.add_child(UIKit.button("Play", "", func() -> void: ClipShare.open_file(_out_file)))
	r1.add_child(UIKit.button("Show in folder", "", func() -> void: ClipShare.show_in_folder(_out_file)))
	var cp := UIKit.button("Copy file", "", Callable())
	cp.pressed.connect(func() -> void:
		cp.text = "Copied" if ClipShare.copy_file(_out_file) else "Path copied"
		var ref: WeakRef = weakref(cp)
		get_tree().create_timer(1.6).timeout.connect(func() -> void:
			var o: Object = ref.get_ref()
			if o != null: (o as Button).text = "Copy file"))
	r1.add_child(cp)
	if _out_file.ends_with(".mp4") or _out_file.ends_with(".webm"):
		_result.add_child(UIKit.button("Post to Discord...", "Primary", _open_share))
		_result.add_child(UIKit.caps("Make a video for"))
		var r2 := UIKit.hbox(8); _result.add_child(r2)
		for k: String in ClipShare.SITES:
			var b := UIKit.button(ClipShare.SITES[k].label, "", _render.bind("_" + k, k))
			b.tooltip_text = "Renders the right format, then opens the folder and the %s upload page." % ClipShare.SITES[k].label
			r2.add_child(b)
		_result.add_child(UIKit.muted("TikTok gets the vertical file without a watermark. Nothing is uploaded by the game.", 15))

func _open_share() -> void:
	var d := ShareDialog.new()
	d.file = _out_file; d.clip_id = id; d.seconds = ClipSpec.out_duration(spec)
	d.default_text = str(spec.caption) if str(spec.caption) != "" else "%s on %s" % [UIKit.mode_title(str(data.meta.get("mode", ""))), UIKit.map_title(str(data.meta.get("map", "")))]
	add_child(d)
