class_name WWearPanel
extends VBoxContainer
## Wear from the Forge: a finished shape becomes a wearable. Choose the point on the character (tap its marker, or the list), place it
## (move, turn, scale, or "Fit to the box"), say which role each painted colour plays, name it, set how much a long part sways, read the
## live checks, then save, wear and share it. The shape shows on the character at once.
##
## The host is a screen that owns a character preview and an Outfit draft: the wardrobe (WardrobeScreen) or the Forge's own dialog
## (ForgeWearDialog). It must have `draft: Outfit`, `preview: WardrobePreview`, `say(text, warn)` and `changed()`.
## Models with more triangles than an item may have are simplified automatically; the panel shows before and after.
signal finished(action: String, id: PackedByteArray)    ## "cancel", "saved" or "worn"
const PLACE_STEP := 0.02
var s: Control
var item := {}
var _name: LineEdit
var _point: OptionButton
var _checks: VBoxContainer
var _roles_box: VBoxContainer
var _roles: Array[OptionButton] = []
var _wobble: HSlider
var _remix_line: Label
var _noremix: CheckBox
var _checks_holder: VBoxContainer
var _compare_box: HBoxContainer
var _before_vp: SubViewport
var _after_vp: SubViewport
var _save_btn: Button
var _wear_btn: Button
var _share_row: HBoxContainer
var _preview_key := PackedByteArray()
var _preview_idx := -1
var _temp: Array[String] = []
var _busy := false
var _last := {}                ## the checks of the item as it is now: {ok, reason, tris, aabb, info}
var _soon := false
var _gen := 0                  ## grows with every change; an answer from an older bake is ignored
var _saved := PackedByteArray()
var _palette: Array = []
var _active := false
var _before_gen := -1

func _init(host: Control) -> void:
	s = host
	add_theme_constant_override("separation", 8)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var v := UIKit.vbox(10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	v.add_child(UIKit.caps("Wear this shape"))
	var row := UIKit.hbox(8)
	_name = UIKit.line_edit("Name", "", WardrobeItem.MAX_NAME)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.text_changed.connect(func(t: String): item["name"] = t; _changed_soon())
	row.add_child(_name)
	_point = UIKit.option(Wardrobe.BOX.keys().map(func(k): return Wardrobe.POINT_TITLES[k]))
	_point.item_selected.connect(func(i: int): _set_point(Wardrobe.BOX.keys()[i]))
	row.add_child(_point)
	v.add_child(row)
	_remix_line = UIKit.label("", 17, BYTheme.AMBER)
	_remix_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_remix_line)
	var hint := UIKit.muted("Tap a dot on the character to choose where it is worn.", 16)
	v.add_child(hint)
	v.add_child(UIKit.caps("Place it (stays inside the size box)"))
	var g := GridContainer.new(); g.columns = 6
	g.add_theme_constant_override("h_separation", 6); g.add_theme_constant_override("v_separation", 6)
	var cells := [["Left", "pos", 0, -PLACE_STEP], ["Right", "pos", 0, PLACE_STEP], ["Down", "pos", 1, -PLACE_STEP], ["Up", "pos", 1, PLACE_STEP], ["Back", "pos", 2, -PLACE_STEP], ["Forward", "pos", 2, PLACE_STEP],
		["Turn <", "rot", 1, -15.0], ["Turn >", "rot", 1, 15.0], ["Tilt <", "rot", 0, -15.0], ["Tilt >", "rot", 0, 15.0], ["Smaller", "scale", -1, 0.9], ["Larger", "scale", -1, 1.1]]
	for c: Array in cells:
		var b := UIKit.button(c[0], "", func(): _move(c[1], c[2], c[3]))
		b.custom_minimum_size = Vector2(100, 48); b.add_theme_font_size_override("font_size", 18)
		g.add_child(b)
	v.add_child(g)
	var fitrow := UIKit.hbox(8)
	var fit := UIKit.button("Fit to the box", "", func(): _fit())
	fit.custom_minimum_size = Vector2(0, 48); fit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var reset := UIKit.button("Reset placement", "", func(): _reset_place())
	reset.custom_minimum_size = Vector2(0, 48); reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fitrow.add_child(fit); fitrow.add_child(reset)
	v.add_child(fitrow)
	v.add_child(UIKit.caps("Colours of the shape: what each one is for"))
	_roles_box = UIKit.vbox(6)
	v.add_child(_roles_box)
	var wr := UIKit.hbox(10)
	wr.add_child(UIKit.label("Sway (long parts)", 20))
	_wobble = HSlider.new(); _wobble.min_value = 0; _wobble.max_value = 1; _wobble.step = 0.1
	_wobble.custom_minimum_size = Vector2(240, 48); _wobble.focus_mode = Control.FOCUS_NONE
	_wobble.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_wobble.value_changed.connect(func(x: float): item["wobble"] = x; _changed_soon())
	wr.add_child(_wobble)
	v.add_child(wr)
	_noremix = CheckBox.new(); _noremix.text = "Do not allow others to remix this shape"; _noremix.focus_mode = Control.FOCUS_NONE
	_noremix.toggled.connect(func(on: bool):
		if on: item["noremix"] = true
		else: item.erase("noremix")
		_changed_soon())
	v.add_child(_noremix)
	_checks_holder = UIKit.vbox(6)
	_checks_holder.add_child(UIKit.caps("Checks"))
	_compare_box = UIKit.hbox(10)
	_compare_box.visible = false
	_checks_holder.add_child(_compare_box)
	_checks = UIKit.vbox(4)
	_checks_holder.add_child(_checks)
	v.add_child(_checks_holder)
	_share_row = UIKit.hbox(8)
	_share_row.visible = false
	var code := UIKit.button("Copy code", "", func(): _share_code())
	var file := UIKit.button("Save file", "", func(): _share_file())
	for b: Button in [code, file]: b.custom_minimum_size = Vector2(0, 48); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _share_row.add_child(b)
	add_child(_share_row)
	var btns := UIKit.hbox(10)
	var cancel := UIKit.button("Cancel", "", func(): _end("cancel")); cancel.custom_minimum_size = Vector2(0, 56)
	_save_btn = UIKit.button("Save", "", func(): _end("saved")); _save_btn.custom_minimum_size = Vector2(0, 56)
	_wear_btn = UIKit.button("Wear this", "Primary", func(): _end("worn")); _wear_btn.custom_minimum_size = Vector2(0, 56)
	for b: Button in [cancel, _save_btn, _wear_btn]: b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; btns.add_child(b)
	add_child(btns)

