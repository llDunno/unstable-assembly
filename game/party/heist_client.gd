class_name HeistClient
extends Node
## Team V5, interface by m2. Heist Night, client: what the team does now as a card under the banner (the clock is the banner's), the two
## break-in times in the left rail, the marker that shows the attackers where the core is, and for the defenders on the balcony the number of
## thieves inside. The marker is drawn over the world; everything else sits in the slots of ui/screen.gd. Reads HeistMode.cs; takes no input.
var mode: HeistMode
var _canvas: Control
var _f_mid: Font
var _times_box: Control
var _times: VBoxContainer
var _card_sig := ""
var _times_sig := ""
var _seen_times := [-1.0, -1.0]        ## the break-in times this client has seen: a new one is a crack, the finish of the round's first half
var _primed := false                   ## the first state only records (a late joiner must not see an old crack again)

static func attach(m: HeistMode) -> void:
	if PUtil.no_visuals(): return
	var c := HeistClient.new(); c.mode = m; c.name = "HeistClient"
	m.world.add_child(c)

func _ready() -> void:
	var layer := CanvasLayer.new(); layer.layer = 9; add_child(layer)
	_f_mid = load(BYTheme.FONT_BODY_BOLD)
	_canvas = Control.new(); _canvas.set_anchors_preset(Control.PRESET_FULL_RECT); _canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_all)
	layer.add_child(_canvas)
	_times = ModeUi.box(self, "left", 3)
	_times_box = ModeUi.panel_of(_times)
	_times_box.visible = false

func _exit_tree() -> void: ModeUi.card_clear("heist")

func _process(_dt: float) -> void:
	var phase := int(Game.mode_state.get("phase", 0))
	var on := Game.me() != null and not mode.cs.is_empty() and phase in [GameMode.Phase.BUILD, GameMode.Phase.PLAY]
	_canvas.visible = on
	if not on:
		ModeUi.card_clear("heist"); _card_sig = ""; _times_box.visible = false
		return
	_card()
	_times_panel()
	_watch_crack()
	_canvas.queue_redraw()

## A break-in time that is new: sparks and a short light at the core that was touched, in the colour of the thieves (a finish: the large effect of the plan's effects rule, once).
## Uses the pooled sparks and light of combat/fx.gd, so the caps and the Low form hold; no sound here, the server's round_win already plays.
func _watch_crack() -> void:
	var t: Array = mode.cs.times
	for i in 2:
		if _primed and float(t[i]) >= 0.0 and float(_seen_times[i]) < 0.0: _crack_fx(i + 1)
		_seen_times[i] = float(t[i])
	_primed = true

func _crack_fx(thief: int) -> void:
	var at := HeistLayout.core_center(mode.other(thief))
	var col := Palette.team(thief).lerp(Color.WHITE, 0.35)
	var w := mode.world
	Fx._sparks(w, at, Vector3.UP, 85.0, int(90.0 * Quality.dust_scale()), 11.0, 1.4, col)
	Fx._shockwave(w, at - Vector3.UP * 0.85, 11.0)
	if Comfort.flash_gate("screen"):   # the bright part, at most 3 a second like every flash
		Fx._sprite(w, at, Color(col.r, col.g, col.b, 0.7 * Comfort.flash()), 2.0, 9.0, 0.22)
		Fx._flash(w, at + Vector3.UP * 1.2, col, 12.0, 20.0, 0.6)

