class_name NoticeView
extends Control
## Client: short messages under the crosshair (docs/DEPTH.md item 261): the reason a request was refused instead of a beep,
## "Picked: Stone", "Undid: placed Planks". A refusal has a red accent, wobbles once and plays the error sound; a notice that
## names a cell flashes that block in the world.
const ROOM := 3          ## messages shown at once
const LIFE := 2.2
var world: World
var _stack := VBoxContainer.new()
var _last := {}          ## text -> panel

func _init() -> void:
	UIKit.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stack.add_theme_constant_override("separation", 6)
	_stack.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(_stack)   # moved into the GameScreen's warn slot when there is one

func _ready() -> void:
	world.ping.noticed.connect(show_notice)
	var scr := GameScreen.current   # the notices sit in the warn slot of the GameScreen: above the hint line, never over the banner or the end panel
	if scr != null: scr.adopt("warn", _stack)

func _exit_tree() -> void:
	if is_instance_valid(_stack) and _stack.get_parent() != self: _stack.queue_free()

## The texts on screen, newest last (tests read this).
func texts() -> Array[String]:
	var out: Array[String] = []
	for p: Node in _stack.get_children(): if not p.is_queued_for_deletion(): out.append(str(p.get_meta("text")))
	return out

func show_notice(text: String, kind: int, pos: Vector3) -> void:
	if kind == IMsg.NOTE_REFUSE: Sfx.play("error", null, -3.0)
	if pos != Vector3.ZERO: _flash_cell(pos)
	var old: Variant = _last.get(text)
	if old != null and is_instance_valid(old) and not (old as Node).is_queued_for_deletion():
		_restart(old as PanelContainer, kind == IMsg.NOTE_REFUSE); return
	while _stack.get_child_count() >= ROOM:
		var first := _stack.get_child(0); _stack.remove_child(first); first.queue_free()
	var accent := BYTheme.RED if kind == IMsg.NOTE_REFUSE else (BYTheme.GOOD if kind == IMsg.NOTE_GOOD else BYTheme.AMBER)
	var p := PanelContainer.new()
	var sb := BYTheme.box(Color(BYTheme.INK, 0.88), 3, 1, Color(1, 1, 1, 0.10), Vector4(14, 6, 16, 7))
	sb.border_width_left = 4; sb.border_color = accent
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.set_meta("text", text)
	var l := UIKit.label(text, 22, BYTheme.TEXT, "OutlinedBody")
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if kind == IMsg.NOTE_REFUSE and (text.contains("cannot be") or text.contains("does not allow")):   # "this is protected": the square with a bar, not only red
		var h := UIKit.hbox(8); h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(Marks.icon(Marks.Kind.UNBREAKABLE, 24)); h.add_child(l); p.add_child(h)
	else: p.add_child(l)
	_stack.add_child(p)
	_last[text] = p
	_restart(p, kind == IMsg.NOTE_REFUSE)

## (Re)starts the life of a notice: appear, hold, fade; a refusal also wobbles.
func _restart(p: PanelContainer, shake: bool) -> void:
	var old: Tween = p.get_meta("tween") if p.has_meta("tween") else null
	if old != null: old.kill()
	p.modulate.a = 0.0; p.pivot_offset = p.size * 0.5
	var tw := p.create_tween()
	p.set_meta("tween", tw)
	tw.tween_property(p, "modulate:a", 1.0, 0.1)
	if shake and Comfort.shake() > 0.0:
		for a: float in [0.035, -0.03, 0.02, -0.01, 0.0]: tw.tween_property(p, "rotation", a, 0.05)
	tw.tween_interval(LIFE)
	tw.tween_property(p, "modulate:a", 0.0, 0.4)
	tw.tween_callback(func() -> void: if is_instance_valid(p): p.queue_free())

## A fading outline around the block at `pos` (the cell the notice is about).
func _flash_cell(pos: Vector3) -> void:
	if world == null or Net.is_dedicated(): return
	var mi := MeshInstance3D.new()
	mi.mesh = _box_mesh()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := mi.mesh.surface_get_material(0) as StandardMaterial3D
	mat.albedo_color = Color(BYTheme.AMBER, 0.95)
	mat.no_depth_test = true
	world.add_child(mi)
	mi.global_position = pos.floor() + Vector3(0.5, 0.5, 0.5)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * 1.25, 0.5).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.5)
	tw.chain().tween_callback(mi.queue_free)

static func _box_mesh() -> ArrayMesh:
	var e := 0.502
	var v := PackedVector3Array()
	for s: Array in [[-1, -1, -1], [1, -1, -1], [1, -1, 1], [-1, -1, 1], [-1, 1, -1], [1, 1, -1], [1, 1, 1], [-1, 1, 1]]:
		v.append(Vector3(s[0], s[1], s[2]) * e)
	var idx := PackedInt32Array([0, 1, 1, 2, 2, 3, 3, 0, 4, 5, 5, 6, 6, 7, 7, 4, 0, 4, 1, 5, 2, 6, 3, 7])
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v; arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.04, 0.04, 0.05, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.surface_set_material(0, mat)
	return mesh
