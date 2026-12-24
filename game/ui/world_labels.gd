class_name WorldLabels
extends CanvasLayer
## Text that hangs on things in the world (the notes an AI pins on a machine, the "Chip running" label of a chip) drawn on the screen by one layout
## instead of as 3D text: labels of neighbouring parts used to pile up on each other, run off the top of the screen under the banner and stayed at full
## length at any distance. Here they are placed in screen space nearest first: a label stands over its thing, or, when that place is taken, above or
## below it in the next free place; it never leaves the safe part of the screen; its text shortens with distance and it disappears far away.
## A Label3D is handed over with adopt(): its own drawing is switched off and its text, colour and position are read every frame, so the code that
## makes and changes the label stays as it was. Client only. docs/POLISH.md items 73 and 77 (nothing overlaps) and the zoo_notes pictures.
enum { CHIP, NOTE }
const SAFE_TOP := 96.0        ## the objective banner
const SAFE_BOTTOM := 190.0    ## the hotbar and its hints
const SAFE_SIDE := 14.0
const FULL := 9.0             ## within this many metres the whole text, up to three lines
const MID := 18.0             ## within this: one line, shortened
const GAP := 4.0
const PAD := Vector2(9, 5)
const MAX_W := 360.0
const FONT_SIZE := 17
const RANGE := [26.0, 34.0]   ## by kind: how far away a label still shows
const BOARD_RANGE := 40.0     ## signs farther than this are not kept clear
const NEAR := 0.2             ## m: where a board is cut when it reaches behind the camera

var _src: Array[Dictionary] = []     ## {node: Label3D, kind}
var _ctl: Array[Dictionary] = []     ## {node: ScriptUiPanel, id}: panels a chip hangs in the world (scriptui/); the same layout places them
var _placed: Array[Dictionary] = []  ## the last layout: {rect, anchor, text, color, kind}
var _canvas: Control
var _occ := {}                       ## Label3D instance id -> [seen, until]: a label behind a wall is not drawn (looked at 3 times a second)
var _occ_t := 0.0
var _links: Array[Dictionary] = []    ## the placed script panels: {rect, anchor}, for their leader lines (the panels are controls, drawn by themselves)
var hidden_count := 0                ## labels that found no free place (tests read it)

## Hands a Label3D over to the layout. Safe to call from anywhere on a client; does nothing on a dedicated server.
static func adopt(label: Label3D, kind: int) -> void:
	var w := Game.world
	if w == null or Net.is_dedicated(): return
	var wl := w.get_node_or_null("WorldLabels") as WorldLabels
	if wl == null:
		wl = WorldLabels.new(); wl.name = "WorldLabels"
		w.add_child(wl)
	label.visible = false
	wl._src.append({"node": label, "kind": kind, "id": label.get_instance_id()})

## Hands a script panel (a Control that knows `at` and `range_m`) over to the layout: it becomes a child of the label canvas and is placed with the labels.
static func adopt_panel(panel: Control) -> void:
	var w := Game.world
	if w == null or Net.is_dedicated(): return
	var wl := w.get_node_or_null("WorldLabels") as WorldLabels
	if wl == null:
		wl = WorldLabels.new(); wl.name = "WorldLabels"
		w.add_child(wl)
	if panel.get_parent() == wl._canvas: return
	if panel.get_parent() != null: panel.get_parent().remove_child(panel)
	wl._canvas.add_child(panel)
	panel.visible = false
	wl._ctl.append({"node": panel, "id": panel.get_instance_id()})

func _init() -> void:
	layer = 6   # under the prompt (8), over the HUD

func _ready() -> void:
	_canvas = Control.new()
	_canvas.theme = BYTheme.build()
	UIKit.full_rect(_canvas)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_all)
	add_child(_canvas)

# --- layout (pure: tests call it with made-up numbers) --------------------------------------------------------------------

## The text to show for a label at `dist` metres. `kind` CHIP: "Chip Ada\nrunning"; NOTE: "AI: the switch sends 1 to the chip".
static func text_at(text: String, kind: int, dist: float) -> String:
	if dist <= FULL: return text
	if kind == CHIP:
		var lines := text.split("\n")
		return (lines[lines.size() - 1] if dist > MID else "Chip " + lines[lines.size() - 1]) if lines.size() > 1 else text
	var flat := text.replace("\n", " ")
	var n := 34 if dist <= MID else 14
	return flat if flat.length() <= n else flat.substr(0, n - 1).strip_edges() + "\u2026"

