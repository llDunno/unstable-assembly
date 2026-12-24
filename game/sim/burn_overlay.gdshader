shader_type canvas_item;
// Flickering fire at the screen edges while the local player burns.
uniform float clock = 0.0;
uniform float level = 1.0;   // flash intensity setting
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec2 uv = SCREEN_UV;
	float edge = max(abs(uv.x - 0.5) * 1.5, 1.0 - uv.y * 1.15);
	float n = vnoise(vec2(uv.x * 7.0, uv.y * 3.0 - clock * 2.5)) * 0.6 + vnoise(vec2(uv.x * 15.0, uv.y * 6.0 - clock * 4.5)) * 0.4;
	float a = smoothstep(0.55 - n * 0.3, 1.0, edge + (1.0 - uv.y) * 0.25) ;
	vec3 c = mix(vec3(0.9, 0.1, 0.02), vec3(1.0, 0.65, 0.12), smoothstep(0.3, 0.9, n));
	COLOR = vec4(c, clamp(a, 0.0, 0.8) * level);
}
