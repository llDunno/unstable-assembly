class_name SHud
extends Control
## OWNER S, panels by m2. Slipstream overlay. The speed, the speed bar and the speed lines at the screen edge are drawn here (they are
## the game); the run clock, splits, records, key hints and messages sit in the slots of the screen (ui/screen.gd) so none of them can
## cover the banner or each other. Reads SClient.
var client: SClient
var _f_big: Font
var _f_mid: Font
var _speed_hist: Array[float] = []
var _lines_t := 0.0
var _notes := 0
var _clock_box: Control
var _clock_l: Label
var _stage_l: Label
var _sub_l: Label
var _rec_box: Control
var _rec_title: Label
var _rec_wr: Label
var _rec_best: Label
var _rec_stage: Label
var _spl_box: Control
var _spl: VBoxContainer
var _spl_key := ""
var _hint_box: Control
var _hint_l: Label

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_f_big = load("res://assets/fonts/BarlowCondensed-Bold.ttf")
	_f_mid = load("res://assets/fonts/Barlow-SemiBold.ttf")

func _ready() -> void:
	var v := ModeUi.box(self, "score", 0)
	_clock_box = ModeUi.panel_of(v)
	_clock_l = ModeUi.label(v, "0.00", 52, Color.WHITE, "Display"); _clock_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_l = ModeUi.label(v, "", 21, Color(0.8, 0.88, 1.0)); _stage_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub_l = ModeUi.label(v, "", 20, Color(1, 1, 1, 0.8)); _sub_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var r := ModeUi.box(self, "left", 2)
	_rec_box = ModeUi.panel_of(r)
	_rec_title = ModeUi.label(r, "", 28, Color.WHITE, "Display")
	_rec_wr = ModeUi.label(r, "", 21, Color(1.0, 0.85, 0.4))
	_rec_best = ModeUi.label(r, "", 21, Color(0.6, 0.95, 1.0))
	_rec_stage = ModeUi.label(r, "", 18, Color(0.85, 0.9, 1.0))
	var sp := ModeUi.box(self, "right", 3)
	_spl_box = ModeUi.panel_of(sp)
	ModeUi.label(sp, "SPLITS", 24, BYTheme.AMBER, "Display")
	_spl = UIKit.vbox(2); _spl.mouse_filter = Control.MOUSE_FILTER_IGNORE; sp.add_child(_spl)
	var h := ModeUi.box(self, "right_low", 0)
	_hint_box = ModeUi.panel_of(h)
	_hint_l = ModeUi.label(h, "", 18, BYTheme.MUTED); _hint_l.autowrap_mode = TextServer.AUTOWRAP_OFF   # three short lines of its own
	for c in [_clock_box, _rec_box, _spl_box, _hint_box]: c.visible = false

## A line for what just happened (a stage time, a record, a refusal): the toasts at the top of the left rail, away from the speed readout at the bottom
## (the warning slot lies over it); without a screen the warning slot, three at most, the newest replaces the oldest.
func toast(text: String, color := Color.WHITE, secs := 3.0) -> void:
	var scr := GameScreen.current
	if scr != null:
		for c in scr.slot("toast").get_children():
			if c is Toasts: (c as Toasts).toast(text, secs, color); return
	_notes += 1
	ModeUi.note("surf_%d" % (_notes % 3), text, color, secs, Marks.Kind.GOAL if color.g > color.r else Marks.Kind.USABLE)

func _process(_dt: float) -> void:
	var on := client != null and client.driver != null and Game.me() != null
	visible = on
	for c in [_clock_box, _rec_box, _spl_box, _hint_box]: c.visible = on
	if on:
		_refresh()
		queue_redraw()

static func fmt(ticks: int, plus := false) -> String:
	var t := absf(ticks) / 60.0
	var s := "%d:%05.2f" % [int(t) / 60, fmod(t, 60.0)] if t >= 60.0 else "%.2f" % t
	if plus: return ("+" if ticks > 0 else "-" if ticks < 0 else "") + s
	return s

func _text(p: Vector2, s: String, font: Font, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, _w := -1.0) -> void:
	var tw := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if align == HORIZONTAL_ALIGNMENT_CENTER: p.x -= tw * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT: p.x -= tw
	draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(size / 9, 3), Color(0, 0, 0, 0.55))
	draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

