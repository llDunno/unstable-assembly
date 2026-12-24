class_name MlBeam
extends RefCounted
## The Lighthouse beam of Millrace (modes/ml_client.gd turns the node this makes): two soft cones that widen away from the lamp, a small flare at the
## lamp room and a weak light on the gallery. It used to be two additive cones that were wide at the lamp and narrow far away, hard edged and nearly
## invisible in daylight, with a strong omni light that made a pale blob round the tower.
const LENGTH := 70.0
const FAR_RADIUS := 6.5

## The node, at world position `at`. Spin it about Y.
static func make(at: Vector3) -> Node3D:
	var root := Node3D.new(); root.position = at
	var sh := load("res://modes/ml_beam.gdshader") as Shader
	var mat := ShaderMaterial.new(); mat.shader = sh; mat.set_shader_parameter("length_m", LENGTH)
	for outward in [1.0, -1.0]:
		var q := MeshInstance3D.new()
		var cm := CylinderMesh.new(); cm.top_radius = FAR_RADIUS; cm.bottom_radius = 0.12; cm.height = LENGTH; cm.radial_segments = 18; cm.rings = 4
		q.mesh = cm; q.material_override = mat; q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.rotation = Vector3(0, 0, -PI * 0.5 * outward); q.position = Vector3(outward * LENGTH * 0.5, 0, 0)   # local +Y (the wide end) points away from the lamp
		root.add_child(q)
	root.add_child(_flare())
	var l := OmniLight3D.new(); l.omni_range = 14.0; l.light_energy = 1.1; l.light_color = Color(1.0, 0.92, 0.65); l.shadow_enabled = false
	root.add_child(l)
	return root

## A small warm star at the lamp, always facing the viewer: it reads as the lamp being lit, not as a pale sphere.
static func _flare() -> MeshInstance3D:
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.97, 0.8, 0.9)); g.set_color(1, Color(1.0, 0.9, 0.55, 0.0))
	g.add_point(0.25, Color(1.0, 0.95, 0.7, 0.45))
	var tex := GradientTexture2D.new(); tex.gradient = g; tex.fill = GradientTexture2D.FILL_RADIAL; tex.fill_from = Vector2(0.5, 0.5); tex.fill_to = Vector2(1.0, 0.5); tex.width = 128; tex.height = 128
	var qm := QuadMesh.new(); qm.size = Vector2(3.4, 3.4)
	var m := StandardMaterial3D.new(); m.albedo_texture = tex; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; m.no_depth_test = false
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new(); mi.mesh = qm; mi.material_override = m; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
