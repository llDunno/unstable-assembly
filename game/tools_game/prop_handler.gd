class_name PropHandler
extends ItemHandler
## OWNER B. Client side of every "prop:*" item: ghost preview at the aim point, spawn, rotate.
var world: World
var def_id := ""
var yaw := 0.0
var aim_override := {}   ## {from, dir}, used by tests and scripted cameras
var ghost: Node3D
var snap_override := false   ## tests hold the snap key with this
var _valid := false
var _bad: Node3D            ## a cross over a ghost that cannot be placed: the red tint alone would not say it
var _ok: Node3D             ## and a tick over one that can: the two read by shape (item 35 of the polish gate), not by green and red alone
var _flash := 0.0           ## seconds the ghost shows the click (it lights up when LMB or RMB is pressed)
var _pos := Vector3.ZERO
var _snap_key := Vector3.INF   ## the face the ghost lined up with last (one tick per face)
var _yaw := 0.0              ## the yaw the ghost really has (the player's, or the aimed prop's when lined up)

func handles(item: String) -> bool: return item.begins_with("prop:")

func select(item: String) -> void:
	_drop()
	def_id = item.get_slice(":", 1)
	if Net.is_dedicated() or not Registry.has_prop(def_id): return
	ghost = Registry.prop_visual(def_id)
	ghost.visible = false
	world.add_child(ghost)
	for m in _meshes(ghost):
		m.transparency = 0.55
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func deselect() -> void: _drop()

func _drop() -> void:
	if is_instance_valid(ghost): ghost.queue_free()
	if is_instance_valid(_bad): _bad.queue_free()
	if is_instance_valid(_ok): _ok.queue_free()
	ghost = null; _bad = null; _ok = null

func _meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D: out.append(n)
	for c in n.get_children(): out.append_array(_meshes(c))
	return out

func hint(_item: String) -> String: return ToolKeys.words("LMB spawn   RMB spawn frozen   {reload} rotate 45 degrees   hold {snap} to line up")

func snapping() -> bool: return snap_override or Input.is_action_pressed("snap")

func _eye_ray() -> Array:
	if not aim_override.is_empty(): return [aim_override.from, (aim_override.dir as Vector3).normalized()]
	var cam := world.players.camera()
	if cam != null: return [cam.global_position, -cam.global_transform.basis.z]
	var la := world.players.local_aim()
	if not la.is_empty(): return [la.from, la.dir]
	return []

## Centre position for a prop whose bottom or side rests on the surface hit.
func place_at(hit: Dictionary) -> Vector3:
	var b := Basis(Vector3.UP, yaw)
	var e := Registry.prop_size(def_id) * 0.5
	var n: Vector3 = hit.normal
	var r := absf(b.x.dot(n)) * e.x + absf(b.y.dot(n)) * e.y + absf(b.z.dot(n)) * e.z
	return (hit.pos as Vector3) + n * (r + 0.02)

func tick(dt: float, _aim: Dictionary) -> void:
	if not is_instance_valid(ghost): return
	_flash = maxf(_flash - dt, 0.0)
	var r := _eye_ray()
	var hit := {}
	if not r.is_empty(): hit = world.aim(r[0], r[1], PropNet.REACH + 4.0, Layers.WORLD | Layers.PROPS)
	_valid = not hit.is_empty() and hit.dist <= PropNet.REACH
	ghost.visible = not hit.is_empty()
	if hit.is_empty():   # nothing to put it on: a small cross in the air where the view points, so "no" has a shape here too
		if not r.is_empty(): _pos = (r[0] as Vector3) + (r[1] as Vector3) * 3.5
		_show_bad(not r.is_empty(), 0.45); _show_ok(false); return
	_pos = place_at(hit)
	_yaw = yaw
	if snapping(): _line_up(hit)
	ghost.global_transform = Transform3D(Basis(Vector3.UP, _yaw), _pos)
	var tint := Color(0.3, 1.0, 0.4, 0.35) if _valid else Color(1.0, 0.25, 0.2, 0.45)
	if _flash > 0.0: tint = Color(0.9, 1.0, 0.95, 0.75)   # the click lights the ghost for a moment
	_show_bad(not _valid); _show_ok(_valid)
	for m in _meshes(ghost):
		m.set_instance_shader_parameter("tint", tint)
		m.set_instance_shader_parameter("glow", Color(0, 0, 0, 0))
		if m.material_overlay == null: m.material_overlay = _overlay()

## The cross over the ghost, turned to the camera, only while the spot is out of reach.
func _show_bad(on: bool, size := 1.0) -> void:
	if on and _bad == null:
		_bad = Node3D.new(); _bad.top_level = true
		var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = Color(1.0, 0.25, 0.2); m.no_depth_test = true
		for a: float in [PI * 0.25, -PI * 0.25]:
			var bar := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.7, 0.09, 0.02); bm.material = m
			bar.mesh = bm; bar.rotation.z = a; bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _bad.add_child(bar)
		world.add_child(_bad)
	if _bad == null: return
	_bad.visible = on
	if not on: return
	var cam := world.players.camera()
	_bad.scale = Vector3.ONE * size * _far(cam)
	_bad.global_position = _pos + Vector3.UP * ((Registry.prop_size(def_id).y * 0.5 + 0.4) if size >= 1.0 else 0.0)
	if size < 1.0 and cam != null:   # the cross in the air stands a little above the crosshair, never on it
		_bad.global_position = cam.project_position(cam.get_viewport().get_visible_rect().size * Vector2(0.5, 0.45), cam.global_position.distance_to(_pos))
	if cam != null and not _bad.global_position.is_equal_approx(cam.global_position): _bad.look_at(cam.global_position, Vector3.UP)

