class_name BlockAtlas
extends RefCounted
## The block texture atlas (assets/blocks/atlas.png, 32x32 tiles, made by tools_dev/gen_blocks.gd), the
## tile list derived from data/blocks.json, and the three shared chunk materials. Clients only: a dedicated
## server must never call anything that loads the texture.

const TILE := 32
const COLUMNS := 8
const PATH := "res://assets/blocks/atlas.png"

static var _materials: Array[ShaderMaterial] = []
static var _array: Texture2DArray

## Texture tile names in first-use order. Layer index in the texture array = index in this list.
static func tile_names() -> Array[String]:
	var out: Array[String] = []
	var arr: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/blocks.json"))
	for b: Dictionary in arr:
		for t in tiles_of(b): if t != "" and t not in out: out.append(t)
	return out

## [top, side, bottom] tile names of a block entry ("" for air).
static func tiles_of(b: Dictionary) -> Array[String]:
	var t = b.get("tex", "")
	if t is Array: return [t[0], t[1], t[2]]
	return [t, t, t]

static func tile_origin(i: int) -> Vector2i: return Vector2i(i % COLUMNS * TILE, i / COLUMNS * TILE)

## Texture2DArray with one layer per tile and mipmaps, so distant blocks never bleed into their neighbours.
static func texture_array() -> Texture2DArray:
	if _array: return _array
	var tex: Texture2D = load(PATH)
	var atlas: Image = tex.get_image()
	atlas.convert(Image.FORMAT_RGBA8)
	var layers: Array[Image] = []
	for i in tile_names().size():
		var o := tile_origin(i)
		var im := atlas.get_region(Rect2i(o, Vector2i(TILE, TILE)))
		im.generate_mipmaps()
		layers.append(im)
	_array = Texture2DArray.new()
	_array.create_from_images(layers)
	return _array

## Tiles whose art is off for daylight get their albedo multiplied (docs/DESIGN.md "One light", Materials): bedrock was near-black (the walls of Vault Row),
## concrete was one flat pale grey (the ground of Yard, Flatgrass, Whisper Hall, Machine Zoo); a little warmer and darker it shows light and shade.
## Bedrock on every face; concrete only on faces that look up (ground), so the shaded concrete walls of a map are not made darker. Two tiles by tile index (not a table per tile: two tiles do not need one).
const BEDROCK_GAIN := 4.4
const CONCRETE_GROUND := Color(0.58, 0.56, 0.52)

## Per tile surface: [roughness, metallic, wind sway, fresnel/glass strength]. Unlisted tiles are matte.
const _SURFACE := {
	"grass_top": [0.96, 0, 0, 0], "grass_side": [0.96, 0, 0, 0], "dirt": [1.0, 0, 0, 0], "stone": [0.82, 0, 0, 0], "cobble": [0.85, 0, 0, 0],
	"sand": [1.0, 0, 0, 0], "snow": [0.6, 0, 0, 0], "ice": [0.07, 0, 0, 1.0], "log_top": [0.85, 0, 0, 0], "log_side": [0.9, 0, 0, 0],
	"planks": [0.78, 0, 0, 0], "leaves": [0.8, 0, 1.0, 0], "brick": [0.88, 0, 0, 0], "concrete": [0.88, 0, 0, 0], "metal": [0.5, 0.6, 0, 0],
	"glass": [0.04, 0, 0, 1.0], "obsidian": [0.1, 0, 0, 0.3], "lamp": [0.35, 0, 0, 0], "neon_pink": [0.3, 0, 0, 0], "neon_cyan": [0.3, 0, 0, 0],
	"tnt_top": [0.7, 0, 0, 0], "tnt_side": [0.7, 0, 0, 0], "tnt_bottom": [0.7, 0, 0, 0], "bounce_top": [0.45, 0, 0, 0], "bounce_side": [0.45, 0, 0, 0],
	"bedrock": [1.0, 0, 0, 0], "core_red": [0.25, 0.2, 0, 0], "core_blue": [0.25, 0.2, 0, 0],
	"water": [0.05, 0, 0, 1.0], "gravel": [0.95, 0, 0, 0], "charcoal": [0.9, 0, 0, 0], "ladder": [0.85, 0, 0, 0],
}

