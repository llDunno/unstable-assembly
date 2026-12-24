class_name ZUi
extends CanvasLayer
## OWNER Z. The Barricade screen: wave banner and Beacon bar, team panel, wallet, ability button, the store (six tabs of
## 100 px tiles), the role picker (six cards), team purchase prompt, match length vote, and a line of notices.
## Everything works with taps: no drag and drop, nothing hover-only. Keys: B store, J roles, X ability, hold E revives or repairs.
## Reads the server's mode state (state.bar) and the private ZMsg.ME record through `mode`.
const TILE := Vector2(112, 128)
const LONG_PRESS := 450
const COL_GOOD := Color(0.56, 0.71, 0.45)
const COL_WARN := Color(0.95, 0.64, 0.23)
const COL_BAD := Color(0.85, 0.33, 0.30)
var mode: Node
var _root := Control.new()
var _bar := {}
var _scr: GameScreen                 ## the slots of the screen (ui/screen.gd); a private one when there is no interface (tests)
var _adopted: Array[Control] = []
var _beacon_box: PanelContainer
var _beacon: ProgressBar
var _beacon_txt: Label
var _beacon_fill: StyleBoxFlat
var _team: VBoxContainer
var _coins: Label
var _pot: Label
var _bp: Label
var _ability: Button
var _store_btn: Button
var _role_btn: Button
var _note_n := 0
var _prompt: PanelContainer
var _prompt_txt: Label
var _len_box: PanelContainer
var _len_a: Button
var _len_b: Button
var _hint_text := ""
var _store: PanelContainer
var _store_tabs: HBoxContainer
var _store_grid: GridContainer
var _store_head: Label
var _detail: Label
var _roles: PanelContainer
var _role_grid: GridContainer
var _tab := "weapons"
var _down_ms := 0
var _hold_t := 0.0
var _hold_send := 0.0
var _catalog: Array = []
var _marks: GateMarks                ## the gates as markers on the screen (where the zombies come from)
var _scrim: ColorRect                ## dims the world behind the store and the roles
var _t := 0.0
var _low := false
var _btn_row: HFlowContainer

func _ready() -> void:
	layer = 11
	_actions()
	_root.theme = BYTheme.build()
	UIKit.full_rect(_root)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_scr = GameScreen.current
	if _scr == null: _scr = GameScreen.new(); _root.add_child(_scr)
	_catalog = ZStore.catalog(mode.tune)
	_marks = GateMarks.new(); _marks.ui = self; UIKit.full_rect(_marks); _marks.mouse_filter = Control.MOUSE_FILTER_IGNORE; _root.add_child(_marks)
	_scrim = ColorRect.new(); _scrim.color = Color(0, 0, 0, 0.5); UIKit.full_rect(_scrim); _scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE; _scrim.visible = false; _root.add_child(_scrim)
	_build_hud(); _build_store(); _build_roles()
	Game.mode_state_changed.connect(_on_state)
	Game.player_changed.connect(func(_p: PlayerInfo): _refresh_team())
	Game.player_removed.connect(func(_p: PlayerInfo): _refresh_team())
	if not Game.mode_state.is_empty(): _on_state(Game.mode_state)

func _exit_tree() -> void:
	Engine.set_meta("ui_modal", false)
	for c in _adopted: if is_instance_valid(c): c.queue_free()
	if _scr != null and is_instance_valid(_scr): _scr.card_clear("barricade"); _scr.warn_clear("revive")

func _put(slot_name: String, c: Control) -> void:
	_scr.adopt(slot_name, c); _adopted.append(c)

static func _actions() -> void:
	for pair in [["bar_store", KEY_B], ["bar_roles", KEY_J], ["bar_ability", KEY_X]]:
		if not InputMap.has_action(pair[0]):
			InputMap.add_action(pair[0])
			var e := InputEventKey.new(); e.physical_keycode = pair[1] as Key; InputMap.action_add_event(pair[0], e)

