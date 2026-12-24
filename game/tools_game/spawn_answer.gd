class_name SpawnAnswer
extends Node3D
## Team P2 tool. The first answer to a spawn click, in the frame of the click, before the server's prop exists (the round trip may be 100 ms): an outline of the prop pops in
## where it will stand. The server's prop replaces it in the frame it arrives (same place, nothing doubled, nothing jumps); if the server says no (a refusal notice within
## a moment) the outline shrinks away with a cross over it, and the notice has the reason in words. If nothing comes at all it fades out after LIFE seconds.
const LIFE := 1.6
var world: World
static var _handled := ""      ## frame and words of the notice an outline already took (every waiting outline hears the same signal)
static var _live: Array = []   ## the outlines still waiting, oldest first: the server answers requests in order, so an answer belongs to the oldest one it fits
var def_id := ""
var _t := 0.0
var _gone := -1.0          ## seconds since the refusal (-1: not refused)
var _vis: Node3D
var _cross: Node3D
var _mats: Array[MeshInstance3D] = []

static func start(w: World, id: String, xf: Transform3D, frozen: bool) -> SpawnAnswer:
	var a := SpawnAnswer.new()
	a.world = w; a.def_id = id
	w.add_child(a)
	a.global_transform = xf
	a._build(frozen)
	return a

func _build(frozen: bool) -> void:
	name = "SpawnAnswer"
	_vis = Registry.prop_visual(def_id)
	add_child(_vis)
	var ov := ShaderMaterial.new(); var sh := Shader.new(); sh.code = Prop.SHADER; ov.shader = sh
	var rim := Color(0.55, 0.85, 1.0, 0.85) if not frozen else Color(0.6, 0.95, 1.0, 0.85)
	for m in _find(_vis):
		m.transparency = 0.6; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.set_instance_shader_parameter("tint", Color(0.85, 0.95, 1.0, 0.3))
		m.set_instance_shader_parameter("glow", rim)
		m.material_overlay = ov
		_mats.append(m)
	_live.append(self)
	if world.props != null:
		world.props.prop_added.connect(_on_added)
	if world.ping != null: world.ping.noticed.connect(_on_notice)

func _exit_tree() -> void: _live.erase(self)

func _find(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D: out.append(n)
	for c in n.get_children(): out.append_array(_find(c))
	return out

## The server's prop is here (the same kind, mine, within a metre and a half): the oldest outline that fits it is done. A quick series keeps the outlines of the props still to come.
func _on_added(p: Prop) -> void:
	if _gone >= 0.0 or p.def_id != def_id or p.owner_peer != Net.my_id() or p.global_position.distance_to(global_position) >= 1.5: return
	for o: SpawnAnswer in _live:
		if o == self: break
		if is_instance_valid(o) and o._gone < 0.0 and o.def_id == def_id and o.global_position.distance_to(p.global_position) < 1.5: return   # an older one waits for this prop
	queue_free()

## A refusal that is about a spawn (its words, or any refusal when this client already knows the mode says no) sends the oldest outline away. Another tool's refusal does not.
func _on_notice(text: String, kind: int, _pos: Vector3) -> void:
	if kind != IMsg.NOTE_REFUSE or _gone >= 0.0 or _t >= 1.2 or not _is_spawn_refusal(world, def_id, text): return
	var key := "%d %s" % [Engine.get_process_frames(), text]
	if key == _handled: return
	for o: SpawnAnswer in _live:
		if o == self: break
		if is_instance_valid(o) and o._gone < 0.0 and o._t < 1.2: return   # an older one is the one that was refused
	_handled = key
	_refuse()

## The words of Refusals.spawn (the counts in the limit line are the server's, so only its start is compared); the mode's own reason is whatever it says, when this client sees that the mode forbids it.
static func _is_spawn_refusal(w: World, id: String, text: String) -> bool:
	for t: String in ["Slow down: too many props", "Too far away to place that", "Your prop limit is full", "The server is full of props", "A player is in the way", "Cannot place that"]:
		if text.begins_with(t): return true
	var me := Game.me()
	return w.mode != null and me != null and not w.mode.can_spawn_prop(me, id, Vector3.ZERO) and text != "" and not text.begins_with("That ") and not text.begins_with("Pick a ")

func _refuse() -> void:
	_gone = 0.0
	_cross = Node3D.new()
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.albedo_color = Color(1.0, 0.25, 0.2); m.no_depth_test = true
	for a: float in [PI * 0.25, -PI * 0.25]:
		var bar := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.7, 0.09, 0.02); bm.material = m
		bar.mesh = bm; bar.rotation.z = a; bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _cross.add_child(bar)
	add_child(_cross)
	_cross.global_position = global_position + Vector3.UP * (Registry.prop_size(def_id).y * 0.5 + 0.2)
	var cam := get_viewport().get_camera_3d()
	if cam != null and not _cross.global_position.is_equal_approx(cam.global_position): _cross.look_at(cam.global_position, Vector3.UP)

func _process(dt: float) -> void:
	_t += dt
	var s := 1.0
	var a := 1.0
	if _gone >= 0.0:
		_gone += dt
		s = lerpf(1.0, 0.6, minf(_gone / 0.3, 1.0)); a = 1.0 - minf(_gone / 0.35, 1.0)
		if _gone >= 0.35: queue_free(); return
	else:
		s = 0.9 + 0.1 * clampf(_t / 0.08, 0.0, 1.0) + 0.02 * sin(_t * 30.0) * maxf(0.0, 1.0 - _t * 4.0)   # a quick pop
		a = clampf((LIFE - _t) / 0.3, 0.0, 1.0)
		if _t >= LIFE: queue_free(); return
	if is_instance_valid(_vis): _vis.scale = Vector3.ONE * s
	for m in _mats: m.transparency = lerpf(1.0, 0.6, a)
	if is_instance_valid(_cross): _cross.scale = Vector3.ONE * (1.0 + 0.3 * (1.0 - a))
