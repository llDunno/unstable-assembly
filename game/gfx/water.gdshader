shader_type spatial;
// Large water plane: fresnel between deep colour and sky reflection, two scrolling ripple layers.
render_mode blend_mix, depth_draw_opaque, cull_disabled;   // the underside is seen from below the sea of a streamed world
uniform vec3 deep_color : source_color = vec3(0.05, 0.2, 0.28);
uniform vec3 shallow_color : source_color = vec3(0.12, 0.35, 0.4);
uniform float alpha_base = 0.9;
varying vec3 wp;
float hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float h(vec2 p) { return vnoise(p * 0.8 + TIME * vec2(0.05, 0.03)) + vnoise(p * 2.1 - TIME * vec2(0.04, 0.07)) * 0.5; }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float e = 0.1;
	float near = 1.0 - smoothstep(30.0, 260.0, length(VERTEX));
	vec2 p = wp.xz * 0.18;
	float c = h(p);
	vec3 n = normalize(vec3((c - h(p + vec2(e, 0.0))) * near, e * 2.6, (c - h(p + vec2(0.0, e))) * near));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fr = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	ALBEDO = mix(deep_color, shallow_color, fr * 0.6);
	ROUGHNESS = 0.06;
	SPECULAR = 0.9;
	METALLIC = 0.0;
	ALPHA = clamp(alpha_base + fr * 0.1, 0.0, 1.0);
	if (!FRONT_FACING) { ALBEDO = mix(shallow_color, vec3(0.55, 0.78, 0.85), 0.5 + 0.4 * fr); ALPHA = 0.5; }   // from below: a bright ceiling, not a mirror
}