# ============================================================================ HUD
func _build_hud() -> void:
	# the wave card (a card of the screen, see _refresh_card) and the Beacon bar under the banner
	_beacon_box = UIKit.panel("Hud"); _beacon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_beacon = ProgressBar.new(); _beacon.custom_minimum_size = Vector2(380, 24); _beacon.show_percentage = false; _beacon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_beacon_txt = UIKit.label("", 18); _beacon_txt.set_anchors_preset(Control.PRESET_FULL_RECT); _beacon_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _beacon_txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_beacon_fill = StyleBoxFlat.new(); _beacon_fill.set_corner_radius_all(2)   # coloured through the fill: a modulate would tint the white text on it too
	_beacon.add_theme_stylebox_override("fill", _beacon_fill)
	_beacon_txt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9)); _beacon_txt.add_theme_constant_override("outline_size", 5)
	_beacon.add_child(_beacon_txt); _beacon_box.add_child(_beacon); _beacon_box.visible = false
	_put("score", _beacon_box)
	# team panel, left
	var tp := UIKit.panel("Hud"); tp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_team = UIKit.vbox(3); _team.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tp.add_child(_team)
	_put("left", tp)
	# low right: money, build points, buttons
	var br := UIKit.vbox(6); br.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var wp := UIKit.panel("Hud"); wp.mouse_filter = Control.MOUSE_FILTER_IGNORE; wp.size_flags_horizontal = Control.SIZE_SHRINK_END
	var wv := UIKit.vbox(0); wv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coins = UIKit.label("", 32, BYTheme.AMBER, "Display"); _pot = UIKit.label("", 18, BYTheme.MUTED); _bp = UIKit.label("", 18, BYTheme.MUTED)
	for n in [_coins, _pot, _bp]: wv.add_child(n)
	wp.add_child(wv); br.add_child(wp)
	var row := HFlowContainer.new(); row.add_theme_constant_override("h_separation", 6); row.add_theme_constant_override("v_separation", 6)   # wraps to two rows when the rail is narrow (interface size 150 %)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE; row.alignment = FlowContainer.ALIGNMENT_END; row.size_flags_horizontal = Control.SIZE_SHRINK_END; _btn_row = row
	_ability = UIKit.button("", "Primary", func(): Net.to_server(ZMsg.ABILITY))
	_store_btn = UIKit.button("Store (%s)" % KeyNames.action("bar_store"), "", func(): toggle_store())
	_role_btn = UIKit.button("Role (%s)" % KeyNames.action("bar_roles"), "", func(): toggle_roles())
	for b in [_ability, _store_btn, _role_btn]: b.custom_minimum_size = Vector2(92, 54); row.add_child(b)
	br.add_child(row)
	_put("right_low", br)
	_build_prompts()

func _build_prompts() -> void:
	_prompt = UIKit.panel("Hud"); _prompt.visible = false
	var v := UIKit.vbox(8)
	_prompt_txt = UIKit.label("", 24); _prompt_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var h := UIKit.hbox(10); h.alignment = BoxContainer.ALIGNMENT_CENTER
	var yes := UIKit.button("Accept", "Primary", func(): Net.to_server(ZMsg.TEAM, ["", true]))
	var no := UIKit.button("Decline", "", func(): Net.to_server(ZMsg.TEAM, ["", false]))
	for b in [yes, no]: b.custom_minimum_size = Vector2(150, 52); h.add_child(b)
	v.add_child(_prompt_txt); v.add_child(h); _prompt.add_child(v)
	_put("card", _prompt)
	_len_box = UIKit.panel("Hud"); _len_box.visible = false   # in the right rail, stacked: it stays out of the middle while the team builds
	var lv := UIKit.vbox(6)
	var lt := UIKit.label("Match length: vote", 20); lt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_len_a = UIKit.button("5 waves (15 min)", "", func(): Net.to_server(ZMsg.LENGTH, [5]))
	_len_b = UIKit.button("10 waves (30 min)", "", func(): Net.to_server(ZMsg.LENGTH, [10]))
	for b in [_len_a, _len_b]: b.custom_minimum_size = Vector2(0, 44); b.add_theme_font_size_override("font_size", 17)
	lv.add_child(lt); lv.add_child(_len_a); lv.add_child(_len_b); _len_box.add_child(lv)
	_len_box.size_flags_horizontal = Control.SIZE_SHRINK_END
	_put("right", _len_box)

