class_name HumanLook
extends RefCounted
## Materials of the human characters: skin (one detail texture per body, any tone as a colour), eyes, hair.
## Clothes use CharLook.material() (vertex colours and the 24 patterns), shared with every other body.
const DIR := "res://assets/humans/tex/"

const SKIN_SHADER := """
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D detail : filter_linear_mipmap, repeat_disable;          // skin detail as a multiplier map: 0.5 = x1, linear data
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D rough_map : hint_roughness_gray, filter_linear_mipmap, repeat_disable;
uniform vec3 tone : source_color = vec3(0.8, 0.6, 0.5);                    // the skin tone of the wardrobe palette
uniform float normal_strength = 1.0;                                       // lowered for the plain build (less muscle relief)
uniform sampler2D face_over : filter_linear_mipmap, repeat_disable;       // the face overlay (stubble, freckles, lines, scar): multiplier map, alpha = coverage
uniform vec4 over_rect = vec4(0.0, 0.0, 1.0, 1.0);                         // where the overlay lies in the skin texture (u0, v0, width, height)
uniform float over_on = 0.0;
void fragment() {
	vec2 ouv = (UV - over_rect.xy) / over_rect.zw;
	float inside = step(0.0, ouv.x) * step(ouv.x, 1.0) * step(0.0, ouv.y) * step(ouv.y, 1.0);
	vec4 ov = texture(face_over, clamp(ouv, 0.0, 1.0));
	vec3 mul = mix(vec3(1.0), ov.rgb * 2.0, ov.a * inside * over_on);
	ALBEDO = tone * (texture(detail, UV).rgb * 2.0) * mul;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
	ROUGHNESS = clamp(texture(rough_map, UV).r * 0.75 + 0.2, 0.0, 1.0);
	SPECULAR = 0.3;
}
"""

const HAIR_SHADER := """
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D detail : filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(0.2, 0.12, 0.07);
uniform float lift = 1.0;
void fragment() {
	ALBEDO = tint * (texture(detail, UV).r * 2.0) * lift;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = 0.8;
	ROUGHNESS = 0.62;
	SPECULAR = 0.35;
}
"""

static var _skin_sh: Shader
static var _hair_sh: Shader
static var _cache := {}
static var _eye_sh: Shader

## `face`: {overlay: file name, rect: [u0, v0, w, h]} of faces.json, or empty.
static func skin(sex: String, tone: Color, plain: float, face: Dictionary = {}) -> ShaderMaterial:
	var key := "skin|%s|%s|%d|%s" % [sex, tone.to_html(false), int(roundf(plain * 8.0)), str(face.get("overlay", ""))]
	if _cache.has(key): return _cache[key]
	if _skin_sh == null:
		_skin_sh = Shader.new(); _skin_sh.code = SKIN_SHADER
	var m := ShaderMaterial.new(); m.shader = _skin_sh
	m.set_shader_parameter("detail", load(DIR + "skin_%s_detail.png" % sex))
	m.set_shader_parameter("normal_map", load(DIR + "skin_%s_normal.png" % sex))
	m.set_shader_parameter("rough_map", load(DIR + "skin_%s_rough.png" % sex))
	m.set_shader_parameter("tone", tone)
	m.set_shader_parameter("normal_strength", lerpf(1.0, 0.45, plain))
	if not face.is_empty():
		var r: Array = face["rect"]
		m.set_shader_parameter("face_over", load(DIR + str(face["overlay"])))
		m.set_shader_parameter("over_rect", Vector4(r[0], r[1], r[2], r[3]))
		m.set_shader_parameter("over_on", 1.0)
	m.resource_name = "human_skin"
	_cache[key] = m
	return m

const EYE_SHADER := """
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap;
uniform vec3 iris = vec3(0.45, 0.30, 0.18);        // the colour of the iris (the pack's own is brown)
void fragment() {
	vec3 base = texture(albedo_tex, UV).rgb;
	float lum = dot(base, vec3(0.3, 0.55, 0.15));
	float sat = max(base.r, max(base.g, base.b)) - min(base.r, min(base.g, base.b));
	float is_iris = smoothstep(0.06, 0.18, sat);
	vec3 coloured = iris * (lum * 3.0 + 0.25);
	ALBEDO = mix(base, coloured, is_iris);
	NORMAL_MAP = texture(normal_map, UV).rgb;
	ROUGHNESS = 0.12;
	SPECULAR = 0.7;
}
"""

## The eyes: the pack's texture with the iris recoloured (`iris` = linear colour of the iris).
static func eyes(iris := Color(0.45, 0.30, 0.18)) -> ShaderMaterial:
	var key := "eyes|%s" % iris.to_html(false)
	if _cache.has(key): return _cache[key]
	if _eye_sh == null:
		_eye_sh = Shader.new(); _eye_sh.code = EYE_SHADER
	var m := ShaderMaterial.new(); m.shader = _eye_sh
	m.set_shader_parameter("albedo_tex", load(DIR + "eye_color.png"))
	m.set_shader_parameter("normal_map", load(DIR + "eye_normal.png"))
	m.set_shader_parameter("iris", Vector3(iris.r, iris.g, iris.b))
	m.resource_name = "human_eyes"
	_cache[key] = m
	return m

## Hair and eyebrows: the shading map of hair style 1 or 2 times the hair colour.
static func hair(style_tex: int, col: Color, lift := 1.0) -> ShaderMaterial:
	var key := "hair|%d|%s|%.2f" % [style_tex, col.to_html(false), lift]
	if _cache.has(key): return _cache[key]
	if _hair_sh == null:
		_hair_sh = Shader.new(); _hair_sh.code = HAIR_SHADER
	var m := ShaderMaterial.new(); m.shader = _hair_sh
	m.set_shader_parameter("detail", load(DIR + "hair_%d_detail.png" % style_tex))
	m.set_shader_parameter("normal_map", load(DIR + "hair_%d_normal.png" % style_tex))
	m.set_shader_parameter("tint", col)
	m.set_shader_parameter("lift", lift)
	m.resource_name = "human_hair"
	_cache[key] = m
	return m
