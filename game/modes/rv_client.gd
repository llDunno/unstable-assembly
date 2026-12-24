class_name RvClient
extends CanvasLayer
## TEAM V3, slots by m2. Client side of the round variants: the rules card (shown while a round starts, and whenever the player taps the
## "Rules" chip or presses the rules key), the status chip under the mode timer, and the small panel each variant needs
## (turn list, layout choice, listening tool, study notes...). It only reads state["rv"] of the mode state. Everything can be
## tapped; keys are InputMap actions (rv_rules, rv_pick_1..3, listen) that the settings panel lists for rebinding.
const SHOW_RULES_SECONDS := 7.0

var mode: RoundMode
var world: World
var _s := {}                   ## state["rv"]
var _phase := -1
var _at := 0                   ## msec of the last state
var _rules_until := 0.0
var _manual := false
var _root: Control
var _chip: Button
var _card: PanelContainer
var _card_title: Label
var _card_lines: VBoxContainer
var _card_note: Label
var _panel: PanelContainer     ## the variant's own panel
var _panel_box: VBoxContainer
var _panel_key := ""
var _sig := ""

static func attach(m: RoundMode) -> void:
	if m.world == null: return
	var c := RvClient.new(); c.name = "RvClient"; c.mode = m; c.world = m.world
	m.world.add_child(c)

func _ready() -> void:
	layer = 8
	for a: String in ["rv_rules", "rv_pick_1", "rv_pick_2", "rv_pick_3", "listen"]:
		_bind(a, int(ExtraInput.KEYS[a]))
	_build()
	Net.on_client(RoundVariants.LISTEN_REPLY, _on_listen)
	Game.mode_state_changed.connect(_on_state)
	if not Game.mode_state.is_empty(): _on_state(Game.mode_state)

func _bind(action: String, key: int) -> void:
	if InputMap.has_action(action): return
	InputMap.add_action(action)
	var e := InputEventKey.new(); e.physical_keycode = key as Key
	InputMap.action_add_event(action, e)

func _build() -> void:
	_root = Control.new(); _root.theme = BYTheme.build(); UIKit.full_rect(_root); _root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_chip = UIKit.button("", "", _toggle_rules)
	_chip.add_theme_font_size_override("font_size", 19)
	_chip.visible = false
	if not ModeUi.place(self, "score", _chip): _root.add_child(_chip)   # the slots of the screen; a test without an interface keeps them here
	_card = UIKit.panel(); _card.mouse_filter = Control.MOUSE_FILTER_PASS; _card.visible = false
	_card.custom_minimum_size = Vector2(540, 0)
	var v := UIKit.vbox(3); _card.add_child(v)
	v.add_child(UIKit.caps("Round variant", BYTheme.AMBER))
	_card_title = UIKit.label("", 26, BYTheme.TEXT, "Display"); v.add_child(_card_title)
	_card_lines = UIKit.vbox(2); v.add_child(_card_lines)
	_card_note = UIKit.muted("", 16); v.add_child(_card_note)
	if not ModeUi.place(self, "card", _card): _root.add_child(_card)
	_panel = UIKit.panel("Hud"); _panel.mouse_filter = Control.MOUSE_FILTER_PASS; _panel.visible = false
	_panel_box = UIKit.vbox(6); _panel.add_child(_panel_box)
	if ModeUi.place(self, "right", _panel): _panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	else: _root.add_child(_panel)

func _toggle_rules() -> void:
	_manual = not _manual
	_rules_until = 0.0

func _on_state(st: Dictionary) -> void:
	_s = st.get("rv", {})
	_at = Time.get_ticks_msec()
	var ph := int(st.get("phase", 0))
	if ph != _phase:
		_phase = ph
		if not _s.is_empty() and ph in [GameMode.Phase.WARMUP, GameMode.Phase.BUILD, GameMode.Phase.PLAY]:
			_rules_until = Time.get_ticks_msec() / 1000.0 + SHOW_RULES_SECONDS   # the warm-up too: a card over the middle of the view for the whole wait covers the course (the chip brings it back)
	_refresh()

