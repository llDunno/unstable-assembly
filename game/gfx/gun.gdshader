shader_type spatial;
// First-person gun material. The vertex stage squeezes the depth range towards the near plane, so the gun never
// pokes through walls while its own parts still sort correctly.
render_mode cull_back;
uniform vec4 albedo : source_color = vec4(0.15, 0.16, 0.18, 1.0);
uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap;
uniform float metallic = 0.85;
uniform float roughness = 0.38;
uniform vec3 emit : source_color = vec3(0.0);
uniform float emit_energy = 0.0;
uniform float squash = 0.03;
void vertex() {
	vec4 p = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	p.z = p.w - (p.w - p.z) * squash;
	POSITION = p;
}
void fragment() {
	ALBEDO = albedo.rgb * texture(albedo_tex, UV).rgb;
	METALLIC = metallic;
	ROUGHNESS = roughness;
	SPECULAR = 0.6;
	RIM = 0.25; RIM_TINT = 0.4;
	EMISSION = emit * emit_energy;
}
