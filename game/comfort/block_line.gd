class_name BlockLine
extends Node3D
## Drag a row of blocks (docs/DEPTH.md item 264). Hold the place button, drag the aim along a wall or the floor and let go: the row
## from the cell you started in to the cell you aim at fills with the held block along the longer direction, up to MAX cells, and a
## count floats at the end while you drag. A plain click is a row of one. This node draws the preview (ghost cubes and the count);
## `cells` is the pure part (tests call it). The BlockHandler owns the state and sends the placements one per tick.
const MAX := 20
var _mm: MultiMeshInstance3D
var _label: Label3D
var _mat: ShaderMaterial
var _id := 0

## The row from `from` towards `to`: along the axis with the largest difference (x before y before z on a tie), `to` included,
## at most `max_len` cells. A single cell when both are the same.
static func cells(from: Vector3i, to: Vector3i, max_len := MAX) -> Array[Vector3i]:
	var d := to - from
	var axis := 0
	if absi(d.y) > absi(d[axis]): axis = 1
	if absi(d.z) > absi(d[axis]): axis = 2
	var out: Array[Vector3i] = []
	var step := Vector3i.ZERO
	step[axis] = 1 if d[axis] >= 0 else -1
	for k in mini(absi(d[axis]) + 1, max_len): out.append(from + step * k)
	return out

func _init() -> void:
	top_level = true
	_mat = BlockFx.ghost_material()
	_mm = MultiMeshInstance3D.new()
	_mm.multimesh = MultiMesh.new()
	_mm.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_mm.multimesh.instance_count = MAX
	_mm.multimesh.visible_instance_count = 0
	_mm.material_override = _mat
	_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mm)
	_label = Label3D.new(); _label.billboard = BaseMaterial3D.BILLBOARD_ENABLED; _label.pixel_size = 0.006; _label.font_size = 72
	_label.outline_size = 18; _label.no_depth_test = true; _label.shaded = false; _label.visible = false
	add_child(_label)
	visible = false

## Shows the row `list` of block `id`; `blocked` greys it out (the row cannot be placed as it is).
func show_row(list: Array[Vector3i], id: int, blocked := false) -> void:
	if list.is_empty(): hide_row(); return
	if id != _id: _id = id; _mm.multimesh.mesh = BlockFx.cube_mesh(id)
	for i in list.size(): _mm.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.97), Vector3(list[i]) + Vector3(0.5, 0.5, 0.5)))
	_mm.multimesh.visible_instance_count = list.size()
	_mat.set_shader_parameter("alpha", 0.42)
	_mat.set_shader_parameter("bad", 1.0 if blocked else 0.0)
	_label.visible = list.size() > 1
	_label.text = "x%d" % list.size()
	_label.modulate = Color(1.0, 0.45, 0.4) if blocked else BYTheme.AMBER
	_label.position = Vector3(list.back()) + Vector3(0.5, 1.55, 0.5)
	visible = true

func hide_row() -> void:
	visible = false
	_mm.multimesh.visible_instance_count = 0