## Lets the host put the live checks (and the before and after pictures) somewhere else on its screen. Returns the control.
func take_checks() -> Control:
	if _checks_holder.get_parent() != null: _checks_holder.get_parent().remove_child(_checks_holder)
	return _checks_holder

## Starts the flow for a recipe in the Forge format. `opts`: fg (true for a model made in the Forge), based_on (item id this is a remix or a new version of), credit (maker of
## that item), roles. The recipe ends in a `move` feature that this panel edits.
func begin(recipe: Dictionary, item_name: String, point: String, opts := {}) -> void:
	var rec := recipe.duplicate(true)
	if opts.get("fg", false) or ForgeWear.is_forge(rec):   ## from the Forge: its own baker; any other recipe (primitives) keeps the built-in one
		rec["fg"] = 1
		for k in ["coll", "nid"]: rec.erase(k)
	var feats: Array = rec.get("features", [])
	var top := 0
	for f: Dictionary in feats: top = maxi(top, int(f.get("id", 0)))
	if feats.is_empty() or str((feats[feats.size() - 1] as Dictionary).get("type", "")) != "move" or (feats[feats.size() - 1] as Dictionary).get("sup", false):
		feats.append({"id": top + 1, "type": "move", "p": {"pos": [0.0, 0.0, 0.0], "rot": [0.0, 0.0, 0.0], "scale": [1.0, 1.0, 1.0]}, "sup": false})
		rec["features"] = feats
	var roles: Array = (opts.get("roles", ["main", "second", "trim"]) as Array).duplicate()
	item = {"v": 1, "name": WardrobeItem.clean_name(item_name), "point": point if Wardrobe.wearable_point(point) else "head_top", "recipe": rec,
		"roles": roles, "wobble": float(opts.get("wobble", 0.0)), "based_on": str(opts.get("based_on", ""))}
	if opts.get("noremix", false): item["noremix"] = true
	if str(opts.get("credit", "")) != "" and item.based_on != "": item["credit"] = str(opts.credit)
	_busy = true
	_active = true
	_name.text = item.name
	_point.selected = Wardrobe.BOX.keys().find(item.point)
	_wobble.value = item.wobble
	_noremix.button_pressed = item.has("noremix")
	_busy = false
	_saved = PackedByteArray()
	_share_row.visible = false
	var line := ""
	if item.based_on != "":
		var o := ItemStore.lookup(str(item.based_on))
		var orig := str(o.item.name) if not o.is_empty() else "an item"
		line = "A new version of %s." % orig if opts.get("own", false) else "Remix of %s%s: the credit travels with it." % [orig, (" by " + str(item.credit)) if item.has("credit") else ""]
	_remix_line.text = line
	_remix_line.visible = line != ""
	if s.preview != null:
		s.preview.pick_points = true
		s.preview.select_point(item.point)
		if not s.preview.point_picked.is_connected(_set_point): s.preview.point_picked.connect(_set_point)
		s.preview.set_close_up(item.point in ["head_top", "hair", "face", "neck"])
	_clear_preview()
	_recheck()

