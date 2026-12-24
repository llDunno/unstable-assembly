class_name ForgeEditor
extends Control
## The modeler window: camera, picking, gizmos, and every edit as a callable action (act_*). The panels are built by ForgeUi;
## the sketch editor is ForgeSketchTool. Input comes only through the actions of ForgeInput, so touch and rebinding can reuse it.
signal closed
signal changed          ## selection, tool or mode changed (panels refresh)

const MIN_SIZE := ForgeSchema.MIN_SIZE
const DEFAULT_SIZE := {"box": [0.3, 0.3, 0.3], "cylinder": [0.3, 0.3, 0.3], "cone": [0.3, 0.3, 0.3], "sphere": [0.3, 0.3, 0.3], "torus": [0.4, 0.1, 0.4], "wedge": [0.3, 0.3, 0.3]}
const SNAPS := [0.01, 0.05, 0.25]
const SEND_INTERVAL := 0.06

var mgr: ForgeManager
var view: ForgeView
var cam: Camera3D
var ui: ForgeUi
var sketcher: ForgeSketchTool
var model_id := 0
var mode := "clay"                ## clay | workshop
var tool := "select"              ## select | place | pushpull | paint | measure | facepick
var gizmo_tool := "move"
var place_type := ""
var op_mode := "add"
var paint_color := 1
var tag_kind := "axle"
var sel := 0                      ## selected feature id
var sel_patch := -1
var sel_edge := -1
var hover_patch := -1
var hover_edge := -1
var hover_feature := 0
var hot_handle := ""
var snap_index := 0
var yaw := 0.7
var pitch := -0.5
var dist := 2.4
var target := Vector3(0, 0.3, 0)
var drag := {}
var ghost := {}                   ## place preview {xf, size}
var measure_pts: Array[Vector3] = []
var pick_target := {}             ## when tool == facepick: {fid, key}
var section := 0.0                ## 0 = off, else clip height
var show_hulls := false
var wear_dialog: ForgeWearDialog
var wear_opts := {}                ## where the model on the bench comes from (set by ForgeEdit): based_on, credit, roles, own
var guide_point := ""              ## the point of the character shown as a guide while modelling a wearable ("" = off)
var _prev_cam: Camera3D
var _prev_mouse := Input.MOUSE_MODE_CAPTURED
var _send_t := 0.0
var _last_cursor_t := 0.0
var _pending_select := 0
var _hulls_node: MeshInstance3D
var _frame_target := Vector3.ZERO
var _anim := 0.0

func open(m: ForgeManager, v: ForgeView, id: int) -> void:
	mgr = m; view = v; model_id = id
	ForgeInput.ensure()
	_prev_cam = get_viewport().get_camera_3d()
	_prev_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Engine.set_meta("ui_modal", true)
	cam = Camera3D.new(); cam.fov = 55.0; cam.near = 0.02; cam.far = 200.0; view.add_child(cam); cam.current = true
	view.set_editing(true)
	_hide_hud()
	if sketcher == null: sketcher = ForgeSketchTool.new(); sketcher.setup(self)
	if ui == null: ui = ForgeUi.new(); ui.build(self)
	visible = true
	mgr.model_changed.connect(_on_model_changed)
	mgr.result_changed.connect(_on_result_changed)
	_apply_camera()
	changed.emit()

var _hidden_layers: Array[CanvasLayer] = []

## The game's own HUD would sit on top of the editor; hide it while we work and put it back afterwards.
func _hide_hud() -> void:
	_hidden_layers.clear()
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		var cl := n as CanvasLayer
		if cl.visible and not cl.is_ancestor_of(self) and cl != get_parent():
			cl.visible = false; _hidden_layers.append(cl)

func _show_hud() -> void:
	for cl in _hidden_layers: if is_instance_valid(cl): cl.visible = true
	_hidden_layers.clear()

func close() -> void:
	if not visible: return
	if wear_dialog != null and wear_dialog.visible: wear_dialog.close()
	if guide_point != "": view.set_guide(""); guide_point = ""
	wear_opts = {}
	if sketcher and sketcher.active: sketcher.finish(true)
	visible = false
	if mgr.model_changed.is_connected(_on_model_changed): mgr.model_changed.disconnect(_on_model_changed)
	if mgr.result_changed.is_connected(_on_result_changed): mgr.result_changed.disconnect(_on_result_changed)
	Net.to_server(ForgeNet.CLOSE_REQ, [model_id])
	view.set_editing(false)
	_show_hud()
	if cam: cam.queue_free(); cam = null
	if _prev_cam and is_instance_valid(_prev_cam): _prev_cam.current = true
	Input.mouse_mode = _prev_mouse if _prev_mouse == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
	Engine.set_meta("ui_modal", false)
	closed.emit()

