extends Node
## Picture sequences for the owner's complaints, from public behaviour only so the same script runs on any build (tag beta-2 = before).
## Needs rendering at a fixed 60 fps:   ./gd shot 120 --fixed-fps 60 -- --host --map=meadow --port=P --no-save --no-ui --test=res://tests/f0_sheet.gd --case=click|hold|fly|ghost --out=<folder> [--tool=physgun|gravgun]
## Frames go to <out>/<case>_<name>_NN.png (480x270); numbers are printed as "[f0s] ..." lines and written to <out>/<case>_<name>.csv.
var out := ""
var w: World
var l: LocalController
var fixed_t := 0.0

func _ready() -> void:
	out = str(Config.args.get("out", ProjectSettings.globalize_path("res://").path_join("../deliver/f0")))
	DirAccess.make_dir_recursive_absolute(out)
	get_tree().create_timer(110.0).timeout.connect(func(): print("[f0s] FAIL timeout"); get_tree().quit(1))
	await _wait(4.0)
	for i in 80:
		if Game.world and Game.world.players.local and Game.world.players.local.alive: break
		await _wait(0.25)
	await _wait(2.0)
	w = Game.world; l = w.players.local
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for i in 9: Game.set_slot(i, "")
	match str(Config.args.get("case", "click")):
		"click": await _click()
		"hold": await _hold()
		"fly": await _fly()
		"ghost": await _ghost()
	print("[f0s] done")
	get_tree().quit(0)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _frame(n: String, i: int) -> void:
	var img := get_viewport().get_texture().get_image()
	img.resize(480, 270, Image.INTERPOLATE_BILINEAR)
	img.save_png(out.path_join("%s_%02d.png" % [n, i]))

