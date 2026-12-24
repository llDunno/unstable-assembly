class_name MatterFx
extends RefCounted
## Client-side looks of the matter layer: debris and sound by material when something breaks, splashes, steam, ignition
## flashes, and what a bullet does to each kind of surface (docs/DEPTH.md items 205, 213, 230). Everything frees itself
## (timers and tweens), counts follow Quality.dust_scale(), a dedicated server draws nothing. Textures are generated once.

const COLORS := {
	"wood": Color(0.56, 0.38, 0.22), "plant": Color(0.30, 0.52, 0.2), "cloth": Color(0.72, 0.62, 0.5), "food": Color(0.62, 0.4, 0.25),
	"metal": Color(0.55, 0.57, 0.6), "glass": Color(0.72, 0.9, 0.95), "stone": Color(0.52, 0.5, 0.48), "dirt": Color(0.4, 0.29, 0.19),
	"sand": Color(0.78, 0.7, 0.48), "snow": Color(0.93, 0.95, 1.0), "ice": Color(0.75, 0.9, 1.0), "plastic": Color(0.85, 0.82, 0.78),
	"rubber": Color(0.14, 0.14, 0.15), "foam": Color(0.9, 0.88, 0.7), "flesh": Color(0.8, 0.5, 0.45), "explosive": Color(0.5, 0.25, 0.18),
	"water": Color(0.7, 0.85, 1.0), "gravel": Color(0.5, 0.48, 0.46), "charcoal": Color(0.12, 0.11, 0.11)}

static var _ring: Texture2D
static var _flame: Texture2D
static var _chip_mats := {}
static var _drops: SphereMesh

## The droplet of a splash: one shared lit, see-through sphere (made once).
static func _drop_mesh() -> SphereMesh:
	if _drops != null: return _drops
	_drops = SphereMesh.new(); _drops.radius = 0.03; _drops.height = 0.06; _drops.radial_segments = 6; _drops.rings = 3
	var dm := StandardMaterial3D.new(); dm.albedo_color = Color(0.82, 0.92, 1.0, 0.85); dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; dm.roughness = 0.1
	_drops.material = dm
	return _drops

static func clear_cache() -> void:
	_ring = null; _flame = null; _drops = null; _chip_mats.clear()

## Debris colour of a material, or `tint` when the prop was painted (alpha > 0).
static func color_of(mat: int, tint := Color(0, 0, 0, 0)) -> Color:
	if tint.a > 0.0: return Color(tint.r, tint.g, tint.b, 1.0)
	return COLORS.get(Materials.name_of(mat), Color(0.6, 0.5, 0.4))

# --- textures ---------------------------------------------------------------------------------------------------

static func ring_texture() -> Texture2D:
	if _ring: return _ring
	var im := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128: for x in 128:
		var d := Vector2(x - 63.5, y - 63.5).length() / 64.0
		var a := clampf(1.0 - absf(d - 0.78) / 0.2, 0.0, 1.0)
		a = a * a * (3.0 - 2.0 * a) * clampf((1.0 - d) * 6.0, 0.0, 1.0)
		im.set_pixel(x, y, Color(1, 1, 1, a))
	_ring = ImageTexture.create_from_image(im)
	return _ring

## A flame tongue: round at the bottom, tapering to a soft tip, a little bent.
static func flame_texture() -> Texture2D:
	if _flame: return _flame
	var w := 64; var h := 128
	var im := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var v := float(y) / float(h - 1)                  # 0 tip .. 1 bottom
		var half := 0.5 * float(w) * pow(v, 0.5) * sqrt(maxf(0.0, 1.0 - pow(v, 7.0))) * 0.95
		var bend := sin(v * 5.0) * 2.5 * (1.0 - v)
		half = maxf(half, 0.001)
		for x in w:
			var dx := absf(float(x) - (w - 1) * 0.5 - bend)
			var a := clampf(1.0 - dx / half, 0.0, 1.0)
			a = pow(a, 0.8)
			a = a * a * (3.0 - 2.0 * a) * clampf(v * 9.0, 0.0, 1.0)
			im.set_pixel(x, y, Color(1, 1, 1, a))
	_flame = ImageTexture.create_from_image(im)
	return _flame

