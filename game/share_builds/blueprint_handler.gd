class_name BlueprintHandler
extends ItemHandler
## OWNER L2. The Blueprint tool ("tool:blueprint"). Select: LMB a prop picks its whole contraption (everything welded, roped,
## hinged or wired to it), R switches to blocks: click two corners for a box. RMB opens the workshop. With a blueprint in
## hand the tool shows a ghost: LMB pastes, R or the wheel turns it, RMB lets go and opens the workshop.
const REACH := 26.0
const AMBER := Color(0.95, 0.65, 0.25)
var sc: BuildShareClient
var world: World
var mode := "props"          ## props | blocks
var armed := false           ## a blueprint ghost follows the crosshair
var plan_mode := false       ## the ghost is placed as a Ghost Plan (plans/) that anybody fills in, not pasted
var yaw := 0.0
var view: ToolView
var aim_override := {}       ## tests and scripted cameras: {from, dir}
var _ghost: Node3D
var _ghost_blocks: MultiMeshInstance3D
var _ghost_mat: StandardMaterial3D
var _lines: MeshInstance3D
var _corner := Vector3i(-1, -1, -1)
var _has_corner := false
var _hover_cell := Vector3i(-1, -1, -1)
var _hover_pid := 0
var _valid := false
var _origin := Vector3.ZERO
var _extent := 1.0           ## half width of the blueprint, to keep it off walls
var _has_blocks := false

func setup(c: BuildShareClient) -> void:
	sc = c; world = c.world

func handles(item: String) -> bool: return item == "tool:blueprint"

func select(_item: String) -> void:
	_ensure_view()
	_build_lines()
	if sc.has_clip() and armed: _build_ghost()

func deselect() -> void:
	_clear_hover()
	_drop_ghost()
	if is_instance_valid(view): view.queue_free()
	view = null
	if is_instance_valid(_lines): _lines.queue_free()
	_lines = null
	_has_corner = false

func hint(_item: String) -> String:
	if armed and plan_mode: return "LMB lay the plan   R / wheel turn   RMB menu (puts it away)"
	if armed: return "LMB paste   R / wheel turn   RMB menu (puts it away)"
	if mode == "blocks": return "LMB click two corners of a block box   R props   RMB menu"
	return "LMB pick a contraption   R blocks   RMB menu (copy, paste, share)"

func _ensure_view() -> void:
	if is_instance_valid(view) and view.is_inside_tree(): return
	var cam := world.players.camera()
	if cam == null: return
	view = ToolView.new(); view.build("blueprint"); view.set_accent(AMBER)
	cam.add_child(view)

func _eye_ray() -> Array:
	if not aim_override.is_empty(): return [aim_override.from, (aim_override.dir as Vector3).normalized()]
	var cam := world.players.camera()
	if cam != null: return [cam.global_position, -cam.global_transform.basis.z]
	var la := world.players.local_aim()
	if not la.is_empty(): return [la.from, la.dir]
	return []

func _ray() -> Dictionary:
	var r := _eye_ray()
	if r.is_empty(): return {}
	return world.aim(r[0], r[1], REACH, Layers.WORLD | Layers.PROPS)

# --- the blueprint in hand ------------------------------------------------------------------------------------------------------------
## Called by the panel: the held blueprint becomes a ghost at the crosshair.
func arm(as_plan := false) -> void:
	armed = true; yaw = 0.0; plan_mode = as_plan
	_build_ghost()

func disarm() -> void:
	armed = false
	_drop_ghost()

