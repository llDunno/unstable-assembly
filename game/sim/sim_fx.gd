class_name SimFx
extends Node3D
## One-shot effects of the simulation: glass and ice shards, water pouring, scooping and splashing, steam where water
## meets fire, sparks of the fire starter. Every emitter frees itself; counts follow Quality.dust_scale().
const SHARD_EMITTERS := 24   ## debris emitters one batch of broken blocks may start at Quality high
static var _mats := {}
static var _drop: Texture2D
var world: World

static func clear_cache() -> void: _mats.clear(); _drop = null

## Round soft droplet with a bright core.
static func drop_texture() -> Texture2D:
	if _drop != null: return _drop
	var g := Gradient.new(); g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new(); t.gradient = g; t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5); t.fill_to = Vector2(1.0, 0.5); t.width = 32; t.height = 32
	_drop = t
	return t

static func particle_material(tex: Texture2D, additive: bool) -> StandardMaterial3D:
	var key := "%d%s" % [tex.get_rid().get_id(), additive]
	if _mats.has(key): return _mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true; m.albedo_texture = tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.billboard_keep_scale = true
	m.particles_anim_h_frames = 1; m.particles_anim_v_frames = 1
	m.proximity_fade_enabled = true; m.proximity_fade_distance = 0.3
	m.disable_receive_shadows = true
	if additive: m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mats[key] = m
	return m

static func ramp(cols: Array, offs: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offs); g.colors = PackedColorArray(cols)
	return g

static func curve(points: Array) -> Curve:
	var c := Curve.new()
	for p: Vector2 in points: c.add_point(p)
	return c

## A billboard burst. `vel` is (min, max) initial speed, `size` the quad size in metres.
func burst(pos: Vector3, tex: Texture2D, additive: bool, count: int, life: float, size: float, vel: Vector2, colors: Gradient, gravity: Vector3,
		dir := Vector3.UP, spread := 60.0, box := Vector3.ZERO, damping := 0.0) -> void:
	var p := FxPool.take("simfx", maxi(1, int(count * Quality.dust_scale())), life, pos)
	if p == null: return
	var q := QuadMesh.new(); q.size = Vector2.ONE; q.material = particle_material(tex, additive)
	p.mesh = q; p.explosiveness = 0.95
	p.randomness = 0.5; p.direction = dir; p.spread = spread
	p.initial_velocity_min = vel.x; p.initial_velocity_max = vel.y
	p.gravity = gravity; p.damping_min = damping; p.damping_max = damping * 1.6
	p.scale_amount_min = size * 0.6; p.scale_amount_max = size * 1.1
	p.scale_amount_curve = curve([Vector2(0, 0.6), Vector2(0.3, 1.0), Vector2(1, 0.4)])
	p.color_ramp = colors
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if box != Vector3.ZERO:
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; p.emission_box_extents = box
	else: p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINT   # a pooled emitter keeps the last burst's shape
	FxPool.start(p, self, pos)

## A batch of broken brittle blocks, as x, y, z, block id ints. A big blast breaks hundreds at once: at most
## `SHARD_EMITTERS` x Quality.dust_scale() cells (spread evenly over the batch) get debris and sparkle, three of them a sound.
func shards(cells: PackedInt32Array) -> void:
	var n := cells.size() / 4
	if n == 0: return
	var budget := maxi(3, int(SHARD_EMITTERS * Quality.dust_scale()))
	var stride := maxi(1, ceili(float(n) / budget))
	var sounds := 0
	for i in range(0, n, stride):
		var cell := Vector3i(cells[i * 4], cells[i * 4 + 1], cells[i * 4 + 2])
		var id: int = cells[i * 4 + 3]
		var c := Vector3(cell) + Vector3.ONE * 0.5
		var col := Color(Registry.block(id).color)
		Fx.block_debris(world, c, BlockTable.tile[id * 3 + 1], 18 if stride == 1 else 10)
		var sparkle := ramp([Color(1, 1, 1, 0), Color(col.lerp(Color.WHITE, 0.7), 0.9), Color(col, 0.0)], [0.0, 0.15, 1.0])
		burst(c, drop_texture(), true, 14 if stride == 1 else 8, 0.7, 0.09, Vector2(2.0, 5.0), sparkle, Vector3(0, -12, 0), Vector3.UP, 180.0, Vector3.ONE * 0.4)
		if sounds < 3:
			Sfx.play("break", c, 3.0); sounds += 1

