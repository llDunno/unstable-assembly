class_name RaceClient
extends Node
## Team P2, interface by m2. The client half of the race modes: the reset key (action race_reset, U is the emote key), lit gate panes (the next
## gate glows), and the screen, all in the slots of ui/screen.gd: lap and clocks under the banner, the standings in the left rail, your parts
## points while building, speed and the reset key in the lower right, and laps, splits, finishes and the wrong-way warning as lines above the
## hint. Reads RaceMode.cs (the mode state) and the events the server sends this player.
var mode: RaceMode
var _wrong_t := 0.0
var _last_lap := -1.0
var _head: Label
var _clock: Label
var _best: Label
var _score_box: Control
var _stand: VBoxContainer
var _stand_key := ""
var _parts_box: Control
var _parts_l: Label
var _parts_bar: ProgressBar
var _speed_box: Control
var _speed: Label
var _speed_hint: Label
var _wrong_on := false
var _build_card := false
var _card_sig := ""
var _goal: GoalMark

static func ensure_input() -> void:
	InputSetup.bind_key("race_reset", int(Config.setting("bind_race_reset", KEY_BACKSPACE)))   # U is the emote key
	InputSetup.bind_key("race_ready", int(Config.setting("bind_race_ready", KEY_J)))   # "I am done building" (J is Build Telephone's "I am done" too: never in the same mode)

## The name of the reset key as this player has bound it.
static func reset_key() -> String: return KeyNames.key(int(Config.setting("bind_race_reset", KEY_BACKSPACE)))

func _ready() -> void:
	ensure_input()
	_build()
	Net.on_client(RaceMsg.EVENT, _cl_event)

func _exit_tree() -> void:
	for k in ["race_lap", "race_split", "race_wrong", "race_state", "race_wait"]: ModeUi.note_clear(k)
	ModeUi.card_clear("race_build")

func _build() -> void:
	var layer := CanvasLayer.new(); layer.layer = 8; layer.name = "RaceMarks"; add_child(layer)
	_goal = GoalMark.new(); layer.add_child(_goal)   # the next gate: a Goal mark with the distance, always on top of the world
	var v := ModeUi.box(self, "score", 0)
	_score_box = ModeUi.panel_of(v)
	_head = ModeUi.label(v, "", 20, BYTheme.TEXT); _head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := UIKit.hbox(14); row.alignment = BoxContainer.ALIGNMENT_CENTER; row.mouse_filter = Control.MOUSE_FILTER_IGNORE; v.add_child(row)
	_clock = ModeUi.label(row, "", 34, Color(1, 0.9, 0.5), "Display")
	_best = ModeUi.label(row, "", 18, Color(0.8, 0.9, 1.0))
	_stand = ModeUi.box(self, "left", 3)
	var pv := ModeUi.box(self, "left_low", 4)
	_parts_box = ModeUi.panel_of(pv)
	_parts_l = ModeUi.label(pv, "", 20)
	_parts_bar = ProgressBar.new(); _parts_bar.show_percentage = false; _parts_bar.custom_minimum_size = Vector2(240, 10); _parts_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pv.add_child(_parts_bar)
	var sv := ModeUi.box(self, "right_low", 0)
	_speed_box = ModeUi.panel_of(sv)
	_speed = ModeUi.label(sv, "0", 56, Color.WHITE, "Display"); _speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var unit := ModeUi.label(sv, "km/h", 20, BYTheme.MUTED); unit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_hint = ModeUi.label(sv, "", 18, BYTheme.MUTED); _speed_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for c in [_score_box, _parts_box, _speed_box, ModeUi.panel_of(_stand)]: c.visible = false

func _cl_event(d: Array) -> void:
	if int(d[0]) != mode.world.session: return
	match str(d[1]):
		"gate":
			var delta := float(d[4])
			ModeUi.note("race_split", "%s   %s%.2f" % [mode.fmt_time(float(d[3])), "+" if delta >= 0.0 else "-", absf(delta)], Color(1, 0.55, 0.5) if delta > 0.0 else Color(0.5, 1, 0.55), 2.6, Marks.Kind.GOAL)
		"lap":
			_last_lap = float(d[3])
			_toast("Lap %d: %s%s" % [int(d[2]), mode.fmt_time(float(d[3])), "   best" if float(d[3]) <= float(d[4]) else ""], Color(1, 0.85, 0.35))
		"run": _toast("Run %d: %s%s   %s for another run" % [int(d[2]), mode.fmt_time(float(d[3])), "   best" if float(d[3]) <= float(d[4]) else "", reset_key()], Color(0.6, 1, 0.7))
		"finish": _toast("Finished %s: %s" % [RaceMode._ordinal(int(d[2])), mode.fmt_time(float(d[3]))], Color(1, 0.85, 0.35))
		"place": _toast("Now %s: %s was faster with penalties" % [RaceMode._ordinal(int(d[2])), str(d[3])], Color(1, 0.7, 0.35))
		"reset": _toast("%s%s" % [str(d[2]), "  +%d s" % int(float(d[3])) if float(d[3]) > 0.0 else ""], Color(1, 0.7, 0.35))
		"newrun": _toast("Run %d" % int(d[2]), Color(0.6, 1, 0.7))
		"wait": ModeUi.note("race_wait", str(d[2]), Color(1, 0.75, 0.35), 1.4, Marks.Kind.USABLE)

