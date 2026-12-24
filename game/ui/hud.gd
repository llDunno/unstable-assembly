class_name Hud
extends Control
## In-game overlay: health, hotbar with item name and hint, mode banner (title, phase, timer, objective), team scores, kill feed, damage
## direction. Everything sits in a slot of the GameScreen (ui/screen.gd), so nothing overlaps; announcements, cards and warnings go through it.
## Reads Game and the world's Combat signals.
const RULE_SECONDS := 8.0
const FEED_NAME_W := 230.0   ## the kill feed never gets wider than 1.5 times this, however wide the screen
## Parts of this HUD a trusted script has hidden (game.hud_part), and the banner words it replaced (game.hud_label). Set by set_parts, read here and by
## the hotbar, so the HUD's own reasons to show or hide a part and the script's never undo each other. Never health, chat, warnings, votes or the result.
static var parts_off := {}
var _labels := {}
var _crosshair: Crosshair
var toasts := Toasts.new()
var screen := GameScreen.new()
var _overlay := Control.new()
var _hint_text: Label
var _hint_box: PanelContainer
var ammo := AmmoView.new()       ## bottom right
var hint_lines: HintLines        ## the instructions of the item in hand, in the opposite colour of what is behind them
var _bar: HealthBar
var _hp_panel: PanelContainer
var _mode_box: PanelContainer
var _mode_title: Label
var _mode_phase: Label
var _mode_timer: Label
var _mode_obj: Label
var _score_box: PanelContainer
var _teams: HBoxContainer
var _announce: Control:   ## the plate behind the big message (the tests read its visibility)
	get: return screen._plate
var _score_on := false
var _team_vals := {}            ## team -> the number now shown (eases toward the real score)
var _team_labels := {}
var _feed := VBoxContainer.new()
var _hurt: Array[Dictionary] = []
var _flash := 0.0
var _state := {}
var _state_at := 0
var _hint_t := 0.0
var _rule_for := ""             ## "<mode>" the rule card was last shown for, and the phase it was shown at
var _rule_at := -99.0
var _last_phase := -1
## The title card (mode name and objective) is there for the first minute after joining and after a round starts, then it fades; the timer stays.
const TITLE_SECONDS := 60.0
const TITLE_BACK := 10.0     ## how long the objective line alone returns when it gets other words (a changed number is not enough)
const TITLE_FADE := 0.8
var title_left := TITLE_SECONDS
var _title_a := 1.0
var obj_left := 0.0
var _obj_a := 1.0
var _title_words := ""
var dim := false                ## a full-screen panel (pause, settings, dialog) is open: the HUD behind it steps back
var rule_blocked := Callable()   ## returns true while something else is the one line of help (the first minute of a first launch)
var _hotbar := Hotbar.new()
## True while the spawn, pause or settings menu or a dialog covers the screen: centre announcements wait out of sight.
var menu_open := false:
	set(v):
		menu_open = v
		if screen: screen.menu_open = v
		if v and _hint_box != null: _hint_box.visible = false   # the spawn menu does not dim the HUD: the tool hint behind its footer would show through
		elif not v: _hint_t = 0.0

func _init() -> void:
	UIKit.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.full_rect(_overlay)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	_crosshair = Crosshair.new(); add_child(_crosshair)   # ui/crosshair.gd
	add_child(screen)
	_build_mode()
	_build_bottom()
	_build_feed()
	screen.adopt("toast", toasts)
	toasts.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	screen.level_changed.connect(func(_l: int) -> void: _update_hint(); _obj_show(); toasts.limit(1 if screen.level >= 3 else 0); _score_vis())
	screen.cards_changed.connect(_obj_show)
	Game.announced.connect(func(text: String, color: Color, seconds: float) -> void: screen.say(YardPrompts.keys(text), color, seconds))
	Game.mode_state_changed.connect(_on_state)
	Game.selected_changed.connect(func(_i: int) -> void: _update_hint())   # the line changes in the frame of the key press, not at the next tick of 0.2 s
	Game.hotbar_changed.connect(_update_hint)
	Game.session_started.connect(bind_world)
	Game.session_started.connect(func() -> void: screen.card_clear("rule"); screen.queue.clear(); _rule_for = ""; _last_phase = -1; _title_words = ""; title_show(TITLE_SECONDS); hint_lines.reset())

