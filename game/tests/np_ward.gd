extends Node
## NX_play: the wardrobe (O) and the item store (N) as a new player meets them, with the real screens and the real keys, with pictures.
## Roles: host (a listen server, the player is the host), ann (a client with a UI), bee (a client that watches Ann: its pictures show how another player sees her).
## Run through tests/np_ward.sh. Pictures go to scratch/np_ward/<role>_<step>.png.
var role := ""
var fails := 0
var checks := 0
var OUT := ProjectSettings.globalize_path("res://").path_join("../scratch/np_ward").simplify_path()
const TP_PAIR := 9110      ## C->S [Ann's place, Bee's place]: both are put there, Ann looking towards Bee and Bee towards Ann
var ui: Node
var screen: WardrobeScreen

func _ready() -> void:
	role = str(Config.args.get("role", "host"))
	preload("res://tests/b_util.gd").shot_window(get_window())
	DirAccess.make_dir_recursive_absolute(OUT)
	get_tree().create_timer(float(Config.args.get("deadline", 320))).timeout.connect(func(): _ok(false, "deadline"); _finish())
	if Config.is_dedicated():
		role = "server"
		Net.on_server(TP_PAIR, _sv_pair, [Proto.V3, Proto.V3], 10.0)
		return
	if Game.world != null and Game.me() != null and Game.me().ready: _go.call_deferred()
	else: Game.session_ready.connect(func(): _go.call_deferred(), CONNECT_ONE_SHOT)

func _sv_pair(_peer: int, d: Array) -> void:
	for p: PlayerInfo in Game.players.values():
		if p.name == "Ann": Game.world.players.teleport(p, Transform3D(Basis(Vector3.UP, PI), d[0]))
		if p.name == "Bee": Game.world.players.teleport(p, Transform3D(Basis(Vector3.UP, 0.0), d[1]))

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _ok(good: bool, what: String) -> void:
	checks += 1
	if not good: fails += 1
	print("[np_ward:%s] %s%s" % [role, "ok   " if good else "FAIL ", what])

func _note(what: String) -> void: print("[np_ward:%s] NOTE %s" % [role, what])

func _finish() -> void:
	print("[np_ward:%s] RESULT %s (%d checks, %d failed)" % [role, "PASS" if fails == 0 else "FAIL", checks, fails])
	get_tree().quit(0 if fails == 0 else 1)

func _shot(step: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [OUT, role, step])

func _key(action: String, down := true) -> void:
	var e: InputEvent = InputMap.action_get_events(action)[0].duplicate()   # the real key of the action, as the keyboard sends it
	e.pressed = down
	Input.parse_input_event(e)

func _tap(action: String) -> void:
	_key(action, true); await _wait(0.08); _key(action, false); await _wait(0.25)

func _find_ui(n: Node) -> Node:
	if n.get("wardrobe") != null and n.get("store") != null: return n
	for c in n.get_children():
		var r := _find_ui(c)
		if r != null: return r
	return null

## First button below `n` whose text contains `t`.
func _button(n: Node, t: String) -> Button:
	if n is Button and (n as Button).text.contains(t) and (n as Button).is_visible_in_tree(): return n
	for c in n.get_children():
		var r := _button(c, t)
		if r != null: return r
	return null

func _click(n: Node, t: String) -> bool:
	var b := _button(n, t)
	if b == null: return false
	if b.disabled: return false
	if b.toggle_mode: b.button_pressed = true
	b.pressed.emit()
	return true

func _go() -> void:
	await _wait(2.0)
	ui = _find_ui(get_tree().root)
	_ok(ui != null, "the interface is there")
	if ui == null: _finish(); return
	screen = ui.wardrobe
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _shot("00_start")
	match role:
		"host": await _explore()
		"ann": await _ann()
		"ann2": await _ann2()
		"bee": await _bee()
	_finish()

