class_name ForgeUi
extends RefCounted
## Builds the panels of the editor: top bar, tool palette, feature tree, properties, variables, sketch tools, Make it real.
## Every button calls a ForgeEditor.act_* method; nothing here changes a model on its own.
const W_LEFT := 236
const W_RIGHT := 336
const FS := 16
const PRIM_NAMES := {"box": "Box", "cylinder": "Cylinder", "cone": "Cone", "sphere": "Sphere", "torus": "Torus", "wedge": "Wedge"}
const SNAP_NAMES := ["1 cm", "5 cm", "25 cm"]

var ed: ForgeEditor
var root: Control
var top: PanelContainer
var left: PanelContainer
var right: PanelContainer
var bottom: PanelContainer
var status: Label
var left_box: VBoxContainer
var right_box: VBoxContainer
var name_label: Label
var mode_clay: Button
var mode_work: Button
var undo_btn: Button
var redo_btn: Button
var real_btn: Button
var wear_btn: Button
var guide_opt: OptionButton
var toast: Label
var dialog: PanelContainer
var _toast_t := 0.0
var _rebuild_pending := false
var _tree_sel_row := {}
var _timeline: HSlider
var _name_edit: LineEdit
var _real_name: LineEdit
var _real_spawn: CheckBox

func build(editor: ForgeEditor) -> void:
	ed = editor
	root = editor
	root.theme = BYTheme.build()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_PASS
	top = _bar(); right = _side(false); left = _side(true); bottom = _bar()
	_build_top();
	left_box = _scroll_box(left); right_box = _scroll_box(right)
	status = Label.new(); status.add_theme_font_size_override("font_size", FS); status.theme_type_variation = "OutlinedBody"
	status.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM); status.grow_horizontal = Control.GROW_DIRECTION_BOTH; status.grow_vertical = Control.GROW_DIRECTION_BEGIN
	status.offset_bottom = -78; status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(status)
	toast = Label.new(); toast.add_theme_font_size_override("font_size", 19); toast.theme_type_variation = "Outlined"
	toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP); toast.grow_horizontal = Control.GROW_DIRECTION_BOTH; toast.offset_top = 66; toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toast)
	_build_bottom()
	ed.changed.connect(_on_changed)
	ed.mgr.note.connect(show_toast)

func _style(color: Color, border := true) -> StyleBoxFlat:
	var s := BYTheme.box(color, 0, 0, Color.TRANSPARENT, Vector4(10, 8, 10, 8))
	if border: s.border_color = BYTheme.EDGE; s.set_border_width_all(1)
	return s

func _bar() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style(Color(BYTheme.INK, 0.94)))
	root.add_child(p)
	return p

func _side(is_left: bool) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style(Color(BYTheme.BG, 0.93)))
	p.set_anchors_preset(Control.PRESET_LEFT_WIDE if is_left else Control.PRESET_RIGHT_WIDE)
	p.offset_top = 52; p.offset_bottom = -64
	if is_left: p.offset_right = W_LEFT
	else: p.offset_left = -W_RIGHT
	root.add_child(p)
	return p

func _scroll_box(p: PanelContainer) -> VBoxContainer:
	var sc := ScrollContainer.new(); sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; p.add_child(sc)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 6); vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sc.add_child(vb)
	return vb

# ---- small widgets --------------------------------------------------------------------------------------------------------------
func lbl(text: String, color := BYTheme.TEXT, size := FS) -> Label:
	var l := Label.new(); l.text = text; l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func caps(text: String) -> Label:
	var l := UIKit.caps(text); l.add_theme_font_size_override("font_size", 13); l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func btn(text: String, cb: Callable, variation := "", toggle := false, tip := "") -> Button:
	var b := Button.new(); b.text = text; b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", FS)
	b.toggle_mode = toggle
	if variation != "": b.theme_type_variation = variation
	b.custom_minimum_size.y = 32
	b.tooltip_text = tip
	if toggle: b.toggled.connect(func(_on): cb.call())
	else: b.pressed.connect(cb)
	return b

func _clear(box: Control) -> void:
	for c in box.get_children(): box.remove_child(c); c.queue_free()

func _row(parent: Control, sep := 6) -> HBoxContainer:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", sep); parent.add_child(h); return h

func _grid(parent: Control, cols: int) -> GridContainer:
	var g := GridContainer.new(); g.columns = cols; g.add_theme_constant_override("h_separation", 6); g.add_theme_constant_override("v_separation", 6)
	parent.add_child(g); return g

func _sep(parent: Control) -> void:
	var s := HSeparator.new(); s.modulate = Color(1, 1, 1, 0.25); parent.add_child(s)

func show_toast(text: String) -> void:
	toast.text = text; toast.modulate = Color.WHITE; _toast_t = 4.5

func process(dt: float) -> void:
	if _toast_t > 0.0:
		_toast_t -= dt
		toast.modulate.a = clampf(_toast_t, 0.0, 1.0)
	if _rebuild_pending: _rebuild_pending = false; refresh()