func _build_mode() -> void:
	_mode_box = UIKit.panel("Hud")
	_mode_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := UIKit.vbox(2)
	_mode_box.add_child(v)
	var h := UIKit.hbox(16)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	_mode_title = UIKit.label("", 28, BYTheme.AMBER, "Display")
	_mode_phase = UIKit.label("", 22, BYTheme.MUTED)
	_mode_timer = UIKit.label("", 34)
	h.add_child(_mode_title); h.add_child(_mode_phase); h.add_child(_mode_timer)
	v.add_child(h)
	_mode_obj = UIKit.label("", 20, Color.WHITE)
	_mode_obj.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_mode_obj)
	screen.adopt("banner", _mode_box)
	_mode_box.visible = false
	_score_box = UIKit.panel("Hud"); _score_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_teams = UIKit.hbox(14); _teams.alignment = BoxContainer.ALIGNMENT_CENTER
	_score_box.add_child(_teams)
	screen.adopt("score", _score_box)
	_score_box.visible = false

func _build_bottom() -> void:
	_hint_text = UIKit.label("", 21, BYTheme.TEXT, "OutlinedBody")
	_hint_box = UIKit.panel("Hud"); _hint_box.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _hint_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_box.add_child(_hint_text)
	hint_lines = HintLines.new(self, _hint_text, _hotbar)
	screen.adopt("hint", _hint_box)
	screen.adopt("hotbar", _hotbar)
	_hotbar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	# health, bottom left: next to the hotbar when there is room, above it when there is not
	_hp_panel = UIKit.panel("Hud")
	_hp_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var row := UIKit.hbox(10)
	row.add_child(UIKit.caps("HP"))
	_bar = HealthBar.new()
	row.add_child(_bar)
	_hp_panel.add_child(row)
	screen.add_child(_hp_panel)
	screen.place_low_left(_hp_panel, 340.0)
	screen.add_child(ammo)
	screen.place_low_right(ammo, 200.0)

func _build_feed() -> void:
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed.add_theme_constant_override("separation", 6)
	_feed.alignment = BoxContainer.ALIGNMENT_BEGIN
	screen.adopt("feed", _feed)
	_feed.size_flags_horizontal = Control.SIZE_SHRINK_END

## Connects to the signals of the current world's combat manager (the world is rebuilt on every session).
func bind_world() -> void:
	var c: Combat = Game.world.combat if Game.world else null
	if c == null: return
	if not c.kill_feed.is_connected(_on_kill): c.kill_feed.connect(_on_kill)
	if not c.local_hurt.is_connected(_on_hurt): c.local_hurt.connect(_on_hurt)

## The word beside the timer. Play has none: the timer says it; "Warmup" and "Round over" are for people, not for the code.
static func phase_word(mode_id: String, phase: int, timed: bool) -> String:
	if mode_id in ["sandbox", "millrace"] and not timed: return ""
	return ["Get ready", "Build", "", "Round over"][clampi(phase, 0, 3)]

func _on_state(s: Dictionary) -> void:
	_state = s; _state_at = Time.get_ticks_msec()
	_mode_title.text = str(_labels.get("title", s.get("title", "")))
	var phase := int(s.get("phase", 0))
	var timed := float(s.get("time", -1.0)) >= 0.0
	_mode_phase.text = phase_word(str(s.get("mode", "")), phase, timed)
	_mode_phase.visible = _mode_phase.text != ""
	_mode_timer.visible = timed
	var obj := str(s.get("objective", ""))
	_mode_obj.text = YardPrompts.keys(str(_labels.get("objective", obj)))
	_title_check(obj, phase)
	_obj_show()
	screen.fit(_mode_obj)
	_teams_update(s)
	_rule_check(s, phase)

func _score_vis() -> void:
	_score_box.visible = _score_on and screen.level < 4 and not parts_off.has("score")

## A trusted script hides parts of the standard HUD and replaces the banner's title or objective words (ScriptUiView calls this with what the server merged
## for this player; empty arguments give everything back). Parts: banner score feed hint hotbar ammo crosshair.
func set_parts(hidden: Array, labels: Dictionary) -> void:
	parts_off = {}
	for n: Variant in hidden: if str(n) in SuiMsg.PARTS: parts_off[str(n)] = true
	_labels = {}
	for k: Variant in labels: if str(k) in SuiMsg.LABELS: _labels[str(k)] = str(labels[k])
	_feed.visible = not parts_off.has("feed")
	if _crosshair != null: _crosshair.visible = not parts_off.has("crosshair")
	_hotbar.refresh()
	hint_lines.reset()
	_update_hint()
	_score_vis()
	if not _state.is_empty():
		_mode_title.text = str(_labels.get("title", _state.get("title", "")))
		_mode_obj.text = YardPrompts.keys(str(_labels.get("objective", _state.get("objective", ""))))
		screen.fit(_mode_obj)
	_obj_show()