# ============================================================================ state in
func _on_state(s: Dictionary) -> void:
	_bar = s.get("bar", {})
	if _bar.is_empty(): return
	_refresh_card()
	var b: Array = _bar.beacon
	_beacon_box.visible = true
	_beacon.max_value = maxf(1.0, float(b[2])); _beacon.value = float(b[1])
	_low = float(b[1]) <= float(b[2]) * 0.25
	_beacon_txt.text = "Beacon  %d / %d%s%s" % [int(b[1]), int(b[2]), "   LOW" if _low else "", "   shield %d" % int(b[3]) if float(b[3]) > 0.0 else ""]   # the word as well as the red
	_beacon_fill.bg_color = COL_GOOD if float(b[1]) > float(b[2]) * 0.5 else (COL_WARN if float(b[1]) > float(b[2]) * 0.25 else COL_BAD)
	_pot.text = "Team pot  %d" % int(_bar.pot)
	_refresh_team(); _refresh_prompt()
	_len_box.visible = _bar.sub == "setup" and not _bar.len_fixed
	if _len_box.visible: _scr.card_clear("rule")   # the vote is this phase's card: the rule card does not stand beside it
	if _len_box.visible:
		_len_a.text = "5 waves (15 min): %d" % int(_bar.len[0]); _len_b.text = "10 waves (30 min): %d" % int(_bar.len[1])

## The wave card: which wave (or the build time) in large, what is left and where they come from under it. One card, updated in place.
func _refresh_card() -> void:
	var t := int(ceilf(float(_bar.t)))
	var clock := "%d:%02d" % [t / 60, t % 60]
	var total := "endless" if _bar.endless else str(_bar.waves)
	var head := ""; var lines: Array = []
	match _bar.sub:
		"setup": head = "BUILD" if _gates_text() != "" else ""   # the banner counts the time; the card says where the first wave comes from, and only once the gates are picked (not during the warm-up)
		"wave":
			head = "WAVE %d / %s%s" % [_bar.wave, total, "   BOSS" if _bar.boss else ""]
			lines = ["Zombies left: %d%s" % [_bar.left, "   (double damage)" if _bar.double else ""]]
		"break":
			head = "BREAK  %s" % clock
			lines = ["Wave %d next: shop, repair, change role" % (int(_bar.wave) + 1)]
		"vote":
			head = "THE BEACON HOLDS"
			lines = ["Vote: play on in Endless mode?"]
	var gt := _gates_text()
	if gt != "": lines.append([gt, Marks.Kind.DANGER])
	if head == "": _scr.card_clear("barricade")
	else: _scr.card("barricade", head, lines, COL_WARN if str(_bar.sub) == "wave" and bool(_bar.boss) else Color.WHITE)

func _gates_text() -> String:
	var names := []
	var key := "gates"
	if _bar.sub == "break" and mode.me.get("role", "") == "scout": key = "next"
	if _bar.sub == "setup":
		for i in _bar.next: names.append(int(i) + 1)
		names.sort(); names = names.map(str)
		return "Wave 1 comes from gate %s: wall them off" % ", ".join(names) if not names.is_empty() else ""
	if key == "gates":
		for i in _bar.gates.size(): if _bar.gates[i][1] and _bar.sub == "wave": names.append(str(i + 1))
		return "Zombies come from gate %s" % ", ".join(names) if not names.is_empty() else ""
	for i in _bar.next: names.append(int(i) + 1)
	names.sort(); names = names.map(str)
	return "Scout: next wave from gate %s" % ", ".join(names) if not names.is_empty() else ""

func _refresh_team() -> void:
	if _bar.is_empty(): return
	for c in _team.get_children(): c.queue_free()
	var head := UIKit.caps("Team: health and coins")   # the bar is health, the number the coins
	_team.add_child(head)
	for e: Array in _bar.team:
		var p: PlayerInfo = Game.players.get(e[0])
		if p == null: continue
		var row := UIKit.hbox(6); row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var role := ZStore.role_text(str(e[1]))   # the role's first letter in its colour: the colour alone would not say which role
		var dot := UIKit.label(str(role.get("name", "?")).substr(0, 1).to_upper(), 18, Color(str(role.get("color", "ffffff"))), "Display"); dot.custom_minimum_size.x = 16; row.add_child(dot)
		var nm := UIKit.label(p.name.substr(0, 12), 18, Color.WHITE if e[0] == Net.my_id() else BYTheme.TEXT); nm.custom_minimum_size.x = 104; row.add_child(nm)
		var hp := ProgressBar.new(); hp.custom_minimum_size = Vector2(70, 12); hp.show_percentage = false; hp.max_value = 100; hp.value = clampi(p.health, 0, 100)
		hp.size_flags_vertical = Control.SIZE_SHRINK_CENTER; hp.mouse_filter = Control.MOUSE_FILTER_IGNORE; row.add_child(hp)
		var state := ""
		if e[4]: state = "OUT"
		elif float(e[3]) > 0.0: state = "DOWN %ds" % ceili(float(e[3]))
		else: state = "%d" % int(e[2])
		var w := UIKit.label(state, 18, COL_BAD if state.begins_with("D") or state == "OUT" else BYTheme.AMBER); w.custom_minimum_size.x = 64; row.add_child(w)
		_team.add_child(row)