## The step card: a head and one or two short lines, rewritten only when its words change (the clock is the banner's).
func _card() -> void:
	var s := mode.cs
	var me := Game.me()
	var stage := str(s.stage)
	var attacking := me.team == int(s.attackers)
	var head := ""
	var lines: Array = []
	var col := BYTheme.AMBER
	match stage:
		"build":
			head = "Build your vault"
			lines = ["Doors, traps and logic. Leave the way to the core and the core's shell free.", "Then the other team breaks in: the faster thief wins."]
		"sealing":
			head = "Inspection"
			lines = ["The inspector checks that both vaults can be broken into."]
		"ready":
			head = "Get ready"
			lines = ["%s breaks into the %s vault in %d" % [mode.team_name(int(s.attackers)), mode.team_name(int(s.target)).to_lower(), maxi(0, ceili(float(s.ready) - (Time.get_ticks_msec() / 1000.0 - mode.cs_at)))]]
		"attack":
			if attacking: head = ""   # no card: the banner says "touch the core" and the start said "Break in!"
			else: head = "Your vault is under attack"; lines = ["%s inside." % ("1 thief" if int(s.inside) == 1 else "%d thieves" % int(s.inside))]
	if stage == "build": ModeUi.card_clear("rule")   # this card says the rule again, with the steps: one card, not two (cheap; the Hud may add its card late)
	var sn := sealed_note(s)
	if sn != "": lines.append(sn)
	var sig := head + "|" + str(lines)
	if head == "": ModeUi.card_clear("heist"); _card_sig = ""; return
	if sig != _card_sig:
		_card_sig = sig
		ModeUi.card("heist", head, lines, col)

## The two break-in times, one line per team: a colour and a shape for the team, the time and who did it, or "no time yet".
func _times_panel() -> void:
	var s := mode.cs
	var t: Array = s.times
	var by: Array = s.by
	var show := str(s.stage) in ["ready", "attack"] or float(t[0]) >= 0.0 or float(t[1]) >= 0.0
	_times_box.visible = show
	var sig := str([t, by, show])
	if not show or sig == _times_sig: return
	_times_sig = sig
	for c in _times.get_children(): _times.remove_child(c); c.queue_free()
	_times.add_child(UIKit.caps("Break-in times", BYTheme.AMBER))
	for i in 2:
		var h := UIKit.hbox(8); h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(Marks.team_icon(i + 1, Palette.team(i + 1), 18))
		var txt := "%s  %s" % [mode.team_name(i + 1), (UIKit.time_text(float(t[i])) + "  " + str(by[i])) if float(t[i]) >= 0.0 else "no time yet"]
		var l := UIKit.label(txt, 20, Palette.team(i + 1)); l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(l); _times.add_child(h)

func _text(p: Vector2, s: String, font: Font, size: int, col: Color, center := false) -> void:
	var tw := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if center: p.x -= tw * 0.5
	_canvas.draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(size / 8, 3), Color(0, 0, 0, 0.8))
	_canvas.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

func _draw_all() -> void:
	var s := mode.cs
	var me := Game.me()
	if me == null or s.is_empty(): return
	if str(s.stage) in ["ready", "attack"] and me.team == int(s.attackers): _marker(s, _canvas.size.y / 1080.0)

func sealed_note(s: Dictionary) -> String:
	var sl: Array = s.sealed
	if int(sl[int(s.target) - 1]) > 0 and str(s.stage) in ["ready", "attack"]: return "The inspector cut a breach into this vault (%d blocks)" % int(sl[int(s.target) - 1])
	return ""

## A diamond over the core when it is in front of you, an arrow at the edge of the screen when it is not, with the distance.
func _marker(s: Dictionary, u: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	var core: Vector3 = s.core
	var sz := _canvas.size
	var dist := cam.global_position.distance_to(core)
	var pos := sz * 0.5
	if not cam.is_position_behind(core): pos = cam.unproject_position(core)
	else: pos = Vector2(sz.x - pos.x, sz.y - 60 * u)
	pos = pos.clamp(Vector2(60, 360 * u), sz - Vector2(60, 80))
	Marks.draw(_canvas, Marks.Kind.GOAL, pos, 15.0 * u)   # the goal mark: a diamond
	_text(pos + Vector2(0, 42 * u), "Core  %d m" % roundi(dist), _f_mid, int(24 * u), BYTheme.AMBER, true)