## One voice: the objective line yields while the rule card is up or a card already says the same (it comes back when the card goes).
func _obj_show() -> void:
	_mode_title.visible = _title_a > 0.0
	_mode_box.visible = not parts_off.has("banner") and not _state.is_empty() and (_title_a > 0.0 or (_obj_a > 0.0 and _mode_obj.text != "") or _mode_timer.visible or _mode_phase.visible)
	_mode_box.self_modulate.a = 1.0 if _mode_timer.visible or _mode_phase.visible else maxf(_title_a, _obj_a)
	_mode_obj.visible = _obj_a > 0.0 and _mode_obj.text != "" and screen.level < 3 and not screen.has_card("rule") and not screen.card_says(_mode_obj.text)

func title_show(seconds: float) -> void:
	title_left = maxf(title_left, seconds)

## A new round starts the minute again; other words in the objective bring that line (not the mode name) back for a moment.
func _title_check(obj: String, phase: int) -> void:
	if phase in [GameMode.Phase.WARMUP, GameMode.Phase.BUILD] and _last_phase == GameMode.Phase.END: title_show(TITLE_SECONDS)
	var words := ""
	for ch in obj: if not (ch >= "0" and ch <= "9"): words += ch
	if words != _title_words and words != "": obj_left = TITLE_BACK
	_title_words = words

## Fades the card out when its time is up and in again while the scoreboard key is held.
func _title_step(dt: float) -> void:
	title_left = maxf(0.0, title_left - dt); obj_left = maxf(0.0, obj_left - dt)
	var to := 1.0 if title_left > 0.0 or Input.is_action_pressed("scoreboard") else 0.0
	var to_obj := 1.0 if to > 0.0 or obj_left > 0.0 else 0.0
	if _title_a == to and _obj_a == to_obj: return
	var step := 1.0 if Motion.calm() else dt / TITLE_FADE
	_title_a = move_toward(_title_a, to, step); _obj_a = move_toward(_obj_a, to_obj, step)
	_mode_title.modulate.a = _title_a; _mode_obj.modulate.a = _obj_a
	_obj_show()

## Team scores: one chip per team with its own shape (disc, square) as well as its colour; the numbers count up to a new score.
func _teams_update(s: Dictionary) -> void:
	var on := bool(s.get("uses_teams", false))
	_score_on = on
	_score_vis()
	if not on:
		for c in _teams.get_children(): c.queue_free()
		_team_labels.clear(); _team_vals.clear()
		return
	var sc: Array = s.get("teams", [0, 0, 0])
	if _team_labels.is_empty():
		for t in [1, 2]:
			var chip := UIKit.hbox(8)
			chip.add_child(Marks.team_icon(t, Palette.team(t), 22))
			chip.add_child(UIKit.label(PlayerInfo.TEAM_NAMES[t], 26, Palette.team(t)))
			var n := UIKit.label("0", 26, Palette.team(t)); n.custom_minimum_size.x = 40
			chip.add_child(n)
			_teams.add_child(chip)
			_team_labels[t] = n; _team_vals[t] = 0
			n.text = str(int(sc[t]))
			_team_vals[t] = int(sc[t])
	for t in [1, 2]:
		var to := int(sc[t])
		if to == int(_team_vals[t]): continue
		var l: Label = _team_labels[t]
		var from := int(_team_vals[t]); _team_vals[t] = to
		if Motion.calm() or to < from: l.text = str(to); continue
		var tw := l.create_tween()
		tw.tween_method(func(v: float) -> void: l.text = str(roundi(v)), float(from), float(to), 0.35)

