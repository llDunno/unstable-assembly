shader_type spatial;
// A live block: crawling arcs along the faces and a bright rim, additive. One MultiMesh draws every live cell.
// INSTANCE_CUSTOM.x is a per-cell seed. Colour is never the only signal: the arcs move and the rim blinks.
render_mode blend_add, unshaded, cull_back, depth_draw_never;
uniform float clock = 0.0;
varying vec3 lp;
varying vec3 nrm;
varying float seed;

float hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	lp = VERTEX;
	nrm = NORMAL;
	seed = INSTANCE_CUSTOM.x;
}

float bolt(vec2 uv, float k, float t) {
	float h = hash(vec2(seed * 7.0 + k, floor(t) * 0.37));
	bool horiz = h > 0.5;
	float along = horiz ? uv.x : uv.y;
	float across = horiz ? uv.y : uv.x;
	float base = 0.15 + 0.7 * fract(h * 7.31);
	float wob = (vnoise(vec2(along * 6.0 + floor(t) * 3.7 + k * 5.0, seed * 9.0 + k)) - 0.5) * 0.5
		+ (vnoise(vec2(along * 17.0 - floor(t) * 1.9, seed * 4.0 + k * 2.0)) - 0.5) * 0.12;
	float d = abs(across - base - wob);
	float fade = smoothstep(0.0, 0.12, along) * smoothstep(1.0, 0.88, along);
	return (smoothstep(0.03, 0.0, d) * 1.0 + smoothstep(0.12, 0.0, d) * 0.25) * fade;
}

void fragment() {
	vec3 p = lp + 0.5;
	vec2 uv = abs(nrm.x) > 0.5 ? p.zy : (abs(nrm.y) > 0.5 ? p.xz : p.xy);
	float t = clock * 9.0 + seed * 11.0;
	float on = step(0.35, hash(vec2(floor(t), seed * 23.0)));
	float arc = (bolt(uv, 0.0, t) + bolt(uv, 1.0, t * 1.3) * 0.8) * (0.35 + 0.65 * on);
	float rim = 1.0 - smoothstep(0.0, 0.05, min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y)));
	float blink = 0.55 + 0.45 * step(0.5, fract(clock * 3.0 + seed));
	vec3 c = vec3(0.30, 0.65, 1.0) * (0.07 + rim * 0.55 * blink) + vec3(0.8, 0.93, 1.0) * arc * 1.5;
	ALBEDO = c;
	ALPHA = clamp(0.08 + arc + rim * 0.5 * blink, 0.0, 1.0);
}