# ---- top bar ---------------------------------------------------------------------------------------------------------------------
func _build_top() -> void:
	top.set_anchors_preset(Control.PRESET_TOP_WIDE); top.offset_bottom = 52
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 10); top.add_child(h)
	var t := UIKit.label("FORGE", 24, BYTheme.AMBER, "Display"); h.add_child(t)
	name_label = lbl("", BYTheme.TEXT, 18); h.add_child(name_label)
	h.add_child(UIKit.spacer(true))
	mode_clay = btn("Clay", func(): ed.act_set_mode("clay"), "Chip", true, "Quick shaping: stamp shapes, add and cut, round, paint"); h.add_child(mode_clay)
	mode_work = btn("Workshop", func(): ed.act_set_mode("workshop"), "Chip", true, "Sketches, dimensions, variables, history"); h.add_child(mode_work)
	var grp := ButtonGroup.new(); mode_clay.button_group = grp; mode_work.button_group = grp
	h.add_child(UIKit.spacer(true))
	undo_btn = btn("Undo", func(): ed.act_undo(), "", false, "Ctrl+Z"); h.add_child(undo_btn)
	redo_btn = btn("Redo", func(): ed.act_redo(), "", false, "Ctrl+Y"); h.add_child(redo_btn)
	h.add_child(btn("Frame", func(): ed.act_frame(), "", false, "F"))
	var gl := lbl("Guide", BYTheme.MUTED, 15); h.add_child(gl)
	guide_opt = UIKit.option(["Off"] + Wardrobe.BOX.keys().map(func(k): return Wardrobe.POINT_TITLES[k]))
	guide_opt.custom_minimum_size = Vector2(150, 32); guide_opt.add_theme_font_size_override("font_size", FS)
	guide_opt.tooltip_text = "Model something to wear: shows your own character around the chosen point, with the size box"
	guide_opt.item_selected.connect(func(i: int): ed.act_guide("" if i == 0 else Wardrobe.BOX.keys()[i - 1]))
	h.add_child(guide_opt)
	wear_btn = btn("Wear this", func(): ed.act_wear(), "Primary", false, "Put this shape on your character: choose the place, colours and name"); h.add_child(wear_btn)
	real_btn = btn("Make it real", _open_real, "Primary", false, "Bake this into a physics prop"); h.add_child(real_btn)
	h.add_child(btn("Close", func(): ed.close(), "Ghost", false, "Esc"))

func _build_bottom() -> void:
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE); bottom.offset_top = -64; bottom.offset_left = W_LEFT; bottom.offset_right = -W_RIGHT
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 12); bottom.add_child(h)
	h.add_child(caps("History"))
	_timeline = HSlider.new(); _timeline.min_value = 0; _timeline.max_value = 1; _timeline.step = 1; _timeline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timeline.value_changed.connect(_on_timeline); h.add_child(_timeline)
	h.add_child(lbl("", BYTheme.MUTED))

func _on_timeline(v: float) -> void:
	var n: int = ed.recipe().features.size()
	var c: Dictionary = ed.cm()
	c["upto"] = -1 if int(v) >= n else int(v) - 1
	c.dirty = true

# ---- refresh -----------------------------------------------------------------------------------------------------------------------
func _on_changed() -> void: _rebuild_pending = true

func refresh() -> void:
	if not ed.visible: return
	var c: Dictionary = ed.cm()
	if c.is_empty(): return
	name_label.text = "%s%s" % [c.name, "" if ed.can_edit() else "   (watching)"]
	mode_clay.set_pressed_no_signal(ed.mode == "clay"); mode_work.set_pressed_no_signal(ed.mode == "workshop")
	undo_btn.disabled = not ed.can_edit(); redo_btn.disabled = not ed.can_edit(); real_btn.disabled = not ed.can_edit()
	var gi := 0 if ed.guide_point == "" else Wardrobe.BOX.keys().find(ed.guide_point) + 1
	if guide_opt.selected != gi: guide_opt.select(gi)
	bottom.visible = ed.mode == "workshop"
	var n: int = ed.recipe().features.size()
	_timeline.max_value = maxi(n, 1); _timeline.set_value_no_signal(n if c.get("upto", -1) < 0 else c.upto + 1)
	_timeline.get_parent().get_child(2).text = "%d / %d" % [int(_timeline.value), n]
	_build_left(); _build_right()
	_update_status()

func _update_status() -> void:
	var r: ForgeResult = ed.result()
	var hint := ""
	match ed.tool:
		"place": hint = "Click to place the %s. Esc cancels." % PRIM_NAMES.get(ed.place_type, "shape")
		"paint": hint = "Click a face to paint it."
		"tag": hint = "Click a flat face: an axle makes the model a wheel that turns about it, a lever makes it swing about it. Shift+click removes a tag."
		"pushpull": hint = "Drag a flat face to push or pull it."
		"measure": hint = "Click two points on the shape." if ed.measure_pts.size() < 2 else "Distance %.3f m" % ed.measure_pts[0].distance_to(ed.measure_pts[1])
		"facepick": hint = "Click the face to use."
		"edgepick": hint = "Click an edge to add it. Esc when done."
	if ed.sketcher.active: hint = "Sketch: %s.  %s" % [ed.sketcher.tool, ed.sketcher.dof_text()]
	if hint == "" and r != null and not r.errors.is_empty(): hint = "A step has a problem: " + str(r.errors.values()[0])
	status.text = hint

# ---- left panel ---------------------------------------------------------------------------------------------------------------------
func _build_left() -> void:
	_clear(left_box)
	if ed.sketcher.active: _sketch_tools(); return
	left_box.add_child(caps("Shapes"))
	var g := _grid(left_box, 3)
	for t: String in PRIM_NAMES:
		var b := btn(PRIM_NAMES[t], func(): ed.act_begin_place(t), "", true)
		b.set_pressed_no_signal(ed.tool == "place" and ed.place_type == t); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b.add_theme_font_size_override("font_size", 14)
		g.add_child(b)
	var r := _row(left_box)
	var add := btn("Add", func(): ed.op_mode = "add"; ed.changed.emit(), "", true, "New shapes join the model"); add.set_pressed_no_signal(ed.op_mode == "add")
	var cut := btn("Cut", func(): ed.op_mode = "cut"; ed.changed.emit(), "", true, "New shapes are carved out of the model"); cut.set_pressed_no_signal(ed.op_mode == "cut")
	var og := ButtonGroup.new(); add.button_group = og; cut.button_group = og
	add.size_flags_horizontal = Control.SIZE_EXPAND_FILL; cut.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(add); r.add_child(cut)
	_sep(left_box)
	left_box.add_child(caps("Tools"))
	var tg := _grid(left_box, 2)
	for e in [["select", "Select"], ["pushpull", "Push / Pull"], ["paint", "Paint"], ["tag", "Part tag"], ["measure", "Measure"]]:
		var b2 := btn(e[1], func(): ed.act_set_tool(e[0]), "", true); b2.set_pressed_no_signal(ed.tool == e[0]); b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL; tg.add_child(b2)
	var mr := _row(left_box)
	var grp := ButtonGroup.new()
	for e in [["move", "Move"], ["scale", "Size"], ["rotate", "Turn"]]:
		var b3 := btn(e[1], func(): ed.gizmo_tool = e[0]; ed.changed.emit(), "", true); b3.button_group = grp; b3.set_pressed_no_signal(ed.gizmo_tool == e[0]); b3.size_flags_horizontal = Control.SIZE_EXPAND_FILL; mr.add_child(b3)
	var sr := _row(left_box); sr.add_child(lbl("Grid", BYTheme.MUTED))
	var snap := OptionButton.new(); snap.focus_mode = Control.FOCUS_NONE; snap.add_theme_font_size_override("font_size", FS)
	for s in SNAP_NAMES: snap.add_item(s)
	snap.selected = ed.snap_index; snap.item_selected.connect(func(i): ed.snap_index = i); snap.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sr.add_child(snap)
	_sep(left_box)
	if ed.mode == "clay": _clay_looks()
	else: _workshop_tools()