func _refresh_prompt() -> void:
	var pr: Dictionary = _bar.prop
	_prompt.visible = not pr.is_empty()
	if pr.is_empty(): return
	var by: PlayerInfo = Game.players.get(int(pr.by))
	_prompt_txt.text = "%s%s\n%s   yes %d / no %d   (%ds)" % [str(pr.name), (" for %d from the pot" % int(pr.price)) if int(pr.price) > 0 else "",
		("proposed by " + by.name) if by != null else "", int(pr.yes), int(pr.no), ceili(float(pr.left))]

func me_changed() -> void:
	var m: Dictionary = mode.me
	_coins.text = "%d coins" % int(m.get("coins", 0))
	_bp.text = "Build points left %d" % int(m.get("bp_left", 0))
	var cd := float(m.get("cd", 0.0))
	var r := ZStore.role_text(str(m.get("role", "")))
	_ability.text = ("%s %ds" % [str(r.get("name", "")), ceili(cd)]) if cd > 0.0 else "%s (%s)" % [str(r.get("name", "Ability")), KeyNames.action("bar_ability")]
	_ability.disabled = cd > 0.0 or not bool(mode.phase != GameMode.Phase.WARMUP)
	if _store.visible: _fill_store()
	if _roles.visible: _fill_roles()
	if not _bar.is_empty(): _refresh_card()

func note(text: String, kind: int) -> void:
	_note_n += 1   # three lines at most, the oldest goes (GameScreen.WARN_MAX); every notice has a mark as well as a colour
	_scr.warn("bar_note_%d" % (_note_n % GameScreen.WARN_MAX), text, 5.0, [Color.WHITE, COL_GOOD, COL_WARN][clampi(kind, 0, 2)], [Marks.Kind.USABLE, Marks.Kind.TEAMMATE, Marks.Kind.DANGER][clampi(kind, 0, 2)])

# ============================================================================ input
func _process(dt: float) -> void:
	var live := Net.is_dedicated() == false and Game.world != null and Game.world.players.local != null
	if not live: return
	_t += dt
	_beacon_box.modulate.a = 1.0 if not _low or Comfort.reduced_motion() else 0.7 + 0.3 * sin(_t * 7.0)   # the bar blinks when the Beacon is nearly gone (a still red bar with the word LOW when motion is reduced)
	_marks.queue_redraw()
	_btn_row.custom_minimum_size.x = 430.0 if _scr.size.x * GameScreen.RAIL >= 350.0 else 0.0   # one row when the rail has room, two or three when it is narrow
	_scrim.visible = _store.visible or _roles.visible
	if (_store.visible or _roles.visible) and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var want := ""
	var me: PlayerInfo = Game.me()
	if me == null or not me.alive or _bar.is_empty(): _set_hint(""); return
	var pos := Game.world.players.local.global_position
	for d: Array in _bar.downed:
		if (d[1] as Vector3).distance_to(pos) < 3.0 and d[0] != me.id:
			var p: PlayerInfo = Game.players.get(d[0])
			want = YardPrompts.keys("Hold {use} to revive %s") % (p.name if p != null else "your teammate")
	_set_hint(want)
	var holding := Input.is_action_pressed("use") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not _store.visible and not _roles.visible
	if holding:
		_hold_t += dt; _hold_send -= dt
		if _hold_t > 0.15 and _hold_send <= 0.0:
			_hold_send = 0.2; Net.to_server(ZMsg.HOLD)
	else: _hold_t = 0.0

func _set_hint(text: String) -> void:
	if text == _hint_text: return
	_hint_text = text
	if text == "": _scr.warn_clear("revive")
	else: _scr.warn("revive", text, 0.0, Color.WHITE, Marks.Kind.USABLE)