const _SHADER := """
shader_type spatial;
render_mode %s;
uniform sampler2DArray tiles : source_color, filter_nearest_mipmap_anisotropic, repeat_disable;
uniform vec4 surf[128];
uniform vec2 gain_tiles;      // layer of bedrock, layer of concrete (-1: none)
uniform float bedrock_gain = 1.0;
uniform vec3 ground_tint = vec3(1.0);
uniform float day_cap = 1.0;   // 1 under the daylight looks (GfxEnv sets it from the look's block_cap); 0 at night, where nothing blows out
uniform float texel = 0.03125;
varying flat float layer;
varying float glow;
varying vec3 wpos;
varying vec3 wnrm;
float hash13(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	float a = hash13(vec3(i, 1.0)); float b = hash13(vec3(i + vec2(1, 0), 1.0));
	float c = hash13(vec3(i + vec2(0, 1), 1.0)); float d = hash13(vec3(i + vec2(1, 1), 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
float lum(vec3 c) { return dot(c, vec3(0.3, 0.59, 0.11)); }
void vertex() {
	layer = UV2.x;
	glow = UV2.y;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wpos = w;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float sway = surf[int(UV2.x + 0.5)].z;
	if (sway > 0.0) {
		float k = sin(TIME * 1.6 + w.x * 0.8 + w.z * 0.6) + 0.5 * sin(TIME * 2.7 + w.z * 1.3 + w.y * 0.9);
		VERTEX += vec3(k * 0.035, k * 0.012, k * 0.025) * sway;
	}
}
void fragment() {
	vec4 t = texture(tiles, vec3(UV, layer));
	vec4 s = surf[int(layer + 0.5)];
	vec3 alb = t.rgb;
	float dist = length(VERTEX);
	vec3 cell = floor(wpos - wnrm * 0.5);
	float hv = hash13(cell);
	float macro = vnoise(wpos.xz * 0.05 + wpos.y * 0.04);
	float fade = 1.0 - smoothstep(30.0, 90.0, dist);
	alb *= 1.0 + (hv - 0.5) * 0.16 * (0.5 + 0.5 * fade);
	alb *= 0.93 + macro * 0.14;
	float edge = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	alb *= mix(1.0, mix(0.9, 1.0, smoothstep(0.0, 0.07, edge)), fade * 0.8);
	alb *= mix(1.0, COLOR.r, 0.95);
	if (s.w < 0.5) alb *= mix(1.0, bedrock_gain, step(abs(layer - gain_tiles.x), 0.5));   // bedrock is lifted at night too (wave 8: the walls of Vault Row by night were black); no other tile is touched at night
	if (s.w < 0.5 && day_cap > 0.5) {   // daylight rule (docs/DESIGN.md "One light"): no blown white walls, no pure black ones; glass and water keep their own look
		alb *= mix(vec3(1.0), ground_tint, step(abs(layer - gain_tiles.y), 0.5) * smoothstep(0.5, 0.9, wnrm.y));
		alb *= min(1.0, 0.66 / max(lum(alb), 1e-4));
		alb = max(alb, vec3(0.07));
	}
	ALBEDO = alb;
	ROUGHNESS = s.x;
	METALLIC = s.y;
	SPECULAR = 0.35;
	if (fade > 0.01 && s.w < 0.5) {
		float hx = lum(texture(tiles, vec3(UV + vec2(texel, 0.0), layer)).rgb) - lum(texture(tiles, vec3(UV - vec2(texel, 0.0), layer)).rgb);
		float hy = lum(texture(tiles, vec3(UV + vec2(0.0, texel), layer)).rgb) - lum(texture(tiles, vec3(UV - vec2(0.0, texel), layer)).rgb);
		vec3 dp1 = dFdx(VERTEX); vec3 dp2 = dFdy(VERTEX);
		vec2 du1 = dFdx(UV); vec2 du2 = dFdy(UV);
		vec3 p2 = cross(dp2, NORMAL); vec3 p1 = cross(NORMAL, dp1);
		vec3 T = p2 * du1.x + p1 * du2.x; vec3 B = p2 * du1.y + p1 * du2.y;
		float im = inversesqrt(max(max(dot(T, T), dot(B, B)), 1e-12));
		NORMAL = normalize(NORMAL + (T * hx + B * hy) * im * 0.9 * fade);
	}
	EMISSION = t.rgb * glow * 2.4;
	%s
}
"""

## The daylight cap and floor of the block shader are for the daylight looks; the night look switches them off (see GfxEnv).
static func set_day_cap(on: bool) -> void:
	for m: ShaderMaterial in materials(): m.set_shader_parameter("day_cap", 1.0 if on else 0.0)

## Materials for the three chunk surfaces: 0 opaque, 1 cutout (leaves), 2 blended (glass, ice).
static func materials() -> Array[ShaderMaterial]:
	if not _materials.is_empty(): return _materials
	var codes := [
		["cull_back", ""],
		["cull_disabled", "ALPHA = t.a; ALPHA_SCISSOR_THRESHOLD = 0.5;"],
		["cull_back, depth_draw_always", "float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0); ALPHA = clamp(t.a + fr * s.w * 0.7, 0.0, 1.0); SPECULAR = 0.8; ALBEDO = mix(ALBEDO, vec3(0.8, 0.9, 0.95), fr * 0.5);"],
	]
	var surf := PackedVector4Array()
	surf.resize(128)
	var names := tile_names()
	for i in mini(names.size(), 128):
		var v: Array = _SURFACE.get(names[i], [0.9, 0, 0, 0])
		surf[i] = Vector4(v[0], v[1], v[2], v[3])
	for c: Array in codes:
		var sh := Shader.new()
		sh.code = _SHADER % [c[0], c[1]]
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("tiles", texture_array())
		m.set_shader_parameter("surf", surf)
		m.set_shader_parameter("gain_tiles", Vector2(names.find("bedrock"), names.find("concrete")))
		m.set_shader_parameter("bedrock_gain", BEDROCK_GAIN)
		m.set_shader_parameter("ground_tint", Vector3(CONCRETE_GROUND.r, CONCRETE_GROUND.g, CONCRETE_GROUND.b))
		m.set_shader_parameter("texel", 1.0 / TILE)
		_materials.append(m)
	return _materials
