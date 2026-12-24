shader_type spatial;
// Burning block overlay: the block chars over about eight seconds, its cracks glow, and flame tongues lick up every
// side from the bottom edge. One MultiMesh draws every burning cell. INSTANCE_CUSTOM: x seed, z time of ignition.
render_mode blend_mix, unshaded, cull_back, depth_draw_never;
uniform float clock = 0.0;
varying vec3 lp;
varying vec3 nrm;
varying vec2 info;

float hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
vec3 ramp(float i) {
	vec3 c = mix(vec3(0.55, 0.05, 0.01), vec3(1.0, 0.38, 0.04), smoothstep(0.0, 0.5, i));
	return mix(c, vec3(1.0, 0.9, 0.5), smoothstep(0.55, 1.0, i));
}

void vertex() {
	lp = VERTEX / 1.0;
	nrm = NORMAL;
	info = vec2(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.z);
}

void fragment() {
	float seed = info.x;
	float age = max(0.0, clock - info.y);
	float grow = smoothstep(0.0, 0.6, age);
	vec3 p = lp + 0.5;
	float h = clamp(p.y, 0.0, 1.0);
	float u = abs(nrm.x) > 0.5 ? p.z : p.x;
	// tongue height 0..1 of the block for this spot, tt = how far up the tongue this pixel is
	float limit;
	if (nrm.y > 0.5) {
		float n = vnoise(vec2(p.x, p.z) * 5.0 + vec2(seed * 9.0, -clock * 2.1));
		float m = vnoise(vec2(p.x, p.z) * 11.0 - vec2(clock * 1.7, seed));
		float edge = min(min(p.x, 1.0 - p.x), min(p.z, 1.0 - p.z));
		limit = clamp((n * 0.65 + m * 0.35 + (0.5 - edge) * 0.3 - 0.45) * 3.0, 0.0, 1.0);
		h = limit * 0.5;
	} else if (nrm.y < -0.5) {
		limit = 0.5;
		h = 0.1;
	} else {
		float n1 = vnoise(vec2(u * 4.5 + seed * 7.0, h * 1.5 - clock * 2.4));
		float n2 = vnoise(vec2(u * 10.0 - seed * 3.0, h * 3.2 - clock * 4.2));
		limit = 0.16 + 0.62 * (n1 * 0.65 + n2 * 0.35);
	}
	float tt = clamp(h / max(limit, 0.05), 0.0, 1.0);
	float body = (1.0 - smoothstep(0.55, 1.0, tt)) * grow;
	if (nrm.y > 0.5) body = smoothstep(0.05, 0.7, limit) * grow;
	vec3 flame_col = mix(vec3(1.0, 0.68, 0.14), vec3(1.0, 0.36, 0.04), smoothstep(0.0, 0.5, tt));
	flame_col = mix(flame_col, vec3(0.85, 0.14, 0.03), smoothstep(0.55, 1.0, tt));
	flame_col *= 1.35;
	float charred = smoothstep(0.0, 6.0, age) * 0.7 + 0.15 * grow;
	float cracks = smoothstep(0.56, 0.7, vnoise(p.xz * 6.0 + p.y * 5.0 + seed * 3.0) + vnoise(p.xy * 9.0 + p.z * 7.0) * 0.5);
	float pulse = 0.65 + 0.35 * sin(clock * 5.0 + seed * 20.0 + p.y * 6.0);
	vec3 char_col = mix(vec3(0.03, 0.02, 0.015), vec3(1.0, 0.3, 0.04) * 1.5, cracks * pulse * smoothstep(0.5, 3.0, age));
	float char_a = charred * (0.5 + 0.4 * cracks);
	float fa = clamp(body * 1.05, 0.0, 0.97);
	ALBEDO = mix(char_col, flame_col, fa);
	ALPHA = max(char_a, fa);
}
