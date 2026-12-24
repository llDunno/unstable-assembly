extends Node
## A first-time player's ten minutes with the depth layer, through real input events only (keys and mouse buttons through
## Input.parse_input_event, no bot hook, nothing called on the server): Play, then shoot a window, sit on a chair, open a
## chest, light a candle, eat a burger, pour water, wade into it, light a fire with the starter, honk. The script only
## decides where the player stands and looks (the camera is not a button) and what lies in front of them.
##   ./gd shot 90 -- --no-save --test=res://tests/int_first.gd        (needs a window, so not headless)
## Pictures go to scratch/first_*.png; the log lines say what the crosshair prompt read.
var ok := true
var home := Vector3.ZERO   ## where the player started: the car must not be spawned from the bottom of the pit
var w: World
var l: LocalController

func _ready() -> void:
	get_tree().create_timer(85.0).timeout.connect(func() -> void: print("[first] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	await _wait(2.0)
	var play := _button(get_tree().root, "Play")
	if play: play.pressed.emit()
	for i in 60:
		await _wait(0.25)
		if Game.world and Game.world.players.local: break
	await _wait(2.5)
	w = Game.world
	l = w.players.local if w else null
	if l != null: home = l.global_position
	_check(l != null, "Play puts the player into a world: " + Game.map_id)
	if l == null: _done(); return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../scratch"))
	await _glass_window()
	await _chair()
	await _candle()
	await _burger()
	await _chest()
	await _door()
	await _lamp()
	await _carry()
	await _fire()
	await _water()
	await _horn()
	_done()

# --- scenes ---------------------------------------------------------------------------------------

func _glass_window() -> void:
	var c := _stand()
	var cell := Vector3i((c + Vector3(0, 1.0, -4.0)).floor())
	w.voxels.set_block(cell, Registry.block_id("glass"))
	await _wait(0.3)
	_aim_at(Vector3(cell) + Vector3.ONE * 0.5)
	Game.select(8)                      # the blaster slot of the sandbox loadout
	await _wait(0.3)
	_check(Game.item() == "weapon:blaster", "slot 9 holds the blaster: " + Game.item())
	await _snap("window_before")
	_mouse(MOUSE_BUTTON_LEFT, true); await _wait(0.12); _mouse(MOUSE_BUTTON_LEFT, false); await _wait(0.6)
	_check(not w.voxels.is_solid(cell), "one shot breaks the glass window")

func _chair() -> void:
	var p := _prop("furniture_chair_a", 2.2)
	await _wait(1.2)
	_aim_prop(p)
	await _wait(0.4)
	var pr := w.verbs.prompt
	_check(pr != null and str(pr.verb.get("label", "")) == "Sit", "the prompt reads 'Sit' (%s)" % str(pr.verb.get("label", "") if pr else "none"))
	await _snap("chair_prompt")
	_tap(KEY_E); await _wait(0.8)
	_check(l.seat != null, "E sits the player down")
	await _snap("chair_seated")
	_tap(KEY_E); await _wait(0.8)
	_check(l.seat == null, "E again stands up")
	_check(not l.is_third(), "and the camera is back in first person")
	_check(l.global_position.distance_to(p.global_position) < 4.0, "and stands beside the chair")
	_clear()

func _candle() -> void:
	var p := _prop("dungeon_candle", 1.6)
	await _wait(1.0)
	_aim_prop(p)
	await _wait(0.4)
	var label := str(w.verbs.prompt.verb.get("label", "")) if w.verbs.prompt else ""
	_check(label != "", "the prompt offers an action on a candle: '%s'" % label)
	var def0 := p.def_id
	_tap(KEY_E); await _wait(0.9)
	var q := w.props.get_prop(p.pid)
	_check(q != null and (q.def_id != def0 or w.matter.is_lit(q)), "E lights the candle")
	await _snap("candle")
	_clear()

func _burger() -> void:
	var p := _prop("kitchen_food_ingredient_burger_cooked", 1.6)
	await _wait(1.0)
	_aim_prop(p)
	await _wait(0.4)
	_check(str(w.verbs.prompt.verb.get("label", "")) == "Eat", "the prompt reads 'Eat' on a burger")
	var pid := p.pid
	Game.me().health = 40
	_tap(KEY_E); await _wait(0.8)
	_check(w.props.get_prop(pid) == null or w.props.get_prop(pid).def_id != "kitchen_food_ingredient_burger_cooked", "E eats it")
	_check(Game.me().health > 40, "and heals (%d HP)" % Game.me().health)
	_clear()

func _door() -> void:
	var p := _prop("kitchen_door_a", 2.4)
	p.global_position += Vector3(0, 0.6, 0)
	await _wait(1.5)
	_aim_prop(p)
	await _wait(0.4)
	var label := str(w.verbs.prompt.verb.get("label", "")) if w.verbs.prompt else ""
	_check(label == "Open", "the prompt on a door reads 'Open' (%s)" % label)
	_tap(KEY_E); await _wait(1.6)
	_check(int(w.verbs.st.get(p.pid, 0)) & UseVerbs.OPEN != 0, "E opens the door")
	await _snap("door_open")
	_aim_prop(p)   # the leaf swung away from the crosshair: look at it again
	await _wait(0.3)
	_tap(KEY_E); await _wait(1.6)
	_check(int(w.verbs.st.get(p.pid, 0)) & UseVerbs.OPEN == 0, "E closes it again")
	_clear()

func _lamp() -> void:
	var p := _prop("furniture_lamp_table", 1.8)
	await _wait(1.2)
	_aim_prop(p)
	await _wait(0.4)
	var label := str(w.verbs.prompt.verb.get("label", "")) if w.verbs.prompt else ""
	_check(label == "Switch on", "the prompt on a lamp reads 'Switch on' (%s)" % label)
	_tap(KEY_E); await _wait(0.8)
	_check(w.matter.is_lit(w.props.get_prop(p.pid)), "E switches the lamp on")
	_tap(KEY_E); await _wait(0.8)
	_check(not w.matter.is_lit(w.props.get_prop(p.pid)), "and off again")
	_clear()

func _carry() -> void:
	var p := _prop("dungeon_bottle_a_green", 1.5)
	await _wait(1.0)
	_aim_prop(p)
	await _wait(0.4)
	_key(KEY_E, true); await _wait(0.7)
	_check(w.verbs.carry.carrying == p.pid, "holding E picks the bottle up")
	await _snap("carrying")
	l.pitch = 0.1   # throw along the ground, not into it
	await _wait(0.4)
	_mouse(MOUSE_BUTTON_LEFT, true); await _wait(0.1); _mouse(MOUSE_BUTTON_LEFT, false)
	_key(KEY_E, false)
	var top := 0.0
	for i in 12:
		await get_tree().physics_frame
		var q := w.props.get_prop(p.pid)
		if q != null: top = maxf(top, q.linear_velocity.length())
	_check(top > 5.0 and w.verbs.carry.carrying == 0, "LMB throws it (%.1f m/s)" % top)
	_clear()

func _chest() -> void:
	var p := _prop("dungeon_chest", 2.0)
	var bottle := _prop("dungeon_bottle_a_green", 3.0)
	await _wait(1.2)
	_aim_prop(p)
	await _wait(0.4)
	_check(str(w.verbs.prompt.verb.get("label", "")) == "Open", "the prompt reads 'Open' on a chest")
	_tap(KEY_E); await _wait(0.8)
	_check(w.verbs.panel != null and w.verbs.panel.visible, "E opens the chest panel")
	await _snap("chest")
	_tap(KEY_ESCAPE); await _wait(0.6)
	_check(w.verbs.panel == null or not w.verbs.panel.visible, "Esc closes the panel")
	_check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "and gives the mouse back to the game")
	bottle.queue_free()
	_clear()

func _water() -> void:
	var c := _stand()
	# a pool in front: stone walls, a source on a ledge
	var base := Vector3i(c.floor()) + Vector3i(-2, 0, -8)
	for x in 5: for z in 5:
		w.voxels.set_block(base + Vector3i(x, -1, z), 0)
		w.voxels.set_block(base + Vector3i(x, -2, z), 0)
		for y in 3: if x in [0, 4] or z in [0, 4]: w.voxels.set_block(base + Vector3i(x, y, z), Registry.block_id("stone"))
	await _wait(0.5)
	Game.set_slot(7, "tool:bucket")
	Game.select(7)
	await _wait(0.2)
	_aim_at(Vector3(base) + Vector3(2.5, -1.0, 2.5))
	await _snap("bucket_aim")
	var before := _water_cells(base)
	for i in 4:
		_mouse(MOUSE_BUTTON_LEFT, true); await _wait(0.1); _mouse(MOUSE_BUTTON_LEFT, false); await _wait(0.4)
	await _wait(3.0)
	var after := _water_cells(base)
	_check(after > before, "the bucket pours water into the pit (%d -> %d cells)" % [before, after])
	await _snap("pit_filling")
	# wade in
	l.global_position = Vector3(base) + Vector3(2.5, -2.0, 2.5)
	l.velocity = Vector3.ZERO
	await _wait(1.5)
	_check(w.voxels.is_fluid(Vector3i((l.global_position + Vector3.UP * 0.3).floor())), "the player stands in the water (in_water %s)" % str(l.in_water))
	await _snap("in_water")
	l.global_position = _stand_pos()

func _fire() -> void:
	var c := _stand()
	var cell := Vector3i((c + Vector3(0, 0.0, -4.0)).floor())
	for y in 3: w.voxels.set_block(cell + Vector3i(0, y, 0), Registry.block_id("planks"))
	await _wait(0.3)
	Game.set_slot(6, "tool:flint")
	Game.select(6)
	await _wait(0.2)
	_aim_at(Vector3(cell) + Vector3(0.5, 1.5, 0.5))
	for i in 3:
		_mouse(MOUSE_BUTTON_LEFT, true); await _wait(0.1); _mouse(MOUSE_BUTTON_LEFT, false); await _wait(0.4)
	await _wait(4.0)
	_check(w.sim.fire.cells.size() > 0 or w.voxels.get_block(cell) == 0, "the fire starter lights wooden planks (%d burning)" % w.sim.fire.cells.size())
	await _snap("fire")
	# put it out: right click with the starter snuffs
	_mouse(MOUSE_BUTTON_RIGHT, true); await _wait(0.1); _mouse(MOUSE_BUTTON_RIGHT, false); await _wait(0.5)

func _horn() -> void:
	l.global_position = home   # the wade-in left the player at the bottom of the pit
	var car := _prop("vehicle_car_sedan", 4.0)
	await _wait(1.5)
	_aim_prop(car)
	await _wait(0.4)
	var label := str(w.verbs.prompt.verb.get("label", "")) if w.verbs.prompt else ""
	_check(label in ["Drive", "Sit", "Ride"], "the prompt on a car reads '%s'" % label)
	_tap(KEY_E); await _wait(1.0)
	_check(l.seat != null, "E gets into the car")
	_key(KEY_H, true); await _wait(0.5)
	_check(w.ping.horns.active.has(car.pid) or Game.me().seat != 0, "H honks the horn from the driver's seat (seat %d)" % Game.me().seat)
	_key(KEY_H, false); await _wait(0.3)
	await _snap("car")
	_tap(KEY_E); await _wait(0.8)
	_check(l.seat == null, "E leaves the car")

# --- helpers --------------------------------------------------------------------------------------

func _stand_pos() -> Vector3:
	var g := float(w.voxels.height_at(int(l.global_position.x), int(l.global_position.z)))
	return Vector3(l.global_position.x, g + 0.1, l.global_position.z)

func _stand() -> Vector3:
	l.global_position = _stand_pos(); l.velocity = Vector3.ZERO
	l.yaw = 0.0; l.pitch = 0.0
	return l.global_position

func _prop(id: String, dist: float) -> Prop:
	var c := _stand()
	var at := c + Vector3(0, 0.6, -dist)
	return w.props.spawn(id, Transform3D(Basis(), at), 1, false)

func _clear() -> void:
	for p: Prop in w.props.props.values().duplicate():
		if p.owner_peer == 1 and p.def_id != "": w.props.remove(p.pid)

## Moves the crosshair over the prop like a player would until the ray touches it (thin things like chairs have holes).
func _aim_prop(p: Prop) -> void:
	var s := p.size
	for off: Vector3 in [Vector3.ZERO, Vector3(0, -0.25, 0), Vector3(0, -0.15, 0.05), Vector3(0, 0.15, 0), Vector3(0.1, -0.2, 0), Vector3(-0.1, -0.2, 0), Vector3(0, -0.35, 0.1)]:
		_aim_at(p.global_position + off * s.y)
		var eye: Vector3 = l.eye_pos()
		var hit := w.aim(eye, l.look_dir(), 7.0, Layers.WORLD | Layers.PROPS, l.exclude_rids())
		if hit.get("kind", "") == "prop" and int(hit.ref) == p.pid: return
	print("[first] note: no crosshair position touched ", p.def_id)

func _aim_at(target: Vector3) -> void:
	var eye: Vector3 = l.global_position + Vector3.UP * (l.height - 0.18)
	var d := target - eye
	l.yaw = atan2(-d.x, -d.z)
	l.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))

func _water_cells(base: Vector3i) -> int:
	var n := 0
	for x in range(-1, 6): for y in range(-3, 4): for z in range(-1, 6):
		if w.voxels.is_fluid(base + Vector3i(x, y, z)): n += 1
	return n

func _button(n: Node, text: String) -> Button:
	if n is Button and n.text.strip_edges().to_lower() == text.to_lower(): return n
	for c in n.get_children():
		var b := _button(c, text)
		if b: return b
	return null

func _key(k: Key, down: bool) -> void:
	var e := InputEventKey.new(); e.keycode = k; e.physical_keycode = k; e.pressed = down; Input.parse_input_event(e)
func _tap(k: Key) -> void: _key(k, true); await _wait(0.08); _key(k, false)
func _mouse(b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new(); e.button_index = b; e.pressed = down; e.position = get_viewport().get_visible_rect().size / 2; Input.parse_input_event(e)
func _check(c: bool, n: String) -> void: print("[first] ", "ok   " if c else "FAIL ", n); ok = ok and c
func _done() -> void: print("[first] ", "PASS" if ok else "FAIL"); get_tree().quit(0 if ok else 1)
func _wait(s: float) -> void: await get_tree().create_timer(s).timeout
func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://../scratch/first_%s.png" % n)
