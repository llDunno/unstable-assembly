class_name ForgeSketchTool
extends RefCounted
## Sketch editing inside the editor: draw lines, rectangles, circles, arcs and polygons on a plane, add constraints and
## dimensions, drag points while the solver keeps every constraint. All of it is callable from code (the UI only calls these).
var ed: ForgeEditor
var active := false
var fid := 0
var sk: Dictionary = {}
var frame: Dictionary = {}
var tool := "select"             ## select | line | rect | circle | arc | polygon
var sides := 6
var chain: Array = []            ## points picked so far by the current tool
var sel_pts: Array = []
var sel_ents: Array = []
var sel_cons := -1
var status: Dictionary = {}
var hover_pt := -1
var hover_ent := -1
var cursor := Vector2.ZERO
var _drag_pt := -1
var _dirty := false
var _send_t := 0.0
var _saved_upto := -1
var _undo: Array = []

func setup(editor: ForgeEditor) -> void: ed = editor

func vars() -> Dictionary: return ed.vars()

## Starts editing sketch feature `id` (it must exist in the model).
func begin(id: int) -> bool:
	var f: Dictionary = ed.feature(id)
	if f.is_empty() or f.type != "sketch": return false
	fid = id; sk = f.p.duplicate(true); active = true; tool = "select"; chain.clear(); sel_pts.clear(); sel_ents.clear(); sel_cons = -1
	var res: ForgeResult = ed.result()
	var resolved := {}
	if res and res.sketches.has(id): frame = res.sketches[id].frame
	else: frame = ForgeSketch.plane_frame(sk.plane, vars(), resolved)
	var c: Dictionary = ed.cm()
	_saved_upto = c.get("upto", -1)
	c["upto"] = ForgeRecipe.index_of(ed.recipe(), id) - 1
	c.dirty = true
	ed.target = frame.o; ed.view_along(frame.n)
	_solve()
	ed.changed.emit()
	return true

## Creates a new sketch on `plane` ("xy", "xz", "yz" with an offset, or a face reference) and opens it.
func new_sketch(plane: Dictionary) -> int:
	var f := ForgeSchema.default_feature("sketch")
	f.p.plane = plane
	var predicted: int = int(ed.cm().recipe.get("nid", 1)) + ed.cm().pending.filter(func(p): return p.op.o == "add").size()
	if ed.send({"o": "add", "f": f}) == 0: return 0
	await_open(predicted)
	return predicted

func await_open(id: int) -> void:
	# the add op is pending on the client already, so the feature exists in the view recipe immediately
	if not begin(id): ed._pending_select = id

func finish(_keep := true) -> void:
	if not active: return
	_commit(true)
	active = false
	var c: Dictionary = ed.cm()
	c["upto"] = _saved_upto; c.dirty = true
	ed.view.hide_sketch()
	ed.sel = fid
	ed.changed.emit()

func escape() -> void:
	if not chain.is_empty() or tool != "select": cancel_tool()
	else: finish()

func cancel_tool() -> void:
	chain.clear(); tool = "select"; ed.changed.emit()

func set_tool(t: String) -> void:
	tool = t; chain.clear(); ed.changed.emit()

# ---- coordinates -----------------------------------------------------------------------------------------------------------------
func to_plane(ray: Dictionary) -> Variant:
	var n: Vector3 = frame.n
	var den: float = ray.d.dot(n)
	if absf(den) < 1e-5: return null
	var t: float = (frame.o - ray.o).dot(n) / den
	if t < 0: return null
	var hit: Vector3 = ray.o + ray.d * t - frame.o
	return Vector2(hit.dot(frame.x), hit.dot(frame.y))

func to_world(p: Vector2) -> Vector3: return frame.o + frame.x * p.x + frame.y * p.y

func _pt(i: int) -> Vector2: return Vector2(sk.pts[i][0], sk.pts[i][1])

func snap_value() -> float: return ed.snap_value()

## nearest point index within `radius` (metres in the plane), -1 if none
func nearest_point(p: Vector2, radius: float) -> int:
	var best := -1; var bd := radius
	for i in sk.pts.size():
		var d := _pt(i).distance_to(p)
		if d < bd: bd = d; best = i
	return best

