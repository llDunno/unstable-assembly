class_name ZLsUi
extends CanvasLayer
## OWNER Z. The Last Stand screen: round banner, power status, team panel, points, boosts, a prompt for whatever you stand
## next to (with a BUY button for touch), the supply crate's possible contents, and the crate reveal. Hold E repairs boards or revives.
const COL_GOOD := Color(0.56, 0.71, 0.45)
const COL_WARN := Color(0.95, 0.64, 0.23)
const COL_BAD := Color(0.85, 0.33, 0.30)
const BOOST_COLORS := {"tonic": Color(0.85, 0.3, 0.28), "rig": Color(0.3, 0.8, 0.95), "coil": Color(0.95, 0.4, 0.75), "kit": Color(0.5, 0.8, 0.4)}
const BOOST_NAMES := {"tonic": "Ironhide Tonic", "rig": "Quickload Rig", "coil": "Overcharge Coil", "kit": "Lifeline Kit"}
var mode: Node
var _root := Control.new()
var _ls := {}
var _scr: GameScreen                 ## the slots of the screen (ui/screen.gd); a private one when there is no interface (tests)
var _adopted: Array[Control] = []
var _team: VBoxContainer
var _points: Label
var _boosts: HBoxContainer
var _prompt: Label
var _prompt_box: PanelContainer
var _hint_box: PanelContainer
var _buy: Button
var _notes: VBoxContainer
var _crate: PanelContainer
var _crate_list: VBoxContainer
var _reveal: Label
var _reveal_icon: TextureRect
var _reveal_box: PanelContainer
var _hint: Label
var _near := {}
var _hold_t := 0.0
var _hold_send := 0.0

func _ready() -> void:
	layer = 11
	_root.theme = BYTheme.build()
	UIKit.full_rect(_root); _root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build()
	Game.mode_state_changed.connect(_on_state)
	Game.player_changed.connect(func(_p: PlayerInfo): _refresh_team())
	if not Game.mode_state.is_empty(): _on_state(Game.mode_state)

func _build() -> void:
	_scr = GameScreen.current
	if _scr == null: _scr = GameScreen.new(); _root.add_child(_scr)   # no interface running (a headless test): a private screen
	var tp := UIKit.panel("Hud"); tp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_team = UIKit.vbox(3); _team.mouse_filter = Control.MOUSE_FILTER_IGNORE; tp.add_child(_team)
	_put("left", tp)
	var pp := UIKit.panel("Hud"); pp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pv := UIKit.vbox(2); pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_points = UIKit.label("", 34, BYTheme.AMBER, "Display"); _boosts = UIKit.hbox(6); _boosts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pv.add_child(_points); pv.add_child(_boosts); pp.add_child(pv)
	pp.size_flags_horizontal = Control.SIZE_SHRINK_END
	_put("right_low", pp)
	_buy = UIKit.button("BUY", "Primary", func(): if not _near.is_empty(): Net.to_server(ZMsg.BUY, [str(_near.id)]))
	_buy.custom_minimum_size = Vector2(250, 58); _buy.visible = false; _buy.size_flags_horizontal = Control.SIZE_SHRINK_END
	_put("right_low", _buy)
	_prompt_box = _line_box(Marks.Kind.USABLE); _prompt = _prompt_box.get_child(0).get_child(1)
	_put("warn", _prompt_box)
	_hint_box = _line_box(Marks.Kind.USABLE); _hint = _hint_box.get_child(0).get_child(1)
	_put("warn", _hint_box)
	_notes = UIKit.vbox(2); _notes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_put("feed", _notes)
	_crate = UIKit.panel("Hud"); _crate.visible = false; _crate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crate_list = UIKit.vbox(2); _crate_list.mouse_filter = Control.MOUSE_FILTER_IGNORE; _crate.add_child(_crate_list)
	_crate.size_flags_horizontal = Control.SIZE_SHRINK_END
	_put("right", _crate)
	_reveal_box = UIKit.panel(); _reveal_box.visible = false; _reveal_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rv := UIKit.vbox(4); rv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reveal_icon = TextureRect.new(); _reveal_icon.custom_minimum_size = Vector2(120, 120); _reveal_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; _reveal_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_reveal = UIKit.label("", 34, BYTheme.AMBER, "Display"); _reveal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rv.add_child(_reveal_icon); rv.add_child(_reveal); _reveal_box.add_child(rv)
	_scr.adopt_end(_reveal_box); _adopted.append(_reveal_box)

