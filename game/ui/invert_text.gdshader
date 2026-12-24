shader_type canvas_item;
render_mode unshaded;
// Text in the opposite colour of what lies behind it, like the crosshair in Minecraft. A plain inversion vanishes on middle grey (stone, concrete),
// so the result is pushed to the far side in brightness. The background is read blurred: one letter does not flicker over a cobble pattern.
// A thin edge in the background's own brightness keeps the letters readable over busy ground.
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float blur = 4.0;
varying float is_fill;

void vertex() { is_fill = step(0.5, COLOR.r); }   // the letter is drawn white, its outline black

void fragment() {
	vec3 bg = textureLod(screen_tex, SCREEN_UV, blur).rgb;
	float l = dot(bg, vec3(0.299, 0.587, 0.114));
	float light = 1.0 - smoothstep(0.44, 0.52, l);          // dark ground: light letters
	vec3 inv = 1.0 - bg;
	vec3 fill = mix(inv * 0.28, mix(inv, vec3(1.0), 0.62), light);
	vec3 edge = mix(vec3(1.0), vec3(0.0), light);
	COLOR = vec4(mix(edge, fill, is_fill), COLOR.a * mix(0.35, 1.0, is_fill));
}
