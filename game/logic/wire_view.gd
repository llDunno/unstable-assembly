class_name WireView
extends MeshInstance3D
## Draws every wire as a thin camera-facing ribbon between its two gadgets. Client only.
const WIDTH := 0.014
const COLORS := {"number": Color(0.25, 0.9, 1.0), "string": Color(1.0, 0.85, 0.3), "vector": Color(1.0, 0.45, 0.9)}
## Shape doubles the colour: numbers are solid, strings dashed, vectors dotted. [on, off] in steps of PATTERN_STEP metres.
## The gaps are cut by the shader along the ribbon (UV.x is the way along the wire in metres, UV2 carries on and period), so a
## dashed wire is as cheap to build as a solid one: it used to be up to 96 short pieces, seven times the work of a solid wire.
const PATTERNS := {"number": [1, 0], "string": [4, 2], "vector": [1, 2]}
const PATTERN_STEP := 0.08
const SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float step_m = 0.08;
void fragment() {
	if (UV2.y > 1.0 && mod(UV.x / step_m, UV2.y) >= UV2.x) discard;
	ALBEDO = COLOR.rgb;
}"""
var lm: LogicManager
var pending_from := 0          ## pid of a wire being drawn by the wire tool
var pending_to := Vector3.ZERO
var _mesh := ImmediateMesh.new()
var _drawn := 0                ## ribbon segments added this frame
var _tail := Vector3.ZERO      ## the last vertex of the strip so far

func setup(manager: LogicManager) -> void:
	lm = manager
	build_material()

## The mesh and the material (also what a test uses to look at the ribbons without a logic manager).
func build_material() -> void:
	mesh = _mesh
	var sh := Shader.new(); sh.code = SHADER
	var mat := ShaderMaterial.new(); mat.shader = sh
	mat.set_shader_parameter("step_m", PATTERN_STEP)
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true

func end_of(pid: int) -> Variant:
	var p := lm.world.props.get_prop(pid) if lm.world and lm.world.props else null
	if p == null: return null
	return p.global_position + Vector3.UP * (Registry.prop_size(p.def_id).y * 0.5 + 0.04)

func _process(_dt: float) -> void:
	_mesh.clear_surfaces()
	var cam := get_viewport().get_camera_3d()
	if cam == null or lm == null or (lm.wires.is_empty() and pending_from == 0): return
	_drawn = 0
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var cam_pos := cam.global_position
	for w in lm.wires:
		var a: Variant = end_of(w[0])
		var b: Variant = end_of(w[2])
		if a == null or b == null: continue
		var t := "number"
		for pt in lm.ports_of(w[0], true): if pt[0] == w[1]: t = pt[1]
		_ribbon(a, b, COLORS.get(t, COLORS.number), cam_pos, PATTERNS.get(t, PATTERNS.number))
	if pending_from != 0:
		var a: Variant = end_of(pending_from)
		if a != null: _ribbon(a, pending_to, Color(1, 1, 1), cam_pos)
	if _drawn > 0: _mesh.surface_end()
	else: _mesh.clear_surfaces()   # an empty surface cannot be ended; begin/clear leaves the mesh empty

## Draws one ribbon from a to b (the part of _process that costs); `kind` is "number", "string" or "vector".
func draw_one(a: Vector3, b: Vector3, kind: String, cam_pos: Vector3) -> void:
	_ribbon(a, b, COLORS.get(kind, COLORS.number), cam_pos, PATTERNS.get(kind, PATTERNS.number))

func _ribbon(a: Vector3, b: Vector3, col: Color, cam_pos: Vector3, pattern := [1, 0]) -> void:
	var len := a.distance_to(b)
	var segs := clampi(int(len * 1.5), 2, 12)
	var pts := PackedVector3Array(); pts.resize(segs + 1)
	for i in segs + 1:
		var t := float(i) / segs
		pts[i] = a.lerp(b, t) + Vector3.DOWN * sin(t * PI) * minf(0.12 * len, 1.2)
	# one triangle strip for all wires: wires are joined by repeating the last and the first vertex (flat triangles nobody sees)
	if _drawn > 0: _mesh.surface_add_vertex(_tail)
	_mesh.surface_set_color(col)
	_mesh.surface_set_uv2(Vector2(float(pattern[0]), float(pattern[0]) + float(pattern[1])))
	var side := Vector3.UP * WIDTH
	for i in segs + 1:
		var s := (pts[mini(i + 1, segs)] - pts[maxi(i - 1, 0)]).cross(cam_pos - pts[i]).normalized() * WIDTH
		if not s.is_zero_approx(): side = s
		_mesh.surface_set_uv(Vector2(float(i) / segs * len, 0.0))
		if i == 0: _mesh.surface_add_vertex(pts[0] - side)
		_mesh.surface_add_vertex(pts[i] - side)
		_mesh.surface_add_vertex(pts[i] + side)
	_tail = pts[segs] + side
	_drawn += segs