## A one-line plate (a mark and a text) for the prompt and hint lines.
func _line_box(kind: int) -> PanelContainer:
	var p := UIKit.panel("Hud"); p.mouse_filter = Control.MOUSE_FILTER_IGNORE; p.visible = false
	var h := UIKit.hbox(8); h.mouse_filter = Control.MOUSE_FILTER_IGNORE; p.add_child(h)
	h.add_child(Marks.icon(kind, 24))
	var l := UIKit.label("", 24, Color.WHITE, "OutlinedBody"); l.mouse_filter = Control.MOUSE_FILTER_IGNORE; h.add_child(l)
	return p

func _put(slot_name: String, c: Control) -> void:
	_scr.adopt(slot_name, c); _adopted.append(c)

func _exit_tree() -> void:
	for c in _adopted: if is_instance_valid(c): c.queue_free()
	if _scr != null: _scr.card_clear("laststand"); _scr.warn_clear("power")

func _on_state(s: Dictionary) -> void:
	_ls = s.get("ls", {})
	if _ls.is_empty(): return
	var head := ""; var sub := ""
	var playing := int(s.get("phase", 0)) == GameMode.Phase.PLAY   # in the warm-up the rule card says what the game is; the first job comes when it begins
	match _ls.sub if playing else "":
		"intro": head = "GET READY"; sub = "Board the windows: hold {use} near one"
		"round": head = "ROUND %d" % _ls.round; sub = "Zombies left: %d" % _ls.left
		"break": head = "ROUND %d SURVIVED" % _ls.round; sub = "Next round in %d s: buy, board up, revive" % ceili(float(_ls.t))
	if head == "": _scr.card_clear("laststand")
	else: _scr.card("laststand", head, [sub], Color.WHITE)
	if _ls.power or _ls.sub == "over": _scr.warn_clear("power")
	else: _scr.warn("power", "POWER OFF: switch it on in the generator room", 0.0, COL_WARN)   # stays until the power is on
	_refresh_team()

func _refresh_team() -> void:
	if _ls.is_empty(): return
	for c in _team.get_children(): c.queue_free()
	_team.add_child(UIKit.caps("Team"))
	for e: Array in _ls.team:
		var p: PlayerInfo = Game.players.get(e[0])
		if p == null: continue
		var row := UIKit.hbox(6); row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var nm := UIKit.label(p.name.substr(0, 12), 18, Color.WHITE if e[0] == Net.my_id() else BYTheme.TEXT); nm.custom_minimum_size.x = 104; row.add_child(nm)
		var hp := ProgressBar.new(); hp.custom_minimum_size = Vector2(70, 12); hp.show_percentage = false; hp.max_value = 150; hp.value = clampi(p.health, 0, 150)
		hp.size_flags_vertical = Control.SIZE_SHRINK_CENTER; hp.mouse_filter = Control.MOUSE_FILTER_IGNORE; row.add_child(hp)
		var over: bool = _ls.sub == "over"   # the game is lost: nobody is waiting for a revive any more
		var st := "OUT" if e[3] else (("DOWN" if over else "DOWN %ds" % ceili(float(e[2]))) if float(e[2]) > 0.0 else str(int(e[1])))
		var w := UIKit.label(st, 18, COL_BAD if e[3] or float(e[2]) > 0.0 else BYTheme.AMBER); w.custom_minimum_size.x = 70; row.add_child(w)
		_team.add_child(row)

func me_changed() -> void:
	var m: Dictionary = mode.me
	_points.text = "%d points" % int(m.get("points", 0))
	for c in _boosts.get_children(): c.queue_free()
	for b: String in m.get("boosts", []):
		var l := UIKit.label(BOOST_NAMES[b].get_slice(" ", 0).substr(0, 4), 16, Color.BLACK); l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pc := PanelContainer.new(); var sb := StyleBoxFlat.new(); sb.bg_color = BOOST_COLORS[b]; sb.set_corner_radius_all(3); sb.content_margin_left = 6; sb.content_margin_right = 6; pc.add_theme_stylebox_override("panel", sb)
		pc.add_child(l); pc.tooltip_text = BOOST_NAMES[b]; pc.mouse_filter = Control.MOUSE_FILTER_IGNORE; _boosts.add_child(pc)

