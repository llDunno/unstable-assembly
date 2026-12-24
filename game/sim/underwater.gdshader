shader_type canvas_item;
// Screen effect while the camera is under water: blue-green tint that deepens with depth, a gentle wobble,
// a darker vignette and slow light shafts.
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform float amount = 1.0;
uniform float depth = 0.0;
uniform float motion = 1.0;   // 0 with reduced motion: no wobble, the light shafts stand still
uniform vec3 tint : source_color = vec3(0.10, 0.42, 0.55);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec2 uv = SCREEN_UV;
	float T = TIME * motion;
	vec2 w = vec2(vnoise(uv * 6.0 + T * 0.5) - 0.5, vnoise(uv * 6.0 - T * 0.4 + 7.0) - 0.5) * 0.012 * amount * motion;
	vec3 c = texture(screen_tex, uv + w).rgb;
	float dist = length(uv - 0.5);
	vec3 deep = tint * (0.35 - 0.2 * clamp(depth, 0.0, 1.0));
	vec3 tinted = mix(c * vec3(0.55, 0.85, 1.0), deep, 0.38 + 0.3 * clamp(depth, 0.0, 1.0));
	float shafts = vnoise(vec2(uv.x * 9.0 + uv.y * 3.0, T * 0.3)) * (1.0 - uv.y) * 0.16 * (1.0 - clamp(depth, 0.0, 1.0));
	tinted += vec3(0.5, 0.8, 0.9) * shafts;
	tinted *= 1.0 - smoothstep(0.35, 0.85, dist) * 0.45;
	COLOR = vec4(mix(c, tinted, amount), 1.0);
}
