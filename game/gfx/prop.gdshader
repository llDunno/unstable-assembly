shader_type spatial;
// Re-grades the pastel gradient palettes of the KayKit / Kenney models: less saturated, a little darker, matte
// plastic turned into stone / wood / painted metal. Neutral grey swatches become metal.
uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 albedo : source_color = vec4(1.0);
uniform float sat = 0.62;
uniform float gain = 0.78;
uniform float metal_amount = 0.25;
uniform float rough = 0.68;
uniform float gloss = 0.0;
uniform vec3 emit : source_color = vec3(0.0);
uniform float emit_energy = 0.0;
uniform float hazard = 0.0;
uniform vec2 band = vec2(0.3, 0.6);
uniform float scissor = 0.0;
varying vec3 lpos;
void vertex() { lpos = VERTEX; }
void fragment() {
	vec4 t = texture(albedo_tex, UV) * albedo;
	vec3 c = t.rgb;
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	float mx = max(c.r, max(c.g, c.b)); float mn = min(c.r, min(c.g, c.b));
	float s = (mx - mn) / max(mx, 1e-3);
	c = mix(vec3(l), c, sat);
	c = pow(max(c * gain, vec3(0.0)), vec3(1.07));
	float metal = smoothstep(0.17, 0.05, s) * smoothstep(0.16, 0.32, l) * smoothstep(0.92, 0.7, l) * metal_amount;
	float r = mix(rough, 0.46, clamp(metal * 3.0, 0.0, 1.0));   // metal stays a little rough: in full sun a mirror finish only glares
	r = mix(r, 0.4, gloss);
	vec3 em = emit * emit_energy;
	if (hazard > 0.5) {
		float inband = step(band.x, lpos.y) * step(lpos.y, band.y);
		float stripe = step(0.5, fract(atan(lpos.z, lpos.x) * 2.5 / 3.14159 + lpos.y * 5.0));
		vec3 red = vec3(0.5, 0.045, 0.035) * (0.55 + l * 0.8);
		vec3 band_c = mix(vec3(0.045), vec3(0.78, 0.55, 0.06), stripe);
		c = mix(red, band_c, inband);
		metal = mix(0.25, 0.0, inband);
		r = 0.5;
		em = vec3(0.0);
	}
	ALBEDO = c;
	METALLIC = clamp(metal + gloss * 0.35, 0.0, 1.0);
	ROUGHNESS = r;
	SPECULAR = 0.4;
	EMISSION = em;
	ALPHA = t.a;
	if (scissor > 0.5) ALPHA_SCISSOR_THRESHOLD = 0.5;
}
