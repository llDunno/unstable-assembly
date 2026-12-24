class_name FloodHud
extends CanvasLayer
## Team P2. The flood screen: stage pips and the next rise under the banner, the crews with their living members (yours highlighted, each
## with its own shape as well as its colour), raft points while building, a gauge of the sea against the map on the right and an air bar
## while the head is under water. Everything sits in a slot of the screen (ui/screen.gd), so nothing can lie over the banner, the
## announcements or the hotbar. Reads FloodMode.cs (the mode state). No input: nothing here needs a click.
var mode: FloodMode
var _root: Control
var _scr: GameScreen
var _adopted: Array[Control] = []
var _stage_box: PanelContainer
var _pips: Pips
var _stage_line: Label
var _crew_box: PanelContainer
var _crew_col: VBoxContainer
var _crew_sig := ""
var _raft_box: VBoxContainer
var _raft_label: Label
var _raft_bar: ProgressBar
var _gauge: Gauge
var _air_box: PanelContainer
var _air_label: Label
var _air_bar: ProgressBar
var _air := 0.0
var _level := 0.0
var _card_sig := ""

var _top: Control                 ## the three slot controls under the names the layout test looks for
var _crews: Control
var _gauge_c: Control

func _ready() -> void:
	layer = 9
	_root = Control.new(); UIKit.full_rect(_root); _root.mouse_filter = Control.MOUSE_FILTER_IGNORE; _root.theme = BYTheme.build(); add_child(_root)

## The pieces go into the slots of the real GameScreen as soon as it exists: the world is built while the interface is still loading, so a
## screen made here would be a private one that nothing else knows (the hotbar and the banner would not push against it).
## With no interface at all (a headless test) there is nothing to draw on and nothing is built.
func _build() -> void:
	_scr = GameScreen.current
	_stage_box = UIKit.panel("Hud"); _stage_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sv := UIKit.vbox(4); sv.mouse_filter = Control.MOUSE_FILTER_IGNORE; _stage_box.add_child(sv)
	_pips = Pips.new(); _pips.custom_minimum_size = Vector2(120, 14); _pips.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; sv.add_child(_pips)
	_stage_line = UIKit.label("", 24, Color.WHITE, "Display"); _stage_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _stage_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sv.add_child(_stage_line)
	_put("score", _stage_box)
	_crew_box = UIKit.panel("Hud"); _crew_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cv := UIKit.vbox(4); cv.mouse_filter = Control.MOUSE_FILTER_IGNORE; _crew_box.add_child(cv)
	cv.add_child(UIKit.caps("Crews"))
	_crew_col = UIKit.vbox(3); _crew_col.mouse_filter = Control.MOUSE_FILTER_IGNORE; cv.add_child(_crew_col)
	_raft_box = UIKit.vbox(2); _raft_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raft_label = UIKit.label("", 20, Color.WHITE); _raft_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raft_bar = ProgressBar.new(); _raft_bar.show_percentage = false; _raft_bar.custom_minimum_size = Vector2(240, 12); _raft_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raft_box.add_child(_raft_label); _raft_box.add_child(_raft_bar); cv.add_child(_raft_box)
	_put("left", _crew_box)
	_gauge = Gauge.new(); _gauge.hud = self; _gauge.custom_minimum_size = Vector2(70, 340); _gauge.size_flags_horizontal = Control.SIZE_SHRINK_END; _put("right", _gauge)
	_air_box = UIKit.panel("Hud"); _air_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; _air_box.visible = false
	var av := UIKit.vbox(3); av.mouse_filter = Control.MOUSE_FILTER_IGNORE; _air_box.add_child(av)
	_air_label = UIKit.label("AIR", 24, Color.WHITE, "Display"); _air_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _air_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_air_bar = ProgressBar.new(); _air_bar.show_percentage = false; _air_bar.custom_minimum_size = Vector2(260, 14); _air_bar.max_value = 1.0; _air_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	av.add_child(_air_label); av.add_child(_air_bar); _put("warn", _air_box)
	_top = _stage_box; _crews = _crew_box; _gauge_c = _gauge

func _put(slot_name: String, c: Control) -> void:
	_scr.adopt(slot_name, c); _adopted.append(c)

func _exit_tree() -> void:
	for c in _adopted: if is_instance_valid(c): c.queue_free()