# ---- model access ----------------------------------------------------------------------------------------------------
func cm() -> Dictionary: return mgr.cmodels.get(model_id, {})
func recipe() -> Dictionary: return mgr.view_recipe(model_id)
func result() -> ForgeResult: return cm().get("result")
func can_edit() -> bool:
	var c := cm()
	if c.is_empty(): return false
	var me := Net.my_id()
	var p: PlayerInfo = Game.players.get(me)
	return me == c.owner or c.helpers.has(me) or c.open or (p != null and p.admin) or (me == 1 and not Net.is_dedicated())
func feature(id: int) -> Dictionary: return ForgeRecipe.get_feature(recipe(), id)
func vars() -> Dictionary:
	var r := result()
	return r.var_values if r else {}

func eval_num(v: Variant, fallback := 0.0) -> float:
	var x := ForgeExpr.eval(v, vars())
	return fallback if is_nan(x) else x

func eval_v3(a: Array, fallback := Vector3.ZERO) -> Vector3:
	return Vector3(eval_num(a[0], fallback.x), eval_num(a[1], fallback.y), eval_num(a[2], fallback.z))

## numbers of a primitive feature: pos, rot (degrees), size and the xf
func feat_xf(f: Dictionary) -> Dictionary:
	if f.is_empty() or not f.type in ForgeSchema.PRIM: return {}
	var p: Dictionary = f.p
	var pos := eval_v3(p.pos); var rot := eval_v3(p.rot); var size := eval_v3(p.size, Vector3.ONE * 0.3)
	return {"pos": pos, "rot": rot, "size": size, "xf": Transform3D(ForgeEval.euler_basis(rot), pos)}

func _on_model_changed(id: int) -> void:
	if id != model_id: return
	if _pending_select != 0 and not feature(_pending_select).is_empty(): sel = _pending_select; _pending_select = 0
	if sel != 0 and feature(sel).is_empty() and _pending_select == 0: sel = 0
	changed.emit()

func _on_result_changed(id: int) -> void:
	if id != model_id: return
	changed.emit()

# ---- actions (everything the UI does goes through these) ------------------------------------------------------------------
func send(op: Dictionary) -> int:
	if not can_edit():
		mgr.note.emit("You can watch this model. Ask the owner to let you edit.")
		return 0
	return mgr.send_op(model_id, op)

func act_set_mode(m: String) -> void:
	mode = m
	if sketcher.active and m == "clay": sketcher.finish(true)
	changed.emit()

func act_set_tool(t: String) -> void:
	if sketcher.active and t != "select": sketcher.finish(true)
	tool = t; ghost = {}; view.hl_face.visible = false
	if t != "place": place_type = ""
	measure_pts.clear()
	changed.emit()

func act_begin_place(type: String) -> void:
	place_type = type; tool = "place"; changed.emit()

func act_add_primitive(type: String, pos := Vector3.ZERO, size := Vector3.ZERO, op := "", rot := Vector3.ZERO) -> int:
	var f := ForgeSchema.default_feature(type)
	var sz: Vector3 = size if size != Vector3.ZERO else Vector3(DEFAULT_SIZE[type][0], DEFAULT_SIZE[type][1], DEFAULT_SIZE[type][2])
	f.p.pos = [pos.x, pos.y, pos.z]; f.p.size = [sz.x, sz.y, sz.z]; f.p.rot = [rot.x, rot.y, rot.z]
	f.p.op = op if op != "" else op_mode
	var predicted: int = int(cm().recipe.get("nid", 1)) + cm().pending.filter(func(p): return p.op.o == "add").size()
	if send({"o": "add", "f": f}) == 0: return 0
	_pending_select = predicted; sel = predicted
	changed.emit()
	return predicted

func act_add_feature(type: String, params := {}, at := -1) -> int:
	var f := ForgeSchema.default_feature(type)
	for k: String in params: f.p[k] = params[k]
	var predicted: int = int(cm().recipe.get("nid", 1)) + cm().pending.filter(func(p): return p.op.o == "add").size()
	if send({"o": "add", "f": f, "at": at}) == 0: return 0
	_pending_select = predicted; sel = predicted
	changed.emit()
	return predicted

func act_select(fid: int) -> void:
	sel = fid; sel_patch = -1; sel_edge = -1
	changed.emit()