## The marks grow with the distance, so they stay as readable at 12 m as at 3.
func _far(cam: Camera3D) -> float:
	return clampf(cam.global_position.distance_to(_pos) / 5.0, 1.0, 3.0) if cam != null else 1.0

## The tick over a ghost that can be placed: two bars turned to the camera, small, above the prop. Green, but it is the shape that says "yes" (the cross says "no").
func _show_ok(on: bool) -> void:
	if on and _ok == null:
		_ok = Node3D.new(); _ok.top_level = true
		var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = Color(0.3, 1.0, 0.4); m.no_depth_test = true
		for part: Array in [[Vector3(-0.1, -0.06, 0.0), 0.28, -PI * 0.25], [Vector3(0.1, 0.02, 0.0), 0.5, PI * 0.25]]:   # [centre, length, turn]
			var bar := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(part[1], 0.08, 0.02); bm.material = m
			bar.mesh = bm; bar.position = part[0]; bar.rotation.z = part[2]; bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _ok.add_child(bar)
		world.add_child(_ok)
	if _ok == null: return
	_ok.visible = on
	if not on: return
	var cam := world.players.camera()
	_ok.scale = Vector3.ONE * (0.8 if _flash <= 0.0 else 1.25) * _far(cam)
	_ok.global_position = _pos + Vector3.UP * (Registry.prop_size(def_id).y * 0.5 + 0.4)
	if cam != null and not _ok.global_position.is_equal_approx(cam.global_position): _ok.look_at(cam.global_position, Vector3.UP)

## Holding the snap key: onto the grid, or face to face with the aimed prop (comfort/prop_snap.gd).
func _line_up(hit: Dictionary) -> void:
	_pos = PropSnap.to_grid(_pos, hit.normal)
	if hit.get("kind", "") != "prop": return
	var other := world.props.get_prop(int(hit.ref))
	if other == null: return
	var f := PropSnap.to_face(other.global_transform, Registry.prop_size(other.def_id), Registry.prop_size(def_id), yaw, hit.pos, hit.normal)
	if f.is_empty(): _snap_key = Vector3.INF; return
	_pos = f.pos; _yaw = f.yaw
	var k := (f.pos as Vector3).snapped(Vector3.ONE * 0.05)
	if k != _snap_key: _snap_key = k; Sfx.play("snap")   # a tick when the ghost lines up with a face

func _overlay() -> ShaderMaterial:
	if Prop._overlay == null:
		var sh := Shader.new(); sh.code = Prop.SHADER
		Prop._overlay = ShaderMaterial.new(); Prop._overlay.shader = sh
	return Prop._overlay

func primary(pressed: bool) -> void: _spawn(pressed, false)
func secondary(pressed: bool) -> void: _spawn(pressed, true)

## The click is answered in its own frame (item 6: three frames even with 100 ms to the server): the outline of the prop pops in, a tick sounds, the ghost lights up and
## the crosshair pulses. The server's prop replaces the outline (SpawnAnswer), a refusal sends it away with the reason in words.
func _spawn(pressed: bool, frozen: bool) -> void:
	if not pressed: return
	if not _valid:
		world.ping.local_notice("Too far away to place that" if ghost != null and ghost.visible else "Nothing to place that on")
		var fb := world.tools.feedback
		if fb != null and fb.reticle != null: fb.reticle.pulse(ToolFeedback.COLORS[ToolFeedback.Outcome.DENIED], 0.8)
		return
	if not Net.is_dedicated() and is_instance_valid(ghost):
		SpawnAnswer.start(world, def_id, Transform3D(Basis(Vector3.UP, _yaw), _pos), frozen)   # before the request: on a host the prop exists inside it
		_flash = 0.12
		var fb := world.tools.feedback
		if fb != null: fb.sound.play("click", "spawn", 1.1 if frozen else 1.4, -3.0)   # with the ring-out of the tool cues: the bare click is 20 ms, and was missed by the first-frame sampling in 2 of 3 presses
		else: Sfx.play("click", null, -3.0, 1.1 if frozen else 1.4)
		if fb != null and fb.reticle != null: fb.reticle.pulse(ToolFeedback.COLORS[ToolFeedback.Outcome.HIT], 0.9)
	world.props.request_spawn(def_id, _pos, _yaw, frozen)

func reload(pressed: bool) -> void:
	if pressed:
		yaw = fposmod(yaw + PI / 4.0, TAU)
		Sfx.play("rotate", null, 0.0, 0.9 + 0.05 * roundi(yaw / (PI / 4.0)))   # the ratchet climbs with every step and starts over after a turn
		_flash = 0.1   # the ghost lights up with the turn, and the crosshair ticks: the answer does not rest on a 50 ms sound alone
		var fb := world.tools.feedback
		if fb != null and fb.reticle != null: fb.reticle.pulse(Color(0.5, 0.85, 1.0), 0.4)