func refresh() -> void:
	if not _active: return
	_recheck()

func _set_point(point: String) -> void:
	if _busy or item.is_empty() or point == item.point: return
	item["point"] = point
	_busy = true
	_point.selected = Wardrobe.BOX.keys().find(point)
	_busy = false
	if s.preview != null:
		s.preview.select_point(point)
		s.preview.set_close_up(point in ["head_top", "hair", "face", "neck"])
	_recheck()

func _move_feature() -> Dictionary:
	var feats: Array = item.recipe.features
	return (feats[feats.size() - 1] as Dictionary).p

func _move(kind: String, axis: int, delta: float) -> void:
	var p := _move_feature()
	if kind == "scale":
		var sc: Array = p.get("scale", [1.0, 1.0, 1.0])
		p["scale"] = [clampf(float(sc[0]) * delta, 0.1, 10.0), clampf(float(sc[1]) * delta, 0.1, 10.0), clampf(float(sc[2]) * delta, 0.1, 10.0)]
	else:
		var a: Array = p.get(kind, [0.0, 0.0, 0.0])
		a[axis] = snappedf(float(a[axis]) + delta, 0.0001)
		p[kind] = a
	_recheck()

func _reset_place() -> void:
	var p := _move_feature()
	p["pos"] = [0.0, 0.0, 0.0]; p["rot"] = [0.0, 0.0, 0.0]; p["scale"] = [1.0, 1.0, 1.0]
	_recheck()

## Scales the shape down when it is larger than the point's box and puts it in the middle of it; a hat or hair sits on top of the point.
func _fit() -> void:
	var saved := _move_feature().duplicate(true)
	var p := _move_feature()
	p["pos"] = [0.0, 0.0, 0.0]; p["rot"] = saved.get("rot", [0.0, 0.0, 0.0]); p["scale"] = [1.0, 1.0, 1.0]
	var probe := WardrobeItem.sanitize(item)
	_move_feature()["pos"] = saved.pos; _move_feature()["scale"] = saved.scale
	if probe.is_empty(): return
	var point: String = item.point
	ItemBaker.request(probe.recipe, {"max_tris": Wardrobe.ITEM_TRIS}, func(r: Dictionary):
		if not r.get("ok", false) or item.is_empty() or item.point != point: return
		var box: AABB = r.aabb
		var limit: Vector3 = Wardrobe.BOX[point]
		var sc := minf(1.0, 0.96 * minf(limit.x / maxf(box.size.x, 0.001), minf(limit.y / maxf(box.size.y, 0.001), limit.z / maxf(box.size.z, 0.001))))
		var centre := box.get_center()
		var want_y := (-0.02 + sc * box.size.y * 0.5) if point in ["head_top", "hair"] else 0.0
		var q := _move_feature()
		q["scale"] = [snappedf(sc, 0.0001), snappedf(sc, 0.0001), snappedf(sc, 0.0001)]
		q["pos"] = [snappedf(-sc * centre.x, 0.0001), snappedf(want_y - sc * centre.y, 0.0001), snappedf(-sc * centre.z, 0.0001)]
		_recheck())

func _set_role(i: int, k: int) -> void:
	if _busy: return
	var roles: Array = item.roles
	while roles.size() <= i: roles.append("main")
	roles[i] = Wardrobe.ROLES[k]
	_changed_soon()