func act_set(fid: int, key: String, value: Variant) -> void: send({"o": "set", "id": fid, "p": {key: value}})
func act_set_many(fid: int, p: Dictionary) -> void: send({"o": "set", "id": fid, "p": p})
func act_delete(fid: int) -> void:
	send({"o": "del", "id": fid})
	if sel == fid: sel = 0
	changed.emit()

func act_duplicate(fid: int) -> void:
	var f := feature(fid)
	if f.is_empty(): return
	var c: Dictionary = f.duplicate(true)
	c.name = f.name + " copy"
	if f.type in ForgeSchema.PRIM:
		c.p.pos = [eval_num(f.p.pos[0]) + 0.1, eval_num(f.p.pos[1]), eval_num(f.p.pos[2]) + 0.1]
	var predicted: int = int(cm().recipe.get("nid", 1)) + cm().pending.filter(func(p): return p.op.o == "add").size()
	send({"o": "add", "f": c}); _pending_select = predicted

func act_suppress(fid: int, on: bool) -> void: send({"o": "sup", "id": fid, "v": on})
func act_rename(fid: int, nm: String) -> void: send({"o": "name", "id": fid, "v": nm})
func act_move_feature(fid: int, to_index: int) -> void: send({"o": "move", "id": fid, "at": to_index})
func act_undo() -> void: Net.to_server(ForgeNet.UNDO_REQ, [model_id, false])
func act_redo() -> void: Net.to_server(ForgeNet.UNDO_REQ, [model_id, true])
func act_set_var(k: String, expr: String) -> void: send({"o": "var", "k": k, "v": expr})
func act_del_var(k: String) -> void: send({"o": "unvar", "k": k})
func act_material(i: int) -> void: send({"o": "mat", "v": i})
func act_base_color(i: int) -> void: send({"o": "base", "v": i})
## "Wear this": opens the placement window with the model as it is now. `opts`: based_on, credit, roles, own (see WWearPanel.begin).
func act_wear(opts := {}) -> bool:
	var r := result()
	if r == null or not r.ok():
		mgr.note.emit("There is nothing to wear yet.")
		return false
	if wear_dialog == null:
		wear_dialog = ForgeWearDialog.new(); wear_dialog.name = "WearDialog"
		add_child(wear_dialog)
	var point := guide_point if guide_point != "" else "head_top"
	var o := {"fg": true}
	o.merge(wear_opts, true)
	o.merge(opts, true)
	wear_dialog.open(recipe().duplicate(true), str(cm().get("name", "Forged item")), point, o)
	return true

## The guide: the player's own character around `point`, with the size box. "" turns it off.
func act_guide(point: String) -> void:
	guide_point = point
	view.set_guide(point)
	if point != "":
		target = Vector3.ZERO; dist = 0.95 if point in ["head_top", "hair", "face", "neck"] else 1.8
		_apply_camera()
	changed.emit()

func act_make_real(nm: String, spawn: bool) -> void: Net.to_server(ForgeNet.BAKE_REQ, [model_id, nm, spawn])
func act_set_section(h: float) -> void: section = h; _apply_section()

func face_ref(patch: int) -> Dictionary:
	var pt: Dictionary = view.patch_data
	if patch < 0 or patch >= pt.get("count", 0): return {}
	var n: Vector3 = pt.normals[patch]; var c: Vector3 = pt.centers[patch]
	return {"n": [n.x, n.y, n.z], "c": [c.x, c.y, c.z], "p": pt.planar[patch] == 1, "ar": maxf(float(pt.areas[patch]), 0.0001)}

func act_paint(patch: int, color: int) -> void:
	var ref := face_ref(patch)
	if ref.is_empty(): return
	# reuse an earlier paint feature on the same face
	for f: Dictionary in recipe().features:
		if f.type == "paint" and f.p.face.has("n") and ForgeEval.resolve_patch(view.patch_data, f.p.face, view.shown_solid) == patch:
			act_set(f.id, "c", color); return
	act_add_feature("paint", {"face": ref, "c": color})

## Tag a face as an axle (a wheel) or a lever, or take the tag away (kind ""). One tag per face; a part is one kind.
func act_tag(patch: int, kind: String) -> void:
	var ref := face_ref(patch)
	if ref.is_empty(): return
	for f: Dictionary in recipe().features:
		if f.type == "tag" and f.p.face.has("n") and ForgeEval.resolve_patch(view.patch_data, f.p.face, view.shown_solid) == patch:
			if kind == "": act_delete(f.id)
			else: act_set(f.id, "kind", kind)
			return
	if kind == "": return
	if not ref.p: mgr.note.emit("A part tag needs a flat face"); return
	for f2: Dictionary in recipe().features:
		if f2.type == "tag" and f2.p.kind != kind: mgr.note.emit("A part is either a wheel or a lever: remove the other tag first"); return
	act_add_feature("tag", {"face": ref, "kind": kind})

