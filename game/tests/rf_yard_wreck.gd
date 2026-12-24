extends Node
## The Yard shows the wrecking (docs/finish/README.md section 1, point 1), in a hosted Yard with the interface, headless or in pictures:
##   APPDATA=<fresh folder in scratch/> ./gd run -- --host --map=yard --port=35701 --no-save --beacon=false --test=res://tests/rf_yard_wreck.gd [--stage=state]
## state: a grenade in a starting slot (and no glass in its place), the second job is the shed, the door has its own sign, the help line after the car names
##   the slot and the shed and only while a grenade can be taken, the pause menu offers Join a friend (alone in the world) and it opens the Join screen with the box in focus.
## front: ONLY PRINTS (it checks nothing and ends with INFO, not PASS): what three grenades thrown at the DOOR wall do to the door, its posts, the keypad and the lamp. A grenade there does
##   destroy them (an open point of the report): a real check would fail until the front wall is protected.
## wreck: ten REAL grenade throws (mouse events) from the east of the shed: a hole in the shed's east wall, the job ticks, and nothing the door, the keypad, the lessons
##   or the spawn need is hurt (door, keypad, lamp props; the door cells; the front wall around the doorway; the spawn ring; the pad). Prints the numbers.
var ok := true
var ui: Node
var w: World
var l: LocalController
const G := 16
var base := {}

func check(c: bool, what: String) -> void:
	print("[rfw] ", "ok   " if c else "FAIL ", what)
	if not c: ok = false

func wait(s: float) -> void: await get_tree().create_timer(s).timeout
func _key(k: Key, down: bool) -> void:
	var e := InputEventKey.new(); e.keycode = k; e.physical_keycode = k; e.pressed = down; Input.parse_input_event(e)
func _tap(k: Key) -> void: _key(k, true); await wait(0.08); _key(k, false)
func _mouse(b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new(); e.button_index = b; e.pressed = down; e.position = get_viewport().get_visible_rect().size / 2; Input.parse_input_event(e)
func _aim_at(target: Vector3) -> void:
	var eye: Vector3 = l.global_position + Vector3.UP * (l.height - 0.18)
	var d := target - eye
	l.yaw = atan2(-d.x, -d.z); l.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))

func _ready() -> void:
	get_tree().create_timer(float(Config.args.get("limit", 120.0))).timeout.connect(func() -> void: print("[rfw] FAIL timeout"); get_tree().quit(1))
	if not "scratch" in OS.get_user_data_dir(): print("[rfw] FAIL not an isolated data folder"); get_tree().quit(1); return
	_run.call_deferred()