## Free places for the labels of `items` ({anchor: Vector2 (screen), size: Vector2, dist: float}) on a screen of `screen` px: returns one rect per
## item (an empty Rect2 where nothing was free), nearest first so a far label gives way. Rects are inside the safe area and never overlap, and they keep
## off `avoid` (the text of the signs in the world, which must stay readable) as long as any place is free; a label that finds none there may stand
## over a sign rather than vanish. `blocked` (the cards at the top of the screen) is never used: nothing stands on it.
static func layout(items: Array, screen: Vector2, avoid: Array[Rect2] = [], blocked: Array[Rect2] = []) -> Array[Rect2]:
	var safe := Rect2(Vector2(SAFE_SIDE, SAFE_TOP), screen - Vector2(SAFE_SIDE * 2.0, SAFE_TOP + SAFE_BOTTOM))
	var order: Array[int] = []
	for i in items.size(): order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return float(items[a].dist) < float(items[b].dist))
	var out: Array[Rect2] = []
	out.resize(items.size())
	var taken: Array[Rect2] = blocked.duplicate()   # (the cards and the banner: a label never stands on them, it goes elsewhere or not at all)
	for i in order:
		var it: Dictionary = items[i]
		var size: Vector2 = it.size
		var home := Rect2(it.anchor - Vector2(size.x * 0.5, size.y + 10.0), size)
		var found := false
		for pass_ in 2:   # first off the signs too, then (when nothing is free) over them
			if pass_ == 1 and avoid.is_empty(): break
			for shift in [0.0, 1.0, -1.0, 2.0, -2.0]:   # over the thing, then higher and higher, then below it; then the same to the right and to the left of it
				for k in 16:
					var r := home
					r.position.y += -float(k) * (size.y + GAP) if k < 7 else float(k - 6) * (size.y + GAP) + size.y + 24.0
					r.position.x += shift * (size.x * 0.5 + 40.0)
					r.position.x = clampf(r.position.x, safe.position.x, safe.end.x - size.x)
					r.position.y = clampf(r.position.y, safe.position.y, safe.end.y - size.y)
					var clash := false
					for t in taken: if r.grow(GAP * 0.5).intersects(t): clash = true; break
					if not clash and pass_ == 0: for t in avoid: if r.intersects(t): clash = true; break
					if clash: continue
					out[i] = r; taken.append(r); found = true
					break
				if found: break
			if found: break
		if not found: out[i] = Rect2()
	return out

# --- every frame --------------------------------------------------------------------------------------------------------------

func _process(dt: float) -> void:
	_occ_t -= dt
	var cam := get_viewport().get_camera_3d()
	_placed = []
	_links = []
	hidden_count = 0
	if cam != null and not (_src.is_empty() and _ctl.is_empty()) and not bool(Engine.get_meta("ui_modal", false)): _collect(cam)
	else: _hide_panels()
	if _canvas != null: _canvas.queue_redraw()

