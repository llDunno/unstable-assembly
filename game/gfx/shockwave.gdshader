shader_type spatial;
// Expanding ground ring for explosions.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float progress = 0.0;
uniform vec3 tint : source_color = vec3(1.0, 0.85, 0.6);
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float ring = smoothstep(progress - 0.22, progress, d) * smoothstep(progress + 0.04, progress - 0.02, d);
	float fade = (1.0 - progress) * (1.0 - progress);
	ALBEDO = tint * ring * 2.0;
	ALPHA = ring * fade;
}