func _run() -> void:
	while ui == null or ui.state != "game" or Game.world == null or Game.world.players.local == null:
		ui = get_tree().get_first_node_in_group("ui_root"); await get_tree().process_frame
	w = Game.world; l = w.players.local
	await wait(2.5)
	base = _regions()
	var stage := str(Config.args.get("stage", "all"))
	if stage == "explore": await _explore()
	if stage == "front":
		await _front()
		print("[rfw] INFO the front stage checks nothing: read the numbers above"); get_tree().quit(0); return
	if stage in ["all", "wreck"]: await _wreck()
	if stage in ["all", "state"]: await _state()
	print("[rfw] ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)

# --- what the Yard says and gives ------------------------------------------------------------------
func _state() -> void:
	var slot := Game.hotbar.find("weapon:grenade")
	print("[rfw] hotbar ", Game.hotbar)
	check(slot >= 0, "a grenade is in a starting slot (slot %d)" % (slot + 1))
	check(not Game.hotbar.slice(0, 9).has("block:glass"), "the glass is gone from the starting slots")
	check(Game.hotbar.has("tool:physgun") and Game.hotbar.has("tool:weld") and Game.hotbar.has("block:planks"), "physgun, weld and planks are still there")
	var g := YardGuide.GOALS
	print("[rfw] goals ", g)
	check(str(g[1]).to_lower().contains("shed") and not str(g[1]).to_lower().contains("miswired"), "the second job is the shed: " + str(g[1]))
	check(str(g[0]).to_lower().contains("catapult"), "the first is the catapult, the third the weld and drive: " + str(g[2]))
	Game.select(0); await wait(0.3)
	var txt := FirstHint.step_text(3)
	print("[rfw] last help line, another item in hand: ", txt)
	check(txt.to_lower().contains("shed") and txt.contains(str(slot + 1)), "the line after the car names the slot and the shed")
	Game.select(slot); await wait(0.3)
	var txt2 := FirstHint.step_text(3)
	print("[rfw] last help line, grenade in hand: ", txt2)
	check(txt2.to_lower().contains("shed") and txt2.contains(YardPrompts.keys("{primary}")), "with the grenade in hand it says how to throw it")
	var kept: String = Game.hotbar[slot]
	Game.set_slot(slot, ""); check(FirstHint.step_text(3) == "", "no grenade in the hotbar: no line"); Game.set_slot(slot, kept)
	# the pause menu
	ui.pause.visible = true; ui.pause.refresh(); await wait(0.5)
	var btn: Button = _button(ui.pause, "Join a friend")
	check(btn != null and btn.is_visible_in_tree(), "pause menu offers Join a friend while alone in the world")
	if btn != null:
		check(btn.theme_type_variation != "Primary", "it is in the normal dark style, not the orange one (%s)" % btn.theme_type_variation)
		var note: Label = null
		for n in ui.pause.find_children("*", "Label", true, false): if (n as Label).text.begins_with("You leave this world"): note = n
		check(note != null and note.visible and note.text.contains("not saved"), "a world that is not saved says so: %s" % (note.text if note != null else "no note"))
		btn.pressed.emit(); await wait(0.5)
		check(ui.state == "game" and Net.active, "the first press only asks: the world is still there (state %s)" % ui.state)
		check(btn.text.contains("without saving"), "and the button now says what it will do: %s" % btn.text)
		DisplayServer.clipboard_set("192.168.1.20:7777")
		btn.pressed.emit(); await wait(1.0)
		check(ui.state == "menu" and ui.browser.visible, "it opens the Join screen (state %s)" % ui.state)
		check(not Net.active, "the world was left (nothing is connected)")
		var box: LineEdit = ui.browser._direct
		check(box.has_focus(), "the cursor is in the address box")
		print("[rfw] box holds '", box.text, "' clipboard '", DisplayServer.clipboard_get(), "'")

func _button(root: Node, text: String) -> Button:
	for n in root.find_children("*", "Button", true, false): if (n as Button).text == text: return n
	return null

# --- the wrecking ----------------------------------------------------------------------------------
func _cells(x0: int, y0: int, z0: int, x1: int, y1: int, z1: int) -> int:
	var n := 0
	for x in range(x0, x1 + 1): for y in range(y0, y1 + 1): for z in range(z0, z1 + 1): if w.voxels.get_block(Vector3i(x, y, z)) != 0: n += 1
	return n

func _regions() -> Dictionary:
	var s := Yard.SHED
	var x0 := s.position.x; var z0 := s.position.y; var x1 := s.end.x - 1; var z1 := s.end.y - 1
	return {
		"east wall": _cells(x1, G + 1, z0 + 1, x1, G + 4, z1 - 1),
		"west wall": _cells(x0, G + 1, z0 + 1, x0, G + 4, z1 - 1),
		"north wall": _cells(x0 + 1, G + 1, z0, x1 - 1, G + 4, z0),
		"front wall": _cells(x0 + 1, G + 1, z1, x1 - 1, G + 4, z1),
		"roof": _cells(x0 - 1, G + 5, z0 - 1, x1 + 1, G + 5, z1 + 1),
		"floor": _cells(x0, G, z0, x1, G, z1),
		"door posts": _cells(Yard.DOOR_X - 1, G + 1, z1, Yard.DOOR_X + 1, G + 3, z1) + _cells(Yard.DOOR_X, G, z1, Yard.DOOR_X, G, z1),
		"doorway (must be air)": _cells(Yard.DOOR_X, G + 1, z1, Yard.DOOR_X, G + 2, z1),
		"spawn ring": _cells(60, G + 1, 58, 68, G + 6, 66),
		"build pad": _cells(54, G + 1, 70, 69, G + 6, 81),
	}

func snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name_])
	print("[rfw] picture ", name_)