# ---------------------------------------------------------------------------------------------- exploring as the host
func _explore() -> void:
	await _tap("wardrobe")
	_ok(screen.visible, "O opens the wardrobe")
	await _wait(0.8)
	await _shot("01_wardrobe_open")
	for t: String in WardrobeScreen.TABS:
		screen.show_tab(t)
		await _wait(0.6)
		await _shot("02_tab_" + t.to_lower())
	screen.show_tab("Body")
	await _tap("menu")
	_note("after Esc the wardrobe is %s" % ("still open" if screen.visible else "closed"))
	screen.close()
	await _wait(0.3)
	await _tap("store")
	await _wait(1.0)
	await _shot("03_store")
	_note("N opens the store: %s" % str(ui.store.visible))
	await _tap("store")
	await _wait(0.3)
	_note("N again closes it: %s" % str(not ui.store.visible))
	if ui.store.visible: ui.store.close_screen()
	await _try_a_hat()

func _worn() -> Outfit: return WardrobeHub.mine()

func _card_button(tab: String, label: String, nth := 0) -> Button:
	var n := 0
	var stack: Array = [screen._pages[tab]]
	while not stack.is_empty():
		var c: Node = stack.pop_front()
		if c is Button and (c as Button).text == label and (c as Button).is_visible_in_tree() and not (c as Button).disabled:
			if n == nth: return c
			n += 1
		stack.append_array(c.get_children())
	return null

## What a new player does: opens the wardrobe, picks a hat, looks at the preview, closes the window. Then again, with the big Wear button.
func _try_a_hat() -> void:
	var before := _worn().acc.size()
	await _tap("wardrobe")
	screen.show_tab("Accessories")
	await _wait(0.5)
	var b := _card_button("Accessories", "Try on", 0)
	_ok(b != null, "the Accessories tab has a button on the first piece")
	if b == null: return
	b.pressed.emit()
	await _wait(0.6)
	_ok(screen.draft.acc.size() == before + 1, "the card's button puts the piece on the preview (draft %d pieces)" % screen.draft.acc.size())
	_ok(_worn().acc.size() == before, "but does not wear it yet: worn %d pieces" % _worn().acc.size())
	var caps: String = screen._pages["Accessories"]._worn_caps.text
	_ok(caps.contains("NOT WORN YET"), "the right column of a tried-on piece says it is not worn yet: '%s'" % caps)
	await _shot("10_hat_tried_on")
	screen.close()
	await _wait(0.4)
	_ok(_worn().acc.size() == before, "closed without the big Wear: nothing is worn (%d pieces, before %d)" % [_worn().acc.size(), before])
	await _tap("wardrobe")
	await _wait(0.4)
	_ok(screen.draft.acc.size() == before + 1, "reopened: the try-on is still there (draft %d pieces) and the window says: '%s'" % [screen.draft.acc.size(), screen._status.text])
	# a second hat replaces the first on the preview
	screen.show_tab("Accessories")
	await _wait(0.3)
	var second := _card_button("Accessories", "Try on", 1)
	if second != null: second.pressed.emit()
	await _wait(0.3)
	_ok(screen.draft.acc_at(Wardrobe.POINTS.find("head_top")).size() == 1, "a second hat replaces the first (%d on the head)" % screen.draft.acc_at(Wardrobe.POINTS.find("head_top")).size())
	# a look saved in beta 4 may have three hats on the head: trying on another one leaves exactly one
	var hp := Wardrobe.POINTS.find("head_top")
	var base: Outfit.Acc = screen.draft.acc_at(hp)[0]
	for i in 2:
		var extra := Outfit.Acc.new(); extra.id = base.id; extra.key = base.key; extra.point = hp
		screen.draft.acc.append(extra)
	screen.changed()
	_ok(screen.draft.acc_at(hp).size() == 3, "an old look with three hats (%d on the head)" % screen.draft.acc_at(hp).size())
	var again := _card_button("Accessories", "Try on", 0)
	if again != null: again.pressed.emit()
	await _wait(0.3)
	_ok(screen.draft.acc_at(hp).size() == 1, "trying on a hat takes all of them off the head and leaves one (%d)" % screen.draft.acc_at(hp).size())
	screen.revert()
	await _wait(0.2)
	_ok(screen.draft.acc.size() == before, "Revert drops the try-on")
	caps = screen._pages["Accessories"]._worn_caps.text
	_ok(caps == "ON YOU", "and the column says '%s' again" % caps)
	screen.close()

