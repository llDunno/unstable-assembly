class_name SurfLabTool
extends ItemHandler
## OWNER S. The Ramp Editor item (tool:ramp). The next piece hangs at the end of the course as a preview; LMB lays it, RMB takes the
## last one back. Settings: R picks one, the wheel changes it. Keys: F new stage start at the aim, G gap, H gate (ends the stage),
## J checkpoint, F5 save, F6 copy share code, F7 paste, F9 load next saved course, F8 clear (twice), F10 test run in Slipstream.
const ORDER := ["kind", "len", "turn", "descent", "roll", "width", "gap", "motion", "stroke", "beat", "rest", "phase"]
const LABELS := {"kind": "Piece", "len": "Length", "turn": "Bend", "descent": "Descent", "roll": "Bank", "width": "Width", "gap": "Gap",
	"motion": "Motion", "stroke": "Stroke", "beat": "Beat", "rest": "Rest", "phase": "Phase"}
const STEP := {"len": 1.0, "turn": 1.0, "descent": 1.0, "roll": 1.0, "width": 0.5, "gap": 1.0, "stroke": 0.5, "beat": 20.0, "rest": 10.0, "phase": 10.0}
const RANGE := {"len": Vector2(2, 16), "turn": Vector2(-30, 30), "descent": Vector2(0, 40), "roll": Vector2(46, 62), "width": Vector2(3, 14), "gap": Vector2(1, 14),
	"stroke": Vector2(-16, 16), "beat": Vector2(60, 1200), "rest": Vector2(0, 300), "phase": Vector2(0, 1190)}
const MOTIONS := ["still", "slide", "lift", "swing"]
const MOTION_TEXT := {"still": "stands still", "slide": "slides sideways (the lane opens and shuts)", "lift": "rises and sinks", "swing": "swings open like a trapdoor"}
const KEYS := {"lab_start": KEY_F, "lab_gap": KEY_G, "lab_gate": KEY_H, "lab_cp": KEY_J, "lab_save": KEY_F5, "lab_copy": KEY_F6,
	"lab_paste": KEY_F7, "lab_clear": KEY_F8, "lab_load": KEY_F9, "lab_test": KEY_F10}

var lab: SurfLab
var world: World
var kind := "V"
var vals := {"len": 8.0, "turn": 0.0, "descent": 12.0, "roll": 55.0, "width": 7.0, "gap": 4.0, "stroke": 8.0, "beat": 240.0, "rest": 60.0, "phase": 0.0}
var motion := "still"
var sel := 1
var active := false
var _preview: MeshInstance3D
var _panel: CanvasLayer
var _text: Label
var _clear_armed := 0.0
var _file_i := 0

func handles(item: String) -> bool: return item == "tool:ramp"

func hint(_item: String) -> String:
	return "LMB lay piece   RMB undo   R setting   Wheel change   F start   G gap   H gate   J checkpoint   F5 save   F6 copy   F7 paste   F10 test"

func select(_item: String) -> void:
	active = true
	for a: String in KEYS: InputSetup.bind_key(a, int(Config.setting("bind_" + a, KEYS[a])))
	if _panel == null:
		_panel = CanvasLayer.new(); _panel.layer = 8
		_text = Label.new(); _text.position = Vector2(24, 120)
		_text.add_theme_font_size_override("font_size", 19); _text.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8)); _text.add_theme_constant_override("outline_size", 6)
		_panel.add_child(_text); world.add_child(_panel)
	_panel.visible = true
	_preview = MeshInstance3D.new()
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.5, 1.0, 0.6, 0.35); m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_preview.material_override = m; _preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(_preview)
	changed()

func deselect() -> void:
	active = false
	if _panel != null: _panel.visible = false
	if is_instance_valid(_preview): _preview.queue_free()

func changed() -> void:
	if not active: return
	_update_preview(); _update_text()

func _item() -> Dictionary:
	return SLab.run_item(kind, vals.len, vals.turn, vals.descent, vals.roll, vals.width, motion_dict())

## The motion the next piece gets ({} when it stands still). A swing's stroke is in degrees, the others' in metres.
func motion_dict() -> Dictionary:
	if motion == "still": return {}
	var amp: float = vals.stroke
	if motion == "swing": amp = clampf(absf(amp) * 5.0, 5.0, 85.0)
	return SLab.clean_motion({"k": motion, "amp": amp, "per": vals.beat, "hold": vals.rest, "ph": vals.phase})

func _update_preview() -> void:
	if not is_instance_valid(_preview): return
	var r := SLab.replay(lab.program)
	if not r.open: _preview.mesh = null; return
	r.b.flush()
	var before := r.b.pieces.size()
	r.b.run(vals.len, vals.turn, kind, vals.roll, vals.width, vals.descent); r.b.flush()   # drawn where it stands at clock 0
	_preview.mesh = SCourseView.pieces_mesh(r.b.pieces.slice(before))