func _toast(text: String, col: Color) -> void: ModeUi.note("race_lap", text, col, 3.5, Marks.Kind.GOAL)

func _process(dt: float) -> void:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if Input.is_action_just_pressed("race_reset"): Net.to_server(RaceMsg.RESET, [])
		if Input.is_action_just_pressed("race_ready") and int(Game.mode_state.get("phase", 0)) == GameMode.Phase.BUILD: Net.to_server(RaceMsg.READY, [])
	_gates()
	var me := Game.me()
	_wrong_t = _wrong_t + dt if me != null and bool(mode.cs.get("wrong", {}).get(me.id, false)) else 0.0
	if me != null and not mode.cs.is_empty(): _refresh()
	else:
		for c in [_score_box, _parts_box, _speed_box, ModeUi.panel_of(_stand)]: c.visible = false

## The next gate of the local player is lit, the others are clear.
func _gates() -> void:
	var holder := mode.world.decor.get_node_or_null("Track")
	var me := Game.me()
	if holder == null or me == null: return
	var row := _my_row()
	var nxt := int(row[2]) if not row.is_empty() else -1
	var go: bool = bool(mode.cs.get("go", false)) or int(Game.mode_state.get("phase", 0)) == GameMode.Phase.PLAY
	var n := mode.track.gate_count()
	_goal.on = int(Game.mode_state.get("phase", 0)) == GameMode.Phase.PLAY and nxt >= 0 and nxt < n
	if _goal.on:
		var closed := bool(mode.cs.get("closed", true))
		_goal.target = (mode.track.gates[nxt].pos as Vector3) + Vector3(0, 4.2, 0)
		_goal.word = "Finish" if (nxt == 0 and closed) or (nxt == n - 1 and not closed) else "Gate"
	for i in mode.track.gate_count():
		var pane := holder.get_node_or_null("Gate%d/Pane" % i) as MeshInstance3D
		if pane == null: continue
		var m := pane.material_override as StandardMaterial3D
		var want := 0.0
		if go and i == nxt: want = 0.28 + 0.1 * sin(Time.get_ticks_msec() / 150.0)
		var cam := pane.get_viewport().get_camera_3d()
		if cam != null: want *= pane_fade(pane.global_transform.affine_inverse() * cam.global_position, (pane.mesh as QuadMesh).size)
		m.albedo_color.a = move_toward(m.albedo_color.a, want, 0.05)
		if i == nxt: m.albedo_color = Color(0.4, 1.0, 0.5, m.albedo_color.a)

## 0..1: how much of the lit gate pane stays when the camera is at `local` (in the pane's own space). The pane is a flat green sheet; with the camera right behind or
## in front of it (the chase camera of a slow car at a gate) it tinted the whole screen, so it fades out inside 1.5 m of the sheet and is whole from 6.5 m.
static func pane_fade(local: Vector3, size: Vector2) -> float:
	var out := Vector3(maxf(absf(local.x) - size.x * 0.5, 0.0), maxf(absf(local.y) - size.y * 0.5, 0.0), absf(local.z))
	return clampf((out.length() - 1.5) / 5.0, 0.0, 1.0)

## The build card: what the cart in the bay can already do, how to make it better, and the one key that says "go" (with who is ready).
func _build_card_update(s: Dictionary, me: PlayerInfo, racers: int) -> void:
	var ready: Array = s.get("ready", [])
	var mine := me.id in ready
	var sig := "%s|%d|%d" % [mine, ready.size(), racers]
	if _build_card and sig == _card_sig: return
	_build_card = true; _card_sig = sig
	var key := KeyNames.action("race_ready")
	var ready_line: Array = ["You are ready (%d of %d). %s takes it back." % [ready.size(), racers, key], Marks.Kind.GOAL] if mine else ["%s when you are ready to race (%d of %d ready)." % [key, ready.size(), racers], Marks.Kind.GOAL]
	ModeUi.card("race_build", "Build your car", ["Your cart already drives. Weld parts on it, or pick a chassis (%s to %s)." % [KeyNames.action("slot_6"), KeyNames.action("slot_9")], "{thrust} fires thrusters, {use} drives.", ready_line], BYTheme.AMBER)

func _my_row() -> Array:
	var me := Game.me()
	if me == null: return []
	for r: Array in mode.cs.get("order", []): if int(r[0]) == me.id: return r
	return []

func _now() -> float: return float(mode.cs.get("t", 0.0)) + (Time.get_ticks_msec() / 1000.0 - mode.cs_at if bool(mode.cs.get("go", false)) else 0.0)