# ---------------------------------------------------------------------------------------------- the helpers of the script
func _open_wardrobe(tab: String) -> void:
	if not screen.visible: await _tap("wardrobe")
	screen.show_tab(tab)
	await _wait(0.4)

## Presses the big Wear button, waits out the 2 s change cooldown first, and says what the player is told.
func _press_wear(label: String) -> bool:
	var wait := WardrobeHub.seconds_until_change()
	if wait > 0.0: _note("%s: the change cooldown still runs (%.1f s): the player must wait before Wear" % [label, wait]); await _wait(wait + 0.2)
	screen._wear_btn.pressed.emit()
	await _wait(0.4)
	var told: String = screen._status.text
	_note("%s: the window says: '%s'" % [label, told])
	await _wait(1.2)
	return told.begins_with("You are wearing")

func _close_wardrobe() -> void:
	screen.close()
	await _wait(0.5)

func _bee_pair() -> void:
	# both stand 4 m apart, Ann looks at Bee and Bee at Ann
	Net.to_server(TP_PAIR, [Vector3(60, 16.2, 60), Vector3(60, 16.2, 62.7)])
	await _wait(1.5)

# ---------------------------------------------------------------------------------------------- Ann: the new player
func _ann() -> void:
	var l := Game.world.players.local
	await _wait_for("Bee")
	await _bee_pair()
	l.bot = {"move": Vector2.ZERO, "yaw": PI, "pitch": 0.0}      # faces +Z: towards Bee
	var out := FileAccess.open(OUT + "/ann_state.txt", FileAccess.WRITE)
	# 1 a hat
	await _open_wardrobe("Accessories")
	_card_button("Accessories", "Try on", 0).pressed.emit()          # Hard hat
	await _wait(0.4)
	await _shot("20_hat_in_preview")
	_ok(await _press_wear("hat"), "Wear puts the hat on")
	_ok(screen._status.text.contains("to see yourself"), "and says how to see yourself in the first person view: '%s'" % screen._status.text)
	await _close_wardrobe()
	_ok(_worn().acc.size() == 1, "one piece worn")
	# 2 colours: main
	await _open_wardrobe("Colours")
	var role_b := _card_button("Colours", "Main")
	if role_b != null: role_b.pressed.emit()
	await _wait(0.3)
	var sw := _swatch_buttons()
	_ok(sw.size() > 20, "the palette has swatches (%d)" % sw.size())
	if sw.size() > 33:
		sw[33].pressed.emit()                                          # a red
		await _wait(0.4)
		await _shot("21_colour_preview")
	_ok(await _press_wear("main colour"), "Wear puts the new colour on")
	await _close_wardrobe()
	# 3 hair with the hat
	await _open_wardrobe("Clothing")
	var hair_before: int = screen.draft.parts[1].id
	var hair_b := _card_button("Clothing", "Try on", 9)               # a hair piece (faces 0-5, hair from 6)
	if hair_b != null: hair_b.pressed.emit()
	await _wait(0.4)
	_note("hair piece %d -> %d" % [hair_before, screen.draft.parts[1].id])
	screen.preview.set_close_up(true)
	await _wait(0.6)
	await _shot("22_hair_and_hat_close")
	screen.preview.set_close_up(false)
	_ok(await _press_wear("hair"), "Wear puts the hair on")
	await _close_wardrobe()
	await _bee_closeup_wait()
	# 4 take the hat off
	await _open_wardrobe("Accessories")
	_card_button("Accessories", "Take off", 0).pressed.emit()
	await _wait(0.4)
	_ok(await _press_wear("hat off"), "Wear takes the hat off")
	await _close_wardrobe()
	_ok(_worn().acc.size() == 0, "no piece worn")
	# 5 body: Woman
	await _open_wardrobe("Body")
	var wb := _card_button("Body", "Woman")
	if wb != null: wb.pressed.emit()
	await _wait(0.5)
	await _shot("23_body_woman")
	_ok(await _press_wear("body"), "Wear changes the body")
	await _close_wardrobe()
	# 6 saved looks
	await _open_wardrobe("Outfits")
	var name_box := _line_edit(screen._pages["Outfits"])
	if name_box != null: name_box.text = "First look"
	_card_button("Outfits", "Save outfit").pressed.emit()
	await _wait(0.4)
	_note("after Save outfit: '%s'" % screen._status.text)
	await _shot("24_outfit_saved")
	screen.shuffle()
	await _wait(0.3)
	_ok(await _press_wear("shuffle"), "Shuffle then Wear")
	var shuffled := _worn().to_text()
	var tryb := _card_button("Outfits", "Try on")
	_ok(tryb != null, "the saved outfit has a Try on button")
	if tryb != null: tryb.pressed.emit()
	await _wait(0.4)
	_ok(await _press_wear("saved look"), "Try on, then Wear brings the saved look back")
	_ok(_worn().to_text() != shuffled, "and it is not the shuffled one")
	await _close_wardrobe()
	# 7 a ready outfit
	await _open_wardrobe("Outfits")
	var cour := _card_button("Outfits", "Courier")
	if cour != null: cour.pressed.emit()
	await _wait(0.4)
	_ok(await _press_wear("ready outfit"), "a ready outfit (Courier) is worn after Wear")
	await _close_wardrobe()
	# 8 the store
	await _tap("store")
	await _wait(1.0)
	var tile := _share_card(ui.store, "Beanie")
	_ok(tile != null, "the store shows the Beanie")
	if tile != null:
		tile.pressed.emit(tile.id)
		await _wait(0.8)
		await _shot("25_store_item_selected")
		var wearb := _button(ui.store, "Wear")
		_ok(wearb != null, "the item has a Wear button in the store")
		if wearb != null:
			var n0 := _worn().acc.size()
			var t0 := _worn().to_text()
			wearb.pressed.emit()
			await _wait(1.0)
			await _shot("26_store_worn")
			_note("store Wear: pieces worn %d -> %d; the store says: %s" % [n0, _worn().acc.size(), _store_say()])
			_ok(_worn().acc_at(Wardrobe.POINTS.find("head_top")).size() == 1 and _worn().to_text() != t0, "the store's Wear puts the Beanie on at once, as the only hat (%d pieces on the head)" % _worn().acc_at(Wardrobe.POINTS.find("head_top")).size())
	await _tap("store")
	await _wait(0.5)
	if ui.store.visible: ui.store.close_screen()
	# 9 a tall hat in a car
	await _tap("store")
	await _wait(1.0)
	var cone := _share_card(ui.store, "Traffic Cone Hat")
	if cone != null:
		cone.pressed.emit(cone.id)
		await _wait(0.6)
		var wb2 := _button(ui.store, "Wear")
		if wb2 != null: wb2.pressed.emit()
		await _wait(2.5)
	await _tap("store")
	if ui.store.visible: ui.store.close_screen()
	await _wait(0.3)
	var w := Game.world
	l.third = true
	Game.world.props.request_spawn("vehicle_car_sedan", l.global_position + Vector3(2.4, 1.0, 0.0), 0.0)
	await _wait(3.0)
	var car: Prop = null
	for pr: Prop in w.props.props.values(): if pr.def_id == "vehicle_car_sedan": car = pr
	_ok(car != null, "a car to sit in")
	if car != null:
		var d := (car.global_transform * Vector3(0.82, 0.45, 0.2)) - l.eye_pos()
		l.bot = {"move": Vector2.ZERO, "yaw": atan2(-d.x, -d.z), "pitch": asin(d.normalized().y)}
		await _wait(0.8)
		w.verbs.use_pressed(); await _wait(0.05); w.verbs.use_released()
		await _wait(2.0)
		_ok(l.seat != null, "Ann sits in the car with the cone hat on")
		await _shot("27_in_car_third_person")
		l.third = false
		await _wait(0.8)
		await _shot("28_in_car_first_person")
		await _wait(3.0)
		w.verbs.use_pressed(); await _wait(0.05); w.verbs.use_released()
		await _wait(1.5)
	var cur := _worn().to_text()
	out.store_string(cur)
	out.close()
	print("[np_ward:ann] final look: ", cur.left(60), "...")
	await _wait(4.0)

