shader_type spatial;
// Water surface of the block world: animated normals from two scrolling noise layers, depth tint from the depth
// buffer (shallow turquoise to deep blue), refraction of what lies below, white foam where it meets the shore and a
// moving streak texture on falling water. COLOR.r is 1 on top faces. `q` is the quality level (0 flat, 1 depth tint,
// 2 refraction and foam).
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 shallow_color : source_color = vec3(0.20, 0.66, 0.68);
uniform vec3 deep_color : source_color = vec3(0.015, 0.16, 0.33);
uniform vec3 foam_color : source_color = vec3(0.93, 0.98, 1.0);
uniform float absorb = 0.34;
uniform float wave_height = 0.03;
uniform float refract_strength = 0.06;
uniform int q = 2;
varying vec3 wpos;
varying float top;

float hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float height(vec2 p) {
	return vnoise(p * 1.7 + vec2(TIME * 0.22, TIME * 0.13)) * 0.6 + vnoise(p * 3.9 - vec2(TIME * 0.31, -TIME * 0.24)) * 0.3 + vnoise(p * 8.5 + vec2(-TIME * 0.5, TIME * 0.4)) * 0.1;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	top = COLOR.r;
	if (top > 0.5 && q > 0) {
		VERTEX.y += (sin(wpos.x * 1.9 + TIME * 1.3) + sin(wpos.z * 1.5 - TIME * 1.1) + sin((wpos.x + wpos.z) * 0.9 + TIME * 0.7)) * 0.33 * wave_height;
	}
}

void fragment() {
	vec3 wn = vec3(0.0, 1.0, 0.0);
	if (top > 0.5) {
		float e = 0.05;
		float h0 = height(wpos.xz);
		float k = 0.07 + float(q) * 0.045;
		wn = normalize(vec3((h0 - height(wpos.xz + vec2(e, 0.0))) * k / e, 1.0, (h0 - height(wpos.xz + vec2(0.0, e))) * k / e));
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	}
	float thick = 4.0;
	if (q > 0) {
		float d = texture(depth_tex, SCREEN_UV).r;
		vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
		thick = max(0.0, -(vp.z / vp.w) + VERTEX.z);
	}
	float t = 1.0 - exp(-thick * absorb);
	vec3 body = mix(shallow_color, deep_color, t);
	vec3 col = body;
	float alpha = 0.78;
	if (q > 1) {
		vec3 seen = texture(screen_tex, SCREEN_UV + wn.xz * refract_strength * clamp(thick, 0.0, 1.0)).rgb;
		seen *= mix(vec3(1.0), shallow_color * 1.25, min(t * 1.6, 1.0));
		col = mix(seen, body, clamp(t * 1.15, 0.0, 0.9));
		alpha = smoothstep(0.0, 0.22, thick);
	} else if (q > 0) {
		alpha = mix(0.55, 0.9, t);
	}
	float foam = 0.0;
	if (q > 1 && top > 0.5) {
		float shore = 1.0 - smoothstep(0.0, 0.5, thick);
		float fn = vnoise(wpos.xz * 4.0 + vec2(TIME * 0.35, -TIME * 0.2)) * 0.7 + vnoise(wpos.xz * 9.0 - TIME * 0.25) * 0.3;
		foam = shore * smoothstep(0.30, 0.62, fn + shore * 0.45);
		float crest = smoothstep(0.84, 0.97, height(wpos.xz * 0.7 + vec2(TIME * 0.06, 0.0)));
		foam = max(foam, crest * 0.22);
	}
	if (top < 0.5) {
		float across = wpos.x * abs(NORMAL.z) + wpos.z * abs(NORMAL.x);
		float s1 = vnoise(vec2(across * 7.0, wpos.y * 0.9 + TIME * 3.4));
		float s2 = vnoise(vec2(across * 15.0 + 3.0, wpos.y * 1.7 + TIME * 5.1));
		foam = smoothstep(0.62, 0.9, s1 * 0.6 + s2 * 0.4) * 0.65;
		col = mix(shallow_color, deep_color, 0.55);
		alpha = 0.34;
	}
	vec3 fin = mix(col, foam_color, foam);
	ALBEDO = vec3(0.0);
	EMISSION = fin;
	ALPHA = clamp(max(alpha, foam), 0.0, 1.0);
	ROUGHNESS = 0.045;
	SPECULAR = 0.9;
	METALLIC = 0.0;
}