func _refresh() -> void:
	var on := not _s.is_empty()
	_chip.visible = on
	if not on:
		_card.visible = false; _panel.visible = false; return
	var applies: bool = _s.get("on", true)
	var chip := str(_s.get("chip", ""))
	if chip.to_lower() == str(_s.name).to_lower(): chip = ""
	_chip.text = "%s  |  %s%s" % [str(_s.name).to_upper(), chip + "  |  " if chip != "" else "", "Rules (%s)" % KeyNames.key(int(Config.setting("bind_rv_rules", KEY_F4)))]
	if not applies: _chip.text = "%s  |  normal rules while you play alone" % str(_s.name).to_upper()
	var sig := str(_s.get("key", "")) + str(_s.get("rules", [])) + str(applies)
	if sig != _sig:
		_sig = sig
		_card_title.text = str(_s.name)
		for c in _card_lines.get_children(): c.queue_free()
		for line: String in _s.get("rules", []):
			var l := UIKit.label(KeyNames.apply(line), 17); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size.x = _card_w()
			_card_lines.add_child(l)
		_card_note.text = "" if applies else "You are alone, so this round uses the normal rules."
		_card_note.visible = not applies
	_build_panel()

func _process(_dt: float) -> void:
	if _s.is_empty(): return
	if Input.is_action_just_pressed("rv_rules") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED: _toggle_rules()
	var now := Time.get_ticks_msec() / 1000.0
	var in_end := _phase == GameMode.Phase.END
	var want := not in_end and (_manual or now < _rules_until)
	var scr := GameScreen.current
	if want and scr != null:
		if scr.has_card("rule"): scr.card_clear("rule")   # the variant card says the rules again: one card under the banner, not two
		# on its own the card shows only when the mode has no card of its own up and the window is not short (it would push the hotbar off); the chip / key brings it back
		if not _manual and (scr.cards_up() > 0 or scr.level >= 3): want = false
	_card.visible = want
	# the card that comes by itself says the first rule only (the screen is small and the round is starting); the chip or the key opens all of them
	var rows := _card_lines.get_children()
	for i in rows.size(): (rows[i] as Control).visible = i == 0 or _manual
	var w := _w()
	if absf(w - _last_w) > 0.5:   # the interface size changed after the panel was built
		_last_w = w
		for c in _panel_box.get_children(): (c as Control).custom_minimum_size.x = w
		_card.custom_minimum_size.x = _card_w() + 20.0
		for c in _card_lines.get_children(): (c as Control).custom_minimum_size.x = _card_w()
	_update_panel()

# --- the variant panels ---------------------------------------------------------------------------------------------
var _lines: Dictionary = {}            ## name -> Label, rebuilt with the panel
var _panel_sig := ""
var _last_w := 300.0
var _listen_text := ""
var _listen_until := 0.0

func _x() -> Dictionary: return _s.get("x", {})
func _secs_since() -> float: return (Time.get_ticks_msec() - _at) / 1000.0
func _me_team() -> int: return Game.me().team if Game.me() != null else 0
func _name_of(peer: int) -> String:
	var p: PlayerInfo = Game.players.get(peer)
	return p.name if p != null else "?"

## The width of a line of the variant's panel: 300, less where the right rail of the screen is narrower (interface size 150 %), so the panel stays inside it.
func _w() -> float:
	var scr := GameScreen.current
	return 300.0 if scr == null else clampf(scr.size.x * GameScreen.RAIL - 44.0, 150.0, 300.0)

## The width of the rules card: 520, less where the centre column of the screen is narrower than that (interface size 150 %).
func _card_w() -> float:
	var scr := GameScreen.current
	return 520.0 if scr == null else clampf(scr.size.x * (1.0 - 2.0 * GameScreen.RAIL) - 130.0, 280.0, 520.0)

func _row(text: String, size := 20, color := BYTheme.TEXT, key := "") -> Label:
	var l := UIKit.label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size.x = _w()
	_panel_box.add_child(l)
	if key != "": _lines[key] = l
	return l

