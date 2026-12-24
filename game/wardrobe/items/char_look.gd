class_name CharLook
extends RefCounted
## The one material every wardrobe character shares (vertex colours plus 24 built-in patterns, no textures, no
## emission, no transparency) and the conversion from WGeo data to a skinned ArrayMesh.

const PATTERN_COUNT := 24
const PATTERN_NAMES := ["None", "Wide stripes", "Stripes", "Vertical stripes", "Pinstripes", "Diagonal", "Checks", "Big checks",
	"Plaid", "Dots", "Polka", "Zigzag", "Hi-vis bands", "Camouflage", "Diamonds", "Fade", "Houndstooth", "Waves", "Crosses",
	"Split", "Blocks", "Speckle", "Grid", "Rings"]
const SHADER := """
shader_type spatial;
// drawn on both sides: cloth of the humans is single sheets (a neckline, a sleeve or a boot has no far wall of its own; with back faces culled the ground
// showed through it and the rim of the opening hung in the air like a wire). Closed meshes (the classic characters) are not changed by this.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform vec3 pal[64];
uniform float pattern_scale = 1.0;
varying flat vec2 pinfo;
varying vec2 pc;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float band(float x, float period, float width) { return step(fract(x / period), width); }

float pat(int id, vec2 p) {
	float u = p.x; float v = p.y;
	switch (id) {
		case 1: return band(v, 0.20, 0.5);
		case 2: return band(v, 0.09, 0.5);
		case 3: return band(u, 0.16, 0.5);
		case 4: return band(u, 0.06, 0.12);
		case 5: return band(u + v, 0.14, 0.5);
		case 6: return abs(band(u, 0.12, 0.5) - band(v, 0.12, 0.5));
		case 7: return abs(band(u, 0.24, 0.5) - band(v, 0.24, 0.5));
		case 8: return max(band(u, 0.30, 0.18), band(v, 0.30, 0.18));
		case 9: return step(length(fract(p / 0.09) - 0.5), 0.2);
		case 10: return step(length(fract(vec2(u, v + step(0.5, fract(u / 0.40)) * 0.10) / 0.20) - 0.5), 0.27);
		case 11: return step(fract((v + abs(fract(u / 0.20) - 0.5) * 0.2) / 0.18), 0.5);
		case 12: return max(band(v, 0.55, 0.12), band(v - 0.27, 0.55, 0.12));
		case 13: return step(0.52, vnoise(p * 9.0) * 0.65 + vnoise(p * 21.0) * 0.35);
		case 14: return step(abs(fract(u / 0.14) - 0.5) + abs(fract(v / 0.14) - 0.5), 0.5);
		case 15: return smoothstep(0.05, 0.6, v);
		case 16: return step(0.5, fract((floor(u / 0.05) + floor(v / 0.05)) * 0.5));
		case 17: return step(fract(v / 0.12), 0.5 + 0.35 * sin(u * 38.0));
		case 18: return max(step(abs(fract(u / 0.12) - 0.5), 0.05) * step(abs(fract(v / 0.12) - 0.5), 0.2), step(abs(fract(v / 0.12) - 0.5), 0.05) * step(abs(fract(u / 0.12) - 0.5), 0.2));
		case 19: return step(0.35, v);
		case 20: return step(0.3, fract(v / 0.9)) * step(fract(v / 0.9), 0.65);
		case 21: return step(0.7, vnoise(p * 55.0));
		case 22: return max(step(fract(u / 0.12), 0.07), step(fract(v / 0.12), 0.07));
		case 23: return step(0.5, fract(length(p - vec2(0.3, 0.3)) / 0.10));
	}
	return 0.0;
}

void vertex() { pinfo = UV; pc = UV2 * pattern_scale; }

void fragment() {
	vec3 c = COLOR.rgb;
	int id = int(pinfo.x + 0.5);
	if (id > 0) {
		float m = clamp(pat(id, pc), 0.0, 1.0);
		c = mix(c, pal[int(pinfo.y + 0.5)] * COLOR.a, m);
	}
	ALBEDO = c;
	ROUGHNESS = 0.86;
	SPECULAR = 0.25;
}
"""
static var _mat: ShaderMaterial

static func material() -> ShaderMaterial:
	if _mat == null:
		var sh := Shader.new(); sh.code = SHADER
		_mat = ShaderMaterial.new(); _mat.shader = sh
		var pal := PackedVector3Array()
		for c in WardrobePalette.all():
			var l := c.srgb_to_linear(); pal.append(Vector3(l.r, l.g, l.b))
		_mat.set_shader_parameter("pal", pal)
	return _mat

static func to_mesh(g: WGeo, skinned: bool = true) -> ArrayMesh:
	var m := ArrayMesh.new()
	if g.v.is_empty(): return m
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = g.v
	a[Mesh.ARRAY_NORMAL] = g.n
	a[Mesh.ARRAY_COLOR] = g.col if g.col.size() == g.v.size() else _white(g.v.size())
	a[Mesh.ARRAY_TEX_UV] = g.pinfo if g.pinfo.size() == g.v.size() else PackedVector2Array()
	a[Mesh.ARRAY_TEX_UV2] = g.pat
	if skinned:
		a[Mesh.ARRAY_BONES] = g.bones
		a[Mesh.ARRAY_WEIGHTS] = g.weights
	a[Mesh.ARRAY_INDEX] = g.idx
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.surface_set_material(0, material())
	m.custom_aabb = AABB(Vector3(-2, -0.5, -2), Vector3(4, 3.5, 4))
	return m

static func _white(n: int) -> PackedColorArray:
	var c := PackedColorArray(); c.resize(n); c.fill(Color.WHITE); return c

## Skin whose bind poses are the inverse global rests of every bone (mesh data is authored in rest space).
static func make_skin(sk: Skeleton3D) -> Skin:
	var sn := Skin.new()
	for i in sk.get_bone_count():
		sn.add_bind(i, sk.get_bone_global_rest(i).affine_inverse())
	return sn