func nearest_entity(p: Vector2, radius: float) -> int:
	var best := -1; var bd := radius
	for i in sk.ents.size():
		var pl := ForgeSketch.entity_polyline(sk, i)
		for k in pl.size() - 1:
			var cp := Geometry2D.get_closest_point_to_segment(p, pl[k], pl[k + 1])
			var d := cp.distance_to(p)
			if d < bd: bd = d; best = i
	return best

# ---- pointer ---------------------------------------------------------------------------------------------------------------------
func pointer(ray: Dictionary, _screen: Vector2) -> void:
	var p: Variant = to_plane(ray)
	if p == null: return
	var r: float = 0.025 * ed.dist / 2.4
	cursor = p
	hover_pt = nearest_point(p, r)
	hover_ent = nearest_entity(p, r) if hover_pt < 0 else -1
	if hover_pt >= 0: cursor = _pt(hover_pt)
	elif snap_value() > 0: cursor = Vector2(snappedf(p.x, snap_value()), snappedf(p.y, snap_value()))
	if _drag_pt >= 0: _drag_to(cursor)

func click(ray: Dictionary, screen: Vector2) -> void:
	pointer(ray, screen)
	match tool:
		"select": _select_click()
		"line": _line_click()
		"rect": _two_click(func(a, b): _make_rect(a, b))
		"circle": _two_click(func(a, b): _make_circle(a, b))
		"polygon": _two_click(func(a, b): _make_polygon(a, b))
		"arc": _arc_click()

func release() -> void:
	if _drag_pt >= 0: _drag_pt = -1; _commit(true)

func _point_at_cursor() -> int:
	if hover_pt >= 0: return hover_pt
	return ForgeSketch.add_point(sk, cursor.x, cursor.y)

func _select_click() -> void:
	var shift := Input.is_key_pressed(KEY_SHIFT)
	if hover_pt >= 0:
		if shift:
			if sel_pts.has(hover_pt): sel_pts.erase(hover_pt)
			else: sel_pts.append(hover_pt)
		else:
			sel_pts = [hover_pt]; sel_ents = []
		_drag_pt = hover_pt
	elif hover_ent >= 0:
		if shift:
			if sel_ents.has(hover_ent): sel_ents.erase(hover_ent)
			else: sel_ents.append(hover_ent)
		else:
			sel_ents = [hover_ent]; sel_pts = []
	elif not shift: sel_pts = []; sel_ents = []
	sel_cons = -1
	ed.changed.emit()

func _line_click() -> void:
	var p := _point_at_cursor()
	if chain.is_empty(): chain = [p]
	else:
		var a: int = chain[chain.size() - 1]
		if a != p:
			ForgeSketch.add_line(sk, a, p)
			_commit(true)
		if p == chain[0] and chain.size() > 1: chain = []; return
		chain.append(p)
	ed.changed.emit()

func _two_click(make: Callable) -> void:
	if chain.is_empty(): chain = [cursor]
	else:
		var a: Vector2 = chain[0]; chain = []
		if a.distance_to(cursor) > 0.003: make.call(a, cursor); _commit(true)
	ed.changed.emit()

func _arc_click() -> void:
	chain.append(cursor)
	if chain.size() == 3:
		var c: Vector2 = chain[0]; var s: Vector2 = chain[1]; var e: Vector2 = chain[2]
		chain = []
		if c.distance_to(s) > 0.003 and c.distance_to(e) > 0.003:
			var r := c.distance_to(s)
			var ei := c + (e - c).normalized() * r
			var ci := ForgeSketch.add_point(sk, c.x, c.y); var si := ForgeSketch.add_point(sk, s.x, s.y); var eii := ForgeSketch.add_point(sk, ei.x, ei.y)
			ForgeSketch.add_arc(sk, ci, si, eii)
			_commit(true)
	ed.changed.emit()

func _make_rect(a: Vector2, b: Vector2) -> void:
	var ls := ForgeSketch.add_rect(sk, a.x, a.y, b.x, b.y)
	sel_ents = ls