func _share_card(n: Node, item_name: String) -> ShareCard:
	if n is ShareCard:
		for c in n.find_children("*", "Label", true, false): if (c as Label).text == item_name: return n
	for c in n.get_children():
		var r := _share_card(c, item_name)
		if r != null: return r
	return null

func _store_say() -> String:
	var s: Variant = ui.store.get("_status")
	return str((s as Label).text) if s is Label else "?"

func _swatch_buttons() -> Array[Button]:
	var out: Array[Button] = []
	var stack: Array = [screen._pages["Colours"]]
	while not stack.is_empty():
		var c: Node = stack.pop_front()
		if c is GridContainer:
			for k in c.get_children(): if k is Button: out.append(k)
		stack.append_array(c.get_children())
	return out

func _line_edit(n: Node) -> LineEdit:
	if n is LineEdit and (n as LineEdit).is_visible_in_tree(): return n
	for c in n.get_children():
		var r := _line_edit(c)
		if r != null: return r
	return null

func _wait_for(name_: String) -> void:
	for i in 300:
		for p: PlayerInfo in Game.players.values(): if p.name == name_ and p.ready: return
		await _wait(0.1)

func _bee_closeup_wait() -> void: await _wait(1.5)

# ---------------------------------------------------------------------------------------------- Ann again, after a rejoin
func _ann2() -> void:
	await _wait(2.0)
	var saved := FileAccess.get_file_as_string(OUT + "/ann_state.txt")
	var now := _worn().to_text()
	_ok(saved != "" and saved == now, "after leaving and joining again Ann still wears what she wore (same look text: %s)" % str(saved == now))
	await _shot("40_rejoined")
	await _tap("camera")
	await _wait(1.0)
	await _shot("41_rejoined_third_person")
	await _wait(6.0)

