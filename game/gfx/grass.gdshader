shader_type spatial;
// Grass blades on top of grass blocks near the camera: swaying, fading out with distance.
render_mode cull_disabled, depth_prepass_alpha;
uniform float fade_start = 7.0;
uniform float fade_end = 13.0;
varying float fade;
varying vec3 base;
void vertex() {
	base = INSTANCE_CUSTOM.rgb;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = clamp(VERTEX.y / 0.14, 0.0, 1.0);
	float sway = sin(TIME * 1.9 + w.x * 1.3 + w.z * 0.9) * 0.5 + sin(TIME * 3.1 + w.z * 2.1) * 0.25;
	VERTEX.x += sway * 0.06 * h * h;
	VERTEX.z += sway * 0.04 * h * h;
	float d = distance(w, CAMERA_POSITION_WORLD);
	fade = 1.0 - smoothstep(fade_start, fade_end, d);
	VERTEX.y *= fade;
}
void fragment() {
	float tip = clamp(UV.y, 0.0, 1.0);
	ALBEDO = base * mix(0.9, 1.45, tip);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA = (1.0 - abs(UV.x * 2.0 - 1.0) * (0.15 + tip * 0.95)) * step(0.01, fade);
}