func _clear_panel() -> void:
	for c in _panel_box.get_children(): c.queue_free()
	_lines.clear()

## Which panel is wanted now and in what shape; the same signature keeps the existing widgets.
func _panel_signature() -> String:
	var x := _x()
	match str(_s.get("key", "")):
		"swap": return "swap|%s" % str(x.get("half1", ""))
		"tower":
			var mine := _my_group()
			return "tower|%s" % str(mine.get("rows", []))
		"spot": return "spot|%s|%s" % [str(x.get("stage", "")), str(x.get("notes", []))] if _me_team() == 2 else "none"
		"rearrange": return "rearrange|%s|%s" % [str(x.get("state", "")), str(x.get("picker", 0))]
		"hill": return "hill"
		"walls": return "walls|%d" % _me_team()
	return "none"

func _build_panel() -> void:
	if not _s.get("on", true) or _s.is_empty(): _panel.visible = false; _panel_sig = ""; return
	var sig := _panel_signature()
	if sig == _panel_sig: return
	_panel_sig = sig
	_clear_panel()
	var x := _x()
	match str(_s.get("key", "")):
		"swap":
			if str(x.get("half1", "")) == "": _panel.visible = false; return
			_row("HALF TIME", 17, BYTheme.MUTED); _row(str(x.half1), 20)
		"tower":
			var mine := _my_group()
			if mine.is_empty(): _panel.visible = false; return
			_row("THE TOWER", 17, BYTheme.MUTED)
			_row("", 26, BYTheme.AMBER, "turn")
			_row("", 20, BYTheme.TEXT, "height")
			for r: Array in mine.rows:
				var out: bool = r[2]
				_row("%s%s   %d placed%s" % ["> " if int(r[0]) == int(mine.turn) else "  ", _name_of(r[0]), r[1], "   OUT" if out else ""], 20,
					BYTheme.MUTED if out else (BYTheme.AMBER if int(r[0]) == Net.my_id() else BYTheme.TEXT))
		"spot":
			if _me_team() != 2 or str(x.get("stage", "")) == "study": _panel.visible = false; return
			_row("STUDY NOTES", 17, BYTheme.MUTED)
			_row("What the room held:", 19, BYTheme.TEXT)
			for n: Array in x.get("notes", []): _row("%s  x%d" % [n[0], n[1]], 21, BYTheme.AMBER)
			if (x.get("notes", []) as Array).is_empty(): _row("(nothing loose in this room)", 19, BYTheme.MUTED)
		"rearrange":
			_row("ARENA COVER", 17, BYTheme.MUTED)
			_row("", 24, BYTheme.AMBER, "layout")
			_row("", 20, BYTheme.TEXT, "who")
			if str(x.get("state", "")) == "pick" and int(x.get("picker", 0)) == Net.my_id():
				_row("You are in last place. Tap a layout or press its key:", 19, BYTheme.AMBER)
				for i in (x.names as Array).size():
					var b := UIKit.button("%s  %s%s" % [KeyNames.key(int(Config.setting("bind_rv_pick_%d" % (i + 1), int(ExtraInput.KEYS["rv_pick_%d" % (i + 1)])))), x.names[i], "  (now)" if i == int(x.current) else ""], "Primary" if i != int(x.current) else "", _pick.bind(i))
					b.disabled = i == int(x.current); b.custom_minimum_size = Vector2(_w(), 46)
					_panel_box.add_child(b)
		"hill":
			_row("THE HILL GROWS", 17, BYTheme.MUTED)
			_row("", 26, BYTheme.AMBER, "layers")
			_row("", 20, BYTheme.TEXT, "next")
		"walls":
			if _me_team() == 2:
				_row("SEEKER", 17, BYTheme.MUTED)
				_row("", 26, BYTheme.AMBER, "digs")
				var b := UIKit.button("Listen  (%s)" % KeyNames.key(int(Config.setting("bind_listen", KEY_B))), "Primary", _listen)
				b.custom_minimum_size = Vector2(_w(), 52); _panel_box.add_child(b)
				_row("", 22, BYTheme.TEXT, "heard")
			else:
				_row("HIDER", 17, BYTheme.MUTED)
				_row("Dig into the ground and seal yourself in with blocks. Seekers hear you within 3 m.", 19)
		_: _panel.visible = false; return
	_panel.visible = true

