shader_type spatial;
// Distant terrain ring: vertex-coloured, with cheap noise so it does not look flat.
render_mode cull_back;
uniform float tint_amount = 0.0;
varying vec3 wp;
float hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float n = vnoise(wp.xz * 0.35) * 0.5 + vnoise(wp.xz * 1.7) * 0.3 + vnoise(wp.xz * 7.0) * 0.2;
	float fade = clamp(1.0 - length(wp.xz - vec2(64.0)) / 260.0, 0.0, 1.0);
	ALBEDO = COLOR.rgb * 0.62 * (0.9 + 0.2 * mix(0.5, n, 0.4 + 0.6 * fade));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
