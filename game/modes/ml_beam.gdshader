shader_type spatial;
// The beam of the Millrace Lighthouse: a soft cone. Bright along its axis and clear at its edges (so it is a shaft of light, not a flat wedge),
// not there at the lamp, fading out towards its far end. Mixed in, not added: added on a bright sky it would vanish in daylight.
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color = vec3(1.0, 0.93, 0.62);
uniform float strength = 0.42;
uniform float length_m = 70.0;
varying float along;
void vertex() { along = VERTEX.y / length_m + 0.5; }   // 0 at the lamp, 1 at the far end
void fragment() {
	float axis = pow(clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.4);
	float a = smoothstep(0.0, 0.1, along) * (1.0 - smoothstep(0.45, 1.0, along));
	ALBEDO = tint;
	ALPHA = strength * axis * a;
}