func _process(dt: float) -> void:
	if _top == null:
		if GameScreen.current == null: return
		_build()
	var lc: LocalController = mode.world.players.local if mode.world != null and mode.world.players != null else null
	var under := lc != null and lc.alive and lc.underwater
	_air = _air + dt if under else maxf(0.0, _air - dt * 4.0)
	if mode.sea != null: _level = move_toward(_level, float(mode.sea.level), dt * 3.0) if absf(_level - mode.sea.level) < 6.0 else float(mode.sea.level)
	var s := mode.cs
	var on := Game.me() != null and not s.is_empty()
	var phase_now := int(Game.mode_state.get("phase", 0))
	for c in [_stage_box, _crew_box, _gauge]: (c as Control).visible = on
	_stage_box.visible = on and phase_now != GameMode.Phase.END   # the end panel says it is over
	if not on: _air_box.visible = false; return
	var phase := int(Game.mode_state.get("phase", 0))
	var stages := int(s.stages)
	_pips.stages = stages; _pips.done = int(s.stage); _pips.custom_minimum_size.x = stages * 26.0 + 8.0; _pips.queue_redraw()
	var line := "Building" if phase <= GameMode.Phase.BUILD else ("Flood over" if phase == GameMode.Phase.END else "")
	if phase == GameMode.Phase.PLAY:
		var rising := int(s.target) > int(s.sea)
		var left := maxf(0.0, float(s.next) - (Time.get_ticks_msec() / 1000.0 - mode.cs_at))
		line = "The sea is rising" if rising else ("Next rise in %d s" % ceili(left) if int(s.stage) < stages else "Final stand")
	_stage_line.text = "%s    +%d m" % [line, maxi(0, int(s.sea) - int(s.start))]
	if phase == GameMode.Phase.BUILD and Quality.level() >= 1: _stage_line.text = "The sea will reach the amber line"   # the tide-line (SeaLevel.mark_level) is on the map; "+0 m" would say nothing yet
	_scr.fit(_stage_line)
	var left_s := maxf(0.0, float(s.next) - (Time.get_ticks_msec() / 1000.0 - mode.cs_at)) if phase == GameMode.Phase.PLAY and int(s.stage) < stages and int(s.target) <= int(s.sea) else 99.0
	_stage_line.add_theme_color_override("font_color", Color.WHITE if left_s > 10.0 else (Color(1.0, 0.8, 0.35) if left_s > 5.0 else Color(1.0, 0.5, 0.35)))   # the next rise gets louder as it nears
	if mode.sea != null:   # the tide-line of the coming level: while building, before the first rise, and in the last 10 s before each rise
		var idle := phase == GameMode.Phase.PLAY and int(s.stage) < stages and int(s.target) <= int(s.sea)
		mode.sea.mark_level = int(s.sea) + FloodMode.RISE if phase == GameMode.Phase.BUILD or (idle and (int(s.stage) == 0 or left_s <= 10.0)) else 0
	_build_card(phase, s)
	_sea_warning(lc, phase, s)
	_fill_crews(s, phase)
	_gauge.queue_redraw()
	# air: a bar that runs out, red as it does (the word changes too: AIR, then DROWNING)
	var left_air := clampf(1.0 - _air / FloodMode.AIR_SECONDS, 0.0, 1.0)
	_air_box.visible = _air > 0.3
	_air_bar.value = left_air
	_air_bar.modulate = Color(0.45, 0.8, 1.0).lerp(BYTheme.RED, 1.0 - left_air)
	_air_label.text = "AIR" if left_air > 0.0 else "DROWNING"

## While building: what to do, in three lines with the shared marks (the banner's long objective gives way to it).
func _build_card(phase: int, s: Dictionary) -> void:
	var sig := "%d|%s" % [phase, str(Game.me() != null and mode.crew_of_peer(Game.me().id) >= 0)]
	if sig == _card_sig: return
	_card_sig = sig
	if phase > GameMode.Phase.BUILD or mode.crew_of_peer(Game.me().id) < 0: _scr.card_clear("flood"); return
	_scr.card("flood", "BUILD A RAFT", [[YardPrompts.keys("{spawn_menu} spawns wood and barrels"), Marks.Kind.GOAL], ["Weld the parts together, then stand on it", Marks.Kind.GOAL], ["Wood floats, metal sinks", Marks.Kind.DANGER]])

## The sea at your feet, in words: close to the water and in it (the air bar already covers the head under water).
func _sea_warning(lc: LocalController, phase: int, s: Dictionary) -> void:
	var say := ""
	if lc != null and lc.alive and phase == GameMode.Phase.PLAY and not lc.underwater:
		var feet := lc.global_position.y
		var chest: bool = mode.world.voxels.is_fluid(Vector3i((lc.global_position + Vector3.UP * 0.9).floor()))
		if chest: say = "Cold water wears you down: climb onto a raft"
		elif int(s.stage) >= FloodMode.LAND_STAGE and lc.seat == null and mode.dry_at(lc.global_position): say = "The storm strikes dry land: get onto a raft"
		elif float(s.sea) >= feet - 0.6 and float(s.sea) <= feet + 0.2: say = "The sea is at your feet: get onto your raft"
	if say == "": _scr.warn_clear("sea")
	else: _scr.warn("sea", say, 0.0, Color(1.0, 0.8, 0.35), Marks.Kind.DANGER)