func _clay_looks() -> void:
	left_box.add_child(caps("Round all edges"))
	var sl := HSlider.new(); sl.min_value = 0.0; sl.max_value = 0.15; sl.step = 0.005; sl.value = ed.round_value(); sl.custom_minimum_size.y = 24
	var rl := lbl("%d mm" % roundi(sl.value * 1000.0), BYTheme.MUTED)
	sl.drag_ended.connect(func(_c): ed.act_round(sl.value)); sl.value_changed.connect(func(v): rl.text = "%d mm" % roundi(v * 1000.0))
	left_box.add_child(sl); left_box.add_child(rl)
	_sep(left_box)
	left_box.add_child(caps("Material"))
	var mo := OptionButton.new(); mo.focus_mode = Control.FOCUS_NONE; mo.add_theme_font_size_override("font_size", FS)
	for m: Dictionary in ForgeSchema.MATERIALS: mo.add_item("%s  (%d kg/m³)" % [m.name, int(m.density)])
	mo.selected = int(ed.recipe().mat); mo.item_selected.connect(func(i): ed.act_material(i)); left_box.add_child(mo)
	left_box.add_child(caps("Paint"))
	var pg := _grid(left_box, 8)
	for i in range(0, 17):
		var sw := Button.new(); sw.custom_minimum_size = Vector2(22, 22); sw.focus_mode = Control.FOCUS_NONE; sw.toggle_mode = true
		var col: Color = ForgeSchema.PALETTE[i - 1] if i > 0 else ForgeSchema.MATERIALS[int(ed.recipe().mat)].color
		var sb := BYTheme.box(col, 2, 2 if ed.paint_color == i else 1, BYTheme.AMBER if ed.paint_color == i else BYTheme.EDGE, Vector4(0, 0, 0, 0))
		for s in ["normal", "hover", "pressed", "hover_pressed"]: sw.add_theme_stylebox_override(s, sb)
		sw.tooltip_text = "Material colour" if i == 0 else "Colour %d" % i
		sw.pressed.connect(func(): ed.paint_color = i; ed.act_set_tool("paint"))
		pg.add_child(sw)
	left_box.add_child(btn("Paint the whole body", func(): ed.act_base_color(ed.paint_color), "", false, "Sets the base colour of every face"))

func _workshop_tools() -> void:
	left_box.add_child(caps("Sketch"))
	var sg := _grid(left_box, 3)
	for e in [["XZ", {"k": "xz", "off": 0.0}], ["XY", {"k": "xy", "off": 0.0}], ["YZ", {"k": "yz", "off": 0.0}]]:
		var b := btn(e[0], func(): ed.sketcher.new_sketch(e[1]), "", false, "Start a sketch on the %s plane" % e[0]); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sg.add_child(b)
	left_box.add_child(btn("Sketch on a face", func(): _sketch_on_face(), "", false, "Pick a flat face to draw on"))
	left_box.add_child(caps("Solid"))
	var bg := _grid(left_box, 2)
	for e in [["extrude", "Extrude"], ["revolve", "Revolve"], ["sweep", "Sweep"], ["loft", "Loft"], ["hole", "Hole"], ["mirror", "Mirror"], ["pattern", "Pattern"]]:
		var b2 := btn(e[1], func(): _add_solid(e[0])); b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL; bg.add_child(b2)
	left_box.add_child(caps("Modify"))
	var mg := _grid(left_box, 2)
	for e in [["round", "Round"], ["bevel", "Bevel"], ["shell", "Shell"], ["offset", "Offset"], ["move", "Move body"], ["push_pull", "Push/Pull"]]:
		var b3 := btn(e[1], func(): _add_solid(e[0])); b3.size_flags_horizontal = Control.SIZE_EXPAND_FILL; mg.add_child(b3)
	left_box.add_child(caps("Surface"))
	var ug := _grid(left_box, 2)
	for e in [["cage", "Cage"], ["thicken", "Thicken"], ["patch", "Patch"]]:
		var b4 := btn(e[1], func(): _add_solid(e[0])); b4.size_flags_horizontal = Control.SIZE_EXPAND_FILL; ug.add_child(b4)
	left_box.add_child(caps("Inspect"))
	var ig := _grid(left_box, 2)
	var meas := btn("Measure", func(): ed.act_set_tool("measure"), "", true); meas.set_pressed_no_signal(ed.tool == "measure"); ig.add_child(meas)
	var hp := btn("Hulls", func(): ed.show_hull_preview(not ed.show_hulls), "", true, "Show the convex pieces physics will use"); hp.set_pressed_no_signal(ed.show_hulls); ig.add_child(hp)
	var sec := HSlider.new(); sec.min_value = 0.0; sec.max_value = 4.0; sec.step = 0.01; sec.value = ed.section; sec.tooltip_text = "Section view: cut the model at this height (0 = off)"
	sec.value_changed.connect(func(v): ed.act_set_section(v)); left_box.add_child(sec)
	_sep(left_box)
	left_box.add_child(caps("History"))
	_feature_tree()

func _sketch_on_face() -> void:
	ed.pick_target = {"fid": -1, "key": "sketch_face"}; ed.tool = "facepick"; ed.changed.emit()