func _mouse(b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new(); e.button_index = b; e.pressed = down; e.position = get_viewport().get_visible_rect().size / 2
	Input.parse_input_event(e)

func _key(k: Key, down: bool) -> void:
	var e := InputEventKey.new(); e.keycode = k; e.physical_keycode = k; e.pressed = down; Input.parse_input_event(e)

func _tap(k: Key) -> void:
	_key(k, true); await get_tree().process_frame; await get_tree().process_frame; _key(k, false)

func _csv(n: String, header: String, rows: Array) -> void:
	var f := FileAccess.open(out.path_join(n + ".csv"), FileAccess.WRITE)
	f.store_line(header)
	for r in rows: f.store_line(",".join((r as Array).map(func(v): return "%.4f" % v)))
	f.close()

func _aim(pt: Vector3) -> void:
	var d := (pt - l.eye_pos()).normalized()
	l.yaw = atan2(-d.x, -d.z); l.pitch = asin(d.y)

func _clear_props() -> void:
	for p: Prop in w.props.props.values(): w.props.remove(p.pid)

# --- left click with each tool: 12 frames at 60 fps from the press ----------------------------------------------------
func _click() -> void:
	var fwd := Vector3(-sin(l.yaw), 0.0, -cos(l.yaw))
	for tool in ["physgun", "gravgun", "weld", "remover"]:
		for target in ["air", "prop"]:
			Game.set_slot(0, "tool:" + tool); Game.select(0)
			await _wait(0.7)
			_clear_props()
			l.pitch = 0.0
			if target == "prop":
				var prop := w.props.spawn("proto_box_c", Transform3D(Basis(), l.eye_pos() + fwd * 3.5), 1, tool != "gravgun")
				await _wait(0.6)
				_aim(prop.global_position)
			else:
				l.pitch = 0.25
			await _wait(0.5)
			var name := "%s_%s" % [tool, target]
			_mouse(MOUSE_BUTTON_LEFT, true)
			for i in 12:
				await RenderingServer.frame_post_draw
				_frame("click_" + name, i)
				if i == 3: _mouse(MOUSE_BUTTON_LEFT, false)
			_mouse(MOUSE_BUTTON_LEFT, false)
			await _wait(0.4)
			_clear_props()
			print("[f0s] click ", name)

# --- held prop following a fast turn of the view ---------------------------------------------------------------------
func _hold() -> void:
	var tool := str(Config.args.get("tool", "physgun"))
	var btn := MOUSE_BUTTON_LEFT if tool == "physgun" else MOUSE_BUTTON_RIGHT
	Game.set_slot(0, "tool:" + tool); Game.select(0)
	await _wait(0.6)
	var pos := l.eye_pos() + Vector3(-sin(l.yaw), 0.0, -cos(l.yaw)) * (4.0 if tool == "physgun" else 2.5)
	var prop := w.props.spawn(str(Config.args.get("def", "proto_box_c")), Transform3D(Basis(), pos), 1, tool == "physgun")
	await _wait(1.5)
	_aim(prop.global_position)
	var yaw0 := l.yaw
	await _wait(0.5)
	_mouse(btn, true)
	await _wait(1.8)
	var rows: Array = []
	var name := tool
	for i in 42:
		var t := i / 60.0
		l.yaw = yaw0 + deg_to_rad(55.0) * smoothstep(0.0, 0.25, t - 0.1)
		await RenderingServer.frame_post_draw
		_frame("hold_" + name, i)
		# angle between where the view points and where the held prop is: the visible lag of the prop behind the aim
		var look := Vector3(-sin(l.yaw) * cos(l.pitch), sin(l.pitch), -cos(l.yaw) * cos(l.pitch))
		var shown: Vector3 = prop.shown_xf().origin if prop.has_method("shown_xf") else prop.global_position
		var to: Vector3 = shown - l.eye_pos()
		rows.append([t, rad_to_deg(look.angle_to(to)), to.length(), prop.global_position.y, rad_to_deg(atan2(-to.x, -to.z)), rad_to_deg(asin(to.normalized().y)), rad_to_deg(l.yaw)])
	_mouse(btn, false)
	var peak := 0.0; var end := 0.0
	for r in rows: peak = maxf(peak, r[1])
	end = rows[rows.size() - 1][1]
	_csv("hold_" + name, "t,angle_deg,dist_m,prop_y,az_deg,el_deg,view_yaw_deg", rows)
	print("[f0s] hold %s: peak lag %.1f deg, after settling %.1f deg" % [name, peak, end])
	_clear_props()

# --- stop flying in the air ------------------------------------------------------------------------------------------
func _fly() -> void:
	await _tap(KEY_V); await _wait(0.4)
	_key(KEY_SPACE, true); await _wait(1.4); _key(KEY_SPACE, false)
	await _wait(0.6)
	var top := l.global_position.y
	await _tap(KEY_V)
	var rows: Array = []
	for i in 72:
		await RenderingServer.frame_post_draw
		_frame("fly_stop", i)
		rows.append([i / 60.0, l.global_position.y - top, l.velocity.y, 1.0 if l.noclip else 0.0])
	_csv("fly_stop", "t,dy_m,vy,noclip", rows)
	var hover := 0.0
	for r in rows: if absf(r[2]) < 0.3 and r[0] < 0.25: hover += 1.0 / 60.0
	print("[f0s] fly: noclip off at end %s, height change after 0.25 s %.2f m, after 1.2 s %.2f m, time with |vy|<0.3 in first 0.25 s %.2f s" % [str(not l.noclip), rows[15][1], rows[71][1], hover])

# --- holding a block: ghost and break outline ------------------------------------------------------------------------
func _ghost() -> void:
	var v := w.voxels
	var fwd := Vector3(-sin(l.yaw), 0.0, -cos(l.yaw))
	var right := fwd.cross(Vector3.UP)
	var o := l.global_position + fwd * 3.0
	for i in 5:
		var c := Vector3i((o + right * (i - 2)).floor())
		var g := v.height_at(c.x, c.z)
		for y in 2: v.set_block(Vector3i(c.x, g + y, c.z), Registry.block_id("stone" if i != 2 else "planks"), 0)
	Game.set_slot(0, "block:stone"); Game.select(0)
	await _wait(1.0)
	for i in 48:
		var t := i / 60.0
		var tgt := o + right * lerpf(-2.0, 2.0, clampf(t / 0.6, 0.0, 1.0))
		tgt.y = float(v.height_at(floori(tgt.x), floori(tgt.z))) + 1.0
		_aim(tgt)
		await RenderingServer.frame_post_draw
		_frame("ghost_sweep", i)
