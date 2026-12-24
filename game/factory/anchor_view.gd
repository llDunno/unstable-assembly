class_name AnchorOutline
extends MeshInstance3D
## The outline of an Anchor's area (64 x 64 blocks, full height): twelve edges, a ring every 16 blocks and a lit floor square, drawn as thin lines so the
## player sees what will stay awake. Shown while placing an Anchor and while aiming at one (FactoryClient). Green = running or free to place, amber =
## slowed, red = out of fuel, refused or not allowed here, grey = sleeping.
const COLORS := [Color(1.0, 0.3, 0.25), Color(0.4, 1.0, 0.6), Color(1.0, 0.75, 0.2), Color(0.6, 0.62, 0.68)]
var _mat: StandardMaterial3D
var _floor: MeshInstance3D
var _walls: MeshInstance3D
var _color := Color.WHITE
var _t := 0.0

func _init() -> void:
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; _mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.vertex_color_use_as_albedo = true; _mat.no_depth_test = false
	material_override = _mat
	_floor = MeshInstance3D.new()
	_floor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fm := StandardMaterial3D.new(); fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED; fm.albedo_color = Color(1, 1, 1, 0.08)
	_floor.material_override = fm
	add_child(_floor)
	_walls = MeshInstance3D.new()
	_walls.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_walls.material_override = fm.duplicate()
	add_child(_walls)

## Builds the lines for an area of `size` x `height` x `size` blocks centred on the origin of this node (x, z) and starting at y = 0.
func build(size: float, height: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	var h := size * 0.5
	var corners := [Vector3(-h, 0, -h), Vector3(h, 0, -h), Vector3(h, 0, h), Vector3(-h, 0, h)]
	var levels: Array[float] = [0.0, height]
	var y := 16.0
	while y < height: levels.append(y); y += 16.0
	for ly in levels:
		for i in 4:
			st.add_vertex(corners[i] + Vector3(0, ly, 0)); st.add_vertex(corners[(i + 1) % 4] + Vector3(0, ly, 0))
	for i in 4:
		st.add_vertex(corners[i]); st.add_vertex(corners[i] + Vector3(0, height, 0))
	for k in range(1, 4):   # a grid on the floor every 16 blocks
		var o := -h + float(k) * size / 4.0
		st.add_vertex(Vector3(o, 0.05, -h)); st.add_vertex(Vector3(o, 0.05, h))
		st.add_vertex(Vector3(-h, 0.05, o)); st.add_vertex(Vector3(h, 0.05, o))
	mesh = st.commit()
	var q := PlaneMesh.new(); q.size = Vector2(size, size)
	_floor.mesh = q; _floor.position = Vector3(0, 0.06, 0)
	var wt := SurfaceTool.new()
	wt.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		var a: Vector3 = corners[i]; var b: Vector3 = corners[(i + 1) % 4]; var up := Vector3(0, height, 0)
		for v: Vector3 in [a, b, b + up, a, b + up, a + up]: wt.add_vertex(v)
	_walls.mesh = wt.commit()

## Puts the outline round a cell (x, z) from `ground_y`, in a colour.
func show_at(cell: Vector3i, ground_y: float, color: Color) -> void:
	position = Vector3(cell.x + 0.5, ground_y, cell.z + 0.5)
	_color = color
	_paint(1.0)
	visible = true

func _process(dt: float) -> void:
	if not visible: return
	_t += dt
	_paint(0.75 + 0.25 * sin(_t * 3.0))

## The lines pulse; the floor and the four walls are tinted so the area can be seen in daylight.
func _paint(pulse: float) -> void:
	_mat.albedo_color = Color(_color.r, _color.g, _color.b, pulse)
	(_floor.material_override as StandardMaterial3D).albedo_color = Color(_color.r, _color.g, _color.b, 0.4 * pulse)
	(_walls.material_override as StandardMaterial3D).albedo_color = Color(_color.r, _color.g, _color.b, 0.2 * pulse)