func _add_solid(type: String) -> void:
	var params := {}
	var r: Dictionary = ed.recipe()
	var last_sketch := 0
	for f: Dictionary in r.features: if f.type == "sketch": last_sketch = f.id
	match type:
		"extrude", "revolve", "sweep":
			if last_sketch == 0: show_toast("Draw a sketch first"); return
			params["sketch"] = last_sketch
		"pattern":
			if ed.sel == 0: show_toast("Select the feature to repeat first"); return
			params["src"] = ed.sel
		"loft":
			var ids := []
			for f2: Dictionary in r.features: if f2.type == "sketch": ids.append(f2.id)
			if ids.size() < 2: show_toast("A loft needs two sketches"); return
			params["sketches"] = ids.slice(-2)
		"push_pull":
			if ed.sel_patch >= 0: params["face"] = ed.face_ref(ed.sel_patch)
		"round", "bevel":
			if ed.sel_edge >= 0: params["edges"] = [ed.edge_ref(ed.sel_edge)]
		"shell":
			if ed.sel_patch >= 0: params["open"] = [ed.face_ref(ed.sel_patch)]
		"cage":
			var pre := ForgeSubdiv.preset("box", 0.4)
			params["verts"] = pre.verts; params["faces"] = pre.faces
		"thicken":
			for f3: Dictionary in r.features: if f3.type in ["cage", "patch"]: params["src"] = f3.id
			if not params.has("src"): show_toast("Add an open cage or a patch first"); return
		"patch":
			if ed.sel_edge >= 0 and ed.view.edge_data[ed.sel_edge].closed:
				var ep: PackedVector3Array = ed.view.edge_data[ed.sel_edge].points
				var loop := []
				var stepn := maxi(1, ep.size() / 48)
				for i in range(0, ep.size() - 1, stepn): loop.append([ep[i].x, ep[i].y, ep[i].z])
				params["loop"] = loop
			else: show_toast("Select a closed edge loop first"); return
		"hole":
			if ed.sel_patch >= 0 and ed.view.patch_data.has("normals"):
				var n: Vector3 = ed.view.patch_data.normals[ed.sel_patch]; var c: Vector3 = ed.view.patch_data.centers[ed.sel_patch]
				params["pos"] = [c.x, c.y, c.z]; params["dir"] = [n.x, n.y, n.z]
	ed.act_add_feature(type, params)

# ---- feature tree ---------------------------------------------------------------------------------------------------------------------
func _feature_tree() -> void:
	var r: Dictionary = ed.recipe()
	var res: ForgeResult = ed.result()
	var errs: Dictionary = res.errors if res else {}
	var feats: Array = r.features
	if feats.is_empty(): left_box.add_child(lbl("Nothing here yet. Add a shape or start a sketch.", BYTheme.MUTED, 14)); return
	for i in feats.size():
		var f: Dictionary = feats[i]
		var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 2)
		var eye := Button.new(); eye.text = "◌" if f.sup else "●"; eye.flat = true; eye.focus_mode = Control.FOCUS_NONE; eye.custom_minimum_size = Vector2(26, 28)
		eye.tooltip_text = "Show or hide this step"; eye.add_theme_font_size_override("font_size", 14)
		eye.pressed.connect(func(): ed.act_suppress(f.id, not f.sup))
		row.add_child(eye)
		var b := Button.new(); b.text = "%s%s" % [("⚠ " if errs.has(f.id) else ""), f.name]; b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true; b.set_pressed_no_signal(ed.sel == f.id); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b.clip_text = true
		b.theme_type_variation = "Chip"; b.add_theme_font_size_override("font_size", 15)
		if errs.has(f.id): b.tooltip_text = str(errs[f.id]); b.add_theme_color_override("font_color", BYTheme.RED)
		elif f.sup: b.add_theme_color_override("font_color", BYTheme.MUTED)
		b.pressed.connect(func(): ed.act_select(f.id))
		b.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.double_click and ev.pressed: _rename(f))
		row.add_child(b)
		left_box.add_child(row)
	var fr := _row(left_box, 4)
	for e in [["▲", -1, "Move up in the history"], ["▼", 1, "Move down"]]:
		fr.add_child(btn(e[0], func(): _shift(e[1]), "", false, e[2]))
	fr.add_child(btn("Copy", func(): ed.act_duplicate(ed.sel)))
	fr.add_child(btn("Delete", func(): ed.act_delete(ed.sel), "Danger"))

func _shift(d: int) -> void:
	var i := ForgeRecipe.index_of(ed.recipe(), ed.sel)
	if i < 0: return
	ed.act_move_feature(ed.sel, clampi(i + d, 0, ed.recipe().features.size() - 1))

func _rename(f: Dictionary) -> void:
	var le := LineEdit.new(); le.text = f.name; le.max_length = ForgeSchema.MAX_NAME
	var pop := PopupPanel.new(); pop.add_child(le); root.add_child(pop)
	le.text_submitted.connect(func(t): ed.act_rename(f.id, t); pop.queue_free())
	pop.popup(Rect2i(Vector2i(root.get_global_mouse_position()), Vector2i(220, 40))); le.grab_focus(); le.select_all()

# ---- right panel -------------------------------------------------------------------------------------------------------------------------
func _build_right() -> void:
	_clear(right_box)
	_info_card()
	if ed.sketcher.active: _sketch_panel()
	elif ed.sel != 0: _properties(ed.feature(ed.sel))
	elif ed.tool == "paint": right_box.add_child(lbl("Pick a colour on the left, then click a face.", BYTheme.MUTED, 14))
	elif ed.tool == "tag": _tag_panel()
	if ed.mode == "workshop": _variables()
	_members()

func _tag_panel() -> void:
	right_box.add_child(caps("Part tag"))
	var hint := lbl("Tag a flat face, then bake the model (Make it real): the prop gains the behaviour. Weld it to something with the Weld tool.", BYTheme.MUTED, 14)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; right_box.add_child(hint)
	var grp := ButtonGroup.new()
	for k: String in ForgeSchema.SPECS.tag.kind[2]:
		var b := btn(ForgeParts.label(k), func(): ed.tag_kind = k; ed.changed.emit(), "", true)
		b.button_group = grp; b.set_pressed_no_signal(ed.tag_kind == k); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; right_box.add_child(b)
	var n := 0
	for f: Dictionary in ed.recipe().features:
		if f.type != "tag": continue
		n += 1
		var row := _row(right_box)
		row.add_child(lbl("Face %d: %s" % [n, f.p.kind], BYTheme.TEXT, 14))
		var rm := btn("Remove", func(): ed.act_delete(f.id), "", false); row.add_child(rm)

