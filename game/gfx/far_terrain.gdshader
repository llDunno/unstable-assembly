shader_type spatial;
// Far terrain of streamed worlds: vertex colours from the map's biomes, a little noise so it is not flat.
render_mode cull_back;
varying vec3 wp;
float hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float n = vnoise(wp.xz * 0.21) * 0.5 + vnoise(wp.xz * 1.3) * 0.3 + vnoise(wp.xz * 6.0) * 0.2;
	ALBEDO = COLOR.rgb * 1.0 * (0.86 + 0.28 * n);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