func _tag_on(patch: int) -> bool:
	for f: Dictionary in recipe().features:
		if f.type == "tag" and f.p.face.has("n") and ForgeEval.resolve_patch(view.patch_data, f.p.face, view.shown_solid) == patch: return true
	return false

func act_push_pull(patch: int, d: float) -> int:
	var ref := face_ref(patch)
	if ref.is_empty() or not ref.p: mgr.note.emit("Push/pull needs a flat face"); return 0
	return act_add_feature("push_pull", {"face": ref, "d": d})

## Clay "Round" slider: one whole-body round at the end of the history.
func act_round(r: float) -> void:
	var existing := 0
	for f: Dictionary in recipe().features: if f.type == "round" and f.p.edges.is_empty(): existing = f.id
	if r < 0.002:
		if existing != 0: act_delete(existing)
	elif existing != 0: act_set(existing, "r", r)
	else: act_add_feature("round", {"r": r})

func round_value() -> float:
	for f: Dictionary in recipe().features: if f.type == "round" and f.p.edges.is_empty(): return eval_num(f.p.r)
	return 0.0

# ---- camera -------------------------------------------------------------------------------------------------------------------
func act_frame() -> void:
	var r := result()
	if r != null and r.ok():
		var bb := r.solid.bounds()
		_frame_target = bb.get_center()
		dist = clampf(bb.size.length() * 1.4 + 0.5, 0.8, 24.0)
	else: _frame_target = Vector3(0, 0.3, 0); dist = 2.4
	target = _frame_target
	_apply_camera()

func _apply_camera() -> void:
	if cam == null: return
	var rot := Basis.from_euler(Vector3(pitch, yaw, 0))
	cam.transform = Transform3D(rot, target + rot.z * dist)

## Look at the target from the side `normal` points to.
func view_along(normal: Vector3) -> void:
	var n := normal.normalized()
	pitch = clampf(-asin(clampf(n.y, -1.0, 1.0)), -1.5, 1.5)
	yaw = atan2(n.x, n.z)
	_apply_camera()

func _apply_section() -> void:
	view.set_section(section)
	changed.emit()

# ---- input ----------------------------------------------------------------------------------------------------------------------
func _gui_input(e: InputEvent) -> void:
	if not visible or cam == null: return
	if e is InputEventMouseMotion: _motion(e)
	elif e is InputEventMouseButton: _button(e)

func _unhandled_key_input(e: InputEvent) -> void:
	if not visible or not e.is_pressed() or e.is_echo(): return
	if wear_dialog != null and wear_dialog.visible:
		if e.is_action_pressed("forge_close"): wear_dialog.close(); get_viewport().set_input_as_handled()
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit: return
	if e.is_action_pressed("forge_undo"): act_undo()
	elif e.is_action_pressed("forge_redo"): act_redo()
	elif e.is_action_pressed("forge_delete") and sel != 0: act_delete(sel)
	elif e.is_action_pressed("forge_move"): gizmo_tool = "move"; changed.emit()
	elif e.is_action_pressed("forge_scale"): gizmo_tool = "scale"; changed.emit()
	elif e.is_action_pressed("forge_rotate"): gizmo_tool = "rotate"; changed.emit()
	elif e.is_action_pressed("forge_frame"): act_frame()
	elif e.is_action_pressed("forge_toggle_mode"): act_set_mode("workshop" if mode == "clay" else "clay")
	elif e.is_action_pressed("forge_close"):
		if sketcher.active: sketcher.escape()
		elif tool != "select": act_set_tool("select")
		else: close()
	else: return
	get_viewport().set_input_as_handled()

func _button(e: InputEventMouseButton) -> void:
	if e.is_action("forge_zoom_in") and e.pressed: dist = clampf(dist * 0.9, 0.3, 30.0); _apply_camera(); return
	if e.is_action("forge_zoom_out") and e.pressed: dist = clampf(dist / 0.9, 0.3, 30.0); _apply_camera(); return
	if e.is_action("forge_orbit"):
		drag = {"kind": "orbit"} if e.pressed else {}
		if e.pressed and sketcher.active and not drag.is_empty(): sketcher.cancel_tool()
		return
	if e.is_action("forge_pan"): drag = {"kind": "pan"} if e.pressed else {}; return
	if e.is_action("forge_select"):
		if e.pressed: press(e.position)
		else: release(e.position)