func _info_card() -> void:
	var inf: Dictionary = ed.info()
	right_box.add_child(caps("Shape"))
	if not inf.ok: right_box.add_child(lbl("Empty. Place a shape to begin.", BYTheme.MUTED, 14)); return
	var s: Vector3 = inf.size
	right_box.add_child(lbl("%.2f × %.2f × %.2f m" % [s.x, s.y, s.z]))
	right_box.add_child(lbl("%d triangles · %.1f kg (%s)" % [inf.tris, inf.mass, inf.material], BYTheme.MUTED, 14))
	var warn := ""
	if maxf(s.x, maxf(s.y, s.z)) > ForgeBake.MAX_DIM: warn = "Too big to make real (limit %.0f m)" % ForgeBake.MAX_DIM
	elif inf.tris > ForgeBake.MAX_TRIS: warn = "Over the %d triangle limit; it will be simplified" % ForgeBake.MAX_TRIS
	if warn != "": right_box.add_child(lbl(warn, BYTheme.AMBER, 14))
	var ex := _row(right_box, 4)
	ex.add_child(btn("Export STL", func(): _export("stl"), "", false, "Saves a 3D-print file in your Unstable Assembly folder"))
	ex.add_child(btn("Export GLB", func(): _export("glb"), "", false, "Saves a model file with colours in your Unstable Assembly folder"))
	if ed.cm().get("import", false): right_box.add_child(btn("Import a file...", _pick_import, "", false, "STL or GLB, up to 5 MB, closed solids only"))
	var plain := CheckBox.new(); plain.text = "Plain boxes for forged shapes (just me)"; plain.button_pressed = bool(Config.setting("forge_plain", false)); plain.focus_mode = Control.FOCUS_NONE
	plain.add_theme_font_size_override("font_size", 13); plain.toggled.connect(func(v): Config.set_setting("forge_plain", v)); right_box.add_child(plain)
	if ed.measure_pts.size() == 2:
		var d: float = ed.measure_pts[0].distance_to(ed.measure_pts[1])
		right_box.add_child(lbl("Measured: %.3f m  (Δ %.3f, %.3f, %.3f)" % [d, absf(ed.measure_pts[1].x - ed.measure_pts[0].x), absf(ed.measure_pts[1].y - ed.measure_pts[0].y), absf(ed.measure_pts[1].z - ed.measure_pts[0].z)], BYTheme.AMBER, 14))

func _num_text(v: Variant) -> String:
	if v is String: return v
	return ("%.4f" % float(v)).rstrip("0").rstrip(".") if absf(float(v)) < 1000 else str(v)

func _parse(t: String) -> Variant:
	t = t.strip_edges()
	if t.is_valid_float(): return t.to_float()
	return t

func _num_field(fid: int, key: String, value: Variant, idx := -1, width := 0) -> LineEdit:
	var le := LineEdit.new(); le.text = _num_text(value); le.add_theme_font_size_override("font_size", 15); le.custom_minimum_size = Vector2(width, 30)
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL; le.select_all_on_focus = true
	var ev := ForgeExpr.eval(value, ed.vars())
	if value is String: le.tooltip_text = "= %s" % ("error" if is_nan(ev) else "%.4f" % ev)
	var commit := func(t: String):
		var f: Dictionary = ed.feature(fid)
		if f.is_empty() or not ed.can_edit(): return
		var nv: Variant = _parse(t)
		if idx >= 0:
			var arr: Array = f.p[key].duplicate(); if arr[idx] == nv: return
			arr[idx] = nv; ed.act_set(fid, key, arr)
		elif f.p[key] != nv: ed.act_set(fid, key, nv)
	le.text_submitted.connect(func(t): commit.call(t); le.release_focus())
	le.focus_entered.connect(func(): Engine.set_meta("ui_modal", true))
	le.focus_exited.connect(func(): commit.call(le.text))
	return le

