class_name MlClient
extends Node3D
## Client side of Millrace: the Lighthouse beam once phase 5 is done, a pulsing outline on the starter vein while the first drill is missing, and
## the window of the orders board (E on the board): the Lighthouse goals with a Deliver button, the three orders, the marks and the survey.
## Every control is a button, so the window works by tap.
var mode: RoundMode
var info := {}
var _ml := {}
var _beam: Node3D
var _spin := 0.0
var _hint: MeshInstance3D
var _lh_mark: Node3D     ## the goal mark over the Lighthouse until its beam is lit
var _vein_mark: Node3D   ## the goal mark over the starter vein while the first drill is missing
var _board_mark: Node3D  ## "usable" rings over the orders board and the first depot beside the spawn: near them, until the board was opened once
var _depot_mark: Node3D
var _board_seen := false
var _t := 0.0
var _panel: CanvasLayer
var _body: VBoxContainer
var _prev_mouse := Input.MOUSE_MODE_CAPTURED
var _pt := 0.0

func _ready() -> void:
	Net.on_client(FMsg.BOARD, _on_board)

## The `ml` part of the mode state.
func apply(ml: Dictionary) -> void:
	_ml = ml
	var map: MapDef = mode.world.map
	if int(ml.get("phase", 0)) >= 5 and _beam == null and map.has_method("lamp_pos"): _make_beam(map.lamp_pos())
	if _beam != null: _beam.visible = int(ml.get("phase", 0)) >= 5
	if map.has_method("lamp_pos"):
		if _lh_mark == null: _lh_mark = _mark("Lighthouse", map.lamp_pos() - Vector3(0, 8.0, 0))   # halfway up: in view from the whole clearing, the top is off the screen from close
		_lh_mark.visible = int(ml.get("phase", 0)) < 5
	if _board_mark == null and not map.points("board").is_empty():
		_board_mark = _mark("Orders board", (map.points("board")[0] as Vector3) + Vector3(0, 2.1, 0), Marks.Kind.USABLE)
		_depot_mark = _mark("Depot", (map.points("depot")[0] as Vector3) + Vector3(0, 2.1, 0), Marks.Kind.USABLE)
	var want := bool(ml.get("hint", false)) and not map.points("starter_vein").is_empty()
	if want and _vein_mark == null: _vein_mark = _mark("Drill goes here", (map.points("starter_vein")[0] as Vector3) + Vector3(0, 3.5, 0))
	if _vein_mark != null: _vein_mark.visible = want
	if want and _hint == null:
		_hint = MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(10, 0.1, 9)
		var m := StandardMaterial3D.new(); m.albedo_color = Color(1.0, 0.85, 0.3, 0.3); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_hint.mesh = bm; _hint.material_override = m; _hint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var p: Vector3 = map.points("starter_vein")[0]
		_hint.position = Vector3(p.x, p.y + 0.12, p.z)
		add_child(_hint)
	elif not want and _hint != null:
		_hint.queue_free(); _hint = null

## A mark in the world: the shape of the Marks language (a goal is a diamond, a usable thing a ring: not only colour) with its words under it, the same size on screen at any distance.
func _mark(text: String, at: Vector3, kind := Marks.Kind.GOAL) -> Node3D:
	var n := Node3D.new(); n.position = at
	var s := Sprite3D.new()
	s.texture = Marks.texture(kind); s.billboard = BaseMaterial3D.BILLBOARD_ENABLED; s.fixed_size = true; s.pixel_size = 0.0011
	s.no_depth_test = true; s.shaded = false; s.render_priority = 9
	n.add_child(s)
	var l := PUtil.marker(text, Color(1.0, 0.93, 0.62) if kind == Marks.Kind.GOAL else Marks.COLORS[kind], 0.036)
	l.font = BYTheme.font(BYTheme.FONT_COND_BOLD); l.offset = Vector2(0, -60); l.outline_size = 22; l.outline_modulate = Color(0.05, 0.04, 0.03, 1.0)
	n.add_child(l)
	add_child(n)
	return n

func _make_beam(at: Vector3) -> void:
	_beam = MlBeam.make(at)
	add_child(_beam)

func _process(dt: float) -> void:
	_t += dt
	if _beam != null and _beam.visible:
		_spin += dt * 0.7; _beam.rotation.y = _spin
	var me: Node3D = mode.world.players.local if mode != null and mode.world != null and mode.world.players != null else null
	for m: Node3D in [_board_mark, _depot_mark]:
		if m != null: m.visible = not _board_seen and me != null and me.global_position.distance_to(m.global_position) < 16.0
	if _hint != null:
		(_hint.material_override as StandardMaterial3D).albedo_color.a = 0.18 + 0.16 * (0.5 + 0.5 * sin(_t * 3.0))
	if _panel != null and _panel.visible:
		_pt += dt
		if _pt >= 1.0:
			_pt = 0.0; Net.to_server(FMsg.BOARD_ACT, ["refresh", ""])

# --- the board window ---------------------------------------------------------------------------------------------------------------

