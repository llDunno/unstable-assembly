class_name BlockFx
extends RefCounted
## Looks of block editing, client only: a unit cube carrying a block's real tiles (ghost, hand, pop shells), the ghost and
## face-outline shaders, and the place / break effects (short shell pop, dust, debris, sound). Never call on a dedicated server.

const FACES := [  # normal axis, sign, right axis, right sign, up axis, up sign (the chunk mesher's texture orientation)
	[0, 1, 2, -1, 1, 1], [0, -1, 2, 1, 1, 1], [1, 1, 0, 1, 2, -1], [1, -1, 0, 1, 2, 1], [2, 1, 0, 1, 1, 1], [2, -1, 0, -1, 1, 1]]

const GHOST_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;
uniform sampler2DArray tiles : source_color, filter_nearest_mipmap, repeat_disable;
uniform float alpha = 0.45;
uniform float bad = 0.0;
uniform float flash = 0.0;
varying flat float layer;
varying vec3 nrm;
void vertex() { layer = UV2.x; nrm = NORMAL; }
void fragment() {
	vec4 t = texture(tiles, vec3(UV, layer));
	float shade = 0.72 + 0.28 * (nrm.y * 0.5 + 0.5) - 0.06 * abs(nrm.x);
	vec3 c = t.rgb * shade;
	float a = max(t.a, 0.4) * alpha;
	float e = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	float w = fwidth(e) + 0.001;
	float dark = 1.0 - smoothstep(0.022 - w, 0.022 + w, e);
	float lite = (1.0 - smoothstep(0.06 - w, 0.06 + w, e)) * (1.0 - dark);
	c = mix(c, vec3(0.05, 0.06, 0.08), dark * 0.55);
	c = mix(c, vec3(1.0), lite * 0.45);
	a = max(a, dark * 0.4 * alpha / 0.45 + lite * 0.3 * alpha / 0.45);
	// cannot place: grey, diagonal hatching and a faint X on every face, so it never relies on colour
	float lum = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 g = mix(vec3(lum), vec3(0.62, 0.64, 0.7), 0.5);
	float hatch = step(0.5, fract((UV.x + UV.y) * 4.0));
	float dx = min(abs(UV.x - UV.y), abs(UV.x + UV.y - 1.0));
	float xcore = 1.0 - smoothstep(0.014, 0.03, dx);   // a bold X: dark core, white halo, so it reads on a dark and on a bright ground
	float xhalo = 1.0 - smoothstep(0.03, 0.07, dx);
	vec3 bc = mix(g, vec3(0.95), xhalo * 0.8) * mix(0.55, 1.0, hatch);
	bc = mix(bc, vec3(0.06, 0.06, 0.08), xcore);
	float ba = max(alpha * 1.35 * mix(0.45, 1.0, hatch), xhalo * 0.85);
	c = mix(c, bc, bad); a = mix(a, ba, bad);
	c = mix(c, vec3(1.0), flash * 0.7);
	ALBEDO = c;
	ALPHA = clamp(a + flash * 0.25, 0.0, 1.0);
}
"""

const FACE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float fade = 1.0;
void fragment() {
	float e = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	float px = fwidth(e);   // one screen pixel in face units: the lines stay at least 2 and 3.5 pixels wide at any distance
	float w = px + 0.0005;
	float t_out = max(0.034, 2.0 * px); float t_in = max(0.062, 3.5 * px);
	float outer = 1.0 - smoothstep(t_out - w, t_out + w, e);
	float inner = (1.0 - smoothstep(t_in - w, t_in + w, e)) * (1.0 - outer);
	vec3 c = mix(vec3(1.0), vec3(0.02, 0.02, 0.03), outer);   // a dark line outside and a white one inside: one of them reads on any block
	float a = max(outer, inner) * 0.97;
	a = max(a, 0.09);   // the faint tint of the whole face
	ALBEDO = c; ALPHA = a * fade;
}
"""