func _properties(f: Dictionary) -> void:
	if f.is_empty(): return
	right_box.add_child(caps("%s" % ForgeSchema.FEATURE_NAMES.get(f.type, f.type)))
	var err = ed.result().errors.get(f.id) if ed.result() else null
	if err != null: var el := lbl("⚠ " + str(err), BYTheme.RED, 14); el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; right_box.add_child(el)
	if f.type == "sketch":
		right_box.add_child(btn("Edit sketch", func(): ed.sketcher.begin(f.id), "Primary")); return
	var spec: Dictionary = ForgeSchema.SPECS[f.type]
	if f.type == "cage": _cage_tools(f)
	for key: String in spec:
		var s: Array = spec[key]
		if f.type == "cage" and key in ["verts", "faces", "creases"]: continue
		var row := VBoxContainer.new(); row.add_theme_constant_override("separation", 2); right_box.add_child(row)
		match s[0]:
			"n":
				var h := _row(row); h.add_child(lbl(_nice(key), BYTheme.MUTED, 14)); h.add_child(_num_field(f.id, key, f.p[key]))
			"v3":
				row.add_child(lbl(_nice(key), BYTheme.MUTED, 14))
				var h2 := _row(row, 4)
				for i in 3: h2.add_child(_num_field(f.id, key, f.p[key][i], i))
			"i":
				var h3 := _row(row); h3.add_child(lbl(_nice(key), BYTheme.MUTED, 14))
				var sb := SpinBox.new(); sb.min_value = s[2]; sb.max_value = s[3]; sb.value = f.p[key]; sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				sb.value_changed.connect(func(v): ed.act_set(f.id, key, int(v))); h3.add_child(sb)
			"b":
				var cb := CheckBox.new(); cb.text = _nice(key); cb.button_pressed = f.p[key]; cb.add_theme_font_size_override("font_size", 15); cb.focus_mode = Control.FOCUS_NONE
				cb.toggled.connect(func(v): ed.act_set(f.id, key, v)); row.add_child(cb)
			"e":
				var h4 := _row(row); h4.add_child(lbl(_nice(key), BYTheme.MUTED, 14))
				var ob := OptionButton.new(); ob.focus_mode = Control.FOCUS_NONE; ob.add_theme_font_size_override("font_size", 15); ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				for o in s[2]: ob.add_item(str(o))
				ob.selected = s[2].find(f.p[key]); ob.item_selected.connect(func(i): ed.act_set(f.id, key, s[2][i])); h4.add_child(ob)
			"id":
				var h5 := _row(row); h5.add_child(lbl(_nice(key), BYTheme.MUTED, 14))
				h5.add_child(_feature_option(f, key, f.p[key]))
			"ids":
				row.add_child(lbl(_nice(key), BYTheme.MUTED, 14))
				var cur: Array = f.p[key]
				for k in 2:
					var h6 := _row(row); h6.add_child(lbl("Section %d" % (k + 1), BYTheme.MUTED, 14))
					h6.add_child(_feature_option(f, key, cur[k] if k < cur.size() else 0, k))
			"ref":
				var h7 := _row(row); h7.add_child(lbl(_nice(key), BYTheme.MUTED, 14))
				h7.add_child(lbl("set" if not f.p[key].is_empty() else "not set", BYTheme.GOOD if not f.p[key].is_empty() else BYTheme.RED, 14))
				h7.add_child(btn("Pick", func(): ed.begin_face_pick(f.id, key)))
			"refs":
				var h8 := _row(row); h8.add_child(lbl("%s: %d" % [_nice(key), f.p[key].size()], BYTheme.MUTED, 14))
				if key == "edges": h8.add_child(btn("Pick edge", func(): ed.begin_edge_pick(f.id, key)))
				else: h8.add_child(btn("Pick face", func(): ed.begin_face_pick(f.id, key)))
				h8.add_child(btn("Clear", func(): ed.act_set(f.id, key, [])))
			"cs":
				var h9 := _row(row); h9.add_child(lbl(_nice(key), BYTheme.MUTED, 14))
				var sb2 := SpinBox.new(); sb2.min_value = 0; sb2.max_value = 16; sb2.value = f.p[key]; sb2.value_changed.connect(func(v): ed.act_set(f.id, key, int(v))); h9.add_child(sb2)

func _cage_tools(f: Dictionary) -> void:
	var vs: Array = f.p.verts
	right_box.add_child(lbl("%d points, %d faces, %d creases" % [vs.size(), f.p.faces.size(), f.p.creases.size()], BYTheme.MUTED, 14))
	var cr := _row(right_box, 4)
	cr.add_child(btn("Crease all", func():
		var list := []; var seen := {}
		for fc: Array in f.p.faces:
			for i in fc.size():
				var a: int = fc[i]; var b: int = fc[(i + 1) % fc.size()]
				var k := Vector2i(mini(a, b), maxi(a, b))
				if not seen.has(k): seen[k] = true; list.append([k.x, k.y, 2.0])
		ed.act_set(f.id, "creases", list), "", false, "Keeps every edge sharp (sharpness 2)"))
	cr.add_child(btn("Smooth all", func(): ed.act_set(f.id, "creases", [])))
	for i in mini(vs.size(), 40):
		var h := _row(right_box, 3)
		h.add_child(lbl("%d" % i, BYTheme.MUTED, 13))
		for j in 3:
			var le := LineEdit.new(); le.text = _num_text(vs[i][j]); le.custom_minimum_size = Vector2(0, 26); le.size_flags_horizontal = Control.SIZE_EXPAND_FILL; le.add_theme_font_size_override("font_size", 13)
			var commit := func(t: String):
				var nv: Array = ed.feature(f.id).p.verts.duplicate(true)
				var val: Variant = _parse(t)
				if nv[i][j] != val: nv[i][j] = val; ed.act_set(f.id, "verts", nv)
			le.text_submitted.connect(func(t): commit.call(t)); le.focus_exited.connect(func(): commit.call(le.text))
			h.add_child(le)

func _feature_option(f: Dictionary, key: String, current: int, slot := -1) -> OptionButton:
	var ob := OptionButton.new(); ob.focus_mode = Control.FOCUS_NONE; ob.add_theme_font_size_override("font_size", 15); ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ids := [0]; ob.add_item("(none)")
	for g: Dictionary in ed.recipe().features:
		if g.id == f.id: break
		var ok: bool = g.type == "sketch" if key in ["sketch", "sketches", "path"] else (g.type in ["cage", "patch"] if f.type == "thicken" else g.type != "sketch")
		if ok: ids.append(g.id); ob.add_item(g.name)
	ob.selected = maxi(ids.find(current), 0)
	ob.item_selected.connect(func(i):
		if slot < 0: ed.act_set(f.id, key, ids[i])
		else:
			var arr: Array = ed.feature(f.id).p[key].duplicate()
			while arr.size() <= slot: arr.append(0)
			arr[slot] = ids[i]; ed.act_set(f.id, key, arr))
	return ob

func _nice(k: String) -> String:
	var m := {"pos": "Position", "rot": "Rotation °", "size": "Size", "op": "Operation", "seg": "Smoothness", "taper": "Taper", "h": "Height", "h2": "Height 2", "sym": "Both sides",
		"d": "Diameter / distance", "r": "Radius", "w": "Width", "t": "Thickness", "src": "Repeat feature", "step": "Step", "angle": "Angle °", "dir": "Direction", "kind": "Kind",
		"c": "Colour", "sketch": "Sketch", "sketches": "Sketches", "path": "Path sketch"}
	return m.get(k, k.capitalize())