## The rule card: one sentence for the mode, under the banner, when somebody joins and when a round starts. Not in the first minute of
## a first launch (that has its one line of help) and not while the player is dead tired of cards: once per round.
func _rule_check(s: Dictionary, phase: int) -> void:
	var id := str(s.get("mode", ""))
	var now := Time.get_ticks_msec() / 1000.0
	var starts: bool = _last_phase == -1 or (phase in [GameMode.Phase.WARMUP, GameMode.Phase.BUILD] and _last_phase == GameMode.Phase.END)
	_last_phase = phase
	if not starts or phase == GameMode.Phase.END or id == "": return
	if now - _rule_at < 12.0 and _rule_for == id: return
	if rule_blocked.is_valid() and rule_blocked.call(): return
	_rule_for = id; _rule_at = now
	screen.card("rule", "The rule", [ModeRules.line(id)], BYTheme.AMBER, RULE_SECONDS)

func _on_kill(attacker: String, victim: String, cause: String) -> void:
	var p := UIKit.panel("Hud")
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := UIKit.hbox(8)
	var me := Game.player_name()
	if attacker != "":
		h.add_child(UIKit.label(attacker, 21, BYTheme.YELLOW if attacker == me else Color.WHITE))
		h.add_child(UIKit.label(">", 21, BYTheme.MUTED))
	h.add_child(UIKit.label(victim, 21, BYTheme.YELLOW if victim == me else Color.WHITE))
	if attacker == "" or cause != "": h.add_child(UIKit.label("(%s)" % cause if cause != "" else "", 17, BYTheme.MUTED))
	_fit_feed_row(h)
	p.add_child(h)
	p.size_flags_horizontal = Control.SIZE_SHRINK_END
	_feed.add_child(p)
	while _feed.get_child_count() > 6: _feed.get_child(0).queue_free(); _feed.remove_child(_feed.get_child(0))
	var tw := p.create_tween()
	tw.tween_interval(6.0); tw.tween_property(p, "modulate:a", 0.0, 0.5); tw.tween_callback(p.queue_free)

## Gives every text of a kill feed row the width of its words, all cut by the same factor (with an ellipsis) when the row would be wider than the right
## rail share of the screen. A trimming label alone reports a width of about 0 to its row, and the row (shrunk to the right) then showed only the ">".
func _fit_feed_row(h: HBoxContainer) -> void:
	var labels: Array[Label] = []
	for c in h.get_children(): if c is Label: labels.append(c)
	var widths: Array[float] = []
	var total := 0.0
	for l in labels:
		var w := ceilf(l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x) + 2.0
		widths.append(w); total += w
	var rail := (screen.size.x - GameScreen.MARGIN.x - GameScreen.MARGIN.z - 24.0) * GameScreen.RAIL if screen.size.x > 1.0 else FEED_NAME_W
	var room := minf(maxf(rail, 120.0), FEED_NAME_W * 1.5) - 24.0 - 8.0 * (labels.size() - 1)   # the panel padding and the gaps
	var k := minf(1.0, room / maxf(total, 1.0))
	for i in labels.size():
		labels[i].text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		labels[i].custom_minimum_size.x = maxf(ceilf(widths[i] * k), 12.0)

func _on_hurt(amount: int, from_dir: Vector3) -> void:
	var f := clampf(0.35 + amount / 60.0, 0.0, 0.8) * Comfort.flash()
	if Comfort.flash_gate("edge"): _flash = f   # a new vignette at most 3 times a second; hits in between keep the one that is fading
	# the arrow that shows where a hit came from is drawn by ui/crosshair.gd (wedges that turn with the camera)

func _process(dt: float) -> void:
	var me := Game.me()
	_hp_panel.visible = me != null and Game.world != null and not bool(_state.get("no_hp", false))   # a mode where nothing can hurt you says so (Slipstream, the races)
	if me:
		_bar.set_health(me.health, dt)
	if _state.get("time", -1.0) >= 0.0:
		_mode_timer.text = UIKit.time_text(float(_state.time) - (Time.get_ticks_msec() - _state_at) / 1000.0)
	_title_step(dt)
	screen.menu_open = menu_open or bool(Engine.get_meta("ui_modal", false))   # not behind a window
	var a := 0.0 if dim else 1.0   # a menu over the world: the banner and the hotbar do not show through its dimming
	modulate.a = a if Motion.calm() else move_toward(modulate.a, a, dt * 6.0)
	_bar.custom_minimum_size.x = 240.0 if screen.in_low_cell(_hp_panel) else 110.0   # squeezed into the left rail on a narrow window: a shorter bar
	_hint_t -= dt
	if _hint_t <= 0.0: _hint_t = 0.2; _update_hint()
	hint_lines.step(dt, _hotbar.is_visible_in_tree() and not menu_open)
	var held := Game.item()
	var ih: ItemHandler = Game.world.handler_for(held) if Game.world and held != "" else null
	ammo.put(ih.stock(held) if ih and not menu_open else {}, dt)
	if parts_off.has("ammo"): ammo.visible = false
	for m in _hurt: m.t -= dt
	_hurt = _hurt.filter(func(m): return m.t > 0.0)
	_flash = maxf(0.0, _flash - dt * 1.2)
	_overlay.queue_redraw()