## The panels: run clock and stage under the banner, records on the left, splits on the right, the keys at the lower right.
func _refresh() -> void:
	var d := client.driver
	var sim := d.sim
	var acc := client.accent
	var map_t := sim.map_ticks if sim.map_started else 0
	_clock_l.text = fmt(map_t)
	var pop := clampf(1.0 - (Time.get_ticks_msec() - client.started_at) / 450.0, 0.0, 1.0)   # the run just began
	_clock_l.add_theme_color_override("font_color", Color(0.9, 1.0, 0.9) if sim.finished else Color.WHITE.lerp(Color(0.5, 1.0, 0.6), pop))
	_clock_l.scale = Vector2.ONE * (1.0 + 0.18 * pop * (0.0 if Comfort.reduced_motion() else 1.0))
	_clock_l.pivot_offset = _clock_l.size * 0.5
	if client.spectating():
		_stage_l.text = "SPECTATING  %s" % client.spec_name()
		_sub_l.text = ModeUi.hint_line([["surf_spectate", "next runner"], ["surf_restart", "back to your run"]])
	else:
		var stage_t := sim.stage_ticks if sim.stage_started else 0
		_stage_l.text = "Stage %d of %d    stage time %s" % [mini(sim.stage + 1, client.course.stage_count()), client.course.stage_count(), fmt(stage_t)]
		if d.practice:
			_sub_l.text = "PRACTICE   %s" % ModeUi.hint_line([["surf_save", "save (%d)" % d.saves.size()], ["surf_load", "load, again for older"], ["", "%s / %s stage" % [KeyNames.action("surf_next"), KeyNames.action("surf_prev")]], ["surf_practice", "to race"]])
		elif not sim.map_started and not sim.finished: _sub_l.text = "Hold %s to roll off: the clock starts at the pad edge" % KeyNames.action("forward")
		elif sim.finished: _sub_l.text = "Shift+%s runs it again" % KeyNames.action("surf_restart")
		elif d.tainted: _sub_l.text = "This run is not a record: the server moved you"
		elif sim.stage == 0 and client.pb_stage(0) == 0 and sim.stage_ticks < 720 and client.course.stages[0].path.size() >= 3: _sub_l.text = "Follow the arrows. %s or %s into a wall gains speed" % [KeyNames.action("left"), KeyNames.action("right")]
		else: _sub_l.text = ""
	if int(Game.mode_state.get("phase", 0)) == GameMode.Phase.END: _sub_l.text = ""   # the round is over: the result panel speaks
	_sub_l.visible = _sub_l.text != ""
	# records
	_rec_title.text = client.course.name.to_upper(); _rec_title.add_theme_color_override("font_color", acc)
	var wr: Array = client.info.get("wr_map", [0, ""])
	var pbm: int = client.pb.map
	_rec_wr.text = "Record  %s  %s" % [fmt(wr[0]) if wr[0] > 0 else "--", wr[1]]
	_rec_best.text = "Best    %s" % (fmt(pbm) if pbm > 0 else "--")
	var swr: Array = client.stage_wr(sim.stage)
	_rec_stage.text = "Stage %d  record %s   best %s" % [sim.stage + 1, fmt(swr[0]) if swr[0] > 0 else "--", fmt(client.pb_stage(sim.stage)) if client.pb_stage(sim.stage) > 0 else "--"]
	# splits, rebuilt when a number changes
	var n := client.course.stage_count()
	var rows: Array = []
	for i in n:
		var cur := i == sim.stage and not sim.finished
		var t: int = sim.stage_times[i] if i < sim.stage_times.size() else 0
		var ref: int = client.split_ref(i)
		rows.append([i, cur, t, ref])
	var key := str(rows)
	if key != _spl_key:
		_spl_key = key
		for c in _spl.get_children(): _spl.remove_child(c); c.queue_free()
		for r: Array in rows:
			var h := UIKit.hbox(8); h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var ix := ModeUi.label(h, "%d" % (int(r[0]) + 1), 22, Color(1, 1, 1, 1.0 if r[1] else 0.6), "Display"); ix.custom_minimum_size.x = 26
			var tt := ModeUi.label(h, fmt(int(r[2])) if int(r[2]) > 0 else (fmt(int(r[3])) if int(r[3]) > 0 else ""), 20, Color.WHITE if int(r[2]) > 0 else Color(1, 1, 1, 0.5)); tt.custom_minimum_size.x = 76
			var dd := ModeUi.label(h, "", 20); dd.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; dd.custom_minimum_size.x = 76
			if int(r[2]) > 0 and int(r[3]) > 0:
				var dt := int(r[2]) - int(r[3])
				dd.text = fmt(dt, true); dd.add_theme_color_override("font_color", Color(0.45, 1.0, 0.6) if dt <= 0 else Color(1.0, 0.55, 0.5))
			_spl.add_child(h)
	if sim.stage_started and sim.stage_ticks > 300 and not d.practice and not client.spectating() and not sim.finished:
		_hint_l.text = ModeUi.hint_line([["surf_restart", "retry stage"]])   # running: the one key that matters; the rest is shown on the pad
	else:
		_hint_l.text = "\n".join([ModeUi.hint_line([["surf_restart", "retry stage"]]), "Shift+%s  restart run" % KeyNames.action("surf_restart"), ModeUi.hint_line([["surf_practice", "practice"], ["surf_ghosts", "ghosts"]]), ModeUi.hint_line([["surf_spectate", "spectate"]])])