## The place shell and the break flash. Each shell owns its material (no instance uniforms: the compatibility renderer lacks them).
const POP_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;
uniform sampler2DArray tiles : source_color, filter_nearest_mipmap, repeat_disable;
uniform float prog = 0.0;            // 0 at the start, 1 at the end
uniform float lum = 1.0;             // how bright the flash may be (the flash intensity setting)
uniform float crack = 0.0;           // 1 = break flash with cracks, 0 = place shell
uniform vec3 tint = vec3(1.0);       // the material's own colour, brightened: the flash is in it, not white
varying flat float layer;
vec2 h2(vec2 p) { p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3))); return fract(sin(p) * 43758.5453); }
void vertex() { layer = UV2.x; }
void fragment() {
	vec4 t = texture(tiles, vec3(UV, layer));
	vec3 c = t.rgb;
	float a = max(t.a, 0.5);
	if (crack > 0.5) {
		vec2 g = UV * 3.0; vec2 i = floor(g); vec2 f = fract(g);
		float d1 = 9.0; float d2 = 9.0;
		for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			float d = length(o + h2(i + o) - f);
			if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
		}
		float line = 1.0 - smoothstep(0.0, 0.12, d2 - d1);
		c = mix(c * 0.7, tint, clamp(line * lum + (1.0 - prog) * 0.25 * lum, 0.0, 1.0));
		a = (0.4 + line * 0.6) * (1.0 - prog * prog);
	} else {
		float e = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
		float rim = 1.0 - smoothstep(0.05, 0.13, e);   // a bright rim: the pop reads as a frame growing out of the block and settling into it
		c = mix(c, tint, clamp((1.0 - prog) * (0.5 + rim * 0.6) * lum, 0.0, 1.0));
		a = (0.8 + 0.2 * rim) * (1.0 - prog) * (1.0 - prog);
	}
	ALBEDO = c; ALPHA = clamp(a, 0.0, 1.0);
}
"""

static var _cubes := {}
static var _ghost_shader: Shader
static var _face_shader: Shader
static var _pop_shader: Shader
static var _hand_mats := {}

const PLACE_POP := 0.12              ## seconds: the shell of a placed block settles from 1.18 to its size (under 150 ms, no camera motion)
const BREAK_FLASH := 0.16            ## seconds: cracks and a flash in the block's own colour

static func clear_cache() -> void:
	_cubes.clear(); _hand_mats.clear(); _ghost_shader = null; _face_shader = null; _pop_shader = null

## Unit cube centred on the origin with the block's top / side / bottom tiles (UV2 = layer, glow; COLOR white so the chunk
## materials accept it). Cached per block id.
static func cube_mesh(id: int) -> ArrayMesh:
	if _cubes.has(id): return _cubes[id]
	var pos := PackedVector3Array(); var nrm := PackedVector3Array(); var col := PackedColorArray()
	var uv := PackedVector2Array(); var uv2 := PackedVector2Array(); var idx := PackedInt32Array()
	for f in 6:
		var d: Array = FACES[f]
		var n := Vector3.ZERO; n[d[0]] = float(d[1])
		var slot := BlockTable.TOP if f == 2 else (BlockTable.BOTTOM if f == 3 else BlockTable.SIDE)
		var layer := float(BlockTable.tile[id * 3 + slot])
		var base := pos.size()
		for c: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 0)]:
			var o := Vector3.ZERO
			o[d[0]] = 0.5 * d[1]
			o[d[2]] = (float(c.x) - 0.5) * d[3]
			o[d[4]] = (float(c.y) - 0.5) * d[5]
			pos.append(o); nrm.append(n); col.append(Color.WHITE)
			uv.append(Vector2(c.x, 1.0 - c.y)); uv2.append(Vector2(layer, 0.0))
		var tri_n := (pos[base + 1] - pos[base]).cross(pos[base + 2] - pos[base])
		if tri_n.dot(n) > 0.0: idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
		else: idx.append_array([base, base + 2, base + 1, base, base + 3, base + 2])
	var a := []; a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pos; a[Mesh.ARRAY_NORMAL] = nrm; a[Mesh.ARRAY_COLOR] = col
	a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_TEX_UV2] = uv2; a[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_cubes[id] = m
	return m

## The chunk material a block id renders with (0 opaque, 1 cutout, 2 blended), so a held cube looks exactly like the block.
static func world_material(id: int) -> ShaderMaterial:
	var k := BlockTable.kind[id]
	return BlockAtlas.materials()[0 if k == BlockTable.OPAQUE else (1 if k == BlockTable.CUTOUT else 2)]

## Fx.warm: the pop shells are built (the pool keeps FxPool.KEEP of them) and the ghost and outline shaders are drawn once, 1 mm big.
static func warm(world: Node3D, at: Vector3) -> void:
	var stone := Registry.block_id("stone")
	for i in FxPool.KEEP: _pop(world, Vector3i(at.floor()), stone, i % 2 == 0, 0.2, 0.001, 0.001)
	var g := MeshInstance3D.new(); g.mesh = cube_mesh(stone); g.material_override = ghost_material(); g.scale = Vector3.ONE * 0.001
	var f := MeshInstance3D.new(); f.mesh = face_mesh(); f.material_override = face_material(); f.scale = Vector3.ONE * 0.001
	world.add_child(g); world.add_child(f); g.global_position = at; f.global_position = at
	Fx._free_later(g, 0.3); Fx._free_later(f, 0.3)   # weak references: the world (and with them these two) can be freed by a map change before the timer ends

## What the held cube is drawn with: the chunk material for solid and cut-out blocks, and for glass and water (the blended chunk
## material turned a held pane into a white block) the ghost look at full strength: the tile's own see-through body and bright edges.
static func hand_material(id: int) -> Material:
	if BlockTable.kind[id] != BlockTable.BLEND: return world_material(id)
	if not _hand_mats.has(id):
		var m := ghost_material(); m.set_shader_parameter("alpha", 0.9)
		_hand_mats[id] = m
	return _hand_mats[id]

static func ghost_material() -> ShaderMaterial:
	if _ghost_shader == null: _ghost_shader = Shader.new(); _ghost_shader.code = GHOST_SHADER
	var m := ShaderMaterial.new(); m.shader = _ghost_shader
	m.set_shader_parameter("tiles", BlockAtlas.texture_array())
	return m

static func face_material() -> ShaderMaterial:
	if _face_shader == null: _face_shader = Shader.new(); _face_shader.code = FACE_SHADER
	var m := ShaderMaterial.new(); m.shader = _face_shader
	m.render_priority = 2
	return m

## One unit quad in the XY plane facing +Z with UV 0..1 (the face outline; rotated onto the aimed face).
static func face_mesh() -> QuadMesh:
	var q := QuadMesh.new(); q.size = Vector2.ONE
	return q

## The block's hue at full brightness: a flash in "its" colour that still reads on a dark block (obsidian flashes violet, not grey).
static func bright(col: Color) -> Color: return Color.from_hsv(col.h, clampf(col.s * 0.8, 0.0, 0.85), 1.0)

## A shell of the block that settles to its size (place) or flashes cracks in the block's colour (break), then goes back to the pool.
## Class HIT (medium) for a break, TRY (small) for a place: 12 shells at most at once, one draw each, no light.
static func _pop(world: Node3D, cell: Vector3i, id: int, crack: bool, dur: float, from_scale: float, to_scale: float) -> void:
	var mi := FxPool.acquire("pop") as MeshInstance3D
	var m: ShaderMaterial
	if mi == null:
		if _pop_shader == null: _pop_shader = Shader.new(); _pop_shader.code = POP_SHADER
		mi = MeshInstance3D.new(); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m = ShaderMaterial.new(); m.shader = _pop_shader; m.render_priority = 1
		m.set_shader_parameter("tiles", BlockAtlas.texture_array())
		mi.material_override = m
		FxPool.adopt(mi, "pop")
	else: m = mi.material_override as ShaderMaterial
	mi.mesh = cube_mesh(id)
	var col := Color(Registry.block(id).color)
	var tint := bright(col)
	m.set_shader_parameter("crack", 1.0 if crack else 0.0); m.set_shader_parameter("prog", 0.0)
	m.set_shader_parameter("lum", Comfort.flash()); m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	var still := Comfort.reduced_motion()   # reduced motion: the shell fades in place, it does not scale
	if still: from_scale = to_scale
	FxPool.seat(mi, world)
	mi.global_position = Vector3(cell) + Vector3(0.5, 0.5, 0.5)
	mi.scale = Vector3.ONE * from_scale
	var t := mi.create_tween()
	t.tween_method(func(k: float):
		if not is_instance_valid(mi): return
		mi.scale = Vector3.ONE * lerpf(from_scale, to_scale, 1.0 - (1.0 - k) * (1.0 - k))   # fast start, soft landing
		m.set_shader_parameter("prog", k), 0.0, 1.0, dur)
	Fx._free_later(mi, dur + 0.05)

## Place and break sound of the block's material.
static func sound(kind: String, id: int, at: Vector3) -> void:
	MatSound.block(kind, BlockTable.mat[id], at)

## calm = a fast mode is in its action phase: no shell, fewer particles. Place is class TRY (the shell, 1.26 times the block and settling in 120 ms, and 3 puffs of dust).
static func placed(world: Node3D, cell: Vector3i, id: int, calm: bool) -> void:
	if Net.is_dedicated(): return
	var centre := Vector3(cell) + Vector3(0.5, 0.5, 0.5)
	sound("place", id, centre)
	if calm: return
	_pop(world, cell, id, false, PLACE_POP, 1.26, 1.0)
	Fx.dust(world, centre + Vector3.DOWN * 0.45, Color(Registry.block(id).color), 3, 0.35, 1.0, 0.25)

## Break is class HIT: cracks and a short flash in the block's colour, 20 pieces of its own tile (9 when calm), dust.
static func broken(world: Node3D, cell: Vector3i, id: int, calm: bool) -> void:
	if Net.is_dedicated(): return
	var centre := Vector3(cell) + Vector3(0.5, 0.5, 0.5)
	sound("break", id, centre)
	var col := Color(Registry.block(id).color)
	if not calm:
		_pop(world, cell, id, true, BREAK_FLASH, 1.0, 1.06)
		Fx._sprite(world, centre, Color(bright(col), 0.38 * Comfort.flash()), 0.5, 1.25, 0.14)
	Fx.block_debris(world, centre, BlockTable.tile[id * 3 + BlockTable.SIDE], 9 if calm else 20)
	Fx.dust(world, centre, col, 2 if calm else 5, 0.55, 1.4, 0.4)