## Typing and dragging a slider fire many events: the checks run once, shortly after the last one.
func _changed_soon() -> void:
	if _soon: return
	_soon = true
	get_tree().create_timer(0.2).timeout.connect(func():
		_soon = false
		if is_inside_tree(): _recheck())

# --- the checks, built on a worker thread ------------------------------------------------------------------------------------
func _recheck() -> void:
	if _busy or item.is_empty(): return
	var clean := WardrobeItem.sanitize(item)
	_gen += 1
	var gen := _gen
	_saved = PackedByteArray()
	_share_row.visible = false
	_line_clear()
	_set_buttons(false)
	if clean.is_empty():
		_last = {"ok": false, "reason": "the shape could not be read", "tris": 0}
		_show_result(_last, {})
		return
	_line("Building the shape...", true, "")
	var started := Time.get_ticks_usec()
	## The check runs with the server's time budget, the strictest one an item meets: a shape that only a patient machine can build
	## would be refused when it is shared. If only the author's own (more patient) budget builds it, it is allowed but flagged slow.
	ItemBaker.request(clean.recipe, {"max_tris": Wardrobe.ITEM_TRIS, "roles": clean.roles, "budget": "server"}, func(strict: Dictionary):
		if gen != _gen or not _active: return
		if strict.get("slow", false):
			ItemBaker.request(clean.recipe, {"max_tris": Wardrobe.ITEM_TRIS, "roles": clean.roles, "budget": "client"}, func(patient: Dictionary):
				if gen != _gen or not _active: return
				var info: Dictionary = patient.duplicate()
				info["slow_warn"] = patient.get("ok", false)
				_finish_check(clean, info, started))
			return
		_finish_check(clean, strict, started))

func _finish_check(clean: Dictionary, info: Dictionary, started: int) -> void:
	var r: Dictionary
	if info.get("ok", false): r = Wardrobe.validate(clean)
	else: r = {"ok": false, "reason": str(info.get("reason", "the shape was refused")), "tris": 0, "aabb": AABB()}
	r["ms"] = (Time.get_ticks_usec() - started) / 1000.0
	_last = r
	_show_result(r, info)

func _line_clear() -> void:
	for c in _checks.get_children(): c.queue_free()

func _show_result(r: Dictionary, info: Dictionary) -> void:
	_line_clear()
	var built := bool(info.get("ok", false))
	_palette = info.get("palette", []) if built else []
	_line("The shape builds", built, "" if built else str(r.get("reason", info.get("reason", ""))))
	var tris := int(info.get("tris", 0))
	_line("%d of %d triangles" % [tris, Wardrobe.ITEM_TRIS], built and tris <= Wardrobe.ITEM_TRIS and tris > 0, "")
	if built and int(info.get("simplified_from", 0)) > 0:
		_line("Simplified automatically from %d to %d triangles (see the pictures)" % [int(info.simplified_from), tris], true, "")
	var box_ok := bool(r.get("ok", false))
	_line("Fits the %s box" % Wardrobe.POINT_TITLES[item.point].to_lower(), box_ok, "" if box_ok else str(r.get("reason", "")))
	_line("No imported meshes, images or scripts", true, "")
	_line("Built in %.0f ms" % float(info.get("ms", r.get("ms", 0.0))), true, "")
	if built and (bool(info.get("slow_warn", false)) or float(info.get("max_feature_ms", 0.0)) > ForgeWear.WARN_FEATURE_MS):
		var why := "a busy server may refuse it for taking too long to build. Fewer segments or a smaller pattern make it safe." if bool(info.get("slow_warn", false)) \
			else "one step takes %.0f ms of the %d ms a server allows. Fewer segments or a smaller pattern would be safer." % [float(info.get("max_feature_ms", 0.0)), int(ForgeWear.SERVER_BUDGET.per_feature_ms)]
		_warn("Slow to build", why)
	_build_roles(info)
	_set_buttons(box_ok)
	if box_ok: _show_preview()
	else: _clear_preview(true)
	_update_compare(info)

func _warn(text: String, why: String) -> void:
	var l := UIKit.label("WARN " + text + ":  " + why, 18, BYTheme.AMBER)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_checks.add_child(l)

func _set_buttons(on: bool) -> void:
	_save_btn.disabled = not on
	_wear_btn.disabled = not on

