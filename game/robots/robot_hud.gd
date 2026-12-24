class_name RobotHud
extends CanvasLayer
## OWNER P3, slots by m2. Client: the league board under the banner (the score slot of ui/screen.gd). During the fight the two names and the
## clock; at all times a small bracket of the class that is on (who met whom, who went through) in the right rail.
var mode: RoundMode
var _root: Control
var _top: PanelContainer
var _top_label: Label
var _sub_label: Label
var _board: PanelContainer
var _board_text: RichTextLabel
var _s := {}
var _at := 0
var _mark: Control        ## the screen of your garage, over the world while you build: where to press the use key to enter the robot
var _f: Font

func _init() -> void:
	layer = 8

func _ready() -> void:
	_root = Control.new(); _root.theme = BYTheme.build(); UIKit.full_rect(_root); _root.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_root)
	_f = load(BYTheme.FONT_BODY_BOLD)
	_mark = Control.new(); UIKit.full_rect(_mark); _mark.mouse_filter = Control.MOUSE_FILTER_IGNORE; _mark.draw.connect(_draw_terminal); _root.add_child(_mark)
	_top = UIKit.panel("Hud")
	var v := UIKit.vbox(2); _top.add_child(v)
	_top_label = UIKit.label("", 26, BYTheme.TEXT, "Display"); _top_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub_label = UIKit.label("", 18, BYTheme.MUTED); _sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_top_label); v.add_child(_sub_label)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE; _top.visible = false
	if not ModeUi.place(self, "score", _top): _root.add_child(_top)
	_board = UIKit.panel("Hud")
	_board.custom_minimum_size = Vector2(280, 0); _board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board_text = RichTextLabel.new(); _board_text.fit_content = true; _board_text.bbcode_enabled = true; _board_text.scroll_active = false
	_board_text.custom_minimum_size = Vector2(260, 0); _board_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board_text.add_theme_font_size_override("normal_font_size", 18); _board_text.add_theme_font_size_override("bold_font_size", 18)
	_board.add_child(_board_text); _board.visible = false
	if ModeUi.place(self, "right", _board): _board.size_flags_horizontal = Control.SIZE_SHRINK_END
	else: _root.add_child(_board)
	if not Game.mode_state.is_empty(): update_state(Game.mode_state)

func update_state(s: Dictionary) -> void:
	_s = s.get("robots", {}); _at = Time.get_ticks_msec()
	if _root == null: return
	_refresh()

func _process(_dt: float) -> void:
	if _root != null and _top.visible: _refresh_clock()
	if _mark != null:
		_mark.visible = int(Game.mode_state.get("phase", 0)) == GameMode.Phase.BUILD
		if _mark.visible: _mark.queue_redraw()

## The usable ring over the screen of YOUR garage (the server sends each player their bay in the state; a watcher without one gets no mark), with the key as it is bound.
## Once your robot is entered the words change to "change your entry" (the same screen withdraws it).
func _draw_terminal() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	var pp := cam.global_position
	if pp.z < RobotArena.BAY_Z0 - 4.0 or pp.z > RobotArena.BAY_Z1 + 1.0: return
	var bays: Dictionary = _s.get("bays", {})
	if not bays.has(Net.my_id()): return
	var at := RobotArena.terminal_xf(int(bays[Net.my_id()])).origin + Vector3(0, 1.7, 0)
	var u := _mark.size.y / 1080.0
	var sz := _mark.size
	var pos := cam.unproject_position(at)
	# behind you (the garage starts with the screen at your back) or off the edge: the mark sits low at the side it is on
	if cam.is_position_behind(at) or pos.x < 60 or pos.x > sz.x - 60 or pos.y < 160 * u or pos.y > sz.y - 160 * u:
		var right := cam.global_transform.basis.x.dot(at - cam.global_position) > 0.0
		pos = Vector2(sz.x - 220 * u if right else 220 * u, sz.y * 0.66)
	Marks.draw(_mark, Marks.Kind.USABLE, pos, 14.0 * u)
	var t := "%s  %s" % [KeyNames.action("use"), "change your entry" if Net.my_id() in (_s.get("owners", []) as Array) else "enter your robot"]
	var fs := int(24 * u)
	var p := pos + Vector2(-_f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5, 40 * u)
	var tw := _f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_mark.draw_rect(Rect2(p + Vector2(-10, -fs), Vector2(tw + 20, fs * 1.4)), Marks.BACK)   # a plate behind the words: the garage walls are white
	_mark.draw_string(_f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Marks.color(Marks.Kind.USABLE))

func _name_of(id: int) -> String:
	if id == -1: return "bye"
	if id < 0: return "?"
	return str((_s.get("entries", {}) as Dictionary).get(id, ["?"])[0])

func _refresh() -> void:
	var sub := str(_s.get("sub", ""))
	var phase: int = int(Game.mode_state.get("phase", 0))
	_top.visible = phase == GameMode.Phase.PLAY and sub != "" and sub != "done"
	_board.visible = phase == GameMode.Phase.PLAY and not (_s.get("pools", []) as Array).is_empty()
	if not _top.visible and not _board.visible: return
	var cur: Array = _s.get("cur", [-1, -1])
	_top_label.text = "%s  vs  %s" % [_name_of(int(cur[0])), _name_of(int(cur[1]))]
	_refresh_clock()
	var lines := ""
	var ents: Dictionary = _s.get("entries", {})
	for pl: Dictionary in _s.get("pools", []):
		lines += "[b]%s[/b]\n" % pl.name
		var rounds: Array = pl.rounds
		for r in rounds.size():
			for m: Array in rounds[r]:
				if m[0] == -1 and m[1] == -1: continue
				var a := _name_of(int(m[0])); var b := _name_of(int(m[1]))
				if m[0] == -2: a = "..."
				if m[1] == -2: b = "..."
				if m[0] == -1 or m[1] == -1: continue
				var line := "%s  v  %s" % [a, b]
				if m[2] >= 0: line = "[color=#8fb573]%s[/color]  [color=#8d9096](%s)[/color]" % [_name_of(int(m[2])), line]
				elif int(m[0]) == int(cur[0]) and int(m[1]) == int(cur[1]): line = "[color=#f2a33a]%s[/color]" % line
				lines += "  " + line + "\n"
		lines += "\n"
	_board_text.text = lines.strip_edges()

func _refresh_clock() -> void:
	var sub := str(_s.get("sub", ""))
	var left := maxf(0.0, float(_s.get("t", 0.0)) - float(Time.get_ticks_msec() - _at) / 1000.0)
	var banner := str(_s.get("banner", ""))
	match sub:
		"intro": _sub_label.text = "%s   starting in %d" % [banner, ceili(left)]
		"fight": _sub_label.text = "%s   %s" % [banner, UIKit.time_text(left)]
		"result":
			var last: Dictionary = _s.get("last", {})
			_sub_label.text = "%s wins: %s" % [last.get("winner", "?"), last.get("reason", "")]
		_: _sub_label.text = banner
