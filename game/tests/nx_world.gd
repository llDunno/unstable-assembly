extends Node
## After beta 4, the minor findings that need a running world (Time Loop on echo_works):
##   APPDATA=<fresh folder> ./gd run -- --host --map=echo_works --mode=timeloop --port=<p> --no-save --no-first-run --rule-scale=0.2 --test=res://tests/nx_world.gd
##  1  the weapon sounds are loaded when the world starts (the first reload click cost 7 ms once)
##  2  Time Loop marks, counted per target: every room has one 3D mark for each control and one for the exit (the right words), and every target is
##     marked once: in 3D when it is on the screen, by the edge arrow of the hud when it is not, never both and never none (four directions per room)
##  4  the marks of the Yard checklist stay beside the first line of a wrapped goal (interface 150 %)
##  3  a new held beam does not spark by itself (the quality and the rank switch the sparks on)
##  5  six held props at each quality: Low no sparks and no ambient particles, Medium and High the 4 nearest beams spark and report 4 x 14 particles, none after release
##  7  the message after spawning a machine reaches the screen with the player's own key (E, then J after a rebind), never the raw {use}
##  6  the physgun and the gravity gun stay clear of the hotbar at field of view 60, 80 and 110 and interface size 75, 100 and 150 % (1280x720)
var fails := 0

func check(ok: bool, what: String) -> void:
	if not ok: fails += 1
	print("[nx-world] ", "ok   " if ok else "FAIL ", what)

func _ready() -> void:
	get_tree().create_timer(140.0).timeout.connect(func() -> void: print("[nx-world] FAIL timeout"); get_tree().quit(1))
	if not "scratch" in OS.get_user_data_dir(): print("[nx-world] FAIL not an isolated data folder"); get_tree().quit(1); return
	_run.call_deferred()

func _until(cond: Callable, seconds: float) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > seconds * 1000.0: return false
	return true