func _update_text() -> void:
	if _text == null: return
	var lines := ["RAMP EDITOR   %s   %d pieces   %d stage(s) finished" % [lab.program.name, (lab.program.items as Array).size(), SLab.replay(lab.program).course.stage_count()]]
	for i in ORDER.size():
		var k: String = ORDER[i]
		var v: String = kind if k == "kind" else (motion if k == "motion" else "%.1f" % vals[k])
		var shown := v
		if k == "kind": shown = {"V": "V chute", "L": "wall, high on the left", "R": "wall, high on the right"}[v]
		elif k == "motion": shown = MOTION_TEXT[v]
		elif k == "stroke": shown = "%.1f %s" % [vals.stroke if motion != "swing" else clampf(absf(vals.stroke) * 5.0, 5.0, 85.0), "degrees" if motion == "swing" else "m"]
		elif k in ["beat", "rest", "phase"]: shown = "%d ticks (%.2f s)" % [int(vals[k]), vals[k] / 60.0]
		lines.append("%s %-8s %s" % [">" if i == sel else " ", LABELS[k], shown])
	if not SLab.replay(lab.program).open: lines.append("Press %s to place a stage start where you aim." % KeyNames.action("lab_start"))
	_text.text = "\n".join(lines)

func primary(pressed: bool) -> void:
	if not pressed: return
	var r := SLab.replay(lab.program)
	if not r.open: _toast("Press %s to start a stage first" % KeyNames.action("lab_start")); return
	_add(_item())

func secondary(pressed: bool) -> void:
	if not pressed: return
	var prog: Dictionary = lab.program.duplicate(true)
	if (prog.items as Array).is_empty(): return
	(prog.items as Array).pop_back()
	lab.request(prog)

func reload(pressed: bool) -> void:
	if pressed: sel = (sel + 1) % ORDER.size(); _update_text()

func wheel(dir: int) -> bool:
	var k: String = ORDER[sel]
	if k == "kind": kind = SLab.KINDS[posmod(SLab.KINDS.find(kind) + dir, SLab.KINDS.size())]
	elif k == "motion": motion = MOTIONS[posmod(MOTIONS.find(motion) + dir, MOTIONS.size())]
	else:
		var rg: Vector2 = RANGE[k]
		vals[k] = clampf(vals[k] + STEP[k] * dir, rg.x, rg.y)
	changed()
	return true

func _add(item: Dictionary) -> void:
	var prog: Dictionary = lab.program.duplicate(true)
	if (prog.items as Array).size() >= SLab.MAX_ITEMS: _toast("The course is full"); return
	(prog.items as Array).append(item)
	if item.t != "start" and not SLab.inside(SLab.replay(prog).b.p if SLab.replay(prog).open or item.t == "gate" else Vector3(64, 40, 64)):
		_toast("That would leave the world", Color(1, 0.6, 0.5)); return
	lab.request(prog)

func _toast(text: String, color := Color(0.8, 1.0, 0.8)) -> void:
	Game.announced.emit(text, color, 2.5)

func tick(dt: float, aim: Dictionary) -> void:
	_clear_armed = maxf(_clear_armed - dt, 0.0)
	if Input.is_action_just_pressed("lab_start"): _place_start(aim)
	elif Input.is_action_just_pressed("lab_gap"): _add({"t": "gap", "len": vals.gap})
	elif Input.is_action_just_pressed("lab_gate"): _add({"t": "gate"})
	elif Input.is_action_just_pressed("lab_cp"): _add({"t": "cp"})
	elif Input.is_action_just_pressed("lab_save"):
		var path := SLab.save_file(lab.program)
		_toast("Saved %s" % path.get_file() if path != "" else "Could not save", Color(0.8, 1.0, 0.8))
	elif Input.is_action_just_pressed("lab_copy"):
		DisplayServer.clipboard_set(SLab.share_code(lab.program)); _toast("Share code copied: send it to a friend, they paste it with F7")
	elif Input.is_action_just_pressed("lab_paste"):
		var prog := SLab.from_share_code(DisplayServer.clipboard_get())
		if prog.is_empty(): _toast("The clipboard holds no course code", Color(1, 0.6, 0.5))
		else: lab.request(prog); _toast("Pasted %s" % prog.name)
	elif Input.is_action_just_pressed("lab_load"):
		var files := SLab.list_files()
		if files.is_empty(): _toast("No saved courses yet (F5 saves)", Color(1, 0.8, 0.5))
		else:
			_file_i = (_file_i + 1) % files.size()
			var prog2 := SLab.load_file(files[_file_i])
			if not prog2.is_empty(): lab.request(prog2); _toast("Loaded %s" % prog2.name)
	elif Input.is_action_just_pressed("lab_clear"):
		if _clear_armed > 0.0: lab.request(SLab.new_program(lab.program.name)); _clear_armed = 0.0
		else: _clear_armed = 2.0; _toast("Press F8 again to clear the whole course", Color(1, 0.8, 0.5))
	elif Input.is_action_just_pressed("lab_test"): _test_run()

func _place_start(aim: Dictionary) -> void:
	var p: Vector3
	if aim.is_empty(): 
		var c: LocalController = world.players.local
		p = c.eye_pos() + c.look_dir() * 10.0
	else: p = aim.pos
	p = Vector3(snappedf(p.x, 0.5), snappedf(p.y, 0.5) + 1.5, snappedf(p.z, 0.5))
	var yaw := rad_to_deg(world.players.local.yaw)
	_add({"t": "start", "p": p, "yaw": snappedf(yaw, 5.0)})

func _test_run() -> void:
	var c := lab.playable()
	if c == null: _toast("Finish a stage with H (gate) to test it", Color(1, 0.8, 0.5)); return
	if not Net.is_server() or Net.is_dedicated():
		_toast("Only the host can start the test run. Share the code (F6) instead.", Color(1, 0.8, 0.5)); return
	SLab.active = lab.program.duplicate(true)
	_toast("Starting the test run...")
	Game.switch_session.call_deferred("surf_custom", "slipstream")