# --- debris ---------------------------------------------------------------------------------------------------------

static func _chip_material(color: Color, glassy: bool) -> StandardMaterial3D:
	var key := "%s%s" % [color.to_html(), glassy]
	if _chip_mats.has(key): return _chip_mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color; m.roughness = 0.15 if glassy else 0.85
	if glassy:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.metallic_specular = 1.0; m.emission_enabled = true
		m.emission = Color(0.5, 0.7, 0.8); m.emission_energy_multiplier = 0.25; m.albedo_color = Color(color.r, color.g, color.b, 0.7)
	_chip_mats[key] = m
	return m

static func _chips(parent: Node3D, pos: Vector3, size: Vector3, color: Color, count: int, speed: float, life: float, glassy := false, spread := 85.0) -> void:
	if count <= 0: return
	var p := FxPool.take("chips", count, life, pos)   # the pool holds the particle budget (gfx/fx_pool.gd)
	if p == null: return
	var bm := BoxMesh.new(); bm.size = size; bm.material = _chip_material(color, glassy)
	p.mesh = bm; p.explosiveness = 0.95; p.randomness = 0.6
	p.direction = Vector3.UP; p.spread = spread; p.initial_velocity_min = speed * 0.35; p.initial_velocity_max = speed
	p.gravity = Vector3(0, -16, 0); p.angle_min = 0.0; p.angle_max = 360.0
	p.angular_velocity_min = -520.0; p.angular_velocity_max = 520.0; p.scale_amount_min = 0.55; p.scale_amount_max = 1.35
	p.scale_amount_curve = Fx._curve([Vector2(0, 1), Vector2(0.8, 1), Vector2(1, 0)])
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; p.emission_sphere_radius = 0.12
	FxPool.start(p, parent, pos)

## What something made of `mat` looks like when it breaks: shards of glass, splinters of wood, chips of stone, tufts of cloth.
## `size_len` is the length of the prop's box diagonal in metres, `tint` its paint (alpha 0 = unpainted).
static func debris(parent: Node3D, pos: Vector3, mat: int, size_len: float, tint := Color(0, 0, 0, 0)) -> void:
	if Net.is_dedicated() or not is_instance_valid(parent): return
	var q := Quality.dust_scale()
	var n := clampi(int((6.0 + size_len * 9.0) * q), 3, 34)
	var c := color_of(mat, tint)
	var speed := clampf(2.5 + size_len * 1.4, 3.0, 7.0)
	var life := 0.9
	var fam := MatSound.family(mat)
	match fam:
		"glass":
			_chips(parent, pos, Vector3(0.12, 0.012, 0.08), c, n + 4, speed, life, true)
			_chips(parent, pos, Vector3(0.05, 0.01, 0.04), Color(1, 1, 1), int(n * 0.6), speed * 1.2, life, true)
			Fx._sparks(parent, pos, Vector3.UP, 120.0, int(4 * q), 3.0, 0.25, Color(0.8, 0.95, 1.0))
		"wood":
			_chips(parent, pos, Vector3(0.035, 0.035, 0.26), c, n, speed, life)
			_chips(parent, pos, Vector3(0.1, 0.07, 0.1), c.darkened(0.2), int(n * 0.35), speed * 0.7, life)
			Fx.dust(parent, pos, c, 3, 0.45, 1.2, 0.5)
		"metal":
			Fx._sparks(parent, pos, Vector3.UP, 110.0, int(16 * q) + 2, speed * 1.2, 0.5, Color(1.0, 0.75, 0.3))
			_chips(parent, pos, Vector3(0.09, 0.025, 0.07), c.darkened(0.15), int(n * 0.5), speed * 0.8, life)
		"stone":
			_chips(parent, pos, Vector3(0.11, 0.09, 0.1), c, n, speed * 0.8, life)
			Fx.dust(parent, pos, c, 6, 0.9, 1.6, 0.5)
		"dirt":
			_chips(parent, pos, Vector3(0.09, 0.07, 0.09), c, n, speed * 0.7, life)
			Fx.dust(parent, pos, c, 7, 0.9, 1.4, 0.5)
		"plastic":
			_chips(parent, pos, Vector3(0.09, 0.025, 0.07), c, n, speed, life)
			_chips(parent, pos, Vector3(0.05, 0.05, 0.05), c.lightened(0.15), int(n * 0.4), speed, life)
		"liquid":
			splash(parent, pos, size_len * 20.0, mat)
		_:   # soft: cloth, plants, food, foam
			_chips(parent, pos, Vector3(0.07, 0.04, 0.07), c, int(n * 0.6), speed * 0.7, life)
			Fx.dust(parent, pos, c, 6, 0.8, 1.2, 0.6)
	MatSound.play("break", mat, pos, clampf(0.45 + size_len * 0.25, 0.5, 1.0), maxf(size_len * 12.0, 1.0))