# ---- variables, members, host ------------------------------------------------------------------------------------------------------------
func _variables() -> void:
	_sep(right_box)
	right_box.add_child(caps("Variables"))
	var vars: Dictionary = ed.recipe().vars
	var res: ForgeResult = ed.result()
	for k: String in vars:
		var h := _row(right_box, 4)
		h.add_child(lbl(k, BYTheme.AMBER, 15)); h.add_child(lbl("=", BYTheme.MUTED, 15))
		var le := LineEdit.new(); le.text = str(vars[k]); le.add_theme_font_size_override("font_size", 15); le.size_flags_horizontal = Control.SIZE_EXPAND_FILL; le.custom_minimum_size.y = 28
		var err = res.var_errors.get(k) if res else null
		if err != null: le.tooltip_text = str(err); le.modulate = Color(1, 0.6, 0.6)
		elif res and res.var_values.has(k): le.tooltip_text = "= %.4f" % res.var_values[k]
		le.text_submitted.connect(func(t): ed.act_set_var(k, t)); le.focus_exited.connect(func(): if le.text != str(vars[k]): ed.act_set_var(k, le.text))
		h.add_child(le)
		h.add_child(btn("✕", func(): ed.act_del_var(k), "Ghost"))
	var add := _row(right_box, 4)
	var nm := LineEdit.new(); nm.placeholder_text = "name"; nm.custom_minimum_size = Vector2(80, 28); nm.add_theme_font_size_override("font_size", 15)
	var ex := LineEdit.new(); ex.placeholder_text = "0.4 or width*2"; ex.size_flags_horizontal = Control.SIZE_EXPAND_FILL; ex.custom_minimum_size.y = 28; ex.add_theme_font_size_override("font_size", 15)
	var go := func(_t = ""):
		if ForgeExpr.valid_name(nm.text) and ex.text != "": ed.act_set_var(nm.text, ex.text); nm.text = ""; ex.text = ""
		else: show_toast("Names use letters, digits and _; give a value too")
	ex.text_submitted.connect(go)
	add.add_child(nm); add.add_child(ex); add.add_child(btn("Add", go))

func _members() -> void:
	var c: Dictionary = ed.cm()
	_sep(right_box)
	right_box.add_child(caps("Who can edit"))
	var me := Net.my_id()
	var pi: PlayerInfo = Game.players.get(c.owner)
	right_box.add_child(lbl("Owner: %s" % (pi.name if pi else "the server"), BYTheme.TEXT, 14))
	var mine: bool = me == c.owner or (Game.players.get(me) != null and Game.players[me].admin)
	if mine:
		var open := CheckBox.new(); open.text = "Everyone may edit"; open.button_pressed = c.open; open.focus_mode = Control.FOCUS_NONE; open.add_theme_font_size_override("font_size", 14)
		open.toggled.connect(func(v): Net.to_server(ForgeNet.HELPER_REQ, [ed.model_id, 0, v])); right_box.add_child(open)
	for p: PlayerInfo in Game.players.values():
		if p.id == c.owner: continue
		var h := _row(right_box, 4)
		h.add_child(lbl(p.name, BYTheme.TEXT, 14)); h.add_child(UIKit.spacer(true))
		var helper: bool = c.helpers.has(p.id)
		if mine: h.add_child(btn("Remove" if helper else "Invite", func(): Net.to_server(ForgeNet.HELPER_REQ, [ed.model_id, p.id, not helper]), "Ghost"))
		else: h.add_child(lbl("editor" if helper else "watching", BYTheme.MUTED, 13))
	if Game.players.get(me) != null and (Game.players[me].admin or (me == 1 and not Net.is_dedicated())): _host_tools()

func _host_tools() -> void:
	_sep(right_box)
	right_box.add_child(caps("Host tools"))
	var h := _row(right_box, 4)
	h.add_child(btn("Forge off", func(): Net.to_server(ForgeNet.HOST_REQ, ["off", ""]), "Warn")); h.add_child(btn("on", func(): Net.to_server(ForgeNet.HOST_REQ, ["on", ""]), "Ghost"))
	for id: String in ed.mgr.cdefs:
		var d := Registry.prop(id)
		if d.is_empty(): continue
		var row := _row(right_box, 4)
		row.add_child(lbl("%s · %s" % [d.get("name", id), d.get("author_name", "?")], BYTheme.TEXT, 13)); row.add_child(UIKit.spacer(true))
		var hid: bool = d.get("hidden", false)
		row.add_child(btn("Show" if hid else "Hide", func(): Net.to_server(ForgeNet.HOST_REQ, ["show" if hid else "hide", id]), "Ghost"))
		row.add_child(btn("Delete", func(): Net.to_server(ForgeNet.HOST_REQ, ["delete", id]), "Danger"))

# ---- sketch panels --------------------------------------------------------------------------------------------------------------------------
func _sketch_tools() -> void:
	var sk: ForgeSketchTool = ed.sketcher
	left_box.add_child(caps("Sketch"))
	left_box.add_child(btn("Finish sketch", func(): sk.finish(), "Primary"))
	var tg := _grid(left_box, 2)
	for e in [["select", "Select"], ["line", "Line"], ["rect", "Rectangle"], ["circle", "Circle"], ["arc", "Arc"], ["polygon", "Polygon"]]:
		var b := btn(e[1], func(): sk.set_tool(e[0]), "", true); b.set_pressed_no_signal(sk.tool == e[0]); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; tg.add_child(b)
	_sep(left_box)
	left_box.add_child(caps("Constraints (select first)"))
	var cg := _grid(left_box, 2)
	for e in [["coincident", "Join"], ["horizontal", "Horizontal"], ["vertical", "Vertical"], ["parallel", "Parallel"], ["perpendicular", "Perpendicular"], ["equal", "Equal"],
			["tangent", "Tangent"], ["pt_on", "On line"], ["midpoint", "Midpoint"], ["symmetric", "Symmetric"], ["fixed", "Fix point"]]:
		var b2 := btn(e[1], func(): _constrain(e[0])); b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b2.add_theme_font_size_override("font_size", 14); cg.add_child(b2)
	left_box.add_child(caps("Dimensions"))
	var dg := _grid(left_box, 2)
	for e in [["distance", "Length"], ["hdist", "Horizontal"], ["vdist", "Vertical"], ["radius", "Radius"], ["diameter", "Diameter"], ["angle", "Angle"], ["angle_x", "Angle to X"]]:
		var b3 := btn(e[1], func(): _constrain(e[0])); b3.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b3.add_theme_font_size_override("font_size", 14); dg.add_child(b3)
	var xr := _row(left_box)
	xr.add_child(btn("Delete", func(): sk.delete_selection(), "Danger")); xr.add_child(btn("Construction", func(): sk.toggle_construction()))