func _run() -> void:
	Config.settings.set_value("user", "hints_done", true)
	await _until(func() -> bool: return Game.world != null and Game.world.mode != null and Game.me() != null and Game.me().ready and Game.world.players.local != null, 40.0)
	var w := Game.world
	_warm()
	_beams()
	await _beam_quality(w)
	await _grips(w)
	await _machine_message(w)
	await _marks(w)
	await _checklist()
	print("[nx-world] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit(1 if fails else 0)

func _warm() -> void:
	var cold: Array = []
	var names: Array = ["equip", "empty", "reload", "swing"]
	for k in Registry.weapons:
		for key in ["snd", "rsnd"]: if Registry.weapons[k].has(key): names.append(Registry.weapons[k][key])
	for n in names:
		var loaded: bool = NSfx._voices.has(n) or NSfx._cache.has(n)
		if not loaded: cold.append(n)
	check(cold.is_empty(), "%d weapon sounds are loaded at world start, not on first use (cold: %s)" % [names.size(), str(cold)])

func _beams() -> void:
	var bf := BeamFx.new(); bf.world = Game.world; add_child(bf)
	for pid in 6: bf.set_hold(100 + pid, 1, "physgun")
	var sparks: Array = bf._beams.values().map(func(b: Dictionary) -> CPUParticles3D: return b.sparks)
	check(sparks.size() == 6 and sparks.all(func(s: CPUParticles3D) -> bool: return not s.emitting), "a new beam does not spark by itself: the quality and the rank decide")
	bf.queue_free()

## Six held props with their beams, at each quality level, counted from the running effect.
func _beam_quality(w: World) -> void:
	var was := Quality.level()
	var bf := BeamFx.new(); bf.world = w; add_child(bf)
	var me := Game.me()
	var props: Array[Prop] = []
	for i in 6:
		var p: Prop = w.props.spawn("kitchen_crate", Transform3D(Basis.IDENTITY, me.position + Vector3(-4 + i * 1.5, 2, -5)), 0, true)
		if p == null: continue
		p.held_by = me.id; bf.set_hold(p.pid, me.id, "gravgun"); props.append(p)
	check(props.size() == 6 and bf._beams.size() == 6, "six held props have six beams")
	var near := mini(6, BeamFx.MAX_LIGHTS)
	for q in [0, 1, 2]:
		Config.set_setting("quality", q)
		for i in 10: await get_tree().process_frame
		var on := 0
		for b: Dictionary in bf._beams.values(): if (b.sparks as CPUParticles3D).emitting: on += 1
		var want_on := 0 if q == 0 else near
		check(on == want_on and FxPool.ambient_particles() == want_on * BeamFx.SPARKS, "quality %d: %d of 6 beams spark (want %d), %d ambient particles (want %d)" % [q, on, want_on, FxPool.ambient_particles(), want_on * BeamFx.SPARKS])
	for p in props: p.held_by = 0
	for i in 3: await get_tree().process_frame
	check(bf._beams.is_empty() and FxPool.ambient_particles() == 0, "after the release no beam and no ambient particle is left")
	for p in props: w.props.remove(p.pid)
	bf.queue_free()
	Config.set_setting("quality", was)

## The line the server sends after a machine was spawned: the client turns {use} into the key that player has bound.
func _machine_message(w: World) -> void:
	Config.settings.clear(); InputSetup.apply()
	var me := Game.me()
	var verbs: UseVerbs = null
	for n in w.find_children("*", "UseVerbs", true, false): verbs = n
	check(verbs != null and verbs.prompt != null, "the use verbs and their prompt are there")
	if verbs == null or verbs.prompt == null: return
	var flash: Label = verbs.prompt._flash
	var told := "%s: %s" % [ZooMachines.name_of("exhibit_lift"), ZooMachines.first("exhibit_lift")]
	check(told.contains("{use}"), "the server's text for the stand carries the token (%s)" % told.left(40))
	var r: Dictionary = w.vehicles.machines.spawn(me.id, "exhibit_lift", me.position + Vector3(0, 0, -5), 0.0)   # the real path (it may be refused here: the mode decides)
	print("[nx-world] real spawn in this mode: ok %s, %s" % [str(r.get("ok")), str(r.get("text", "")).left(50)])
	if bool(r.get("ok", false)):
		for n in 12: await get_tree().process_frame
		check(flash.text.contains("Press E on the stand") and not flash.text.contains("{"), "after the spawn the screen says: %s" % flash.text)
	Net.send(me.id, UseVerbs.MSG, [told, 2])
	for n in 12: await get_tree().process_frame
	check(flash.text.contains("Press E on the stand") and not flash.text.contains("{"), "the line shows the use key E: %s" % flash.text)
	Config.set_setting("bind_use", KEY_J); InputSetup.bind_key("use", KEY_J)
	Net.send(me.id, UseVerbs.MSG, [told, 2])
	for n in 12: await get_tree().process_frame
	check(flash.text.contains("Press J on the stand") and not flash.text.contains("{"), "and J after a rebind: %s" % flash.text)
	Config.settings.clear(); InputSetup.apply()

## The tool in hand and the hotbar: nothing of the physgun or the gravity gun is drawn over a slot.
func _grips(w: World) -> void:
	var win := get_window()
	var ui := get_tree().get_first_node_in_group("ui_root")
	var cam := w.players.camera()
	var bar := get_tree().get_first_node_in_group("hotbar") as Control
	Game.set_slot(0, "tool:physgun"); Game.select(0)   # a mode with no tools shows no hotbar
	check(cam != null and bar != null, "the camera and the hotbar are there")
	if cam == null or bar == null: return
	win.size = Vector2i(1280, 720)
	var worst := 0.0; var bad: Array = []; var lifts: Array = []
	for item in ["physgun", "gravgun"]:
		var view := ToolView.new(); view.build(item); cam.add_child(view)
		for fov in [60.0, 80.0, 110.0]:
			for sc in [0.75, 1.0, 1.5]:
				win.content_scale_factor = sc
				Config.set_setting("fov", fov)
				for n in 4: await get_tree().process_frame
				view._process(0.0)
				var rect := bar.get_global_rect()
				cam.fov = fov   # (what the camera itself draws: the check does not use the tool's own projection)
				var low := -INF
				for v: Vector3 in view._vertices():
					var g := view.global_transform * v
					if cam.is_position_behind(g): continue
					var sp := cam.unproject_position(g)
					if sp.x >= rect.position.x and sp.x <= rect.end.x: low = maxf(low, sp.y)
				var room := rect.position.y - low   # px between the lowest point over the bar and the bar's top
				if room < -1.0: bad.append("%s fov %d at %d %%: %.0f px over the slots" % [item, int(fov), int(sc * 100), -room])
				worst = minf(worst, room) if worst != 0.0 else room
				lifts.append(snappedf(view.lift, 0.001))
		view.queue_free()
	check(bad.is_empty(), "the physgun and gravity gun are clear of the hotbar at 60, 80 and 110 degrees and 75, 100, 150 %% (tightest gap %.0f px; lifts %s) %s" % [worst, str(lifts), str(bad)])
	Config.set_setting("fov", 80.0)
	win.size = Vector2i(1920, 1080); win.content_scale_factor = 1.0

## Every plate, pad and switch of the room has its 3D mark, the exit has its own, and the words are the right ones.
func _expected_words(room: int) -> Array:
	var out: Array = []
	var r := TlRooms.room(room)
	for id: String in r.controls:
		var c: Dictionary = r.controls[id]
		var word := "Plate"
		match str(c.kind):
			"pulse": word = "Pad"
			"latch": word = "Switch"
			_: if int(c.get("need", 1)) > 1: word = "Plate x%d" % int(c.need)
		out.append(word)
	out.append("Exit")
	return out

func _marks(w: World) -> void:
	var m := w.mode as TimeLoopMode
	m.force_phase(GameMode.Phase.PLAY)
	var tl: TlMarks = w.get_node_or_null("Marks")
	var hud: TlHud = null
	for c in get_tree().root.find_children("TlHud", "", true, false): hud = c
	check(tl != null and hud != null, "the Time Loop marks and hud are there")
	if tl == null or hud == null: return
	var l := w.players.local
	var cam := w.players.camera()
	var bad_count := 0; var bad_once := 0; var arrows := 0; var on3d := 0
	for room in TlRooms.count():
		m.enter_room(room)
		await _until(func() -> bool: return int(m.cs.get("room", -1)) == room and tl._room == room, 8.0)
		await get_tree().create_timer(0.4).timeout
		var words: Array = tl.get_children().map(func(c: Node) -> String: return ((c as Node).get_child(0) as Label3D).text)
		var want := _expected_words(room)
		words.sort(); want.sort()
		if words != want: bad_count += 1; print("[nx-world] room %d marks %s, wanted %s" % [room + 1, str(words), str(want)])
		var r := TlRooms.room(room)
		var targets := {"Exit": TlRooms.world_pos(room, TlRooms.exit_box(room).get_center()) + Vector3(0, TlMarks.EXIT_UP, 0)}
		if r.has("hint1"): targets["Plate"] = TlRooms.world_pos(room, TlRooms.plate_rect((r.controls as Dictionary).values()[0]).get_center()) + Vector3(0, TlMarks.PLATE_UP, 0)
		for yaw in [0.0, 90.0, 180.0, 270.0]:
			l.yaw = deg_to_rad(yaw); l.pitch = 0.0
			for n in 4: await get_tree().process_frame
			var vp := get_viewport().get_visible_rect()
			var seen: Array = hud.marks_2d.duplicate()
			for word: String in targets:
				var at: Vector3 = targets[word]
				var here := TlRooms.local_of(room, cam.global_position)
				var inside := word == "Exit" and TlRooms.exit_box(room).has_point(here)   # standing in the exit: no arrow, the 3D mark stays
				var on_screen := not cam.is_position_behind(at) and vp.has_point(cam.unproject_position(at))
				var n2: int = seen.count(word)
				var once := (n2 == 0 and (on_screen or inside)) or (n2 == 1 and not on_screen and not inside)
				if on_screen: on3d += 1
				arrows += n2
				if not once: bad_once += 1; print("[nx-world] room %d yaw %d: %s on screen %s, arrows %d" % [room + 1, int(yaw), word, str(on_screen), n2])
	check(bad_count == 0, "all %d rooms: one 3D mark for each control and one for the exit, with the right words" % TlRooms.count())
	check(bad_once == 0, "every target is marked once, in 3D on the screen and by an arrow off it (%d on screen, %d arrows)" % [on3d, arrows])
	check(on3d > 0 and arrows > 0, "both cases happened in the run")

## The Yard checklist: the marks stay beside the first line of a wrapped goal (the goal list sits in the left rail of the running game).
func _checklist() -> void:
	var win := get_window()
	win.size = Vector2i(1280, 720); win.content_scale_factor = 1.5
	var ui := get_tree().get_first_node_in_group("ui_root")
	var yp: YardPrompts = ui.yard
	var long := "The door is miswired: fix it (Q, Tools, Wire) and then watch the lamp over the door while the others look on"
	var st := {"title": "Try these", "goals": ["Short", long, "Another short one"], "done": [false, false, false], "hint": ""}
	yp._on_state([JSON.stringify(st).to_utf8_buffer()])
	for n in 6: await get_tree().process_frame
	var rows := yp._lines.get_children()
	check(rows.size() == 3, "three goal rows")
	var ok := true
	for row in rows:
		var icon := (row as Control).get_child(0) as Control
		var label := (row as Control).get_child(1) as Label
		var r := (row as Control).get_global_rect()
		if icon.get_global_rect().position.y - r.position.y > 6.0: ok = false
		print("[nx-world] row: icon top +%.0f, label height %.0f, row height %.0f" % [icon.get_global_rect().position.y - r.position.y, label.size.y, r.size.y])
	check(ok, "each mark sits at the top of its row, beside the first line, wrapped or not")
	yp.visible = false
	win.size = Vector2i(1920, 1080); win.content_scale_factor = 1.0
