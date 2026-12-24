shader_type spatial;
render_mode cull_disabled;
// Slipstream ramps: a light steel body that reads in daylight (it was dark slate: black against a bright sky, no ramp shape visible),
// a thin lit rim along the high edge of every top surface, a faint line along the low edge and cross lines for the feel of speed.
// COLOR.a selects the kind: 0 strip top (UV.x = across 0..1, COLOR.r = width / 64), 0.5 box top (UV = metres from the
// middle, COLOR.rg = half sizes / 64), 1 body (sides and underside, dark).
uniform vec3 accent : source_color = vec3(0.30, 0.80, 1.00);
uniform vec3 base_lo : source_color = vec3(0.190, 0.235, 0.320);
uniform vec3 base_hi : source_color = vec3(0.560, 0.630, 0.750);
uniform float edge_w = 0.09;
uniform float edge_energy = 2.1;
uniform float line_gap = 4.0;
varying vec4 vcol;
varying vec2 vuv;

void vertex() {
	vcol = COLOR;
	vuv = UV;
}

void fragment() {
	float kind = vcol.a * 2.0;
	vec2 dims = vcol.rg * 64.0;
	float e_hi = 10.0;
	float e_lo = 10.0;
	vec3 base = base_lo * 0.7;
	if (kind < 0.5) {
		e_lo = vuv.x * dims.x;
		e_hi = (1.0 - vuv.x) * dims.x;
		base = mix(base_lo, base_hi, smoothstep(0.0, 1.0, vuv.x));
	} else if (kind < 1.5) {
		e_hi = min(dims.x - abs(vuv.x), dims.y - abs(vuv.y));
		base = mix(base_lo, base_hi, 0.7);
	}
	float top = kind < 1.5 ? 1.0 : 0.0;
	float rim = top * (1.0 - smoothstep(0.0, edge_w, e_hi));
	float glow = top * (1.0 - smoothstep(0.0, edge_w * 6.0, e_hi));
	float crease = top * step(kind, 0.5) * (1.0 - smoothstep(0.0, edge_w * 1.2, e_lo));
	float s = abs(fract(vuv.y / line_gap + 0.5) - 0.5) * line_gap;
	float line = top * (1.0 - smoothstep(0.012, 0.045, s)) * step(edge_w * 4.0, e_hi) * step(edge_w * 4.0, e_lo);
	ALBEDO = base;
	ROUGHNESS = 0.7;
	METALLIC = 0.0;
	SPECULAR = 0.3;
	EMISSION = base * 0.32 + accent * (rim * edge_energy + glow * 0.06 + crease * 0.35 + line * 0.22);
}