func _collect(cam: Camera3D) -> void:
	var font := _canvas.get_theme_default_font() if _canvas != null else ThemeDB.fallback_font
	var screen := get_viewport().get_visible_rect().size
	var items: Array = []
	var meta: Array[Dictionary] = []
	var space := cam.get_world_3d().direct_space_state if _occ_t <= 0.0 else null
	if _occ_t <= 0.0: _occ_t = 0.33
	var signed := _signed_chips(cam)
	for s: Dictionary in _src.duplicate():
		var any = s.node   # (untyped: a label freed by queue_free cannot go into a typed variable)
		if not is_instance_valid(any) or not (any as Node).is_inside_tree(): _src.erase(s); _occ.erase(s.get("id", 0)); continue
		var n: Label3D = any
		if n.text == "": continue
		if s.kind == CHIP and signed.has(int(n.get_meta("chip_pid", -1))): continue   # the chip's own sign is in view: it says all that "Chip running" would
		var p := n.global_position
		if s.kind == CHIP and Game.map_id == "yard" and Yard.chip_label_quiet(p): continue   # the Yard's traffic light speaks for itself
		var d := cam.global_position.distance_to(p)
		if d > float(RANGE[s.kind]) or cam.is_position_behind(p): continue
		if s.kind == CHIP and not _visible_from(cam, n.get_instance_id(), p, space): continue   # (a note was always drawn through walls: it has to be found)
		var text := text_at(n.text, s.kind, d)
		var max_lines := 3 if d <= FULL else 1
		var sz := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, MAX_W, FONT_SIZE, max_lines) + PAD * 2.0
		var a := cam.unproject_position(p)
		if a.x < -200.0 or a.x > screen.x + 200.0 or a.y < -600.0 or a.y > screen.y + 300.0: continue   # a little off the screen is kept: the label is pulled in (a note pinned high over a part)
		items.append({"anchor": a, "size": sz, "dist": d})
		meta.append({"text": text, "color": n.modulate, "kind": s.kind, "lines": max_lines})
	for s: Dictionary in _ctl.duplicate():
		var any = s.node
		if not is_instance_valid(any) or not (any as Node).is_inside_tree(): _ctl.erase(s); _occ.erase(s.get("id", 0)); continue
		var pnl: ScriptUiPanel = any
		pnl.visible = false
		var at: Variant = panel_anchor(pnl)
		if at == null: continue
		var p3: Vector3 = at
		var d := cam.global_position.distance_to(p3)
		if d > pnl.range_m or cam.is_position_behind(p3): continue
		if not _visible_from(cam, int(s.id), p3, space): continue
		pnl.set_near(d <= FULL)
		pnl.reset_size()
		var a := cam.unproject_position(p3)
		if a.x < -200.0 or a.x > screen.x + 200.0 or a.y < -600.0 or a.y > screen.y + 300.0: continue
		items.append({"anchor": a, "size": pnl.size, "dist": d})
		meta.append({"panel": pnl})
	var blocked: Array[Rect2] = []
	var gs := GameScreen.current
	if gs != null and is_instance_valid(gs): blocked = gs.top_stack_rects()
	var rects := layout(items, screen, _boards(cam, screen), blocked)
	for i in items.size():
		if meta[i].has("panel"):
			var pnl: ScriptUiPanel = meta[i].panel
			if rects[i].size == Vector2.ZERO: hidden_count += 1
			else:
				pnl.position = rects[i].position; pnl.visible = true
				_links.append({"rect": rects[i], "anchor": items[i].anchor})
			continue
		if rects[i].size == Vector2.ZERO: hidden_count += 1; continue
		_placed.append({"rect": rects[i], "anchor": items[i].anchor, "text": meta[i].text, "color": meta[i].color, "kind": meta[i].kind, "lines": meta[i].lines})

## The chips (pid -> true) whose own script sign is within its range of the camera: their "Chip running" label stays out.
func _signed_chips(cam: Camera3D) -> Dictionary:
	var out := {}
	for s: Dictionary in _ctl:
		var any = s.node
		if not is_instance_valid(any) or not (any as Node).is_inside_tree(): continue
		var pnl: ScriptUiPanel = any
		if pnl.at.size() != 1: continue
		var at: Variant = panel_anchor(pnl)
		if at != null and cam.global_position.distance_to(at as Vector3) <= pnl.range_m: out[int(pnl.at[0])] = true
	return out

