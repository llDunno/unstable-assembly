class_name PlanView
extends Node3D
## Ghost Plans, client side (and the listen host): receives the blueprint of every plan once, draws the pieces that are still missing as translucent amber-edged blocks and ghost props,
## and a floating label with the progress. Which block pieces are missing is worked out here from the client's own copy of the world, a slice of the cells every 0.1 s, so building next to
## a ghost shows at once and costs the network nothing. The ghost has no collision: aiming and building go straight through it.
const SLICE := 1500
const LABEL_RANGE := 400.0

class Ghost extends RefCounted:
	var id := 0
	var name := ""
	var owner := ""
	var origin := Vector3.ZERO
	var yaw := 0.0
	var bp: Dictionary
	var cells: Array = []          ## [cell, block id]
	var shown := PackedByteArray() ## 1 while the ghost block is drawn
	var cursor := 0
	var blocks_done := 0
	var blocks_total := 0
	var mask := PackedByteArray()
	var who := ""
	var root: Node3D
	var mm: MultiMeshInstance3D
	var props: Array = []          ## [Node3D visual, piece index]
	var label: Label3D
	var prop_total := 0
	var blocked := 0               ## cells of the plan where something else stands
	var center := Vector3.ZERO     ## the middle of the plan, for the distance
	func finished() -> int:
		var n := blocks_done
		for i in prop_total: if i >> 3 < mask.size() and mask[i >> 3] & (1 << (i & 7)) != 0: n += 1
		return n
	func total() -> int: return blocks_total + prop_total
	func percent() -> int: return 100 if total() == 0 else int(floorf(100.0 * finished() / total()))
	func progress_text() -> String: return "%d%%  %d of %d pieces%s" % [percent(), finished(), total(), ("  (%d blocked)" % blocked) if blocked > 0 else ""]
	## "34 m north-east" from the player (empty when there is no player yet).
	func where_text() -> String:
		var me := Game.me()
		if me == null: return ""
		var d := center - me.position
		var dist := Vector2(d.x, d.z).length()
		if dist < 3.0: return "here"
		var names := ["south", "south-east", "east", "north-east", "north", "north-west", "west", "south-west"]   # +z is south, +x is east
		var a := fposmod(atan2(d.x, d.z), TAU)
		return "%d m %s" % [roundi(dist), names[roundi(a / (TAU / 8.0)) % 8]]
	func text() -> String: return "%s  %s" % [name, progress_text()]

signal changed                    ## a plan came, went or moved on (the workshop redraws its Plans tab)
var mgr: PlanManager
var ghosts := {}                   ## id -> Ghost
var _asm := {}                     ## id -> {count, parts, head}
var _t := 0.0
var _mat: ShaderMaterial

const SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_mix, shadows_disabled;
varying vec3 vpos;
varying vec4 vcol;
void vertex() { vpos = VERTEX; vcol = COLOR; }
void fragment() {
	vec3 a = abs(vpos) / 0.49;
	float e = max(max(min(a.x, a.y), min(a.y, a.z)), min(a.x, a.z));
	float edge = smoothstep(0.80, 0.98, e);
	vec3 tinted = mix(vcol.rgb, vec3(0.45, 0.62, 0.9), 0.35);
	ALBEDO = mix(tinted, vec3(1.0, 0.72, 0.28), edge);
	ALPHA = mix(0.32, 0.95, edge);
}
"""

func setup(m: PlanManager) -> void:
	mgr = m
	Net.on_client(PlanManager.DEF, _cl_def)
	Net.on_client(PlanManager.STATE, _cl_state)
	Net.on_client(PlanManager.GONE, _cl_gone)

func _material() -> ShaderMaterial:
	if _mat == null:
		var sh := Shader.new(); sh.code = SHADER
		_mat = ShaderMaterial.new(); _mat.shader = sh
	return _mat

# --- messages -------------------------------------------------------------------------------------------------------------------------

func _cl_def(d: Array) -> void:
	if d[0] != mgr.world.session: return
	var id: int = d[1]
	var a: Dictionary = _asm.get_or_add(id, {"count": d[7], "parts": {}, "head": d})
	a.parts[d[6]] = d[8]
	if a.parts.size() < a.count: return
	_asm.erase(id)
	var bytes := PackedByteArray()
	for i in a.count: bytes.append_array(a.parts[i])
	var r := Blueprint.parse(bytes)
	if not r.ok: return
	_remove(id)
	var g := Ghost.new()
	g.id = id; g.name = str(d[2]); g.owner = str(d[3]); g.origin = d[4]; g.yaw = d[5]; g.bp = r.bp
	var abs: bool = g.bp.get("abs", false)
	for c: Array in Blueprint.block_cells(g.bp, g.origin, g.yaw):
		var bid := Registry.block_id(str(c[1]))
		if bid != 0: g.cells.append([c[0], mgr._canon(bid)])
	g.blocks_total = g.cells.size()
	g.shown.resize(g.cells.size()); g.shown.fill(1)
	g.root = Node3D.new(); g.root.name = "Plan%d" % id; add_child(g.root)
	if not g.cells.is_empty():
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true
		var bm := BoxMesh.new(); bm.size = Vector3.ONE * 0.98
		if DisplayServer.get_name() != "headless": bm.material = _material()   # a headless client (the tests) has no renderer to compile it
		mm.mesh = bm; mm.instance_count = g.cells.size()
		for i in g.cells.size():
			var cell: Vector3i = g.cells[i][0]
			mm.set_instance_transform(i, Transform3D(Basis(), Vector3(cell) + Vector3(0.5, 0.5, 0.5)))
			mm.set_instance_color(i, _color_of(int(g.cells[i][1])))
		g.mm = MultiMeshInstance3D.new(); g.mm.multimesh = mm; g.mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.mm.extra_cull_margin = 4000.0
		g.root.add_child(g.mm)
	var lo := Vector3(INF, INF, INF); var hi := Vector3(-INF, -INF, -INF)
	for c: Array in g.cells:
		lo = lo.min(Vector3(c[0])); hi = hi.max(Vector3(c[0]) + Vector3.ONE)
	var i := 0
	for e: Dictionary in g.bp.props:
		if not Registry.has_prop(str(e.d)): continue
		var xf := Blueprint.prop_transform(e, g.origin, g.yaw, abs)
		if not Net.is_dedicated():
			var vis := Registry.prop_visual(str(e.d))
			g.root.add_child(vis)
			vis.global_transform = xf
			for m in _meshes(vis):
				m.transparency = 0.6; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g.props.append([vis, i])
		lo = lo.min(xf.origin); hi = hi.max(xf.origin)
		i += 1
	g.prop_total = i
	if lo.x == INF: lo = g.origin; hi = g.origin
	g.label = Label3D.new(); g.label.billboard = BaseMaterial3D.BILLBOARD_ENABLED; g.label.font_size = 40; g.label.pixel_size = 0.0125
	g.label.outline_size = 10; g.label.modulate = Color(1.0, 0.72, 0.3); g.label.outline_modulate = Color(0.05, 0.05, 0.06)
	g.label.no_depth_test = true
	g.label.position = Vector3((lo.x + hi.x) * 0.5, hi.y + 1.4, (lo.z + hi.z) * 0.5)
	g.center = Vector3((lo.x + hi.x) * 0.5, (lo.y + hi.y) * 0.5, (lo.z + hi.z) * 0.5)
	g.root.add_child(g.label)
	ghosts[id] = g
	_refresh_label(g)
	_slice(g, g.cells.size())
	changed.emit()

func _color_of(id: int) -> Color:
	var b: Dictionary = Registry.block(id)
	return Color(str(b.get("color", "#888888")))

func _meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D: out.append(n)
	for c in n.get_children(): out.append_array(_meshes(c))
	return out

func _cl_state(d: Array) -> void:
	if d[0] != mgr.world.session: return
	var g: Ghost = ghosts.get(int(d[1]))
	if g == null: return
	g.blocks_done = int(d[2]); g.blocks_total = int(d[3]); g.mask = d[4]; g.who = str(d[5])
	g.blocked = int(d[6]) if d.size() > 6 else 0
	for e: Array in g.props: (e[0] as Node3D).visible = not (int(e[1]) >> 3 < g.mask.size() and g.mask[int(e[1]) >> 3] & (1 << (int(e[1]) & 7)) != 0)
	_refresh_label(g)
	changed.emit()

func _cl_gone(d: Array) -> void:
	if d[0] == mgr.world.session: _remove(int(d[1])); changed.emit()

func _remove(id: int) -> void:
	var g: Ghost = ghosts.get(id)
	if g == null: return
	if is_instance_valid(g.root): g.root.queue_free()
	ghosts.erase(id)

func _refresh_label(g: Ghost) -> void:
	if g.label == null: return
	g.label.text = "%s\n%d%%   %d of %d%s\n%s%s" % [g.name, g.percent(), g.finished(), g.total(), ("   %d blocked" % g.blocked) if g.blocked > 0 else "",
		("built by " + g.who) if g.who != "" else "by " + g.owner, "\n" + g.where_text() if g.where_text() != "" else ""]

# --- keeping the ghost honest ---------------------------------------------------------------------------------------------------------

func _process(dt: float) -> void:
	if ghosts.is_empty(): return
	_t += dt
	if _t < 0.1: return
	_t = 0.0
	var cam := get_viewport().get_camera_3d()
	for g: Ghost in ghosts.values():
		if g.cells.is_empty(): continue
		_slice(g, SLICE)
		if cam != null and g.label != null:
			g.label.visible = cam.global_position.distance_to(g.label.global_position) < LABEL_RANGE
			if g.label.visible: _refresh_label(g)   # the distance moves with the player

## Looks at `n` cells of the plan from the cursor on and hides the ghost where the block of the plan stands.
func _slice(g: Ghost, n: int) -> void:
	var v := mgr.world.voxels
	var count := g.cells.size()
	var mm := g.mm.multimesh
	for k in mini(n, count):
		var i := g.cursor
		g.cursor = (g.cursor + 1) % count
		var cell: Vector3i = g.cells[i][0]
		var built := v.is_loaded(cell) and mgr._canon(v.get_block(cell)) == int(g.cells[i][1])
		if (not built) != (g.shown[i] == 1):
			g.shown[i] = 0 if built else 1
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO) if built else Basis(), Vector3(cell) + Vector3(0.5, 0.5, 0.5)))
