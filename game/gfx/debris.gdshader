shader_type spatial;
// Small block fragments carrying the broken block's own texture.
render_mode cull_back;
uniform sampler2DArray tiles : source_color, filter_linear_mipmap, repeat_disable;
uniform float layer = 0.0;
uniform vec3 tint : source_color = vec3(1.0);
void fragment() {
	vec2 uv = fract(UV * vec2(3.0, 2.0));
	ALBEDO = texture(tiles, vec3(uv, layer)).rgb * tint * COLOR.rgb;
	ROUGHNESS = 0.9;
}