var out := ""
func _wreck() -> void:
	out = str(Config.args.get("out", ProjectSettings.globalize_path("res://../scratch/rfw")))
	base = _regions()
	print("[rfw] before ", base)
	var slot := Game.hotbar.find("weapon:grenade")
	if slot < 0:
		print("[rfw] FAULT no grenade in the hotbar: the test puts one in slot 4 to measure the blast anyway")
		Game.set_slot(3, "weapon:grenade"); slot = 3
	Game.select(slot); Input.mouse_mode = Input.MOUSE_MODE_CAPTURED; await wait(0.5)
	var stand := Vector3(Yard.GRENADE_SPOT.x, G, Yard.GRENADE_SPOT.z)
	w.players.teleport(Game.me(), Transform3D(Basis(), stand)); await wait(0.6)
	var door := _find_tag_prop("gadget_door"); var keypad := _find_tag_prop("gadget_keypad")
	check(door != null and keypad != null, "the door and the keypad exist before")
	var door_at: Vector3 = door.global_position if door != null else Vector3.ZERO
	var after_n := []
	_aim_at(Vector3(Yard.SHED.end.x - 0.3, G + 1.5, stand.z)); await wait(0.5)
	await snap("a_before_from_the_patch")
	for i in 10:
		_aim_at(Vector3(Yard.SHED.end.x + 0.3, G + float(Config.args.get("ay", 0.2)), stand.z + float(Config.args.get("az", 0.0)))); await wait(0.15)
		_mouse(MOUSE_BUTTON_LEFT, true); await wait(0.06); _mouse(MOUSE_BUTTON_LEFT, false)
		if i == 0: print("[rfw] after the click: item ", Game.item(), ", projectiles ", w.combat.weapons._proj.size(), ", mouse mode ", Input.mouse_mode, ", pos ", l.global_position, " yaw ", l.yaw, " pitch ", l.pitch)
		await wait(0.5)
		if i == 0: print("[rfw]   0.5 s later: projectiles ", w.combat.weapons._proj.size(), " ", w.combat.weapons._proj.values().map(func(p): return p.pos))
		await wait(3.1)
		after_n.append(int(_regions()["east wall"]))
		if i in [0, 2, 9]:
			_aim_at(Vector3(Yard.SHED.end.x - 0.3, G + 1.5, stand.z)); await wait(0.4); await snap("b_after_throw_%d" % (i + 1))
	print("[rfw] east wall cells after each throw: ", after_n)
	await wait(2.0)
	var now := _regions()
	print("[rfw] after ", now)
	var settle := float(Config.args.get("settle", 0.0))
	if settle > 0.0:   # the grenades set the planks of the shed's foot and floor alight: what is left after the fire has had its time
		await snap("c_burning")
		await wait(settle)
		now = _regions()
		print("[rfw] after the fire, +%.0f s: " % settle, now, " burning cells: ", w.get("fire") if false else "-")
		await snap("d_after_the_fire")
	var guide: YardGuide = w.get_node("YardGuide")
	var gone := Yard.SHED_WALL_FULL - Yard.shed_wall_cells(w.voxels)
	check(Yard.shed_wall_cells(w.voxels) <= Yard.SHED_WALL_FULL - YardGuide.SHED_HOLE and int(now["east wall"]) < int(base["east wall"]), "a hole in the east wall: %d of %d wall cells left, %d wall blocks gone in all" % [now["east wall"], base["east wall"], gone])
	check(Yard.shed_wall_cells(w.voxels) == int(now["east wall"]) + int(now["west wall"]) + int(now["north wall"]) + int(now["front wall"]) + 16 and int(base["east wall"]) + int(base["west wall"]) + int(base["north wall"]) + int(base["front wall"]) + 16 == Yard.SHED_WALL_FULL, "the wall count of the job is the sum of the four walls and their corners (full is %d)" % Yard.SHED_WALL_FULL)
	check(guide.done[1], "the second job ticked itself off")
	check(int(now["front wall"]) == int(base["front wall"]), "the front wall is whole (%d)" % now["front wall"])
	check(int(now["door posts"]) == int(base["door posts"]), "the cells round the doorway are whole (%d)" % now["door posts"])
	check(int(now["doorway (must be air)"]) == 0, "the doorway is open air")
	check(int(now["spawn ring"]) == 0 and int(now["build pad"]) == 0, "nothing fell on the spawn ring or the pad")
	check(int(now["west wall"]) == int(base["west wall"]), "the west wall is whole")
	door = _find_tag_prop("gadget_door"); keypad = _find_tag_prop("gadget_keypad")
	check(door != null and keypad != null and door.global_position.distance_to(door_at) < 0.3, "door and keypad still stand where they were")
	check(w.props.props.values().any(func(p: Prop) -> bool: return p.def_id == "gadget_lamp" and absf(p.global_position.z - (Yard.SHED.end.y + 0.3)) < 0.1), "the lamp over the door is still there")
	var tip_over := w.props.props.values().filter(func(p: Prop) -> bool: return p.def_id == "gadget_door" or p.def_id == "gadget_keypad").size()
	print("[rfw] door and keypad props: ", tip_over)

