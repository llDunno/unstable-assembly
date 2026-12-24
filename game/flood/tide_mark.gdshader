shader_type spatial;
// The tide-mark of the coming rise: the plane is clear everywhere except an amber band (about half a metre high) where the level of the next rise meets
// cliffs, rocks and props, so the sea is seen on the map before it comes and the view stays open (nothing is filled). The scene behind the plane
// comes from the depth buffer; the band is measured in height from the plane (both ways: from under it, everything above would fill), so it keeps its size at any angle.
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 line_color : source_color = vec3(1.0, 0.72, 0.25);
uniform float height = 0.5;

void fragment() {
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float scene_y = (INV_VIEW_MATRIX * vec4(vp.xyz / vp.w, 1.0)).y;
	float plane_y = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y;
	ALBEDO = line_color;
	ALPHA = (1.0 - smoothstep(height * 0.6, height, abs(plane_y - scene_y))) * 0.9;
}