func _motion(e: InputEventMouseMotion) -> void:
	var k: String = drag.get("kind", "")
	if k == "orbit" and Input.is_key_pressed(KEY_SHIFT): k = "pan"
	if k == "orbit":
		yaw -= e.relative.x * 0.006; pitch = clampf(pitch - e.relative.y * 0.006, -1.5, 1.5); _apply_camera(); return
	if k == "pan":
		var b := cam.global_transform.basis
		target += (-b.x * e.relative.x + b.y * e.relative.y) * dist * 0.0016; _apply_camera(); return
	update_pointer(e.position)

## Pointer moved (also callable from tests and from the touch layer)
func update_pointer(pos: Vector2) -> void:
	var ray := view.local_ray(cam, pos)
	if not drag.is_empty() and drag.kind != "orbit" and drag.kind != "pan": drag_update(ray); return
	if sketcher.active: sketcher.pointer(ray, pos); return
	hot_handle = view.gizmo_pick(ray) if sel != 0 else ""
	hover_feature = 0; hover_patch = -1; hover_edge = -1
	if hot_handle == "":
		match tool:
			"place": _update_ghost(ray)
			"select", "paint", "tag", "pushpull", "measure", "facepick", "edgepick":
				var h := view.pick_face(ray)
				if h.get("hit", false):
					hover_patch = h.patch
					if (tool == "select" and mode == "workshop") or tool == "edgepick":
						hover_edge = view.pick_edge(ray, 0.018 * dist / 2.4)
				if tool == "select" and mode == "clay": hover_feature = pick_feature(ray)
	view.highlight_patch(hover_patch, false)
	if hover_edge >= 0: view.highlight_edge(hover_edge, false)
	elif sel_edge >= 0: view.highlight_edge(sel_edge, true)
	else: view.hl_edge.visible = false
	_refresh_gizmo()

func press(pos: Vector2) -> void:
	var ray := view.local_ray(cam, pos)
	if sketcher.active: sketcher.click(ray, pos); return
	if hot_handle == "" and sel != 0: hot_handle = view.gizmo_pick(ray)
	if hot_handle != "" and sel != 0: drag_begin(hot_handle, ray); return
	match tool:
		"place": if not ghost.is_empty(): place_here()
		"paint":
			var h := view.pick_face(ray)
			if h.get("hit", false): act_paint(h.patch, paint_color)
		"tag":
			var ht := view.pick_face(ray)
			if ht.get("hit", false): act_tag(ht.patch, "" if _tag_on(ht.patch) and Input.is_key_pressed(KEY_SHIFT) else tag_kind)
		"pushpull":
			var h2 := view.pick_face(ray)
			if h2.get("hit", false): begin_push_pull(h2, ray)
		"measure":
			var h3 := view.pick_face(ray)
			if h3.get("hit", false):
				measure_pts.append(h3.point)
				if measure_pts.size() > 2: measure_pts = [h3.point]
				changed.emit()
		"facepick":
			var h4 := view.pick_face(ray)
			if h4.get("hit", false): finish_face_pick(h4.patch)
		"edgepick":
			var e5 := view.pick_edge(ray, 0.02 * dist / 2.4)
			if e5 >= 0: finish_edge_pick(e5)
		_:
			select_at(ray)

func release(_pos: Vector2) -> void:
	if not drag.is_empty() and drag.kind != "orbit" and drag.kind != "pan": drag_end()
	elif sketcher.active: sketcher.release()

func select_at(ray: Dictionary) -> void:
	var fid := pick_feature(ray)
	if fid != 0: act_select(fid); return
	var h := view.pick_face(ray)
	if h.get("hit", false) and mode == "workshop":
		var e := view.pick_edge(ray, 0.018 * dist / 2.4)
		sel_edge = e; sel_patch = h.patch if e < 0 else -1
		view.highlight_patch(sel_patch, true)
		if e >= 0: view.highlight_edge(e, true)
		changed.emit()
		return
	sel = 0; sel_patch = -1; sel_edge = -1; changed.emit()