func _on_board(d: Array) -> void:
	if d[0] != mode.world.session: return
	info = d[1]
	_board_seen = true   # the rings have done their job
	if _panel == null: _build()
	_fill()

func _build() -> void:
	_panel = CanvasLayer.new(); _panel.layer = 65; _panel.visible = false
	var root := Control.new(); root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); root.theme = BYTheme.build(); _panel.add_child(root)
	var dim := ColorRect.new(); dim.color = Color(0, 0, 0, 0.4); dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); root.add_child(dim)
	var pc := PanelContainer.new()
	pc.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pc.custom_minimum_size = Vector2(520, 0)
	pc.grow_horizontal = Control.GROW_DIRECTION_BOTH; pc.grow_vertical = Control.GROW_DIRECTION_BOTH
	var sb := StyleBoxFlat.new(); sb.bg_color = BYTheme.PANEL; sb.set_corner_radius_all(BYTheme.R); sb.set_content_margin_all(16)
	sb.border_color = BYTheme.EDGE; sb.set_border_width_all(1)
	pc.add_theme_stylebox_override("panel", sb)
	root.add_child(pc)
	_body = VBoxContainer.new(); _body.add_theme_constant_override("separation", 8); pc.add_child(_body)
	add_child(_panel)

func close() -> void:
	if _panel == null or not _panel.visible: return
	_panel.visible = false
	Engine.set_meta("ui_modal", false)
	Input.mouse_mode = _prev_mouse if _prev_mouse != Input.MOUSE_MODE_VISIBLE else Input.MOUSE_MODE_CAPTURED
	Net.to_server(FMsg.BOARD_ACT, ["close", ""])

func _input(event: InputEvent) -> void:
	if _panel == null or not _panel.visible: return
	if event.is_action_pressed("menu") or event.is_action_pressed("use"):   # actions, not keys: the same on a phone
		close(); get_viewport().set_input_as_handled()

func _act(action: String, arg: String) -> void:
	Net.to_server(FMsg.BOARD_ACT, [action, arg])

func _fill() -> void:
	if not _panel.visible:
		_prev_mouse = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Engine.set_meta("ui_modal", true)
		_panel.visible = true
	for c in _body.get_children(): c.queue_free()
	_body.add_child(UIKit.heading("Lighthouse and orders"))
	_body.add_child(UIKit.muted("Tier %d     Marks: %d" % [int(info.tier), int(info.marks)]))
	if bool(info.won):
		_body.add_child(UIKit.label("The beam is lit (after %d min). The factory goes on: fill orders for marks." % int(info.won_min), 17, Color(1.0, 0.9, 0.45)))
	else:
		_body.add_child(UIKit.caps("Phase %d of %d: %s" % [int(info.phase) + 1, int(info.phases), str(info.name)]))
		var any := false
		for g: Array in info.goods:
			var r := UIKit.hbox(8)
			var l := UIKit.label("%s   %d / %d   (depots hold %d)" % [FactoryItems.name_of(str(g[0])), int(g[1]), int(g[2]), int(g[3])], 17)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; r.add_child(l)
			var pb := ProgressBar.new(); pb.max_value = float(g[2]); pb.value = float(g[1]); pb.custom_minimum_size = Vector2(120, 14); pb.show_percentage = false
			pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER; r.add_child(pb)
			_body.add_child(r)
			if int(g[3]) > 0 and int(g[1]) < int(g[2]): any = true
		_body.add_child(UIKit.muted("Done: %s" % str(info.unlocks)))
		var b := UIKit.button("Deliver from the depots", "Primary", func() -> void: _act("deliver", ""))
		b.disabled = not any
		_body.add_child(b)
	_body.add_child(UIKit.caps("Orders"))
	for o: Array in info.orders:
		var r2 := UIKit.hbox(8)
		var mins := int(o[4]) / 60
		var l2 := UIKit.label("%s   %d / %d   %d marks   %d min left" % [FactoryItems.name_of(str(o[1])), int(o[2]), int(o[3]), int(o[5]), mins], 17)
		l2.size_flags_horizontal = Control.SIZE_EXPAND_FILL; r2.add_child(l2)
		var ob := UIKit.button("Deliver", "Chip", func() -> void: _act("order", str(o[0])))
		ob.disabled = int(o[6]) <= 0
		r2.add_child(ob)
		_body.add_child(r2)
	if info.orders.is_empty(): _body.add_child(UIKit.muted("No orders right now"))
	else: _body.add_child(UIKit.muted("An order that runs out still pays for what was delivered."))
	var sv := UIKit.button("Deep vein survey (%d marks)" % int(info.survey), "", func() -> void: _act("survey", ""))
	sv.disabled = int(info.marks) < int(info.survey)
	_body.add_child(sv)
	for rv: Array in info.revealed: _body.add_child(UIKit.muted("Deep %s vein: x %d, z %d" % [FactoryItems.name_of(str(rv[2])).to_lower(), int(rv[0]), int(rv[1])]))
	_body.add_child(UIKit.button("Close", "", close))