# --- water and steam ------------------------------------------------------------------------------------------------

## A splash at the water surface; `impulse` is mass x speed in kg m/s (3 is a drop, 150 a barrel dropped from a roof).
static func splash(parent: Node3D, pos: Vector3, impulse: float, _mat := 0) -> void:
	if Net.is_dedicated() or not is_instance_valid(parent): return
	var s := clampf(sqrt(maxf(impulse, 0.0)) / 12.0, 0.08, 1.2)
	var q := Quality.dust_scale()
	# the ring (a pooled quad: the first splash of a game must not compile it, Fx.warm draws one tiny)
	var k := 0.001 if FxPool.quiet else 1.0
	var mi := FxPool.acquire("ring") as MeshInstance3D
	var m: StandardMaterial3D
	if mi == null:
		mi = MeshInstance3D.new()
		var quad := QuadMesh.new(); quad.size = Vector2.ONE; quad.orientation = PlaneMesh.FACE_Y
		m = StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = ring_texture(); m.cull_mode = BaseMaterial3D.CULL_DISABLED
		quad.material = m; mi.mesh = quad; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		FxPool.adopt(mi, "ring")
	else: m = (mi.mesh as QuadMesh).material as StandardMaterial3D
	m.albedo_color = Color(0.85, 0.94, 1.0, 0.75)
	FxPool.seat(mi, parent); mi.global_position = pos + Vector3.UP * 0.02; mi.scale = Vector3.ONE * (0.25 + 0.3 * s) * k
	var life := 0.55 + 0.5 * s
	var t := mi.create_tween().set_parallel(true)
	t.tween_property(mi, "scale", Vector3.ONE * (1.0 + 3.2 * s) * k, life).set_ease(Tween.EASE_OUT)
	t.tween_property(m, "albedo_color:a", 0.0, life).set_ease(Tween.EASE_IN)
	Fx._free_later(mi, life + 0.1)
	# droplets
	var d := FxPool.take("drops", maxi(4, int((8 + 44 * s) * q)), 0.5 + 0.5 * s, pos + Vector3.UP * 0.05)
	if d != null:   # a full budget drops only the droplets: the foam and the sound stay
		d.mesh = _drop_mesh(); d.explosiveness = 0.95; d.randomness = 0.5
		d.direction = Vector3.UP; d.spread = 28.0 + 20.0 * s; d.initial_velocity_min = 1.5 + 2.0 * s; d.initial_velocity_max = 3.0 + 5.5 * s
		d.gravity = Vector3(0, -14, 0); d.scale_amount_min = 0.6; d.scale_amount_max = 1.5
		FxPool.start(d, parent, pos + Vector3.UP * 0.05)
	# crown of foam
	var foam := Fx._ramp([Color(0.9, 0.96, 1.0, 0.0), Color(0.9, 0.96, 1.0, 0.5), Color(0.9, 0.96, 1.0, 0.0)], [0.0, 0.2, 1.0])
	Fx._puff(parent, pos + Vector3.UP * 0.1, Fx.soft_texture(), false, 3 + int(7.0 * s), 0.7 + 0.4 * s, 0.35 + 0.55 * s, Vector2(0.4, 1.0 + 2.2 * s), foam,
		Vector3(0, -2.0, 0), Vector3.UP, 40.0, 1.6)
	if not FxPool.quiet: MatSound.splash(pos, clampf(s, 0.0, 1.0))