func water(cell: Vector3i, kind: int) -> void:
	var c := Vector3(cell) + Vector3(0.5, 0.5, 0.5)
	match kind:
		CellSim.WFX_POUR:
			var drops := ramp([Color(0.7, 0.9, 1.0, 0.0), Color(0.75, 0.93, 1.0, 0.9), Color(0.6, 0.85, 1.0, 0.0)], [0.0, 0.2, 1.0])
			burst(c + Vector3.UP * 0.4, drop_texture(), false, 14, 0.8, 0.12, Vector2(1.2, 3.0), drops, Vector3(0, -9, 0), Vector3.UP, 70.0, Vector3(0.3, 0.1, 0.3))
			Sfx.play("place", c, -8.0)
		CellSim.WFX_SCOOP:
			var drops := ramp([Color(0.7, 0.9, 1.0, 0.0), Color(0.75, 0.93, 1.0, 0.9), Color(0.6, 0.85, 1.0, 0.0)], [0.0, 0.2, 1.0])
			burst(c, drop_texture(), false, 10, 0.6, 0.1, Vector2(1.5, 3.0), drops, Vector3(0, -8, 0), Vector3.UP, 40.0, Vector3(0.3, 0.1, 0.3))
			Sfx.play("remove", c, -6.0)
		CellSim.WFX_STEAM: steam(c, 1.0)
		CellSim.WFX_SPARK:
			var sp := ramp([Color(1.0, 0.95, 0.6, 0.0), Color(1.0, 0.8, 0.35, 1.0), Color(1.0, 0.35, 0.1, 0.0)], [0.0, 0.1, 1.0])
			burst(c, drop_texture(), true, 10, 0.5, 0.06, Vector2(1.5, 4.0), sp, Vector3(0, -6, 0), Vector3.UP, 120.0)
		CellSim.WFX_SPLASH:
			var spl := ramp([Color(0.8, 0.95, 1.0, 0.0), Color(0.85, 0.96, 1.0, 0.9), Color(0.7, 0.9, 1.0, 0.0)], [0.0, 0.15, 1.0])
			burst(c + Vector3.UP * 0.2, drop_texture(), false, 22, 1.0, 0.14, Vector2(2.0, 5.0), spl, Vector3(0, -12, 0), Vector3.UP, 55.0, Vector3(0.35, 0.1, 0.35))
			Sfx.play("impact", c, -4.0)
		CellSim.WFX_DENY:
			var fb: ToolFeedback = world.tools.feedback if world != null and world.tools != null else null   # a click at nothing was answered already (tools_game/tool_feedback.gd)
			if fb == null or not fb.quiet_deny(): Sfx.play("error")

## White steam that rises and thins out; `strength` 1 is one burning cell going out.
func steam(pos: Vector3, strength: float) -> void:
	var s := ramp([Color(1, 1, 1, 0.0), Color(0.93, 0.95, 0.97, 0.55), Color(0.9, 0.93, 0.96, 0.0)], [0.0, 0.2, 1.0])
	burst(pos, Fx.smoke_texture(), false, int(10 * strength), 1.6, 1.1, Vector2(0.8, 1.8), s, Vector3(0, 1.4, 0), Vector3.UP, 35.0, Vector3(0.3, 0.2, 0.3), 1.2)
	Sfx.play("toggle", pos, -14.0)
