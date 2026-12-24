class_name SGhosts
extends Node3D
## OWNER S. Translucent runners replaying input logs through SSim next to the local player: the player's own best run of the
## stage (cyan) and the server record (gold). They restart with every stage attempt and follow its clock.
const MAX_GHOSTS := 2

class Ghost extends RefCounted:
	var sim: SSim
	var log: PackedByteArray
	var node: Node3D
	var label: Label3D
	var i := 0
	var prev := Vector3.ZERO
	var cur := Vector3.ZERO
	var done := false
	var ticks := 0

var course: SCourse
var visible_on := true
var _ghosts: Array[Ghost] = []

func clear() -> void:
	for g in _ghosts: if is_instance_valid(g.node): g.node.queue_free()
	_ghosts.clear()

## Starts replaying `logs` = [{log, color, name, ticks}] from the beginning of `stage`.
func begin(stage: int, logs: Array) -> void:
	clear()
	for l: Dictionary in logs:
		if (l.log as PackedByteArray).is_empty(): continue
		var g := Ghost.new()
		g.sim = SSim.new(course, stage); g.log = l.log; g.ticks = int(l.ticks)
		g.prev = g.sim.st.pos; g.cur = g.sim.st.pos
		g.node = _make_node(l.color, l.name)
		add_child(g.node)
		_ghosts.append(g)

func _make_node(col: Color, label_text: String) -> Node3D:
	var n := Node3D.new()
	var body := MeshInstance3D.new(); var cm := CapsuleMesh.new(); cm.radius = 0.32; cm.height = 1.75
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(col.r, col.g, col.b, 0.34); m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	cm.material = m; body.mesh = cm; body.position.y = 0.9; body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(body)
	var tag := Label3D.new(); tag.text = label_text; tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED; tag.pixel_size = 0.0045
	tag.modulate = Color(col.r, col.g, col.b, 0.9); tag.position.y = 2.15; tag.no_depth_test = true; tag.font_size = 48; tag.outline_size = 8
	tag.shaded = false
	n.add_child(tag)
	return n

## Advance to the local attempt clock (ticks since the attempt began).
func sync_to(attempt_ticks: int) -> void:
	for g in _ghosts:
		while g.i < attempt_ticks and not g.done:
			if g.i >= SLog.count(g.log): g.done = true; break
			g.prev = g.sim.st.pos
			var ev := g.sim.tick(SLog.keys_at(g.log, g.i), SLog.yaw_q_at(g.log, g.i))
			g.i += 1
			g.cur = g.sim.st.pos
			for e in ev:
				if e.k == SSim.GATE or e.k == SSim.FINISH or e.k == SSim.FALL or e.k == SSim.RESTART_STAGE: g.done = true
			if g.done: g.cur = g.prev
		if is_instance_valid(g.node): g.node.visible = visible_on and not g.done

func _process(_dt: float) -> void:
	var f := Engine.get_physics_interpolation_fraction()
	var cam := get_viewport().get_camera_3d()
	for g in _ghosts:
		if not is_instance_valid(g.node): continue
		var at := g.prev.lerp(g.cur, f)
		g.node.global_position = at
		# not while the camera is inside or next to it (the start pad: every attempt begins with the camera in the ghost, which would be a cyan fog)
		var d := (cam.global_position - at) if cam != null else Vector3(9.0, 9.0, 9.0)
		var near := Vector2(d.x, d.z).length() < LocalController.NEAR_BODY and d.y > -0.4 and d.y < 2.2
		g.node.visible = visible_on and not g.done and not near
