shader_type sky;
// Procedural daylight sky: gradient, soft drifting clouds and a sun disc. Colours are linear, tonemapped later.
uniform vec3 top_color : source_color = vec3(0.2, 0.4, 0.8);
uniform vec3 horizon_color : source_color = vec3(0.7, 0.8, 0.9);
uniform vec3 ground_color : source_color = vec3(0.4, 0.45, 0.4);
uniform vec3 sun_color : source_color = vec3(1.0, 0.92, 0.78);
uniform vec3 cloud_light : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 cloud_shade : source_color = vec3(0.55, 0.6, 0.68);
uniform float cloud_cover = 0.5;
uniform float cloud_speed = 0.004;
// The cloud clock is a global uniform, NOT TIME: a sky shader that reads TIME makes the engine rebuild the whole sky lighting map every frame (sky.cpp setup_sky: uses_time -> reflection.dirty). Set by CloudClock.
global uniform float cloud_time;
uniform float sun_size = 0.0035;
uniform float sun_power = 14.0;
uniform float horizon_glow = 0.35;

float hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float a = 0.5; float s = 0.0;
	for (int i = 0; i < 5; i++) { s += a * vnoise(p); p = p * 2.03 + vec2(17.0, 9.0); a *= 0.5; }
	return s;
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 col = mix(horizon_color, top_color, pow(clamp(h, 0.0, 1.0), 0.5));
	col = mix(col, ground_color, smoothstep(0.0, -0.12, h));
	vec3 sun_dir = LIGHT0_DIRECTION;
	float sd = max(dot(d, sun_dir), 0.0);
	// warm glow around the sun, strongest near the horizon
	col += sun_color * (pow(sd, 6.0) * 0.12 + pow(sd, 48.0) * 0.28) * (1.0 + horizon_glow * (1.0 - clamp(h, 0.0, 1.0)));
	if (h > -0.02 && !AT_CUBEMAP_PASS) {
		float t = max(h, 0.0);
		vec2 p = d.xz / (t + 0.16) * 0.55 + vec2(cloud_time * cloud_speed, cloud_time * cloud_speed * 0.4);
		float n = fbm(p);
		float c = smoothstep(1.0 - cloud_cover - 0.02, 1.0 - cloud_cover + 0.14, n);
		float n2 = fbm(p + sun_dir.xz * 0.12 / (t + 0.3));
		float lit = clamp(0.62 + (n - n2) * 5.0, 0.0, 1.0);
		vec3 cc = mix(cloud_shade, cloud_light, lit) + sun_color * pow(sd, 10.0) * 0.35 * (1.0 - c * 0.3);
		c *= smoothstep(0.0, 0.14, t);
		col = mix(col, cc, c * 0.92);
	}
	if (!AT_CUBEMAP_PASS) {
		float ang = acos(clamp(sd, 0.0, 1.0));
		float disc = smoothstep(sun_size * 1.3, sun_size * 0.8, ang);
		float halo = exp(-ang * 14.0) * 0.5 + exp(-ang * 55.0) * 1.6;
		col += sun_color * (disc * sun_power + halo) * step(0.0, h + 0.03);
	}
	if (AT_CUBEMAP_PASS) col = mix(vec3(dot(col, vec3(0.333))), col, 0.45);   // ambient light from the sky is not blue in shadow
	COLOR = col;
}