func _make_circle(c: Vector2, e: Vector2) -> void:
	var ci := ForgeSketch.add_point(sk, c.x, c.y)
	sel_ents = [ForgeSketch.add_circle(sk, ci, c.distance_to(e))]

func _make_polygon(c: Vector2, e: Vector2) -> void:
	var r := c.distance_to(e); var a0 := (e - c).angle()
	var pts := []
	for i in sides: pts.append(c + Vector2(cos(a0 + TAU * i / sides), sin(a0 + TAU * i / sides)) * r)
	sel_ents = ForgeSketch.add_polygon(sk, pts)

func _drag_to(p: Vector2) -> void:
	status = ForgeSketch.solve(sk, vars(), [[_drag_pt, p.x, p.y]], 30)
	_dirty = true

# ---- constraints and dimensions --------------------------------------------------------------------------------------------------
## Adds the constraint `kind` to the current selection. Returns an empty string or the reason it does not fit.
func apply_constraint(kind: String, value: Variant = null) -> String:
	var P := sel_pts; var E := sel_ents
	var lines := E.filter(func(i): return sk.ents[i].t == "line")
	var circs := E.filter(func(i): return sk.ents[i].t in ["circle", "arc"])
	var c := {}
	match kind:
		"coincident": if P.size() == 2: c = {"t": "coincident", "p": [P[0], P[1]], "e": []}
		"horizontal": c = _hv("horizontal", lines, P)
		"vertical": c = _hv("vertical", lines, P)
		"parallel", "perpendicular", "equal":
			if lines.size() == 2: c = {"t": kind, "p": [], "e": [lines[0], lines[1]]}
			elif kind == "equal" and E.size() == 2 and circs.size() == 2: c = {"t": "equal", "p": [], "e": [E[0], E[1]]}
		"tangent":
			if lines.size() == 1 and circs.size() == 1 or circs.size() == 2: c = {"t": "tangent", "p": [], "e": [E[0], E[1]]}
		"pt_on": if P.size() == 1 and E.size() == 1: c = {"t": "pt_on", "p": [P[0]], "e": [E[0]]}
		"midpoint": if P.size() == 1 and lines.size() == 1: c = {"t": "midpoint", "p": [P[0]], "e": [lines[0]]}
		"symmetric": if P.size() == 2 and lines.size() == 1: c = {"t": "symmetric", "p": [P[0], P[1]], "e": [lines[0]]}
		"fixed": if P.size() == 1: c = {"t": "fixed", "p": [P[0]], "e": []}
		"distance":
			if P.size() == 2: c = {"t": "distance", "p": [P[0], P[1]], "e": [], "v": value if value != null else snappedf(_pt(P[0]).distance_to(_pt(P[1])), 0.0001)}
			elif lines.size() == 1: c = {"t": "distance_e", "p": [], "e": [lines[0]], "v": value if value != null else snappedf(_line_len(lines[0]), 0.0001)}
		"hdist": if P.size() == 2: c = {"t": "hdist", "p": [P[0], P[1]], "e": [], "v": value if value != null else snappedf(_pt(P[1]).x - _pt(P[0]).x, 0.0001)}
		"vdist": if P.size() == 2: c = {"t": "vdist", "p": [P[0], P[1]], "e": [], "v": value if value != null else snappedf(_pt(P[1]).y - _pt(P[0]).y, 0.0001)}
		"radius": if circs.size() == 1: c = {"t": "radius", "p": [], "e": [circs[0]], "v": value if value != null else snappedf(float(sk.ents[circs[0]].r), 0.0001)}
		"diameter": if circs.size() == 1: c = {"t": "diameter", "p": [], "e": [circs[0]], "v": value if value != null else snappedf(float(sk.ents[circs[0]].r) * 2.0, 0.0001)}
		"angle": if lines.size() == 2: c = {"t": "angle", "p": [], "e": [lines[0], lines[1]], "v": value if value != null else snappedf(_line_angle(lines[0], lines[1]), 0.1)}
		"angle_x": if lines.size() == 1: c = {"t": "angle_x", "p": [], "e": [lines[0]], "v": value if value != null else snappedf(_line_angle_x(lines[0]), 0.1)}
	if c.is_empty(): return "That does not fit the current selection"
	sk.cons.append(c)
	_commit(true)
	if status.get("ok", true) == false: return "The sketch conflicts now: undo or delete that constraint"
	return ""