func _unhandled_input(e: InputEvent) -> void:
	if not e is InputEventKey or not e.pressed or e.echo: return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _store.visible and not _roles.visible: return
	if e.is_action_pressed("bar_store"): toggle_store(); get_viewport().set_input_as_handled()
	elif e.is_action_pressed("bar_roles"): toggle_roles(); get_viewport().set_input_as_handled()
	elif e.is_action_pressed("bar_ability") and not _store.visible and not _roles.visible: Net.to_server(ZMsg.ABILITY); get_viewport().set_input_as_handled()
	elif e.is_action_pressed("menu") and (_store.visible or _roles.visible): _close_panels(); get_viewport().set_input_as_handled()

func _close_panels() -> void:
	Motion.set_open(_store, false); Motion.set_open(_roles, false)
	Engine.set_meta("ui_modal", false)

func toggle_store() -> void:
	var open := not _store.visible
	_close_panels()
	if open: Motion.set_open(_store, true); Engine.set_meta("ui_modal", true); _fill_store()

func toggle_roles() -> void:
	var open := not _roles.visible
	_close_panels()
	if open: Motion.set_open(_roles, true); Engine.set_meta("ui_modal", true); _fill_roles()

# ============================================================================ store
func _build_store() -> void:
	_store = UIKit.panel(); _store.visible = false
	_store.custom_minimum_size = Vector2(1010, 560)
	_store.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_store.grow_horizontal = Control.GROW_DIRECTION_BOTH; _store.grow_vertical = Control.GROW_DIRECTION_BOTH
	var v := UIKit.vbox(8)
	var top := UIKit.hbox(10)
	_store_head = UIKit.label("Store", 34, Color.WHITE, "Display"); _store_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close := UIKit.button("Close (%s)" % KeyNames.action("bar_store"), "", func(): _close_panels()); close.custom_minimum_size = Vector2(130, 46)
	top.add_child(_store_head); top.add_child(close)
	_store_tabs = UIKit.hbox(6)
	_store_grid = GridContainer.new(); _store_grid.columns = 8; _store_grid.add_theme_constant_override("h_separation", 8); _store_grid.add_theme_constant_override("v_separation", 8)
	var scroll := ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(_store_grid)
	_detail = UIKit.muted("Tap to buy. Hold or right-click for details. Walls and traps (Build tab) are placed where your crosshair was.", 19); _detail.custom_minimum_size.y = 64
	for n in [top, _store_tabs, scroll, _detail]: v.add_child(n)
	_store.add_child(v)
	_root.add_child(_store)

func _fill_store() -> void:
	var m: Dictionary = mode.me
	var open := bool(m.get("open", false))
	_store_head.text = "Store    %d coins    pot %d%s" % [int(m.get("coins", 0)), int(_bar.get("pot", 0)), "" if open else "    (only ammo during a wave)"]
	for c in _store_tabs.get_children(): c.queue_free()
	for t: Dictionary in ZStore.tabs():
		var b := UIKit.button(str(t.name), "Primary" if t.id == _tab else "", func(): _tab = str(t.id); _fill_store())
		b.custom_minimum_size = Vector2(120, 44); _store_tabs.add_child(b)
	for c in _store_grid.get_children(): c.queue_free()
	for item: Dictionary in _catalog:
		if item.tab != _tab: continue
		_store_grid.add_child(_tile(item, m, open))