func _update_hint() -> void:
	var item := Game.item()
	var h: ItemHandler = Game.world.handler_for(item) if Game.world and item != "" else null
	var off := parts_off.has("hint")   # a script hides the instructions and the name of the item in hand
	hint_lines.put(item, Registry.item_name(item) if item != "" and not off else "", ToolKeys.words(h.hint(item)) if h and not off else "", screen.level < 3)   # LMB, RMB and {action} in plain words from the keys the player really has (tools_game/tool_keys.gd); a very short window has no room for them
	_hint_box.visible = _hint_text.text != "" and not menu_open and not parts_off.has("hint")

func _draw_overlay() -> void:
	var c := _overlay.size / 2.0
	if _flash > 0.0:
		var s := _overlay.size
		for i in 6:
			var a := _flash * (1.0 - i / 6.0) * 0.5
			var t := 14.0 * i + 14.0
			var col := Color(1, 0.1, 0.15, a)
			_overlay.draw_rect(Rect2(0, 0, s.x, t), col); _overlay.draw_rect(Rect2(0, s.y - t, s.x, t), col)
			_overlay.draw_rect(Rect2(0, 0, t, s.y), col); _overlay.draw_rect(Rect2(s.x - t, 0, t, s.y), col)
	for m in _hurt:
		var dir := Vector2(sin(m.a), -cos(m.a))
		var tip := c + dir * 190.0
		var side := dir.orthogonal()
		var alpha := clampf(m.t, 0.0, 1.0)
		_overlay.draw_colored_polygon(PackedVector2Array([tip + dir * 26.0, tip + side * 22.0, tip - side * 22.0]), Color(1, 0.2, 0.25, alpha))

## The health bar: the fill follows the health at once, a pale segment shows what was just lost and drains away after a moment, the
## number eases. Low health also shows the danger mark (shape, not colour alone). Reduced motion: no draining, the number jumps.
class HealthBar extends Control:
	const HOLD := 0.45         ## seconds the lost part stays before it drains
	var value := 100.0
	var shown := 100.0         ## the number on screen (eases)
	var trail := 100.0         ## top of the pale "lost" segment
	var _hold := 0.0
	func _init() -> void:
		custom_minimum_size = Vector2(240, 26)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func set_health(v: float, dt: float) -> void:
		if v < value - 0.5: _hold = HOLD; trail = maxf(trail, value)
		value = v
		if v > trail: trail = v
		_hold -= dt
		if _hold <= 0.0 and trail > v: trail = v if Motion.calm() else maxf(v, trail - dt * 110.0)
		shown = Motion.ease_to(shown, v, dt, 0.2)
		queue_redraw()
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, BYTheme.INK); draw_rect(r, BYTheme.EDGE, false, 1.0)
		var f := clampf(value / 100.0, 0.0, 1.0)
		var inner := Rect2(Vector2(2, 2), size - Vector2(4, 4))
		if trail > value: draw_rect(Rect2(inner.position, Vector2(inner.size.x * clampf(trail / 100.0, 0.0, 1.0), inner.size.y)), Color(1, 1, 1, 0.8))
		var col: Color = BYTheme.RED if f < 0.3 else (BYTheme.AMBER if f < 0.6 else BYTheme.GREEN)
		draw_rect(Rect2(inner.position, Vector2(inner.size.x * f, inner.size.y)), col)
		var font := get_theme_font("font", "Label")
		var txt := str(roundi(shown))
		var fs := 22
		var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
		var at := Vector2((size.x - w) / 2.0, size.y / 2.0 + fs * 0.35)
		draw_string_outline(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(0, 0, 0, 0.9))
		draw_string(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, BYTheme.TEXT)
		if f < 0.3: Marks.draw(self, Marks.Kind.DANGER, Vector2(size.x - 16.0, size.y / 2.0), 9.0)
