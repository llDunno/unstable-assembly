class_name ArcadeScreenView
extends Node3D
## OWNER P3. Client: draws the picture of one pixel screen on the glass of its prop. The picture goes up as an 8-bit
## index image and a small shader looks the colour up and adds the pixel grid, so a refresh costs one texture upload.
const NEAR := 60.0           ## screens farther from the camera than this keep their old picture until you come closer
const SHADER := """shader_type spatial;
render_mode unshaded;
uniform sampler2D pic : filter_nearest, repeat_disable;
uniform sampler2D pal : source_color, filter_nearest, repeat_disable;
uniform vec2 res = vec2(32.0, 32.0);
void fragment() {
	float idx = floor(texture(pic, UV).r * 255.0 + 0.5);
	vec3 c = texture(pal, vec2((idx + 0.5) / 16.0, 0.5)).rgb;
	vec2 f = fract(UV * res);
	vec2 e = min(f, 1.0 - f);
	c *= mix(0.6, 1.0, smoothstep(0.0, 0.2, min(e.x, e.y)));
	vec2 d = UV - 0.5;
	c *= 1.0 - 0.35 * dot(d, d);
	ALBEDO = c * 1.12;
}"""
static var _shader: Shader
static var _pal: ImageTexture

var hub: ArcadeHub
var prop: Prop
var _pid := 0
var _idle: PixelBuffer
var _img: Image
var _tex: ImageTexture
var _dirty := true
var _quad: MeshInstance3D

func setup(h: ArcadeHub, p: Prop, kind: String) -> void:
	hub = h; prop = p; _pid = p.pid
	var sz := ArcadeKinds.size_of(kind)
	_idle = PixelBuffer.new(sz.x, sz.y)
	var face: Array = p.def.get("face", [0.6, 0.9, 0.9, -0.13])
	var size := Registry.prop_size(p.def_id)
	_quad = MeshInstance3D.new()
	var q := QuadMesh.new(); q.size = Vector2(float(face[1]), float(face[2]))
	_quad.mesh = q
	_quad.position = Vector3(0.0, float(face[0]) - size.y * 0.5, float(face[3]) - 0.003)
	_quad.rotation.y = PI
	_quad.visibility_range_end = NEAR * 1.5
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad.set_meta("label_board", q.size); _quad.add_to_group("label_boards")   # the glass you play on: world labels (a chip's "running") keep off it (ui/world_labels.gd)
	add_child(_quad)
	if _shader == null:
		_shader = Shader.new(); _shader.code = SHADER
		var pi := Image.create(16, 1, false, Image.FORMAT_RGB8)
		for i in 16: pi.set_pixel(i, 0, PixelBuffer.PALETTE[i])
		_pal = ImageTexture.create_from_image(pi)
	var m := ShaderMaterial.new(); m.shader = _shader
	m.set_shader_parameter("pal", _pal)
	m.set_shader_parameter("res", Vector2(sz.x, sz.y))
	_quad.material_override = m
	hub.screen_changed.connect(_on_changed)
	_upload(_idle)

func _on_changed(pid: int) -> void:
	if pid == _pid: _dirty = true

func _process(_dt: float) -> void:
	if not _dirty: return
	var cam := get_viewport().get_camera_3d()
	if cam != null and cam.global_position.distance_to(global_position) > NEAR: return
	_dirty = false
	var b := hub.picture(_pid)
	_upload(b if b != null and b.drawn else _idle)

func _upload(b: PixelBuffer) -> void:
	_img = Image.create_from_data(b.w, b.h, false, Image.FORMAT_L8, b.px)
	if _tex == null or _tex.get_width() != b.w or _tex.get_height() != b.h:
		_tex = ImageTexture.create_from_image(_img)
		(_quad.material_override as ShaderMaterial).set_shader_parameter("pic", _tex)
	else:
		_tex.update(_img)