## The panels follow the mode state: head and clock under the banner, standings on the left, parts while building, speed while driving.
func _refresh() -> void:
	var s := mode.cs
	var me := Game.me()
	var phase := int(Game.mode_state.get("phase", 0))
	var variant := str(s.variant)
	var row := _my_row()
	var go := bool(s.go)
	var head := ""
	var clock := ""
	if phase <= GameMode.Phase.BUILD: head = ""   # the build card says it
	elif not go and phase == GameMode.Phase.PLAY: head = "On the grid"
	elif not row.is_empty():
		match variant:
			"downhill":
				var waiting := int(row[2]) >= int(s.gates)
				head = "Run %d   best %s" % [int(row[9]) + (0 if waiting else 1), mode.fmt_time(float(row[5])) if float(row[5]) > 0.0 else "-"]
				clock = mode.fmt_time(_now() - float(row[10]) + float(row[7])) if not waiting else reset_key() + ": new run"
			_:
				head = "Lap %d / %d   gate %d / %d" % [mini(int(row[1]) + 1, int(s.laps)), int(s.laps), int(row[2]), int(s.gates)] if variant == "circuit" else "Leg   gate %d / %d" % [int(row[2]), int(s.gates)]
				clock = mode.fmt_time(_now() - float(row[6]))
	_head.text = head; _clock.text = clock; _clock.visible = clock != ""
	var best := "best %s" % mode.fmt_time(float(row[4])) if not row.is_empty() and float(row[4]) > 0.0 and variant != "downhill" and clock != "" else ""
	_best.text = best; _best.visible = best != ""
	_score_box.visible = head != "" and phase != GameMode.Phase.END   # the result panel has the numbers
	# standings: rebuilt only when a line changes
	var rows: Array = s.order if phase >= GameMode.Phase.PLAY else []
	var lines: Array = []
	for i in mini(rows.size(), 8):
		var r: Array = rows[i]
		var p: PlayerInfo = Game.players.get(int(r[0]))
		if p == null: continue
		var info := ""
		if variant == "downhill": info = mode.fmt_time(float(r[5])) if float(r[5]) > 0.0 else "-"
		elif float(r[3]) >= 0.0: info = mode.fmt_time(float(r[3]))
		elif variant == "relay": info = "gate %d" % int(r[2])
		else: info = "lap %d" % mini(int(r[1]) + 1, int(s.laps))
		lines.append([i + 1, p.name, info, p == me, PlayerInfo.TEAM_COLORS[int(r[8])] if variant == "relay" else Color(1, 1, 1, 0.9)])
	var key := str(lines)
	if key != _stand_key:
		_stand_key = key
		for c in _stand.get_children(): _stand.remove_child(c); c.queue_free()
		for l: Array in lines:
			var h := UIKit.hbox(10); h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var mine: bool = l[3]
			if variant == "relay": h.add_child(Marks.team_icon(int(rows[int(l[0]) - 1][8]), l[4], 16))
			var n := ModeUi.label(h, "%d  %s" % [l[0], l[1]], 24, Color(1, 0.9, 0.5) if mine else l[4], "Display")
			n.custom_minimum_size.x = 150
			var inf := ModeUi.label(h, str(l[2]), 19, Color(1, 1, 1, 0.8)); inf.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; inf.custom_minimum_size.x = 80
			_stand.add_child(h)
	ModeUi.panel_of(_stand).visible = not lines.is_empty()
	# parts while building, with the one line that says how
	var building := phase == GameMode.Phase.BUILD and me != null
	_parts_box.visible = building
	if building:
		var used := int(s.used.get(me.id, 0))
		_parts_l.text = "Parts %d / %d" % [int(s.points) - used, int(s.points)]
		_parts_bar.max_value = float(s.points); _parts_bar.value = float(int(s.points) - used)
	if building: _build_card_update(s, me, (s.order as Array).size())
	elif _build_card:
		_build_card = false; _card_sig = ""; ModeUi.card_clear("race_build")
	if building: ModeUi.card_clear("rule")   # one card under the banner: the build card says what the rule card said
	# speed
	var car := mode.world.vehicles.my_vehicle()
	var driving := car != null and phase == GameMode.Phase.PLAY
	_speed_box.visible = driving
	if driving:
		_speed.text = "%d" % roundi(car.linear_velocity.length() * 3.6)
		_speed_hint.text = reset_key() + ": back on track" if go else ""
		_speed_hint.visible = _speed_hint.text != ""
	if _wrong_t > 1.0 and not _wrong_on: _wrong_on = true; ModeUi.note("race_wrong", "WRONG WAY: turn around", Color(1, 0.4, 0.35), 0.0, Marks.Kind.DANGER)
	elif _wrong_t <= 1.0 and _wrong_on: _wrong_on = false; ModeUi.note_clear("race_wrong")