func _hv(t: String, lines: Array, P: Array) -> Dictionary:
	if lines.size() == 1: return {"t": t, "p": [], "e": [lines[0]]}
	if P.size() == 2: return {"t": t + "2", "p": [P[0], P[1]], "e": []}
	return {}

func _line_len(i: int) -> float: return _pt(sk.ents[i].a).distance_to(_pt(sk.ents[i].b))
func _line_angle_x(i: int) -> float: var d := _pt(sk.ents[i].b) - _pt(sk.ents[i].a); return rad_to_deg(d.angle())
func _line_angle(i: int, j: int) -> float:
	var a := _pt(sk.ents[i].b) - _pt(sk.ents[i].a); var b := _pt(sk.ents[j].b) - _pt(sk.ents[j].a)
	return rad_to_deg(a.angle_to(b))

func set_dimension(ci: int, value: Variant) -> void:
	if ci < 0 or ci >= sk.cons.size() or not sk.cons[ci].has("v"): return
	sk.cons[ci].v = value
	_commit(true)

func delete_constraint(ci: int) -> void:
	if ci < 0 or ci >= sk.cons.size(): return
	sk.cons.remove_at(ci); sel_cons = -1; _commit(true)

## Deletes the selected entities (and points no entity uses any more), re-indexing every reference.
func delete_selection() -> void:
	if sel_ents.is_empty() and not sel_pts.is_empty():
		sel_ents = []
		for i in sk.ents.size():
			var e: Dictionary = sk.ents[i]
			if sel_pts.has(e.get("a", -1)) or sel_pts.has(e.get("b", -1)) or sel_pts.has(e.get("m", -1)): sel_ents.append(i)
	var dead: Array = sel_ents.duplicate(); dead.sort(); dead.reverse()
	var emap := {}
	var keep := []
	for i in sk.ents.size(): if not dead.has(i): emap[i] = keep.size(); keep.append(sk.ents[i])
	var cons := []
	for c: Dictionary in sk.cons:
		var ok := true; var ne := []
		for e in c.e:
			if emap.has(e): ne.append(emap[e])
			else: ok = false
		for p in c.p:
			if sel_pts.has(p): ok = false
		if ok: c.e = ne; cons.append(c)
	sk.ents = keep; sk.cons = cons
	_prune_points()
	sel_ents = []; sel_pts = []
	_commit(true)

func _prune_points() -> void:
	var used := {}
	for e: Dictionary in sk.ents:
		for k in ["a", "b", "m"]: if e.has(k): used[e[k]] = true
		if e.has("pts"): for q in e.pts: used[q] = true
	for c: Dictionary in sk.cons: for p in c.p: used[p] = true
	var pmap := {}; var pts := []
	for i in sk.pts.size(): if used.has(i): pmap[i] = pts.size(); pts.append(sk.pts[i])
	for e: Dictionary in sk.ents:
		for k in ["a", "b", "m"]: if e.has(k): e[k] = pmap[e[k]]
		if e.has("pts"): e.pts = e.pts.map(func(q): return pmap[q])
	for c: Dictionary in sk.cons: c.p = c.p.map(func(p): return pmap[p])
	sk.pts = pts

func toggle_construction() -> void:
	for i in sel_ents: sk.ents[i].c = 0 if sk.ents[i].get("c", 0) == 1 else 1
	_commit(true)

# ---- solving, committing, drawing --------------------------------------------------------------------------------------------------
func _solve() -> void:
	status = ForgeSketch.solve(sk, vars())

func _commit(now := false) -> void:
	_solve()
	_dirty = true
	if now: _send(); ed.changed.emit()

func _send() -> void:
	if not _dirty or not active: return
	_dirty = false; _send_t = Time.get_ticks_msec() / 1000.0
	ed.send({"o": "sketch", "id": fid, "sk": sk})

