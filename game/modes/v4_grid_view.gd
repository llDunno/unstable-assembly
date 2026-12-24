class_name V4GridView
extends Node3D
## Client side of the electric variants (Last Stand "Keep The Lights On", Turncoat "The Base Turns On You"): a small grid panel (generator, lamps lit, cables whole), a marker and a hold-E bar at every cut cable,
## an amber spark over every cable chewer and a hint to use the flashlight while the bunker is dark. Reads state.ls.grid; draws nothing without it.
var mode: Node
var _root: Control
var _scr: GameScreen
var _panel: PanelContainer
var _head: Label
var _lines: Label
var _dark_hint: Label
var _bar: ProgressBar
var _gaps := {}        ## cable index -> Label3D
var _marks := {}       ## npc id -> Label3D
var _grid := {}
var _hold := 0.0
var _dim := 0.0        ## the sky's own light follows the lamps: eased towards grid.dark so a cut cable is seen in the whole room, not only as a lamp

func _ready() -> void:
	name = "V4GridView"
	if PUtil.no_visuals(): return
	_root = PUtil.ui_layer(self)
	_scr = GameScreen.current
	if _scr == null: _scr = GameScreen.new(); _root.add_child(_scr)   # no interface (a headless test): a private screen
	_panel = UIKit.panel("Hud"); _panel.mouse_filter = Control.MOUSE_FILTER_IGNORE; _panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	_scr.adopt("right", _panel)   # the right rail, under the kill feed, not a fixed corner
	var v := UIKit.vbox(4); _panel.add_child(v)
	_head = UIKit.label("", 22, BYTheme.AMBER, "Display"); v.add_child(_head)
	_lines = UIKit.label("", 18); v.add_child(_lines)
	_bar = ProgressBar.new(); _bar.custom_minimum_size = Vector2(240, 14); _bar.show_percentage = false; _bar.max_value = 1.0; _bar.visible = false
	v.add_child(_bar)
	_dark_hint = UIKit.label("", 22, BYTheme.AMBER, "OutlinedBody"); _dark_hint.visible = false
	_scr.adopt("warn", _dark_hint)
	_panel.visible = false
	Net.on_client(V4Msg.GRID, _cl_grid)
	Game.mode_state_changed.connect(_on_state)
	if not Game.mode_state.is_empty(): _on_state(Game.mode_state)

func _exit_tree() -> void:
	Net.on_client(V4Msg.GRID, func(_d: Array): pass)
	for c: Control in [_panel, _dark_hint]: if c != null and is_instance_valid(c): c.queue_free()
	_set_dim(0.0)   # give the room its light back

func _set_dim(f: float) -> void:
	if mode == null or not is_instance_valid(mode.world) or not mode.world.is_inside_tree(): return
	var g := mode.world.get_node_or_null("Gfx") as GfxEnv
	if g != null: g.set_dim(f)

func _cl_grid(d: Array) -> void:
	if Net.is_server() or mode == null or mode.world == null or d[0] != mode.world.session: return
	Sfx.play("break" if d[1] == "cut" else "coin", d[2], -4.0)

func _on_state(s: Dictionary) -> void:
	_grid = (s.get("ls", s.get("tc", {})) as Dictionary).get("grid", {})
	if _panel == null: return
	_panel.visible = not _grid.is_empty()
	if _grid.is_empty(): return
	_head.text = "GRID  %s" % ("generator on" if _grid.gen else "generator off")
	_head.add_theme_color_override("font_color", BYTheme.AMBER if _grid.gen else Color(0.75, 0.4, 0.35))
	_lines.text = "Lamps %d / %d\nCables %d / %d" % [_grid.lamps, _grid.lamps_total, _grid.cables, _grid.cables_total]
	var live := {}
	for g: Array in _grid.gaps:
		live[g[0]] = true
		if not _gaps.has(g[0]):
			var l := Label3D.new(); l.text = "CABLE CUT\nhold %s" % KeyNames.action("use"); l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.pixel_size = 0.0055; l.font_size = 64
			l.modulate = Color(1.0, 0.7, 0.25); l.outline_size = 14; l.no_depth_test = true; l.position = (g[1] as Vector3) - Vector3(0, 0.5, 0)
			l.add_child(_mark(Marks.Kind.USABLE, 0.62)); add_child(l); _gaps[g[0]] = l   # a cut to mend: usable, an open ring
	for k: int in _gaps.keys():
		if not live.has(k): _gaps[k].queue_free(); _gaps.erase(k)
	var seen := {}
	for nid: int in _grid.chewers:
		seen[nid] = true
		if _marks.has(nid): continue
		var v: Node3D = mode.world.npcs._views.get(nid) if mode != null and mode.world != null else null
		if v == null: continue
		var m := Label3D.new(); m.text = "CHEWER"; m.billboard = BaseMaterial3D.BILLBOARD_ENABLED; m.pixel_size = 0.005; m.font_size = 56
		m.modulate = Color(1.0, 0.65, 0.2); m.outline_size = 12; m.position = Vector3(0, 2.25, 0); m.no_depth_test = true
		m.add_child(_mark(Marks.Kind.DANGER, 0.42)); v.add_child(m); _marks[nid] = m   # a chewer is a danger: a triangle
	for nid: int in _marks.keys():
		if not seen.has(nid):
			if is_instance_valid(_marks[nid]): _marks[nid].queue_free()
			_marks.erase(nid)
	_dark_hint.text = YardPrompts.keys("It is dark: {flashlight} switches your flashlight on") if float(_grid.dark) > 0.55 and _grid.gen else ""
	_dark_hint.visible = _dark_hint.text != ""

## A mark above a label (a child of it), drawn through walls like the label.
func _mark(kind: int, up: float) -> Sprite3D:
	var s := Sprite3D.new(); s.texture = Marks.texture(kind); s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.pixel_size = 0.0055; s.position = Vector3(0, up, 0); s.no_depth_test = true; s.render_priority = 10
	return s

func _process(dt: float) -> void:
	var want := float(_grid.get("dark", 0.0))
	if not is_equal_approx(_dim, want):
		_dim = move_toward(_dim, want, dt * 0.8); _set_dim(_dim)
	if _bar == null or _grid.is_empty(): return
	var me := Game.me()
	var near := false
	if me != null:
		for g: Array in _grid.gaps:
			if (g[1] as Vector3).distance_to(me.position + Vector3.UP * 1.4) < V4Grid.REPAIR_REACH: near = true
	var holding := Input.is_action_pressed("use") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	_hold = (_hold + dt) if near and holding else maxf(0.0, _hold - dt * 2.0)
	_bar.visible = near
	_bar.value = clampf(_hold / V4Grid.REPAIR_S, 0.0, 1.0)
	if near and not holding: _lines.text = YardPrompts.keys("Hold {use} at the cut to mend it") + "\nLamps %d / %d   Cables %d / %d" % [_grid.lamps, _grid.lamps_total, _grid.cables, _grid.cables_total]
