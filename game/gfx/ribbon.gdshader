shader_type spatial;
// Camera-facing energy ribbon (physgun beam, tracers): soft edges, vertex colour carries intensity.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float edge_power = 1.6;
void fragment() {
	float across = abs(UV.x * 2.0 - 1.0);
	float a = pow(clamp(1.0 - across, 0.0, 1.0), edge_power);
	ALBEDO = COLOR.rgb * a;
	ALPHA = clamp(a * COLOR.a, 0.0, 1.0);
}