func _draw() -> void:
	if client == null or client.driver == null: return
	var d := client.driver
	var sz := size
	var u := sz.y / 1080.0
	var acc := client.accent
	if int(Game.mode_state.get("phase", 0)) == GameMode.Phase.END: return   # the result panel stands where the readout is
	var sp := (d.speed() if not d.sim.finished else 0.0) if not client.spectating() else client.spec_speed()   # the finish stops the runner: no speed to show
	var vmax := client.course.vmax
	_draw_lines(sz, u, sp, vmax, acc)
	# speed
	var cx := sz.x * 0.5
	var base := Vector2(cx, sz.y - 235 * u)   # above the warning lines (stage times, records), which sit at the foot of the middle column
	var k := clampf(sp / vmax, 0.0, 1.0)
	var scol := Color(1, 1, 1).lerp(acc, clampf(sp / 30.0, 0.0, 1.0)).lerp(Color(1.0, 0.62, 0.3), clampf((k - 0.85) / 0.15, 0.0, 1.0))
	_text(base, "%d" % roundi(sp), _f_big, int(96 * u), scol, HORIZONTAL_ALIGNMENT_CENTER, 0)
	_text(base + Vector2(0, 26 * u), "m/s", _f_mid, int(22 * u), Color(1, 1, 1, 0.65), HORIZONTAL_ALIGNMENT_CENTER, 0)
	var bar := Rect2(cx - 190 * u, sz.y - 172 * u, 380 * u, 7 * u)
	draw_rect(bar, Color(1, 1, 1, 0.14))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * k, bar.size.y)), scol)
	var gain := _gain(sp)
	if absf(gain) > 0.4 and sp > 3.0:
		var up := gain > 0.0
		var ap := Vector2(cx + 96 * u, base.y - 28 * u)
		var pts := PackedVector2Array([ap + Vector2(0, -9 * u if up else 9 * u), ap + Vector2(-8 * u, 5 * u if up else -5 * u), ap + Vector2(8 * u, 5 * u if up else -5 * u)])
		draw_colored_polygon(pts, Color(0.45, 1.0, 0.65, 0.9) if up else Color(1.0, 0.5, 0.45, 0.9))

func _gain(sp: float) -> float:
	_speed_hist.append(sp)
	if _speed_hist.size() > 24: _speed_hist.pop_front()
	return sp - _speed_hist[0]

func _draw_lines(sz: Vector2, u: float, sp: float, vmax: float, acc: Color) -> void:
	var k := clampf((sp - 16.0) / maxf(vmax - 16.0, 1.0), 0.0, 1.0)
	if k <= 0.02 or Comfort.reduced_motion(): return   # the lines flicker 18 times a second: reduced motion has none
	var c := sz * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = int(Time.get_ticks_msec() / 55)
	var n := int(8 + 34 * k)
	for i in n:
		var a := rng.randf() * TAU
		var dir := Vector2(cos(a), sin(a) * 0.62)
		var r0 := rng.randf_range(0.62, 0.85) * sz.x * 0.5
		var len := rng.randf_range(0.05, 0.16) * sz.x * (0.5 + k)
		draw_line(c + dir * r0, c + dir * (r0 + len), Color(acc.r, acc.g, acc.b, 0.05 + 0.22 * k * rng.randf()), maxf(1.5 * u, 1.0))