func _build_ghost() -> void:
	_drop_ghost()
	if Net.is_dedicated() or not sc.has_clip(): return
	var bp: Dictionary = sc.clip
	_ghost = Node3D.new(); _ghost.name = "BlueprintGhost"; _ghost.visible = false
	world.add_child(_ghost)
	var lo := Vector3(INF, INF, INF); var hi := Vector3(-INF, -INF, -INF)
	for e: Dictionary in bp.props:
		var vis := Registry.prop_visual(str(e.d))
		_ghost.add_child(vis)
		vis.transform = Blueprint.prop_transform(e, Vector3.ZERO, 0.0, true)
		var half := Registry.prop_size(str(e.d)) * 0.5
		lo = lo.min(vis.position - half); hi = hi.max(vis.position + half)
		for m in _meshes(vis):
			m.transparency = 0.55; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_has_blocks = bp.has("box")
	if _has_blocks:
		var cells: Array = Blueprint.block_cells(bp, Vector3(0.5, 0, 0.5), 0.0)
		if not cells.is_empty():
			var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true
			var bm := BoxMesh.new(); bm.size = Vector3.ONE * 0.98
			_ghost_mat = StandardMaterial3D.new()
			_ghost_mat.vertex_color_use_as_albedo = true; _ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; _ghost_mat.albedo_color = Color(1, 1, 1, 0.45)
			bm.material = _ghost_mat; mm.mesh = bm; mm.instance_count = cells.size()
			for i in cells.size():
				var c: Vector3i = cells[i][0]
				mm.set_instance_transform(i, Transform3D(Basis(), Vector3(c) + Vector3(0.0, 0.5, 0.0)))
				mm.set_instance_color(i, Color(str(Registry.block(Registry.block_id(str(cells[i][1]))).get("color", "#888888"))))
				lo = lo.min(Vector3(c.x - 0.5, c.y, c.z - 0.5)); hi = hi.max(Vector3(c.x + 0.5, c.y + 1, c.z + 0.5))
			_ghost_blocks = MultiMeshInstance3D.new(); _ghost_blocks.multimesh = mm
			_ghost.add_child(_ghost_blocks)
	_extent = maxf(0.5, maxf(maxf(absf(lo.x), absf(hi.x)), maxf(absf(lo.z), absf(hi.z)))) if lo.x != INF else 0.5

func _drop_ghost() -> void:
	if is_instance_valid(_ghost): _ghost.queue_free()
	_ghost = null; _ghost_blocks = null; _ghost_mat = null

func _meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D: out.append(n)
	for c in n.get_children(): out.append_array(_meshes(c))
	return out

func _turn(dir: int) -> void:
	var step := PI / 2.0 if _has_blocks else PI / 4.0
	yaw = fposmod(yaw + step * dir, TAU)
	Sfx.play("rotate")

# --- input -----------------------------------------------------------------------------------------------------------------------------------
func primary(pressed: bool) -> void:
	if not pressed: return
	if armed: _paste(); return
	var h := _ray()
	if mode == "props":
		if h.get("kind", "") == "prop":
			sc.select_contraption(int(h.ref)); Sfx.play("tool")
		else: Sfx.play("error")
	else:
		if h.get("kind", "") != "block": Sfx.play("error"); return
		var cell: Vector3i = h.cell
		if not _has_corner:
			_corner = cell; _has_corner = true; Sfx.play("tool")
		else:
			sc.set_box(_corner, cell); _has_corner = false; Sfx.play("place")
		_refresh_lines(cell)

func secondary(pressed: bool) -> void:
	if not pressed: return
	if armed: disarm()
	sc.panel.open_tab("blueprints")

func reload(pressed: bool) -> void:
	if not pressed: return
	if armed: _turn(1); return
	mode = "blocks" if mode == "props" else "props"
	_has_corner = false
	Sfx.play("toggle")
	sc.toast("Selecting %s." % ("blocks: click two corners" if mode == "blocks" else "props: click a contraption"))
	_refresh_lines(Vector3i(-1, -1, -1))

func wheel(dir: int) -> bool:
	if armed: _turn(dir); return true
	return false

func _paste() -> void:
	if not _valid: Sfx.play("error"); return
	sc.ensure_uploaded(func(ok: bool) -> void:
		if not ok: return
		if plan_mode: sc.plan_at(_origin, yaw); disarm()
		else: sc.paste_at(_origin, yaw))

# --- every frame -------------------------------------------------------------------------------------------------------------------------------
func tick(_dt: float, _aim: Dictionary) -> void:
	_ensure_view()
	var h := _ray()
	if armed:
		_tick_ghost(h)
		return
	if not sc.selected.is_empty(): _refresh_lines(_hover_cell)
	if mode == "props":
		var pid := int(h.ref) if h.get("kind", "") == "prop" else 0
		if pid != _hover_pid:
			_clear_hover()
			var p := world.props.get_prop(pid)
			if p != null and p.highlight() == 0: p.set_highlight(3)
			_hover_pid = pid
	else:
		_clear_hover()
		var cell: Vector3i = h.cell if h.get("kind", "") == "block" else Vector3i(-1, -1, -1)
		if cell != _hover_cell:
			_hover_cell = cell
			_refresh_lines(cell)