func _tile(item: Dictionary, m: Dictionary, open: bool) -> Control:
	var id: String = item.id
	var role := str(m.get("role", ""))
	var price := ZStore.price_for(mode.tune, id, role)
	var sub := ""
	var enabled := open or id.begins_with("ammo:") or id.begins_with("heal:")
	var coins := int(m.get("coins", 0))
	var key := id.get_slice(":", 1)
	var is_weapon := id.begins_with("weapon:")
	var owned := false
	var up := ""
	if is_weapon:
		var slot := ZStore.slot_of(mode.tune, key)
		owned = str(m.get(slot, "")) == key
		var lvl := int((m.get("mk", {}) as Dictionary).get(key, 0))
		if owned:
			sub = ["Mk I", "Mk II", "Mk III"][lvl]
			price = ZStore.mk_price(mode.tune, key, lvl + 2) if lvl < 2 else 0
			up = "to " + ["Mk II", "Mk III", ""][lvl]
			if lvl >= 2: enabled = false
		elif int(m.get("shop_wave", 1)) < int(item.from_wave): sub = "wave %d" % int(item.from_wave); enabled = false
		elif price == 0: sub = "free"
	elif id.begins_with("power:") or id.begins_with("team:") or id.begins_with("build:") or id.begins_with("gadget:"):
		if id.begins_with("team:"):
			price = ZStore.base_price(mode.tune, id)
			sub = "pot %d" % int(_bar.get("pot", 0))
			enabled = open and int(_bar.get("pot", 0)) >= price
		elif id == "power:second_wind" and int(m.get("sw", 0)) > 0: sub = "owned"; enabled = false
	var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 2)
	var b := Button.new(); b.custom_minimum_size = TILE; b.focus_mode = Control.FOCUS_NONE; b.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	b.disabled = not enabled or (coins < price and not id.begins_with("team:") and price > 0)
	var inner := UIKit.vbox(2); inner.mouse_filter = Control.MOUSE_FILTER_IGNORE; inner.alignment = BoxContainer.ALIGNMENT_CENTER
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
	var ic := TextureRect.new(); ic.texture = _icon(str(item.icon)); ic.custom_minimum_size = Vector2(52, 52); ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; ic.mouse_filter = Control.MOUSE_FILTER_IGNORE; ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var nm := UIKit.label(str(item.name), 16); nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; nm.mouse_filter = Control.MOUSE_FILTER_IGNORE; nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var pr := UIKit.label((("%s %d" % [up, price]).strip_edges()) if price > 0 else (sub if sub != "" else "free"), 20, BYTheme.AMBER); pr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; pr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for n in [ic, nm, pr]: inner.add_child(n)
	if sub != "" and price > 0:
		var sl := UIKit.label(sub, 14, BYTheme.MUTED); sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; sl.mouse_filter = Control.MOUSE_FILTER_IGNORE; inner.add_child(sl)
	b.add_child(inner)
	b.button_down.connect(func(): _down_ms = Time.get_ticks_msec())
	b.pressed.connect(func(): _tile_pressed(item, price))
	b.gui_input.connect(func(e: InputEvent): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT: _show_detail(item, price))
	col.add_child(b)
	if is_weapon and owned and ZStore.invested(mode.tune, key, int((m.get("mk", {}) as Dictionary).get(key, 0))) > 0 and open:
		var worth := roundi(ZStore.invested(mode.tune, key, int((m.get("mk", {}) as Dictionary).get(key, 0))) * float(mode.tune.v.sell_back))
		var sell := UIKit.button("Sell +%d" % worth, "", func(): Net.to_server(ZMsg.BUY, ["sell:" + key])); sell.custom_minimum_size.y = 30
		col.add_child(sell)
	return col

func _tile_pressed(item: Dictionary, price: int) -> void:
	if Time.get_ticks_msec() - _down_ms >= LONG_PRESS: _show_detail(item, price); return
	var id: String = item.id
	if id.begins_with("team:"): Net.to_server(ZMsg.TEAM, [id, true])
	else: Net.to_server(ZMsg.BUY, [id])

func _show_detail(item: Dictionary, price: int) -> void:
	var extra := ""
	if item.id.begins_with("build:") or item.id.begins_with("gadget:"):
		extra = "\nLook at the spot first, then open the store and tap: it is placed where your crosshair was."
	_detail.text = KeyNames.apply("%s  (%d)  -  %s%s" % [item.name, price, item.desc, extra])

func _icon(spec: String) -> Texture2D:
	if spec.begins_with("item:"): return ItemDefs.icon(spec.substr(5))
	return Registry.item_icon(spec)

# ============================================================================ roles
func _build_roles() -> void:
	_roles = UIKit.panel(); _roles.visible = false
	_roles.custom_minimum_size = Vector2(1040, 0)
	_roles.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_roles.grow_horizontal = Control.GROW_DIRECTION_BOTH; _roles.grow_vertical = Control.GROW_DIRECTION_BOTH
	var v := UIKit.vbox(8)
	var top := UIKit.hbox(10)
	var title := UIKit.label("Choose your role", 34, Color.WHITE, "Display"); title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close := UIKit.button("Close (%s)" % KeyNames.action("bar_roles"), "", func(): _close_panels()); close.custom_minimum_size = Vector2(130, 46)
	top.add_child(title); top.add_child(close)
	var hint := UIKit.muted("Everyone can shoot, build, repair and revive. A role is a bonus and one ability. Change it in any break.", 18)
	_role_grid = GridContainer.new(); _role_grid.columns = 3; _role_grid.add_theme_constant_override("h_separation", 10); _role_grid.add_theme_constant_override("v_separation", 10)
	for n in [top, hint, _role_grid]: v.add_child(n)
	_roles.add_child(v)
	_root.add_child(_roles)