func process(_dt: float) -> void:
	if _dirty and Time.get_ticks_msec() / 1000.0 - _send_t > 0.15: _send()
	_draw()

func dof_text() -> String:
	if status.is_empty(): return ""
	if not status.get("ok", true): return "Conflict: " + str(status.get("error", ""))
	return "Fully constrained" if status.dof == 0 else "%d degrees of freedom" % status.dof

func profile_info() -> Dictionary:
	return ForgeSketch.profiles(sk)

func _draw() -> void:
	var lines := []; var pts := []
	var bad: Array = status.get("conflicts", [])
	var off: Vector3 = frame.n * 0.004
	for i in sk.ents.size():
		var pl := ForgeSketch.entity_polyline(sk, i)
		var w := PackedVector3Array()
		for q in pl: w.append(to_world(q) + off)
		var col := Color(0.25, 0.8, 1.0)
		if sk.ents[i].get("c", 0) == 1: col = Color(0.6, 0.65, 0.75)
		if sel_ents.has(i): col = Color(1.0, 0.75, 0.25)
		elif i == hover_ent: col = Color(0.7, 0.95, 1.0)
		lines.append([w, col])
	# rubber band of the running tool
	if not chain.is_empty():
		match tool:
			"line":
				var a: int = chain[chain.size() - 1]
				lines.append([PackedVector3Array([to_world(_pt(a)) + off, to_world(cursor) + off]), Color(1.0, 0.75, 0.25, 0.8)])
			"rect":
				var a2: Vector2 = chain[0]
				var q := [a2, Vector2(cursor.x, a2.y), cursor, Vector2(a2.x, cursor.y), a2]
				var w2 := PackedVector3Array(); for v in q: w2.append(to_world(v) + off)
				lines.append([w2, Color(1.0, 0.75, 0.25, 0.8)])
			"circle", "polygon":
				var c0: Vector2 = chain[0]
				var w3 := PackedVector3Array()
				var n := 48 if tool == "circle" else sides
				var a0 := (cursor - c0).angle() if tool == "polygon" else 0.0
				for k in n + 1: var t := a0 + TAU * k / n; w3.append(to_world(c0 + Vector2(cos(t), sin(t)) * c0.distance_to(cursor)) + off)
				lines.append([w3, Color(1.0, 0.75, 0.25, 0.8)])
			"arc":
				if chain.size() == 1: lines.append([PackedVector3Array([to_world(chain[0]) + off, to_world(cursor) + off]), Color(1.0, 0.75, 0.25, 0.8)])
				elif chain.size() == 2:
					var c: Vector2 = chain[0]; var s: Vector2 = chain[1]
					var e2 := c + (cursor - c).normalized() * c.distance_to(s)
					var arc := ForgeSketch._arc_points(c, s, e2)
					var w4 := PackedVector3Array(); for v in arc: w4.append(to_world(v) + off)
					lines.append([w4, Color(1.0, 0.75, 0.25, 0.8)])
	var free: Array = status.get("free", [])
	for i in sk.pts.size():
		var col2 := Color(0.45, 0.7, 1.0) if (i < free.size() and free[i]) else Color(0.55, 0.9, 0.5)
		if sel_pts.has(i): col2 = Color(1.0, 0.75, 0.25)
		elif i == hover_pt: col2 = Color(1.0, 0.95, 0.7)
		pts.append([to_world(_pt(i)) + off * 2.0, col2, 1.3 if (sel_pts.has(i) or i == hover_pt) else 1.0])
	if tool != "select" or hover_pt < 0: pts.append([to_world(cursor) + off * 2.0, Color(1, 1, 1, 0.8), 0.8])
	for ci in bad:
		for e in sk.cons[ci].e:
			if e < sk.ents.size(): lines.append([_world_poly(e, off), Color(0.95, 0.3, 0.3)])
	var xf := Transform3D(Basis(frame.x, frame.y, frame.n), frame.o)
	ed.view.show_sketch(lines, pts, xf, 0.6)

func _world_poly(e: int, off: Vector3) -> PackedVector3Array:
	var w := PackedVector3Array()
	for q in ForgeSketch.entity_polyline(sk, e): w.append(to_world(q) + off)
	return w
