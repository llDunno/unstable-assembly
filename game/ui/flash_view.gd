class_name FlashView
extends Node3D
## Client: the lights of `world.ping.lights` (docs/DEPTH.md item 252). Every player with a flashlight on gets a spotlight along
## their view and a faint visible beam, so you see who is looking where. Only the nearest few lights cast real light (the cost
## stays flat with sixteen players); the local one also casts shadows. The beam is hidden for your own first person view.
const MAX_LIGHTS := 4
const RANGE := 38.0
const ANGLE := 27.0
const BEAM_LEN := 13.0
var world: World
var _rigs := {}   ## peer -> {light: SpotLight3D, beam: MeshInstance3D}
static var _beam_mesh: ArrayMesh

func _process(_dt: float) -> void:
	var on: Dictionary = world.ping.lights.on
	for peer: int in _rigs.keys():
		if not on.has(peer) or not Game.players.has(peer) or (Game.players[peer] as PlayerInfo).disguise != "": _free(peer)
	var cam := world.players.camera()
	var ranked: Array = []
	for peer: int in on.keys():
		if Game.players.has(peer) and (Game.players[peer] as PlayerInfo).disguise != "": continue   # a lamp would give a hider away
		var pose := _pose(peer)
		if pose.is_empty(): _free(peer); continue
		var rig: Dictionary = _rigs.get(peer, {})
		if rig.is_empty(): rig = _make(peer); _rigs[peer] = rig
		var xf: Transform3D = pose.xf
		(rig.light as SpotLight3D).global_transform = xf
		(rig.beam as MeshInstance3D).global_transform = xf
		(rig.beam as MeshInstance3D).visible = not pose.first_person
		var d := cam.global_position.distance_to(xf.origin) if cam != null else 0.0
		(rig.beam as MeshInstance3D).set_instance_shader_parameter("fade", _axis_fade(cam, xf))
		ranked.append([0.0 if peer == Net.my_id() else d + 1.0, peer])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in ranked.size():
		(_rigs[ranked[i][1]].light as SpotLight3D).visible = i < MAX_LIGHTS

## Seen straight down its axis the cone is a flat disc that hides the head of its owner: fade it out as the view lines up.
static func _axis_fade(cam: Camera3D, xf: Transform3D) -> float:
	if cam == null: return 1.0
	var along := absf((xf.origin - cam.global_position).normalized().dot(-xf.basis.z))
	return 1.0 - smoothstep(0.82, 0.97, along)

## Where the light of `peer` is and which way it points: {xf, first_person}, {} when the body is unknown.
func _pose(peer: int) -> Dictionary:
	if peer == Net.my_id():
		var l := world.players.local
		if l == null or not l.alive: return {}
		var b := Basis.from_euler(Vector3(l.pitch, l.yaw, 0.0))
		return {"xf": Transform3D(b, l.eye_pos() + b * Vector3(0.16, -0.14, -0.35)), "first_person": not l.is_third()}
	var rp := world.players.node_of(peer) as RemotePlayer
	if rp == null: return {}
	var rb := Basis.from_euler(Vector3(rp.avatar.aim_pitch, rp.yaw, 0.0))
	var head := 1.2 if rp.flags & PMsg.F_CROUCH != 0 else 1.5
	return {"xf": Transform3D(rb, rp.global_position + Vector3.UP * head + rb * Vector3(0.2, 0.0, -0.4)), "first_person": false}

func _make(peer: int) -> Dictionary:
	var light := SpotLight3D.new()
	light.spot_range = RANGE; light.spot_angle = ANGLE; light.spot_angle_attenuation = 0.7; light.spot_attenuation = 0.9
	light.light_energy = 6.0; light.light_color = Color(1.0, 0.95, 0.82); light.light_specular = 0.6
	light.shadow_enabled = peer == Net.my_id()
	add_child(light)
	var beam := MeshInstance3D.new()
	beam.mesh = _beam()
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
	return {"light": light, "beam": beam}

func _free(peer: int) -> void:
	var rig: Dictionary = _rigs.get(peer, {})
	if rig.is_empty(): return
	(rig.light as Node).queue_free(); (rig.beam as Node).queue_free()
	_rigs.erase(peer)

const BEAM_SHADER := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
instance uniform float fade = 1.0;
varying float along;
void vertex() { along = COLOR.a; }
void fragment() {
	float face = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.2);
	ALBEDO = vec3(1.0, 0.93, 0.76) * along * face * 0.6 * fade;
	ALPHA = 1.0;
}"""

## The visible cone: apex at the lamp, fading to nothing 13 m ahead (the light is along -Z). The shader soft-edges it.
static func _beam() -> ArrayMesh:
	if _beam_mesh != null: return _beam_mesh
	var n := 24
	var r := BEAM_LEN * tan(deg_to_rad(ANGLE)) * 0.55
	var slope := r / BEAM_LEN
	var pos := PackedVector3Array(); var col := PackedColorArray(); var nor := PackedVector3Array(); var idx := PackedInt32Array()
	pos.append(Vector3.ZERO); col.append(Color(1, 1, 1, 0.2)); nor.append(Vector3(0, 0, 1))
	for i in n:
		var a := TAU * i / n
		pos.append(Vector3(cos(a) * r, sin(a) * r, -BEAM_LEN)); col.append(Color(1, 1, 1, 0.0))
		nor.append(Vector3(cos(a), sin(a), slope).normalized())
	for i in n:
		idx.append(0); idx.append(1 + i); idx.append(1 + (i + 1) % n)
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pos; arrays[Mesh.ARRAY_COLOR] = col; arrays[Mesh.ARRAY_NORMAL] = nor; arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var sh := Shader.new(); sh.code = BEAM_SHADER
	var mat := ShaderMaterial.new(); mat.shader = sh
	mesh.surface_set_material(0, mat)
	_beam_mesh = mesh
	return mesh
