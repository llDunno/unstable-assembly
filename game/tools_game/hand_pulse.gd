class_name HandPulse
extends Node3D
## Team P2 tool. The generic first answer in the hand: a small glow where the tool sits at the lower right of the view, for tools whose own model does not move
## on a click (the bucket and the fire starter keep their kick, this is added to it). Small and short (it only says "the click arrived"), additive, never in
## the middle of the view, and it follows the flash intensity of the Comfort page. A child of the camera.
const REST := Vector3(0.24, -0.22, -0.5)
var _parts: Array[MeshInstance3D] = []
var _t := 1.0
var _life := 0.16
var _strength := 1.0
var _color := Color.WHITE

func _init() -> void:
	name = "HandPulse"; position = REST; visible = false
	for i in 3:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new(); q.size = Vector2.ONE * [0.14, 0.09, 0.05][i]
		var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; m.albedo_texture = Fx.soft_texture()
		m.no_depth_test = true; m.disable_receive_shadows = true
		q.material = m; mi.mesh = q; mi.visible = false; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("gfx_styled", true)
		add_child(mi); _parts.append(mi)

## A click was answered: flash `color` for a moment. strength 0..1 (a quiet answer, such as "nothing there", is weaker).
func pulse(color: Color, strength := 1.0) -> void:
	_color = color; _strength = strength * Comfort.flash(); _t = 0.0
	visible = _strength > 0.0

func _process(dt: float) -> void:
	if _t >= 1.0: return
	_t += dt / _life
	var k := clampf(_t, 0.0, 1.0)
	if k >= 1.0:
		visible = false
		for p in _parts: p.visible = false
		return
	for i in _parts.size():
		var p := _parts[i]
		p.visible = true
		p.scale = Vector3.ONE * (0.6 + (0.7 + 0.5 * i) * k)
		(p.mesh as QuadMesh).material.set("albedo_color", Color(_color.r, _color.g, _color.b, (1.0 - k) * (0.55 - 0.12 * i) * _strength))