## Steam and a hiss: a fire put out, a hot thing in water, food that is done.
static func steam(parent: Node3D, pos: Vector3, amount: float, sound := true) -> void:
	if Net.is_dedicated() or not is_instance_valid(parent): return
	var ramp := Fx._ramp([Color(0.92, 0.93, 0.95, 0.0), Color(0.92, 0.93, 0.95, 0.42), Color(0.9, 0.9, 0.92, 0.0)], [0.0, 0.25, 1.0])
	Fx._puff(parent, pos + Vector3.UP * 0.1, Fx.smoke_texture(), false, 6 + int(10.0 * amount), 1.4, 0.4 + 0.4 * amount, Vector2(0.3, 1.0), ramp,
		Vector3(0, 1.3, 0), Vector3.UP, 30.0, 2.4)
	if sound: MatSound.play_named(MatSound.pick("douse", 2), pos, clampf(0.45 + 0.5 * amount, 0.3, 1.0))

## Ash and smoke when a prop has burnt out.
static func burnout(parent: Node3D, pos: Vector3, size_len: float) -> void:
	if Net.is_dedicated() or not is_instance_valid(parent): return
	var ramp := Fx._ramp([Color(0.2, 0.19, 0.18, 0.0), Color(0.2, 0.19, 0.18, 0.55), Color(0.3, 0.3, 0.3, 0.0)], [0.0, 0.2, 1.0])
	Fx._puff(parent, pos, Fx.smoke_texture(), false, 8 + int(size_len * 6.0), 2.2, 0.5 + 0.3 * size_len, Vector2(0.3, 1.1), ramp,
		Vector3(0, 1.4, 0), Vector3.UP, 40.0, 2.6)
	_chips(parent, pos, Vector3(0.07, 0.03, 0.06), Color(0.12, 0.11, 0.1), int((4 + size_len * 4.0) * Quality.dust_scale()), 2.2, 1.0, false, 60.0)
	MatSound.play_named(MatSound.pick("crackle", 4), pos, 0.55)

## A flame catches: a brief flash and a whoosh. `amount` is the size of the flash.
static func ignite(parent: Node3D, pos: Vector3, amount: float) -> void:
	if Net.is_dedicated() or not is_instance_valid(parent): return
	Fx._flash(parent, pos, Color(1.0, 0.7, 0.35), 1.0 + 3.0 * amount, 2.5 + 3.0 * amount, 0.22)
	Fx._sprite(parent, pos, Color(1.0, 0.65, 0.3, 0.55 * Comfort.flash()), 0.2 * amount + 0.1, 0.7 * amount + 0.3, 0.2, flame_texture())
	MatSound.play_named(MatSound.pick("ignite", 2), pos, clampf(0.4 + amount * 0.6, 0.3, 1.0))

## Food that is done: a little steam and a sizzle.
static func cooked(parent: Node3D, pos: Vector3) -> void:
	steam(parent, pos, 0.3, false)
	MatSound.play_named("cook_1", pos, 0.8)

# --- bullets ----------------------------------------------------------------------------------------------------------

## Material of what a shot hit at `pos` (surface normal `normal`): a block under the point, else a prop, else -1.
static func surface_mat(world: World, pos: Vector3, normal: Vector3) -> int:
	var cell := Vector3i((pos - normal * 0.02).floor())
	var id := world.voxels.get_block(cell)
	if id != 0: return BlockTable.mat[id]
	var q := PhysicsRayQueryParameters3D.create(pos + normal * 0.1, pos - normal * 0.1, Layers.PROPS)
	var h := world.get_world_3d().direct_space_state.intersect_ray(q)
	if not h.is_empty() and h.collider is Prop: return (h.collider as Prop).mat
	return -1

