shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
// Gates and zone markers: a soft light curtain that fades towards its edges and drifts upward.
uniform vec3 tint : source_color = vec3(0.30, 0.80, 1.00);
uniform float strength = 0.55;
uniform float scroll = 0.25;
uniform float bands = 6.0;
void fragment() {
	float edge = smoothstep(0.0, 0.18, UV.x) * smoothstep(1.0, 0.82, UV.x);
	float rise = smoothstep(0.0, 0.9, 1.0 - UV.y);
	float band = 0.65 + 0.35 * sin((UV.y * bands - TIME * scroll * bands) * 6.2832);
	ALBEDO = tint * strength * edge * (0.25 + 0.75 * rise) * band;
	ALPHA = 1.0;
}