func _line(text: String, ok: bool, why: String) -> void:
	var l := UIKit.label(("OK   " if ok else "NO   ") + text + ((":  " + why) if why != "" else ""), 18, BYTheme.GOOD if ok else BYTheme.AMBER)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_checks.add_child(l)

## One row per colour the model was painted with (at most three: an item has three roles; more share the last one).
func _build_roles(info: Dictionary) -> void:
	for c in _roles_box.get_children(): c.queue_free()
	_roles.clear()
	if not bool(info.get("ok", false)): return
	var rec: Dictionary = item.recipe
	var n := mini(_palette.size(), Wardrobe.ITEM_REGIONS)
	var roles: Array = item.roles
	for i in n:
		var row := UIKit.hbox(10)
		var sw := ColorRect.new(); sw.custom_minimum_size = Vector2(44, 44); sw.color = _palette_color(int(_palette[i]), int(rec.get("mat", 2)))
		row.add_child(sw)
		row.add_child(UIKit.label("Colour %d" % (i + 1), 18, BYTheme.MUTED))
		var o := UIKit.option(Wardrobe.ROLES.map(func(r): return r.capitalize()))
		o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_busy = true
		o.selected = maxi(0, Wardrobe.ROLES.find(str(roles[mini(i, roles.size() - 1)])))
		_busy = false
		o.item_selected.connect(func(k: int): _set_role(i, k))
		row.add_child(o); _roles.append(o)
		_roles_box.add_child(row)
	if _palette.size() > Wardrobe.ITEM_REGIONS:
		_roles_box.add_child(UIKit.muted("%d colours are used; an item has three, so the rest share the last one." % _palette.size(), 16))
	elif _palette.size() <= 1:
		_roles_box.add_child(UIKit.muted("Paint faces in the Forge with other colours to give them roles of their own.", 16))

static func _palette_color(id: int, mat: int) -> Color:
	if id <= 0: return ForgeSchema.MATERIALS[clampi(mat, 0, ForgeSchema.MATERIALS.size() - 1)].color
	return ForgeSchema.PALETTE[clampi(id - 1, 0, ForgeSchema.PALETTE.size() - 1)]

# --- before and after simplifying --------------------------------------------------------------------------------------------
func _update_compare(info: Dictionary) -> void:
	var simplified := bool(info.get("ok", false)) and int(info.get("simplified_from", 0)) > 0
	_compare_box.visible = simplified
	if not simplified:
		for c in _compare_box.get_children(): c.queue_free()
		return
	var clean := WardrobeItem.sanitize(item)
	if clean.is_empty() or DisplayServer.get_name() == "headless": return
	var gen := _gen
	_before_gen = gen
	ItemBaker.request(clean.recipe, {"max_tris": 40000, "roles": clean.roles, "mesh": true}, func(before: Dictionary):
		if gen != _gen or not _active or not before.get("ok", false): return
		for c in _compare_box.get_children(): c.queue_free()
		_compare_box.add_child(_wire_view("Before: %d triangles" % int(before.tris), before.mesh, before.aabb))
		_compare_box.add_child(_wire_view("After: %d triangles" % int(info.tris), ForgeWear.mesh_of(info, item.roles), info.aabb)))

## A small turntable picture of a mesh with its triangle edges drawn.
func _wire_view(caption: String, mesh: Mesh, box: AABB) -> Control:
	var col := UIKit.vbox(4)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var c := SubViewportContainer.new(); c.stretch = true; c.custom_minimum_size = Vector2(170, 130)
	var vp := SubViewport.new(); vp.own_world_3d = true; vp.transparent_bg = false; vp.msaa_3d = Viewport.MSAA_4X
	vp.debug_draw = Viewport.DEBUG_DRAW_WIREFRAME
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	c.add_child(vp)
	var mi := MeshInstance3D.new(); mi.mesh = mesh
	var white := StandardMaterial3D.new(); white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; white.albedo_color = Color(0.95, 0.75, 0.35)
	mi.material_override = white
	vp.add_child(mi)
	var cam := Camera3D.new(); cam.fov = 30.0
	vp.add_child(cam)
	var radius := maxf(box.size.length() * 0.5, 0.05)
	var centre := box.get_center()
	cam.look_at_from_position(centre + Vector3(0.6, 0.5, 1.0).normalized() * radius / sin(deg_to_rad(15.0)) * 1.05, centre, Vector3.UP)
	var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color(0.13, 0.14, 0.17)
	cam.environment = env
	col.add_child(c)
	col.add_child(UIKit.label(caption, 16, BYTheme.MUTED))
	return col