## The text of the signs in view as screen rects (LessonSign puts its boards in the group "label_boards" with the size of the text block in the meta "label_board").
## A board that reaches behind the camera is cut at the near plane (not dropped, or it would flicker in and out of the layout as you walk past).
func _boards(cam: Camera3D, screen: Vector2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var view := Rect2(Vector2.ZERO, screen)
	for n: Node in get_tree().get_nodes_in_group("label_boards"):
		var b := n as Node3D
		if b == null or not b.is_inside_tree() or not b.has_meta("label_board"): continue
		if cam.global_position.distance_to(b.global_position) > BOARD_RANGE: continue
		var sz: Vector2 = b.get_meta("label_board")
		var r := quad_rect(cam, [b.global_transform * Vector3(-sz.x * 0.5, -sz.y * 0.5, 0.0), b.global_transform * Vector3(sz.x * 0.5, -sz.y * 0.5, 0.0),
			b.global_transform * Vector3(sz.x * 0.5, sz.y * 0.5, 0.0), b.global_transform * Vector3(-sz.x * 0.5, sz.y * 0.5, 0.0)]).intersection(view)
		if r.has_area(): out.append(r)
	return out

## The screen rect of a quad in the world, cut at the camera's near plane (an empty Rect2 when all of it is behind the camera).
static func quad_rect(cam: Camera3D, corners: Array) -> Rect2:
	var inv := cam.global_transform.affine_inverse()
	var pts: Array[Vector3] = []
	for i in corners.size():
		var a: Vector3 = corners[i]; var b: Vector3 = corners[(i + 1) % corners.size()]
		var za := (inv * a).z; var zb := (inv * b).z   # the camera looks down -z
		var in_a := za < -NEAR; var in_b := zb < -NEAR
		if in_a: pts.append(a)
		if in_a != in_b: pts.append(a.lerp(b, (-NEAR - za) / (zb - za)))
	if pts.size() < 3: return Rect2()
	var lo := Vector2(INF, INF); var hi := Vector2(-INF, -INF)
	for p in pts:
		var sp := cam.unproject_position(p)
		lo = lo.min(sp); hi = hi.max(sp)
	return Rect2(lo, hi - lo)

## Where a script panel hangs: above the prop it is on, or at its free point. Null while the prop is not (yet) in the world: the panel waits for it.
static func panel_anchor(pnl: ScriptUiPanel) -> Variant:
	if pnl.at.size() == 3: return Vector3(float(pnl.at[0]), float(pnl.at[1]), float(pnl.at[2]))
	if pnl.at.size() != 1 or Game.world == null or Game.world.props == null: return null
	var pr: Prop = Game.world.props.get_prop(int(pnl.at[0]))
	if pr == null: return null
	return pr.global_position + Vector3.UP * (pr.size.y * 0.5 + 0.35)

func _hide_panels() -> void:
	for s: Dictionary in _ctl.duplicate():
		if is_instance_valid(s.node): (s.node as Control).visible = false
		else: _ctl.erase(s)

## False when a wall or a block is between the eye and a chip label (checked three times a second, the answer is kept in between).
func _visible_from(cam: Camera3D, id: int, p: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
	var st: Array = _occ.get_or_add(id, [true, 0.0])
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, p, Layers.WORLD)
		st[0] = space.intersect_ray(q).is_empty()
	return bool(st[0])

func _draw_all() -> void:
	var font := _canvas.get_theme_default_font()
	var view := Rect2(Vector2.ZERO, _canvas.size)
	for e: Dictionary in _placed + _links:   # every leader line first: under all the boxes, so one never runs through the text of another label
		var r: Rect2 = e.rect
		var col: Color = e.get("color", BYTheme.AMBER)
		var anchor: Vector2 = e.anchor
		var edge := Vector2(clampf(anchor.x, r.position.x, r.end.x), clampf(anchor.y, r.position.y, r.end.y))   # a short line from the nearest edge to the thing, when the label stands apart from it
		if edge.distance_to(anchor) > 16.0 and view.has_point(anchor): _canvas.draw_line(edge, anchor, Color(col, 0.5), 1.5, true); _canvas.draw_circle(anchor, 2.5, Color(col, 0.8))
	for e: Dictionary in _placed:
		var col: Color = e.color
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.04, 0.05, 0.07, 0.82)
		bg.set_corner_radius_all(6)
		bg.set_border_width_all(2 if e.kind == NOTE else 1); bg.border_color = Color(col, 0.9 if e.kind == NOTE else 0.5)
		_canvas.draw_style_box(bg, e.rect)
	for e: Dictionary in _placed:
		var r: Rect2 = e.rect
		var col: Color = e.color
		_canvas.draw_multiline_string(font, r.position + Vector2(PAD.x, PAD.y + font.get_ascent(FONT_SIZE)), e.text, HORIZONTAL_ALIGNMENT_LEFT, MAX_W, FONT_SIZE, e.lines, Color(col.r, col.g, col.b, 1.0))

## The rectangles of the last layout (tests and pictures read them).
func rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for e: Dictionary in _placed: out.append(e.rect)
	return out