## Nearest primitive feature whose oriented box the ray crosses.
func pick_feature(ray: Dictionary) -> int:
	var best := 0; var best_t := 1e9
	for f: Dictionary in recipe().features:
		if f.sup or not f.type in ForgeSchema.PRIM: continue
		var n := feat_xf(f)
		var inv: Transform3D = n.xf.affine_inverse()
		var o: Vector3 = inv * ray.o; var d: Vector3 = inv.basis * ray.d
		var h: Vector3 = n.size * 0.5
		var t0 := -1e9; var t1 := 1e9; var ok := true
		for i in 3:
			if absf(d[i]) < 1e-9:
				if absf(o[i]) > h[i]: ok = false; break
			else:
				var a := (-h[i] - o[i]) / d[i]; var b := (h[i] - o[i]) / d[i]
				t0 = maxf(t0, minf(a, b)); t1 = minf(t1, maxf(a, b))
		if ok and t0 <= t1 and t1 > 0.0:
			var t := maxf(t0, 0.0)
			if t < best_t: best_t = t; best = f.id
	return best

# ---- placing ---------------------------------------------------------------------------------------------------------------------
func snap_value() -> float: return SNAPS[snap_index] if not Input.is_action_pressed("forge_nosnap") else 0.0
func snap_val(v: float) -> float:
	var s := snap_value()
	return snappedf(v, s) if s > 0.0 else v

func _update_ghost(ray: Dictionary) -> void:
	if place_type == "": return
	var size := Vector3(DEFAULT_SIZE[place_type][0], DEFAULT_SIZE[place_type][1], DEFAULT_SIZE[place_type][2])
	var h := view.pick_face(ray)
	var point := Vector3.ZERO; var normal := Vector3.UP
	if h.get("hit", false): point = h.point; normal = h.normal
	elif absf(ray.d.y) > 1e-4 and (-ray.o.y / ray.d.y) > 0:
		point = ray.o + ray.d * (-ray.o.y / ray.d.y)
	else: ghost = {}; return
	point = Vector3(snap_val(point.x), snap_val(point.y), snap_val(point.z))
	var center := point
	if op_mode == "add":
		var half := absf(normal.x) * size.x * 0.5 + absf(normal.y) * size.y * 0.5 + absf(normal.z) * size.z * 0.5
		center = point + normal * half
	ghost = {"xf": Transform3D(Basis(), center), "size": size}
	view.show_box(ghost.xf, size)

func place_here() -> void:
	if ghost.is_empty(): return
	act_add_primitive(place_type, ghost.xf.origin, ghost.size)
	ghost = {}; view.hide_box()
	act_set_tool("select")

# ---- push / pull -----------------------------------------------------------------------------------------------------------------
func begin_push_pull(hit: Dictionary, ray: Dictionary) -> void:
	var ref := face_ref(hit.patch)
	if ref.is_empty() or not ref.p: mgr.note.emit("Push/pull needs a flat face"); return
	var n := Vector3(ref.n[0], ref.n[1], ref.n[2]); var c := Vector3(ref.c[0], ref.c[1], ref.c[2])
	var fid := act_add_feature("push_pull", {"face": ref, "d": 0.0})
	Net.to_server(ForgeNet.LOCK_REQ, [model_id, fid, true])
	drag = {"kind": "pushpull", "fid": fid, "axis_o": c, "axis_d": n, "t0": _axis_param(ray, c, n), "d": 0.0, "send": 0.0}

func _axis_param(ray: Dictionary, p: Vector3, a: Vector3) -> float:
	# parameter along line p + a*t closest to the ray
	var w0: Vector3 = ray.o - p
	var bb: float = ray.d.dot(a); var d1: float = ray.d.dot(w0); var e1: float = a.dot(w0)
	var den := 1.0 - bb * bb
	if absf(den) < 1e-6: return 0.0
	return (e1 - bb * d1) / den

# ---- gizmo drags -----------------------------------------------------------------------------------------------------------------
func drag_begin(handle: String, ray: Dictionary) -> void:
	var f := feature(sel)
	var n := feat_xf(f)
	if n.is_empty(): return
	var kind := handle.get_slice(":", 0); var idx := int(handle.get_slice(":", 1))
	drag = {"kind": kind, "idx": idx, "fid": sel, "pos0": n.pos, "rot0": n.rot, "size0": n.size, "xf0": n.xf, "send": 0.0, "last": {}}
	Net.to_server(ForgeNet.LOCK_REQ, [model_id, sel, true])
	match kind:
		"move":
			var ax: Vector3 = [Vector3.RIGHT, Vector3.UP, Vector3.BACK][idx]
			drag["axis"] = ax; drag["t0"] = _axis_param(ray, n.pos, ax)
		"scale":
			var ax2: Vector3 = n.xf.basis[idx / 2].normalized() * (1.0 if idx % 2 == 0 else -1.0)
			drag["axis"] = ax2; drag["t0"] = _axis_param(ray, n.pos + ax2 * (n.size[idx / 2] * 0.5), ax2)
		"rotate":
			var nn: Vector3 = [Vector3.RIGHT, Vector3.UP, Vector3.BACK][idx]
			drag["axis"] = nn; drag["a0"] = _plane_angle(ray, n.pos, nn)