func _fill_crews(s: Dictionary, phase: int) -> void:
	var my_crew := mode.crew_of_peer(Game.me().id)
	var sig := str(s.crews) + "|" + str(my_crew)
	if sig != _crew_sig:
		_crew_sig = sig
		for c in _crew_col.get_children(): c.queue_free()
		for c: Array in s.crews:
			if int(c[1]) == 0: continue
			var col := FloodCrews.color(int(c[0]))
			var mine := int(c[0]) == my_crew
			var row := UIKit.hbox(8); row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(Marks.team_icon(int(c[0]) + 1, col, 22))   # a shape of its own as well as the colour
			var l := UIKit.label("%s   %d / %d%s" % [FloodCrews.NAMES[int(c[0])], int(c[2]), int(c[1]), "   (you)" if mine else ""], 24, GameScreen.legible(col) if mine else BYTheme.TEXT, "Display")
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE; row.add_child(l); _crew_col.add_child(row)
	# raft points while building
	_raft_box.visible = false
	if my_crew >= 0 and phase <= GameMode.Phase.BUILD:
		for c: Array in s.crews:
			if int(c[0]) != my_crew: continue
			var spent := int(c[3]); var cap := maxi(1, int(c[4]))
			_raft_box.visible = true
			_raft_label.text = "Raft points %d / %d" % [cap - spent, cap]
			_raft_bar.max_value = cap; _raft_bar.value = cap - spent
			_raft_bar.modulate = FloodCrews.color(my_crew)

## The stage pips: filled for every rise that has happened.
class Pips extends Control:
	var stages := 0
	var done := 0
	func _draw() -> void:
		for i in stages:
			var r := Rect2(4.0 + i * 26.0, 2.0, 18.0, size.y - 4.0)
			draw_rect(r, Color(0.45, 0.8, 1.0) if i < done else Color(1, 1, 1, 0.2))

## A vertical gauge: the sea against the heights of the map, a marker for where you stand, ticks for the stages.
class Gauge extends Control:
	var hud: FloodHud
	func _draw() -> void:
		var s := hud.mode.cs
		if s.is_empty(): return
		var font := get_theme_font("font", "Label")
		var water := Color(0.45, 0.8, 1.0)
		var top := 30.0; var h := size.y - 40.0; var x := size.x - 30.0
		draw_rect(Rect2(x - 4, top - 4, 22, h + 8), Color(0.07, 0.08, 0.1, 0.85))
		draw_rect(Rect2(x, top, 14, h), Color(0, 0, 0, 0.45))
		var lo := float(s.start); var hi := float(s["final"])
		var f := clampf((hud._level - lo) / maxf(hi - lo, 0.01), 0.0, 1.0)
		draw_rect(Rect2(x, top + h * (1.0 - f), 14, h * f), Color(water, 0.9))
		for i in int(s.stages) + 1: draw_rect(Rect2(x - 4, top + h * (1.0 - float(i) / float(s.stages)), 22, 1.5), Color(1, 1, 1, 0.45))
		if int(s.stage) < int(s.stages): draw_rect(Rect2(x - 8, top + h * (1.0 - float(int(s.stage) + 1) / float(s.stages)) - 1.0, 30, 3.0), Color(1.0, 0.8, 0.35))   # the next rise
		var lc: LocalController = hud.mode.world.players.local if hud.mode.world != null and hud.mode.world.players != null else null
		if Game.me() != null and lc != null:
			var pf := clampf((lc.global_position.y - lo) / maxf(hi - lo, 0.01), 0.0, 1.0)
			var at := Vector2(x - 8, top + h * (1.0 - pf))   # an arrow pointing at the gauge from the left: "you are here"
			draw_colored_polygon(PackedVector2Array([at + Vector2(8, 0), at + Vector2(-6, -6), at + Vector2(-6, 6)]), Color(1, 0.85, 0.35))
		var w := font.get_string_size("SEA", HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		draw_string_outline(font, Vector2(x + 7 - w * 0.5, 20), "SEA", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 5, Color(0, 0, 0, 0.9))
		draw_string(font, Vector2(x + 7 - w * 0.5, 20), "SEA", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, water)