func _my_group() -> Dictionary:
	for g: Dictionary in _x().get("groups", []):
		for r: Array in g.rows: if int(r[0]) == Net.my_id(): return g
	var gs: Array = _x().get("groups", [])
	return gs[0] if not gs.is_empty() else {}

func _update_panel() -> void:
	if not _panel.visible: return
	var x := _x()
	var dt := _secs_since()
	match str(_s.get("key", "")):
		"tower":
			var g := _my_group()
			if g.is_empty(): return
			var left := maxf(0.0, float(g.left) - dt)
			var turn := int(g.turn)
			var t := ""
			match str(g.phase):
				"place": t = ("YOUR TURN  %d" % ceili(left)) if turn == Net.my_id() else "%s places  %d" % [_name_of(turn), ceili(left)]
				"settle": t = "Settling...  %d" % ceili(left)
				"reset", "intro": t = "Get ready"
				"done": t = "Tower finished"
			(_lines.turn as Label).text = t
			(_lines.height as Label).text = "Height %.1f m" % float(g.h)
		"rearrange":
			var left := maxf(0.0, float(x.left) - dt)
			(_lines.layout as Label).text = "Layout: %s" % x.names[maxi(0, int(x.current))]
			var who := ""
			match str(x.state):
				"wait": who = "Next change: last place picks in %d s" % ceili(left)
				"pick": who = "%s (last place) picks: %d s" % [_name_of(int(x.picker)), ceili(left)]
				"warn": who = "%s in %d s" % [x.names[maxi(0, int(x.pending))], ceili(left)]
				"move": who = "The walls are moving"
			(_lines.who as Label).text = who
			if str(x.state) == "pick" and int(x.picker) == Net.my_id() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				for i in 3: if Input.is_action_just_pressed("rv_pick_%d" % (i + 1)): _pick(i)
		"hill":
			(_lines.layers as Label).text = "+%d of %d blocks" % [int(x.layers), int(x.max)]
			var held: bool = x.held
			(_lines.next as Label).text = ("Rises in %d s" % ceili(maxf(0.0, float(x.every) - float(x.hold) - (dt if held else 0.0)))) if held and int(x.layers) < int(x.max) else ("Full height" if int(x.layers) >= int(x.max) else "Hold the hill alone to make it grow")
		"walls":
			if _me_team() == 2 and _lines.has("digs"):
				(_lines.digs as Label).text = "DIGS LEFT  %d" % int(x.get("digs", {}).get(Net.my_id(), 0))
				(_lines.heard as Label).text = _listen_text if Time.get_ticks_msec() / 1000.0 < _listen_until else ""
				if Input.is_action_just_pressed("listen") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED: _listen()

func _pick(i: int) -> void: Net.to_server(RoundVariants.PICK, [i])

func _listen() -> void: Net.to_server(RoundVariants.LISTEN, [])

## The answer of the listening tool: a few knocks and a line of text.
func _on_listen(d: Array) -> void:
	var band := int(d[0]); var vert := int(d[1])
	if Config.args.has("no-ui"): print("[v3c] listen band=%d vertical=%d metres=%.1f" % [band, vert, float(d[2])])
	var words := ["Nothing near", "Faint: about %d m" % int(roundf(d[2])), "Close: about %d m" % int(roundf(d[2])), "VERY CLOSE: %.0f m" % float(d[2])]
	_listen_text = words[clampi(band, 0, 3)] + ((" , below you" if vert < 0 else (" , above you" if vert > 0 else " , level")) if band > 0 else "")
	_listen_until = Time.get_ticks_msec() / 1000.0 + 3.0
	for k in band:
		get_tree().create_timer(0.22 * k).timeout.connect(func(): Sfx.play("countdown" if band < 3 else "hit"))