func _plane_angle(ray: Dictionary, c: Vector3, n: Vector3) -> float:
	var den: float = ray.d.dot(n)
	if absf(den) < 1e-5: return 0.0
	var t: float = (c - ray.o).dot(n) / den
	var hit: Vector3 = ray.o + ray.d * t - c
	var u := Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT
	var bx := (u - n * u.dot(n)).normalized(); var by := n.cross(bx)
	return atan2(hit.dot(by), hit.dot(bx))

func drag_update(ray: Dictionary) -> void:
	match drag.kind:
		"move":
			var t := _axis_param(ray, drag.pos0, drag.axis)
			var delta := snap_val(t - drag.t0)
			var np: Vector3 = drag.pos0 + drag.axis * delta
			_send_drag({"pos": [np.x, np.y, np.z]})
		"scale":
			var i: int = drag.idx / 2
			var t2 := _axis_param(ray, drag.pos0 + drag.axis * (drag.size0[i] * 0.5), drag.axis)
			var d := snap_val(t2 - drag.t0)
			var ns: Vector3 = drag.size0
			ns[i] = clampf(drag.size0[i] + d, MIN_SIZE, ForgeSchema.MAX_SIZE)
			var np2: Vector3 = drag.pos0 + drag.axis * ((ns[i] - drag.size0[i]) * 0.5)
			_send_drag({"pos": [np2.x, np2.y, np2.z], "size": [ns.x, ns.y, ns.z]})
		"rotate":
			var a: float = _plane_angle(ray, drag.pos0, drag.axis) - drag.a0
			var step := 0.0 if Input.is_action_pressed("forge_nosnap") else deg_to_rad(15.0)
			if step > 0: a = snappedf(a, step)
			var b := Basis(drag.axis, a) * ForgeEval.euler_basis(drag.rot0)
			var e := b.get_euler(EULER_ORDER_YXZ)
			_send_drag({"rot": [snappedf(rad_to_deg(e.x), 0.1), snappedf(rad_to_deg(e.y), 0.1), snappedf(rad_to_deg(e.z), 0.1)]})
		"pushpull":
			var t3 := _axis_param(ray, drag.axis_o, drag.axis_d)
			var dd := snap_val(t3 - drag.t0)
			drag["d"] = dd
			_send_drag({"d": dd})

func _send_drag(p: Dictionary) -> void:
	drag["want"] = p
	var now := Time.get_ticks_msec() / 1000.0
	if now - drag.send < SEND_INTERVAL: return
	_flush_drag()

func _flush_drag() -> void:
	if drag.get("want", {}).is_empty() or drag.get("want") == drag.last: return
	drag.send = Time.get_ticks_msec() / 1000.0
	drag.last = drag.want.duplicate(true)
	act_set_many(drag.fid, drag.want)

func drag_end() -> void:
	_flush_drag()
	if drag.has("fid"): Net.to_server(ForgeNet.LOCK_REQ, [model_id, drag.fid, false])
	drag = {}

func finish_face_pick(patch: int) -> void:
	var ref := face_ref(patch)
	var t := pick_target
	pick_target = {}
	act_set_tool("select")
	if t.is_empty() or ref.is_empty(): return
	if t.key == "sketch_face":
		var pt: Dictionary = view.patch_data
		if patch < 0 or pt.planar[patch] == 0: mgr.note.emit("Sketches need a flat face"); return
		var n: Vector3 = pt.normals[patch]; var c: Vector3 = pt.centers[patch]
		var x := (Vector3.RIGHT if absf(n.dot(Vector3.RIGHT)) < 0.9 else Vector3.BACK)
		x = (x - n * x.dot(n)).normalized()
		sketcher.new_sketch({"k": "face", "off": 0.0, "o": [c.x, c.y, c.z], "x": [x.x, x.y, x.z], "n": [n.x, n.y, n.z], "ref": ref})
		return
	if t.key == "edges" or t.key == "open":
		var f := feature(t.fid); var lst: Array = f.p[t.key].duplicate(true); lst.append(ref); act_set(t.fid, t.key, lst)
	else: act_set(t.fid, t.key, ref)