func _constrain(kind: String) -> void:
	var msg: String = ed.sketcher.apply_constraint(kind)
	if msg != "": show_toast(msg)

func _sketch_panel() -> void:
	var sk: ForgeSketchTool = ed.sketcher
	right_box.add_child(caps("Sketch constraints"))
	var st := lbl(sk.dof_text(), BYTheme.GOOD if sk.status.get("ok", true) and sk.status.get("dof", 1) == 0 else (BYTheme.RED if not sk.status.get("ok", true) else BYTheme.AMBER), 14)
	right_box.add_child(st)
	var pr: Dictionary = sk.profile_info()
	right_box.add_child(lbl("%d closed profile%s%s" % [pr.regions.size(), "" if pr.regions.size() == 1 else "s", "" if pr.open == 0 else ", %d open" % pr.open], BYTheme.MUTED, 14))
	if pr.error != "": var e := lbl(pr.error, BYTheme.AMBER, 13); e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; right_box.add_child(e)
	var conflicts: Array = sk.status.get("conflicts", []); var red: Array = sk.status.get("redundant", [])
	for ci in sk.sk.cons.size():
		var c: Dictionary = sk.sk.cons[ci]
		var h := _row(right_box, 4)
		var col := BYTheme.RED if conflicts.has(ci) else (BYTheme.AMBER if red.has(ci) else BYTheme.TEXT)
		h.add_child(lbl(String(c.t).replace("_", " ").capitalize(), col, 14))
		h.add_child(UIKit.spacer(true))
		if c.has("v"):
			var le := LineEdit.new(); le.text = _num_text(c.v); le.custom_minimum_size = Vector2(86, 26); le.add_theme_font_size_override("font_size", 14)
			le.text_submitted.connect(func(t): sk.set_dimension(ci, _parse(t)))
			le.focus_exited.connect(func(): if _parse(le.text) != c.v: sk.set_dimension(ci, _parse(le.text)))
			h.add_child(le)
		h.add_child(btn("✕", func(): sk.delete_constraint(ci), "Ghost"))

func _export(ext: String) -> void:
	var r: ForgeResult = ed.result()
	if r == null or not r.ok(): show_toast("Nothing to export yet"); return
	var nm: String = ed.cm().name
	var path := ForgeIO.export_stl(r.solid, nm) if ext == "stl" else ForgeIO.export_glb(r.solid, nm, ForgeResult.ids_to_colors(r.patch_ids(ed.view.patch_data), r.mat), r.mat)
	show_toast("Saved " + ProjectSettings.globalize_path(path) if path != "" else "Could not save the file")

func _pick_import() -> void:
	var fd := FileDialog.new(); fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE; fd.access = FileDialog.ACCESS_FILESYSTEM; fd.use_native_dialog = false
	fd.filters = PackedStringArray(["*.stl, *.glb ; STL and GLB models"]); fd.size = Vector2i(760, 480); fd.title = "Import a model"
	fd.file_selected.connect(func(path: String): import_file(path); fd.queue_free()); fd.canceled.connect(func(): fd.queue_free())
	root.add_child(fd); fd.popup_centered()

## Reads, checks and uploads a model file. The server checks everything again.
func import_file(path: String) -> void:
	if not FileAccess.file_exists(path): show_toast("File not found"); return
	var bytes := FileAccess.get_file_as_bytes(path)
	var parsed := ForgeIO.parse(bytes, path.get_extension())
	var made := ForgeIO.to_solid(parsed)
	if not made.ok: show_toast("Cannot import: " + made.err); return
	var packed: PackedByteArray = made.solid.pack_mesh()
	if ForgeNet.pack({"mesh": packed}).is_empty(): show_toast("Cannot import: the model is too detailed for the network limit"); return
	if ed.mgr.send_raw(ed.model_id, {"o": "import", "name": path.get_file().get_basename(), "mesh": packed, "mat": int(ed.recipe().mat)}): show_toast("Uploading the model...")

# ---- Make it real --------------------------------------------------------------------------------------------------------------------------------
func _open_real() -> void:
	if dialog and is_instance_valid(dialog): dialog.queue_free()
	var inf: Dictionary = ed.info()
	dialog = PanelContainer.new()
	dialog.set_anchors_and_offsets_preset(Control.PRESET_CENTER); dialog.grow_horizontal = Control.GROW_DIRECTION_BOTH; dialog.grow_vertical = Control.GROW_DIRECTION_BOTH
	dialog.custom_minimum_size = Vector2(420, 0)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 10); dialog.add_child(vb)
	vb.add_child(UIKit.label("Make it real", 30, BYTheme.TEXT, "Display"))
	if not inf.ok: vb.add_child(lbl("There is nothing to bake yet.", BYTheme.MUTED))
	else:
		var s: Vector3 = inf.size
		vb.add_child(lbl("%.2f × %.2f × %.2f m, about %.1f kg of %s." % [s.x, s.y, s.z, inf.mass, inf.material.to_lower()], BYTheme.TEXT, 16))
		vb.add_child(lbl("It becomes a physics prop with up to %d convex pieces. You can weld it, physgun it and save it like any prop." % ForgeBake.MAX_HULLS, BYTheme.MUTED, 14))
	_real_name = UIKit.line_edit("Name", ed.cm().name, 32); vb.add_child(_real_name)
	_real_spawn = CheckBox.new(); _real_spawn.text = "Place it next to the bench"; _real_spawn.button_pressed = true; _real_spawn.focus_mode = Control.FOCUS_NONE; vb.add_child(_real_spawn)
	var h := _row(vb)
	h.add_child(UIKit.spacer(true))
	h.add_child(btn("Cancel", func(): dialog.queue_free(), "Ghost"))
	var go := btn("Make it real", func(): ed.act_make_real(_real_name.text, _real_spawn.button_pressed); dialog.queue_free(); show_toast("Working on it..."), "Primary"); go.disabled = not inf.ok
	h.add_child(go)
	root.add_child(dialog)
	_real_name.grab_focus(); _real_name.select_all()