func note(text: String, kind: int) -> void:
	var l := UIKit.label(text, 22, [Color.WHITE, COL_GOOD, COL_WARN][clampi(kind, 0, 2)], "OutlinedBody")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notes.add_child(l)
	while _notes.get_child_count() > 5: var c := _notes.get_child(0); _notes.remove_child(c); c.queue_free()
	var tw := create_tween(); tw.tween_interval(5.0); tw.tween_property(l, "modulate:a", 0.0, 1.0); tw.tween_callback(l.queue_free)

func aux(kind: String, data: Variant) -> void:
	if kind != "crate": return
	_reveal_icon.texture = Registry.item_icon("weapon:" + str(data))
	_reveal.text = str(Registry.weapons.get(str(data), {}).get("name", data))
	_reveal_box.visible = true
	Sfx.play("pickup")
	get_tree().create_timer(2.6).timeout.connect(func(): _reveal_box.visible = false)

func _process(dt: float) -> void:
	if Net.is_dedicated() or Game.world == null or Game.world.players.local == null or _ls.is_empty(): return
	var me: PlayerInfo = Game.me()
	if me == null or not me.alive: _prompt.text = ""; _buy.visible = false; _hint.text = ""; _prompt_box.visible = false; _hint_box.visible = false; return
	var pos := Game.world.players.local.global_position + Vector3.UP * 1.2
	_near = {}
	var bd := 3.2
	for it: Array in _ls.items:
		var d := (it[2] as Vector3).distance_to(pos)
		if d < bd and int(it[5]) != 2: bd = d; _near = {"id": it[0], "kind": it[1], "cost": it[3], "label": it[4], "state": it[5], "weapon": it[6]}
	_buy.visible = not _near.is_empty() and _near.kind != "switch"
	if _near.is_empty(): _prompt.text = ""
	elif _near.kind == "switch": _prompt.text = YardPrompts.keys("Press {use} to switch the power on")
	else:
		var extra := ""
		if int(_near.state) == 1: extra = "   (needs power)"
		_prompt.text = YardPrompts.keys("{use}: %s   %d points%s") % [_near.label, int(_near.cost), extra]
		_buy.text = "BUY  %s  %d" % [_near.label, int(_near.cost)]
	# crate contents
	var near_crate := false
	for it: Array in _ls.items: if it[1] == "crate" and (it[2] as Vector3).distance_to(pos) < 7.0: near_crate = true
	_crate.visible = near_crate
	if near_crate and _crate_list.get_child_count() == 0:
		_crate_list.add_child(UIKit.caps("Crate: " + str(_ls.crate_cost)))
		var total := 0.0
		for k: String in mode.cfg.crate_pool: total += float(mode.cfg.crate_pool[k])
		for k: String in mode.cfg.crate_pool:
			var row := UIKit.hbox(6); row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var ic := TextureRect.new(); ic.texture = Registry.item_icon("weapon:" + k); ic.custom_minimum_size = Vector2(34, 34); ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			var l := UIKit.label("%s  %d%%" % [Registry.weapons[k].name, roundi(float(mode.cfg.crate_pool[k]) / total * 100.0)], 18); l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(ic); row.add_child(l); _crate_list.add_child(row)
	# hints for repair and revive
	_hint.text = ""
	for d: Array in _ls.downed:
		if (d[1] as Vector3).distance_to(pos) < 3.0 and d[0] != me.id: _hint.text = YardPrompts.keys("Hold {use} to revive")
	if _hint.text == "":
		for w: Array in _ls.windows:
			if w[3] and int(w[2]) < 6 and (w[1] as Vector3).distance_to(pos) < 3.4: _hint.text = YardPrompts.keys("Hold {use} to board the window (+10 points each)")
	_prompt_box.visible = _prompt.text != ""; _hint_box.visible = _hint.text != ""
	var holding := Input.is_action_pressed("use") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if holding:
		_hold_t += dt; _hold_send -= dt
		if _hold_t > 0.15 and _hold_send <= 0.0: _hold_send = 0.2; Net.to_server(ZMsg.HOLD)
	else: _hold_t = 0.0