func edge_ref(edge: int) -> Dictionary:
	if edge < 0 or edge >= view.edge_data.size(): return {}
	var pts: PackedVector3Array = view.edge_data[edge].points
	var c := Vector3.ZERO
	for q in pts: c += q
	c /= pts.size()
	var a := pts[0]; var b := pts[pts.size() - 1]
	return {"a": [a.x, a.y, a.z], "b": [b.x, b.y, b.z], "c": [c.x, c.y, c.z]}

func begin_edge_pick(fid: int, key: String) -> void:
	pick_target = {"fid": fid, "key": key}; tool = "edgepick"; changed.emit()

func finish_edge_pick(edge: int) -> void:
	var ref := edge_ref(edge)
	var t := pick_target
	if t.is_empty() or ref.is_empty(): return
	var f := feature(t.fid)
	if f.is_empty(): return
	var lst: Array = f.p[t.key].duplicate(true); lst.append(ref)
	act_set(t.fid, t.key, lst)
	changed.emit()

func begin_face_pick(fid: int, key: String) -> void:
	pick_target = {"fid": fid, "key": key}; tool = "facepick"; changed.emit()

# ---- per frame -------------------------------------------------------------------------------------------------------------------
func _process(dt: float) -> void:
	if not visible or cam == null: return
	ui.process(dt)
	if not drag.is_empty() and drag.kind != "orbit" and drag.kind != "pan": _flush_drag()
	_refresh_gizmo()
	_cursor_update(dt)
	if sketcher.active: sketcher.process(dt)

func _cursor_update(dt: float) -> void:
	_last_cursor_t += dt
	if _last_cursor_t < 0.1: return
	_last_cursor_t = 0.0
	var pos := get_viewport().get_mouse_position()
	var ray := view.local_ray(cam, pos)
	var p: Vector3 = ray.o + ray.d * dist
	var h := view.pick_face(ray)
	if h.get("hit", false): p = h.point
	Net.to_server(ForgeNet.CURSOR_REQ, [model_id, p, sel])

func _refresh_gizmo() -> void:
	var f := feature(sel) if sel != 0 else {}
	var n := feat_xf(f)
	if n.is_empty() or tool == "place" or sketcher.active or f.get("sup", false):
		view.hide_gizmo()
		if sel == 0 or tool == "place": view.hide_box()
		return
	var xf: Transform3D = n.xf; var size: Vector3 = n.size
	view.show_box(xf, size)
	view.place_gizmo(gizmo_tool, xf, size, dist * 0.3, hot_handle)

## Everything the player could want to know about the shape right now, for the info panel.
func info() -> Dictionary:
	var r := result()
	if r == null or not r.ok(): return {"ok": false}
	var bb := r.solid.bounds()
	var mat: Dictionary = ForgeSchema.MATERIALS[r.mat]
	var mp := r.solid.mass_properties(mat.density)
	return {"ok": true, "tris": r.tri_count, "size": bb.size, "volume": r.solid.volume(), "mass": clampf(mp.get("mass", 0.0), ForgeBake.MIN_MASS, ForgeBake.MAX_MASS),
		"area": r.solid.surface_area(), "genus": r.solid.genus(), "ms": r.total_ms, "errors": r.errors, "material": mat.name}

## convex hull preview (what physics will see) as a translucent overlay
func show_hull_preview(on: bool) -> void:
	show_hulls = on
	if _hulls_node: _hulls_node.queue_free(); _hulls_node = null
	var r := result()
	if not on or r == null or not r.ok(): return
	var hulls := r.solid.convex_hulls(ForgeBake.MAX_HULLS, ForgeBake.MAX_HULL_VERTS, 20000, 3000)
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for h: PackedVector3Array in hulls:
		var hs := ForgeSolid.hull_points(h)
		var raw := hs.raw_mesh()
		if raw.is_empty(): continue
		var idx: PackedInt32Array = raw.indices; var vs: PackedVector3Array = raw.vertices
		for t in idx.size() / 3:
			for k in 3:
				im.surface_add_vertex(vs[idx[t * 3 + k]]); im.surface_add_vertex(vs[idx[t * 3 + (k + 1) % 3]])
	im.surface_end()
	_hulls_node = MeshInstance3D.new(); _hulls_node.mesh = im
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = Color(0.4, 0.9, 1.0, 0.6); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hulls_node.material_override = m
	view.add_child(_hulls_node)