## What a bullet does to a surface: sparks and a whine on metal, splinters in wood, dust on dirt, chips on stone, a
## soft thud in cloth. False when the surface is unknown, so the caller draws the generic hit.
static func impact(parent: Node3D, pos: Vector3, normal: Vector3) -> bool:
	if Net.is_dedicated() or not is_instance_valid(parent) or Game.world == null: return false
	var mat := surface_mat(Game.world, pos, normal)
	if mat < 0: return false
	var n := normal if normal != Vector3.ZERO else Vector3.UP
	var c := color_of(mat)
	var fam := MatSound.family(mat)
	var q := Quality.dust_scale()
	match fam:
		"metal":
			Fx._sparks(parent, pos + n * 0.03, n, 50.0, int(10 * q) + 3, 6.5, 0.4, Color(1.0, 0.7, 0.25))
			Fx._flash(parent, pos + n * 0.2, Color(1.0, 0.8, 0.5), 1.8, 2.6, 0.08)
			Fx._decal(parent, pos + n * 0.01, n, 0.22, true, 14.0)
			MatSound.play("hit", mat, pos, 0.9, 20.0)
			MatSound.play_named(MatSound.pick("ricochet", 3), pos, 0.55, randf_range(0.9, 1.15))
		"wood":
			_chips(parent, pos + n * 0.03, Vector3(0.025, 0.025, 0.2), c, int(7 * q) + 2, 4.0, 0.7, false, 45.0)
			Fx.dust(parent, pos + n * 0.05, c, 2, 0.3, 0.8, 0.4)
			Fx._decal(parent, pos + n * 0.01, n, 0.2, false, 14.0)
			MatSound.play("hit", mat, pos, 0.85, 12.0)
		"glass":
			_chips(parent, pos + n * 0.03, Vector3(0.07, 0.01, 0.05), c, int(8 * q) + 2, 4.5, 0.6, true, 50.0)
			Fx._sparks(parent, pos + n * 0.03, n, 60.0, int(5 * q) + 1, 4.0, 0.25, Color(0.85, 0.95, 1.0))
			MatSound.play("hit", mat, pos, 0.9, 3.0)
		"stone":
			_chips(parent, pos + n * 0.03, Vector3(0.06, 0.05, 0.05), c, int(8 * q) + 2, 4.5, 0.6, false, 55.0)
			Fx.dust(parent, pos + n * 0.05, c, 3, 0.5, 1.0, 0.4)
			Fx._sparks(parent, pos + n * 0.03, n, 40.0, int(3 * q) + 1, 4.0, 0.25, Color(1.0, 0.8, 0.4))
			Fx._decal(parent, pos + n * 0.01, n, 0.26, false, 14.0)
			MatSound.play("hit", mat, pos, 0.9, 60.0)
		"dirt":
			Fx.dust(parent, pos + n * 0.05, c, 6, 0.7, 1.6, 0.6)
			_chips(parent, pos + n * 0.03, Vector3(0.05, 0.04, 0.05), c, int(5 * q) + 1, 3.0, 0.6, false, 60.0)
			MatSound.play("hit", mat, pos, 0.8, 30.0)
		"plastic":
			_chips(parent, pos + n * 0.03, Vector3(0.05, 0.015, 0.04), c, int(6 * q) + 2, 4.0, 0.5, false, 55.0)
			MatSound.play("hit", mat, pos, 0.85, 4.0)
		"liquid":
			splash(parent, pos, 12.0, mat)
		_:
			Fx.dust(parent, pos + n * 0.05, c, 4, 0.5, 1.0, 0.5)
			MatSound.play("hit", mat, pos, 0.8, 8.0)
	return true