func _find_tag_prop(id: String) -> Prop:
	for p: Prop in w.props.props.values():
		if p.def_id == id and absf(p.global_position.z - float(Yard.SHED.end.y)) < 1.0: return p
	return null

# --- how a thrown grenade really digs: a few ways to throw, two wall materials, the world put back between ---------------------
func _explore() -> void:
	var slot := Game.hotbar.find("weapon:grenade")
	Game.select(slot); Input.mouse_mode = Input.MOUSE_MODE_CAPTURED; await wait(0.5)
	var s := Yard.SHED
	var x1 := s.end.x - 1
	var cells := []
	for x in range(40, 62): for y in range(8, 25): for z in range(34, 54): cells.append(Vector3i(x, y, z))
	var saved := {}
	for c: Vector3i in cells: saved[c] = w.voxels.get_block(c)
	var configs := [[56.0, 1.6, "7 m, at the wall middle"], [53.0, 0.2, "4 m, at the foot of the wall"], [56.0, 4.5, "7 m, high lob at the top"], [51.0, 0.0, "2 m, down at the foot"]]
	for mat in ["brick", "planks"]:
		for cfg: Array in configs:
			var wall := []
			for y in range(G + 1, G + 5): for z in range(s.position.y + 1, s.end.y - 1): wall.append(Vector3i(x1, y, z))
			w.voxels.set_blocks(wall, MapUtil.b(mat), 0)
			await wait(0.3)
			var before := _cells(x1, G + 1, s.position.y + 1, x1, G + 4, s.end.y - 2)
			var stand := Vector3(float(cfg[0]), G, 43.5)
			w.players.teleport(Game.me(), Transform3D(Basis(), stand)); await wait(0.5)
			_aim_at(Vector3(x1 + 0.7, G + float(cfg[1]), 43.5)); await wait(0.15)
			_mouse(MOUSE_BUTTON_LEFT, true); await wait(0.06); _mouse(MOUSE_BUTTON_LEFT, false)
			var last := Vector3.ZERO
			var t := 0.0
			while t < 4.0:
				await get_tree().process_frame; t += get_process_delta_time()
				var pr: Array = w.combat.weapons._proj.values()
				if not pr.is_empty(): last = pr[0].pos
				elif t > 0.3: break
			await wait(2.5)
			var after := _cells(x1, G + 1, s.position.y + 1, x1, G + 4, s.end.y - 2)
			print("[rfw] explore %s wall, %s: blew up at %s (%.1f m from the wall face), wall cells %d -> %d (%d gone)" % [mat, cfg[2], last, 49.0 - last.x, before, after, before - after])
			var back := {}
			for c: Vector3i in saved:
				var now := w.voxels.get_block(c)
				if now != saved[c]: back[saved[c]] = back.get(saved[c], []) + [c]
			for id: int in back: w.voxels.set_blocks(back[id], id, 0)
			await wait(0.5)

## A newcomer who throws at the nearest wall, the one with the door: how bad is it for the door, the keypad and the lamp?
func _front() -> void:
	var slot := Game.hotbar.find("weapon:grenade")
	Game.select(slot); Input.mouse_mode = Input.MOUSE_MODE_CAPTURED; await wait(0.5)
	var z1 := Yard.SHED.end.y - 1
	for spot: float in [Yard.DOOR_X + 3.0, Yard.DOOR_X + 1.2, Yard.DOOR_X - 1.4]:
		for n in 3:
			w.players.teleport(Game.me(), Transform3D(Basis(), Vector3(spot, G, z1 + 5.0))); await wait(0.5)
			_aim_at(Vector3(spot, G + 0.2, z1 + 0.7)); await wait(0.15)
			_mouse(MOUSE_BUTTON_LEFT, true); await wait(0.06); _mouse(MOUSE_BUTTON_LEFT, false)
			await wait(4.5)
		var r := _regions()
		var props := w.props.props.values().filter(func(p: Prop) -> bool: return is_instance_valid(p) and absf(p.global_position.z - float(Yard.SHED.end.y)) < 1.0).map(func(p: Prop) -> String: return "%s@%.1f" % [p.def_id, p.global_position.x])
		print("[rfw] front, thrown at x=%.1f, 3 grenades: front wall %d (of %d), doorway posts %d (of %d), air in doorway %d; props at the wall: %s" % [spot, r["front wall"], base["front wall"], r["door posts"], base["door posts"], r["doorway (must be air)"], props])