# --- the character -------------------------------------------------------------------------------------------------------------
func _show_preview() -> void:
	var clean := WardrobeItem.sanitize(item)
	if clean.is_empty(): return
	var key := WardrobeItem.id_of(clean)
	var hex := Wardrobe.hex(key)
	_clear_preview(true)
	for old in _temp: if old != hex and not WardrobeStore.is_kept_on_disk(old): WardrobeStore.uncache(old)   ## only the newest preview stays in memory
	_temp = _temp.filter(func(h: String): return h == hex)
	if not WardrobeStore.bank.has(hex): _temp.append(hex)
	WardrobeStore.bank[hex] = clean
	var a := Outfit.Acc.new(); a.key = key; a.point = Wardrobe.POINTS.find(clean.point)
	s.draft.acc.append(a)
	_preview_idx = s.draft.acc.size() - 1; _preview_key = key
	s.preview.show_look(s.draft)

func _clear_preview(keep_open := false) -> void:
	if _preview_idx >= 0 and _preview_idx < s.draft.acc.size() and s.draft.acc[_preview_idx].key == _preview_key: s.draft.acc.remove_at(_preview_idx)
	_preview_idx = -1; _preview_key = PackedByteArray()
	if not keep_open and s.draft != null: s.changed()

# --- finishing -----------------------------------------------------------------------------------------------------------------
## The item as it will be kept: signed with the maker's name when this player has a maker key and a name.
func _finished_item() -> Dictionary:
	var clean := WardrobeItem.sanitize(item)
	if clean.is_empty(): return {}
	var name := str(Config.setting("maker_name", ""))
	if MakerKey.has_key() and ItemCheck.clean_name(name):
		var signed := MakerKey.sign_item(clean, name)
		if not signed.is_empty(): return signed
	return clean

func _end(action: String) -> void:
	if action == "cancel":
		_leave()
		finished.emit("cancel", PackedByteArray())
		return
	if not bool(_last.get("ok", false)): return
	var id := Wardrobe.keep(_finished_item())
	if id.is_empty():
		s.say("Could not save the item: it was not accepted.", true)
		return
	_saved = id
	for hex in _temp: if hex != Wardrobe.hex(id): WardrobeStore.uncache(hex)
	_temp = _temp.filter(func(h: String): return h == Wardrobe.hex(id))
	_share_row.visible = true
	if action == "worn":
		_leave(true)
		finished.emit("worn", id)
	else:
		s.say("Saved \"%s\" to your items. Copy its code or save it as a file to share it." % item.name)
		finished.emit("saved", id)

## Stops listening to the character and drops the preview piece.
func _leave(clear := true) -> void:
	_active = false
	_gen += 1
	if clear: _clear_preview(true)
	if s.preview != null:
		s.preview.pick_points = false
		if s.preview.point_picked.is_connected(_set_point): s.preview.point_picked.disconnect(_set_point)
	if clear:
		for hex in _temp: WardrobeStore.uncache(hex)
		_temp.clear()

func _kept_item() -> Dictionary:
	return WardrobeStore.item_of(Wardrobe.hex(_saved)) if not _saved.is_empty() else {}

func _share_code() -> void:
	var it := _kept_item()
	if it.is_empty(): return
	var code := ItemCodec.to_code(it)
	if code == "": s.say("This item is too large for a code. Save it as a file.", true); return
	DisplayServer.clipboard_set(code)
	s.say("Code copied (%d characters). Paste it in the Store's Added tab on any copy of the game." % code.length())

func _share_file() -> void:
	var it := _kept_item()
	if it.is_empty() or ShareHub.instance == null: return
	var path := ShareHub.instance.store.export_file(it)
	s.say("Saved to %s" % ProjectSettings.globalize_path(path) if path != "" else "Could not write the file.", path == "")

## The saved item's file path, for tests and the share row.
func exported_path() -> String:
	var it := _kept_item()
	return ShareHub.instance.store.export_file(it) if not it.is_empty() and ShareHub.instance != null else ""