func _fill_roles() -> void:
	for c in _role_grid.get_children(): c.queue_free()
	var counts := {}
	for e: Array in _bar.get("team", []): counts[str(e[1])] = int(counts.get(str(e[1]), 0)) + 1
	var mine := str(mode.me.get("role", ""))
	var open := bool(mode.me.get("open", false))
	for id: String in ZStore.role_ids():
		var r := ZStore.role_text(id)
		var b := Button.new(); b.custom_minimum_size = Vector2(330, 236); b.focus_mode = Control.FOCUS_NONE
		b.disabled = not open and id != mine
		var inner := UIKit.vbox(3); inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
		var stripe := ColorRect.new(); stripe.color = Color(str(r.color)); stripe.custom_minimum_size.y = 6; stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE; inner.add_child(stripe)
		var head := UIKit.label("%s%s" % [str(r.name), "   (you)" if id == mine else ""], 30, Color.WHITE, "Display"); head.mouse_filter = Control.MOUSE_FILTER_IGNORE; inner.add_child(head)
		for line: Array in [[r.blurb, BYTheme.MUTED], ["Active: " + str(r.ability), BYTheme.AMBER], [r.p1, BYTheme.TEXT], [r.p2, BYTheme.TEXT]]:
			var l := UIKit.label(str(line[0]), 17, line[1]); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.mouse_filter = Control.MOUSE_FILTER_IGNORE; inner.add_child(l)
		var cnt := UIKit.label("%d on the team" % int(counts.get(id, 0)), 16, BYTheme.MUTED); cnt.mouse_filter = Control.MOUSE_FILTER_IGNORE; inner.add_child(cnt)
		b.add_child(inner)
		b.pressed.connect(func(): Net.to_server(ZMsg.ROLE, [id]))
		_role_grid.add_child(b)

## The gates as marks on the screen: a red triangle on the gate while zombies come through it, a hollow amber one for the gates of the coming wave
## (everybody before wave 1, a Scout later). Off the screen or behind the player the mark sits at the edge of the middle of the view, towards the gate.
class GateMarks extends Control:
	var ui: ZUi
	## Where a mark goes: where it is when that lies in the free middle of the view (between the card stack above and the hint panel below), else on the edge of that rectangle towards the gate.
	static func place(sp: Vector2, behind: bool, size: Vector2) -> Vector2:
		var rect := Rect2(size.x * 0.25, size.y * 0.38, size.x * 0.50, size.y * 0.40)
		if not behind and rect.has_point(sp): return sp
		var c := rect.get_center()
		var d := sp - c
		if behind: d = -d
		if d.length() < 1.0: d = Vector2.UP
		return c + d * minf(rect.size.x * 0.5 / maxf(absf(d.x), 0.001), rect.size.y * 0.5 / maxf(absf(d.y), 0.001))
	func _draw() -> void:
		var bar: Dictionary = ui._bar
		var cam := get_viewport().get_camera_3d()
		if bar.is_empty() or cam == null or Engine.get_meta("ui_modal", false): return
		var scout: bool = ui.mode.me.get("role", "") == "scout"
		var font := get_theme_font("font", "Label")
		for i in bar.gates.size():
			var active: bool = bar.gates[i][1] and bar.sub == "wave"
			var coming: bool = int(i) in bar.next and (bar.sub == "setup" or (bar.sub == "break" and scout))
			if not active and not coming: continue
			var at: Vector3 = (bar.gates[i][0] as Vector3) + Vector3(0, 4.0, 0)
			var sp := cam.unproject_position(at)
			sp = place(sp, cam.is_position_behind(at), size)
			Marks.draw(self, Marks.Kind.DANGER, sp, 15.0, active)
			var txt := "Gate %d  %d m" % [i + 1, roundi(cam.global_position.distance_to(bar.gates[i][0]))]
			draw_string_outline(font, sp + Vector2(22, 7), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 6, Color(0, 0, 0, 0.9))
			draw_string(font, sp + Vector2(22, 7), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Marks.color(Marks.Kind.DANGER) if active else Color(1.0, 0.85, 0.5))