func _clear_hover() -> void:
	var p := world.props.get_prop(_hover_pid)
	if p != null and p.highlight() == 3: p.set_highlight(0)
	_hover_pid = 0

func _tick_ghost(h: Dictionary) -> void:
	if not is_instance_valid(_ghost): return
	_valid = not h.is_empty() and h.dist <= REACH
	_ghost.visible = not h.is_empty()
	if h.is_empty(): return
	var n: Vector3 = h.normal
	if _has_blocks:
		var place: Vector3i = h.place
		_origin = Vector3(place.x + 0.5, place.y, place.z + 0.5)
	else:
		_origin = (h.pos as Vector3) + n * (0.02 if absf(n.y) > 0.5 else _extent)
	_ghost.global_transform = Transform3D(Basis(Vector3.UP, yaw), _origin)
	var tint := Color(0.3, 1.0, 0.4, 0.35) if _valid else Color(1.0, 0.25, 0.2, 0.45)
	for m in _meshes(_ghost):
		m.set_instance_shader_parameter("tint", tint)
		m.set_instance_shader_parameter("glow", Color(0, 0, 0, 0))
		if m.material_overlay == null: m.material_overlay = _overlay()
	if _ghost_mat != null: _ghost_mat.albedo_color = Color(1, 1, 1, 0.45) if _valid else Color(1.0, 0.5, 0.45, 0.45)

func _overlay() -> ShaderMaterial:
	if Prop._overlay == null:
		var sh := Shader.new(); sh.code = Prop.SHADER
		Prop._overlay = ShaderMaterial.new(); Prop._overlay.shader = sh
	return Prop._overlay

# --- the box of blocks --------------------------------------------------------------------------------------------------------------------------
func _build_lines() -> void:
	if Net.is_dedicated() or is_instance_valid(_lines): return
	_lines = MeshInstance3D.new(); _lines.name = "BlueprintBox"
	_lines.mesh = ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.albedo_color = AMBER
	mat.no_depth_test = true; mat.render_priority = 4; mat.vertex_color_use_as_albedo = true; mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_lines.material_override = mat
	_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lines.top_level = true
	world.add_child(_lines)
	if not sc.selection_changed.is_connected(_on_selection): sc.selection_changed.connect(_on_selection)
	_refresh_lines(Vector3i(-1, -1, -1))

func _on_selection() -> void: _refresh_lines(_hover_cell)

func _refresh_lines(hover: Vector3i) -> void:
	if not is_instance_valid(_lines): return
	var im := _lines.mesh as ImmediateMesh
	im.clear_surfaces()
	var boxes: Array = []
	var props_drawn := false   # a selection of props that are gone draws nothing: an empty surface is an engine error
	for pid: int in sc.selected:
		if world.props.get_prop(pid) != null: props_drawn = true; break
	if sc.has_box(): boxes.append([sc.box_min, sc.box_max, 1.0])
	if mode == "blocks":
		if _has_corner and hover.x >= 0: boxes.append([_corner.min(hover), _corner.max(hover), 0.5])
		elif hover.x >= 0: boxes.append([hover, hover, 0.35])
	if boxes.is_empty() and not props_drawn: return
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for pid: int in sc.selected:   # every selected prop gets a frame that follows it
		var p := world.props.get_prop(pid)
		if p == null: continue
		var half := p.size * 0.5
		var c: Array[Vector3] = []
		for k in 8: c.append(p.global_transform * Vector3(half.x if k & 1 else -half.x, half.y if k & 2 else -half.y, half.z if k & 4 else -half.z))
		for e in [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]:
			im.surface_set_color(AMBER); im.surface_add_vertex(c[e[0]])
			im.surface_set_color(AMBER); im.surface_add_vertex(c[e[1]])
	for b: Array in boxes:
		var lo := Vector3(b[0]); var hi := Vector3(b[1] + Vector3i.ONE)
		var col := AMBER
		col.a = float(b[2])
		var c := [Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, lo.y, hi.z), Vector3(lo.x, lo.y, hi.z),
			Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)]
		for e in [[0, 1], [1, 2], [2, 3], [3, 0], [4, 5], [5, 6], [6, 7], [7, 4], [0, 4], [1, 5], [2, 6], [3, 7]]:
			im.surface_set_color(col); im.surface_add_vertex(c[e[0]])
			im.surface_set_color(col); im.surface_add_vertex(c[e[1]])
	im.surface_end()