# ---------------------------------------------------------------------------------------------- Bee: watches Ann
func _bee() -> void:
	var l := Game.world.players.local
	var last := PackedByteArray()
	var n := 0
	var seen_at := -1.0
	var t_end := Time.get_ticks_msec() + 200000
	while Time.get_ticks_msec() < t_end:
		await get_tree().physics_frame
		var i := Time.get_ticks_msec() - (t_end - 200000)
		var ann: PlayerInfo = null
		for p: PlayerInfo in Game.players.values(): if p.name == "Ann": ann = p
		if ann == null: continue
		var rp: RemotePlayer = Game.world.players.node_of(ann.id) as RemotePlayer
		if rp != null:
			var d := (rp.global_position + Vector3(0, 1.45, 0)) - l.eye_pos()
			l.bot = {"move": Vector2.ZERO, "yaw": atan2(-d.x, -d.z), "pitch": clampf(asin(d.normalized().y), -1.0, 1.0)}
		var b: PackedByteArray = WardrobeHub.looks[ann.id].bytes if WardrobeHub.looks.has(ann.id) else PackedByteArray()
		if b != last:
			last = b
			seen_at = Time.get_ticks_msec() / 1000.0
		elif seen_at > 0.0 and Time.get_ticks_msec() / 1000.0 - seen_at > 1.6:
			seen_at = -1.0
			n += 1
			var o := Outfit.from_bytes(b)
			print("[np_ward:bee] sees Ann change %d: body %d, %d pieces, text %s" % [n, o.body if o != null else -1, o.acc.size() if o != null else -1, (o.to_text().left(24) if o != null else "?")])
			await _shot("30_sees_ann_%02d" % n)
		if n >= 9 and FileAccess.file_exists(OUT + "/ann_state.txt") and i > 60000 and FileAccess.get_file_as_string(OUT + "/ann_state.txt") != "": break
	_note("Bee saw %d looks of Ann" % n)
