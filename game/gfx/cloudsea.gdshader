shader_type spatial;
// A floor of cloud for maps that float in the sky.
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
uniform vec3 light_color : source_color = vec3(0.92, 0.94, 0.96);
uniform vec3 shade_color : source_color = vec3(0.6, 0.65, 0.72);
varying vec3 wp;
float hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { float a = 0.5; float s = 0.0; for (int i = 0; i < 5; i++) { s += a * vnoise(p); p = p * 2.02 + 11.0; a *= 0.5; } return s; }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz * 0.006 + TIME * vec2(0.004, 0.0015);
	float n = fbm(p);
	float n2 = fbm(p + vec2(0.04, 0.03));
	ALBEDO = mix(shade_color, light_color, clamp(0.6 + (n - n2) * 9.0, 0.0, 1.0));
	ALPHA = smoothstep(0.30, 0.55, n);
}
