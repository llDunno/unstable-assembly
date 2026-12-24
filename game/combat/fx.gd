class_name Fx
## Client-side cosmetic effects: explosions, impacts, tracers, dust, debris, decals. Everything is pooled (gfx/fx_pool.gd): a
## burst, sprite, shockwave, tracer or decal is taken from the pool and given back when it ends, and the particle budget (400 on High)
## is held there. Quality.dust_scale() thins particle counts on low settings; every effect also asks Comfort.flash().
## The effects rule (polish plan 5.3): small for trying, medium for hitting, large only for a finish; docs/polish/next/block.md lists them.
const MAX_DECALS := 48           ## on High; FxPool.CAP_DECALS has Medium and Low
const MAX_LIGHTS := 8            ## live effect lights (explosions, impacts, sparks of tools) at most; none on Low
const LIGHT_IDLE := 4.0          ## an effect light nobody asked for in this many seconds is freed again (the node count returns to baseline)
static var _soft: Texture2D
static var _smoke: Texture2D
static var _scorch: Texture2D
static var _hole: Texture2D
static var _mats := {}
static var _decals: Array[Node3D] = []
static var _lights: Array = []   ## OmniLight3D; untyped because a light can be freed with its world. The pool of effect lights, at most MAX_LIGHTS
static var _ribbon: Shader
static var _debris_mats := {}    ## layer -> the BoxMesh of the block's debris
static var _quads := {}          ## texture and blend -> the shared QuadMesh of a puff
static var _spark_mesh: BoxMesh
static var _chip_mesh: BoxMesh
static var _warmed := false

## Drops every cached resource; called when the world is freed so nothing is still referenced at exit.
static func clear_cache() -> void:
	_soft = null; _smoke = null; _scorch = null; _hole = null; _ribbon = null; _spark_mesh = null; _chip_mesh = null; _warmed = false
	_mats.clear(); _debris_mats.clear(); _quads.clear(); _decals.clear(); _lights.clear(); FxPool.clear_cache()

## A lambda that captures a node must not outlive it: the engine reports "Lambda capture was freed" before the body can check,
## so these static helpers only ever hold weak references.
## A pooled node (meta "fxgen") goes back to the pool unless it was taken again since; any other node is freed.
static func _free_later(n: Node, seconds: float) -> void:
	n.get_tree().create_timer(seconds).timeout.connect(_free_ref.bind(weakref(n), int(n.get_meta("fxgen", -1))))

static func _free_ref(ref: WeakRef, gen := -1) -> void:
	var n := ref.get_ref() as Node
	if n == null: return
	if gen < 0: n.queue_free()
	elif int(n.get_meta("fxgen", -1)) == gen: FxPool.release(n as Node3D)

# --- shared resources ------------------------------------------------------------------------------

static func soft_texture() -> Texture2D:
	if _soft: return _soft
	var g := Gradient.new(); g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new(); t.gradient = g; t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5); t.fill_to = Vector2(1.0, 0.5); t.width = 64; t.height = 64
	_soft = t
	return t

static func smoke_texture() -> Texture2D:
	if _smoke: return _smoke
	var n := FastNoiseLite.new(); n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; n.frequency = 0.07; n.seed = 5
	var im := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64: for x in 64:
		var d := Vector2(x - 31.5, y - 31.5).length() / 32.0
		var a := clampf(1.0 - d, 0.0, 1.0)
		a = a * a * (3.0 - 2.0 * a) * clampf(0.65 + n.get_noise_2d(x, y) * 0.9, 0.0, 1.0)
		im.set_pixel(x, y, Color(1, 1, 1, a))
	_smoke = ImageTexture.create_from_image(im)
	return _smoke

static func _decal_tex(scorch: bool) -> Texture2D:
	if scorch and _scorch: return _scorch
	if not scorch and _hole: return _hole
	var n := FastNoiseLite.new(); n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; n.frequency = 0.09; n.seed = 11 if scorch else 3
	var s := 96 if scorch else 48
	var im := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s: for x in s:
		var d := Vector2(x - s * 0.5 + 0.5, y - s * 0.5 + 0.5).length() / (s * 0.5)
		var edge := 0.62 + n.get_noise_2d(x * (96.0 / s), y * (96.0 / s)) * 0.35
		var a := clampf((edge - d) * (4.0 if scorch else 7.0), 0.0, 1.0)
		var core := clampf(1.0 - d * 1.6, 0.0, 1.0)
		var c := 0.03 + (0.1 if scorch else 0.02) * (1.0 - core)
		im.set_pixel(x, y, Color(c, c * 0.95, c * 0.9, a * (0.85 if scorch else 0.9)))
	var t := ImageTexture.create_from_image(im)
	if scorch: _scorch = t
	else: _hole = t
	return t

static func _particle_mat(tex: Texture2D, additive: bool, fade_dist := 0.4) -> StandardMaterial3D:
	var key := "%d%s" % [tex.get_rid().get_id(), additive]
	if _mats.has(key): return _mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true; m.albedo_texture = tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.billboard_keep_scale = true
	m.particles_anim_h_frames = 1; m.particles_anim_v_frames = 1
	m.proximity_fade_enabled = true; m.proximity_fade_distance = fade_dist
	m.disable_receive_shadows = true
	if additive: m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mats[key] = m
	return m

static func _curve(points: Array) -> Curve:
	var c := Curve.new()
	for p: Vector2 in points: c.add_point(p)
	return c

static func _ramp(cols: Array, offs: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offs); g.colors = PackedColorArray(cols)
	return g

static func _quad(tex: Texture2D, additive: bool) -> QuadMesh:
	var key := "%d%s" % [tex.get_rid().get_id(), additive]
	if not _quads.has(key):
		var q := QuadMesh.new(); q.size = Vector2.ONE; q.material = _particle_mat(tex, additive)
		_quads[key] = q
	return _quads[key]

## One-shot billboard particle burst from the pool. Returns the emitter, or null when the budget had no room for it.
static func _puff(parent: Node3D, pos: Vector3, tex: Texture2D, additive: bool, count: int, life: float, size: float, vel: Vector2, ramp: Gradient,
		grav: Vector3, dir := Vector3.UP, spread := 180.0, grow := 2.0, box := Vector3.ZERO) -> CPUParticles3D:
	var p := FxPool.take("puff", maxi(1, int(count * Quality.dust_scale())), life, pos)
	if p == null: return null
	p.mesh = _quad(tex, additive); p.explosiveness = 0.92
	p.randomness = 0.6; p.direction = dir; p.spread = spread
	p.initial_velocity_min = vel.x; p.initial_velocity_max = vel.y
	p.gravity = grav; p.damping_min = 1.5; p.damping_max = 3.0
	p.scale_amount_min = size * 0.7; p.scale_amount_max = size * 1.2
	p.scale_amount_curve = _curve([Vector2(0, 0.35), Vector2(0.25, 1.0), Vector2(1, 0.7 * grow)])
	p.angle_min = 0.0; p.angle_max = 360.0
	p.color_ramp = ramp
	if box != Vector3.ZERO:
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; p.emission_box_extents = box
	else: p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINT
	FxPool.start(p, parent, pos)
	return p

## A short light from the pool: at most MAX_LIGHTS live at once, none on Low (an explosion keeps its additive sprite there). When the
## pool is full a new light only takes the place of a dimmer one, so a storm of impacts never pushes out an explosion.
static func _flash(parent: Node3D, pos: Vector3, color: Color, energy: float, range_m: float, seconds: float) -> void:
	var k := Comfort.flash()
	if k <= 0.0 or Quality.level() == 0 or not parent.is_inside_tree(): return
	var l := _take_light(parent, energy * k)
	if l == null: return
	var gen := int(l.get_meta("gen", 0)) + 1
	l.set_meta("gen", gen)
	var old: Tween = l.get_meta("tw") if l.has_meta("tw") else null
	if old != null: old.kill()
	l.light_color = color; l.light_energy = energy * k; l.omni_range = range_m; l.visible = true
	l.global_position = pos
	var t := l.create_tween(); t.tween_property(l, "light_energy", 0.0, seconds).set_ease(Tween.EASE_OUT)
	t.tween_callback(_light_off.bind(weakref(l), gen))
	l.set_meta("tw", t)

static func _take_light(parent: Node3D, energy: float) -> OmniLight3D:
	for i in range(_lights.size() - 1, -1, -1):
		var v: Variant = _lights[i]
		if not is_instance_valid(v) or not (v as Node).is_inside_tree(): _lights.remove_at(i)
	var dimmest: OmniLight3D = null
	for x: OmniLight3D in _lights:
		if not x.visible: dimmest = x; break   # an idle one
		if dimmest == null or x.light_energy < dimmest.light_energy: dimmest = x
	if dimmest != null and (not dimmest.visible or (_lights.size() >= MAX_LIGHTS and dimmest.light_energy < energy)):
		if dimmest.get_parent() != parent: dimmest.reparent(parent)
		return dimmest
	if _lights.size() >= MAX_LIGHTS: return null
	var l := OmniLight3D.new(); l.shadow_enabled = false; l.visible = false; l.add_to_group("effect_light")
	parent.add_child(l)
	_lights.append(l)
	return l

static func _light_off(ref: WeakRef, gen: int) -> void:
	var l := ref.get_ref() as OmniLight3D
	if l == null or int(l.get_meta("gen", 0)) != gen: return
	l.visible = false; l.light_energy = 0.0
	l.get_tree().create_timer(LIGHT_IDLE).timeout.connect(_light_idle.bind(ref, gen))

static func _light_idle(ref: WeakRef, gen: int) -> void:
	var l := ref.get_ref() as OmniLight3D
	if l == null or l.visible or int(l.get_meta("gen", 0)) != gen: return
	_lights.erase(l)
	l.queue_free()

## Effect lights shining right now (tests, and the storm check of the gate).
static func live_lights() -> int:
	var n := 0
	for v: Variant in _lights:
		if is_instance_valid(v) and (v as OmniLight3D).visible: n += 1
	return n

static func _sprite(parent: Node3D, pos: Vector3, color: Color, size0: float, size1: float, seconds: float, tex: Texture2D = null) -> void:
	var mi := FxPool.acquire("sprite") as MeshInstance3D
	var m: StandardMaterial3D
	if mi == null:
		mi = MeshInstance3D.new()
		var q := QuadMesh.new(); q.size = Vector2.ONE
		m = StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; m.no_depth_test = false
		q.material = m; mi.mesh = q; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		FxPool.adopt(mi, "sprite")
	else: m = (mi.mesh as QuadMesh).material as StandardMaterial3D
	m.albedo_texture = tex if tex else soft_texture(); m.albedo_color = color
	if FxPool.quiet: size0 = 0.001; size1 = 0.001
	FxPool.seat(mi, parent); mi.global_position = pos; mi.scale = Vector3.ONE * size0
	var t := mi.create_tween().set_parallel(true)
	t.tween_property(mi, "scale", Vector3.ONE * size1, seconds).set_ease(Tween.EASE_OUT)
	t.tween_property(m, "albedo_color:a", 0.0, seconds).set_ease(Tween.EASE_IN)
	_free_later(mi, seconds + 0.1)

## A mark on a surface from the ring of FxPool.decal_cap() (48 on High, 16 on Low with shadows, none on Low without): the oldest is reused. Decal nodes need the
## Forward+ or Mobile renderer; the compatibility renderer gets a flat quad of the same picture.
static func _decal(parent: Node3D, pos: Vector3, normal: Vector3, size: float, scorch: bool, life: float) -> void:
	var cap := FxPool.decal_cap()
	if cap <= 0 or (not Quality.shadows() and Quality.level() == 0): return   # Low without shadows draws no marks (as before the budget); the Low machine is not measured yet
	var d: Node3D = null
	while _decals.size() >= cap:
		var old: Variant = _decals.pop_front()   # may already be freed with its parent: a typed variable would raise an error
		if not is_instance_valid(old): continue
		var tw: Tween = (old as Node).get_meta("tw") if (old as Node).has_meta("tw") else null
		if tw != null: tw.kill()
		if d == null: d = old as Node3D
		else: FxPool.release(old as Node3D)
	if d == null: d = FxPool.acquire("decal") as Node3D
	var flat := Quality.compat
	if d == null:
		if flat:
			var mi := MeshInstance3D.new()
			var q := QuadMesh.new(); q.orientation = PlaneMesh.FACE_Y
			var fm := StandardMaterial3D.new(); fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			fm.cull_mode = BaseMaterial3D.CULL_DISABLED; fm.render_priority = -1
			q.material = fm; mi.mesh = q; d = mi
		else:
			var dc := Decal.new(); dc.cull_mask = 1; dc.upper_fade = 0.2; dc.lower_fade = 0.2; dc.normal_fade = 0.25; d = dc
		if flat: (d as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		FxPool.adopt(d, "decal")
	else: FxPool.rearm(d)
	var tex := _decal_tex(scorch)
	if flat:
		var q2 := (d as MeshInstance3D).mesh as QuadMesh
		q2.size = Vector2(size, size); (q2.material as StandardMaterial3D).albedo_texture = tex
	else:
		(d as Decal).texture_albedo = tex; (d as Decal).size = Vector3(size, 0.5, size)
	var up := normal.normalized()
	var x := up.cross(Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD).normalized()
	var z := x.cross(up)
	var b := Basis(x, up, z).rotated(up, randf() * TAU)
	FxPool.seat(d, parent)
	d.global_transform = Transform3D(b, pos - up * (-0.012 if flat else 0.02))
	_decal_alpha(1.0, d)
	_decals.append(d)
	var ref: WeakRef = weakref(d)
	var t := d.create_tween(); t.tween_interval(life); t.tween_method(func(a: float) -> void: _decal_alpha(a, ref.get_ref() as Node3D), 1.0, 0.0, 3.0)
	t.tween_callback(_decal_done.bind(ref))
	d.set_meta("tw", t)

static func _decal_alpha(a: float, d: Node3D) -> void:
	if not is_instance_valid(d): return
	if d is Decal: (d as Decal).modulate = Color(1, 1, 1, a)
	else: (((d as MeshInstance3D).mesh as QuadMesh).material as StandardMaterial3D).albedo_color = Color(1, 1, 1, a)

static func _decal_done(ref: WeakRef) -> void:
	var d := ref.get_ref() as Node3D
	if d == null: return
	_decals.erase(d)
	FxPool.release(d)

# --- effects ---------------------------------------------------------------------------------------

## Class FINISH (large): the only effect that may fill the view. About 70 particles on High, one light, one flash that the screen limiter may
## refuse (Comfort.flash_gate), a shockwave ring, a scorch mark. The fire and dust sit low and the smoke goes up, so the thing that was hit stays visible.
static func explosion(parent: Node3D, pos: Vector3, radius: float) -> void:
	var r := maxf(radius, 1.0)
	var k := clampf(r / 3.0, 0.4, 1.0)   # a small blast (a drone) is a smaller burst, not the same one on a smaller scale
	var cam := parent.get_viewport().get_camera_3d() if parent.is_inside_tree() else null
	var bright := true   # an explosion in the light's reach brightens the whole view: at most 3 such flashes a second, however many go off
	if cam != null and cam.global_position.distance_to(pos) < r * 6.0: bright = Comfort.flash_gate("screen")
	if bright:
		_flash(parent, pos + Vector3.UP * 0.6, Color(1.0, 0.72, 0.4), 22.0, r * 5.0, 0.55)
		_sprite(parent, pos + Vector3.UP * 0.3, Color(1.0, 0.7, 0.35, 0.6 * Comfort.flash()), r * 0.5, r * 2.0, 0.16)
	var fire := _ramp([Color(1.0, 0.72, 0.32, 0.85), Color(0.95, 0.42, 0.08, 0.75), Color(0.3, 0.07, 0.03, 0.35), Color(0.05, 0.03, 0.03, 0.0)], [0.0, 0.25, 0.6, 1.0])
	_puff(parent, pos + Vector3.UP * 0.4, smoke_texture(), true, int(14 * k) + 1, 0.85, r * 1.9, Vector2(r * 0.8, r * 2.4), fire, Vector3(0, 1.5, 0), Vector3.UP, 180.0, 1.4)
	var smoke := _ramp([Color(0.22, 0.2, 0.19, 0.0), Color(0.2, 0.19, 0.18, 0.85), Color(0.3, 0.29, 0.28, 0.5), Color(0.4, 0.4, 0.4, 0.0)], [0.0, 0.12, 0.6, 1.0])
	if Quality.level() >= 1:
		_puff(parent, pos + Vector3.UP * 0.6, smoke_texture(), false, int(14 * k) + 1, 2.4, r * 2.0, Vector2(r * 0.4, r * 1.3), smoke, Vector3(0, 2.4, 0), Vector3.UP, 28.0, 2.6, Vector3(r * 0.2, 0.2, r * 0.2))
	var dust := _ramp([Color(0.55, 0.5, 0.42, 0.0), Color(0.55, 0.5, 0.42, 0.55), Color(0.5, 0.46, 0.4, 0.0)], [0.0, 0.2, 1.0])
	_puff(parent, pos + Vector3.UP * 0.15, smoke_texture(), false, int(12 * k) + 1, 1.4, r * 1.0, Vector2(r * 2.4, r * 3.6), dust, Vector3(0, 0.2, 0), Vector3.UP, 88.0, 2.2)
	_sparks(parent, pos + Vector3.UP * 0.3, Vector3.UP, 180.0, int(22 * k * Quality.dust_scale()), r * 5.0, 0.7, Color(1.0, 0.7, 0.25))
	_debris(parent, pos + Vector3.UP * 0.2, int(8 * k * Quality.dust_scale()), r * 4.0)
	_shockwave(parent, pos + Vector3.UP * 0.12, r * 3.4)
	_decal(parent, pos + Vector3.UP * 0.4, Vector3.UP, r * 2.6, true, 25.0)
	Sfx.play("explode", pos)
	var local := (Game.world.players.local as LocalController) if Game.world else null
	if local != null: local.shake = maxf(local.shake, clampf(1.0 - local.global_position.distance_to(pos) / (r * 7.2), 0.0, 1.0))

static func _shockwave(parent: Node3D, pos: Vector3, size: float) -> void:
	var mi := FxPool.acquire("wave") as MeshInstance3D
	var m: ShaderMaterial
	if mi == null:
		mi = MeshInstance3D.new()
		var q := QuadMesh.new(); q.orientation = PlaneMesh.FACE_Y
		m = ShaderMaterial.new(); m.shader = load("res://gfx/shockwave.gdshader")
		q.material = m; mi.mesh = q; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		FxPool.adopt(mi, "wave")
	else: m = (mi.mesh as QuadMesh).material as ShaderMaterial
	(mi.mesh as QuadMesh).size = Vector2.ONE * (0.001 if FxPool.quiet else size)
	m.set_shader_parameter("progress", 0.1)
	FxPool.seat(mi, parent); mi.global_position = pos
	var t := mi.create_tween()
	t.tween_method(func(v: float): m.set_shader_parameter("progress", v), 0.1, 1.0, 0.5).set_ease(Tween.EASE_OUT)
	_free_later(mi, 0.6)

## Streaking additive sparks flying from pos.
static func _sparks(parent: Node3D, pos: Vector3, dir: Vector3, spread: float, count: int, speed: float, life: float, color: Color) -> void:
	if count <= 0: return
	var p := FxPool.take("sparks", count, life, pos)
	if p == null: return
	if _spark_mesh == null:
		_spark_mesh = BoxMesh.new(); _spark_mesh.size = Vector3(0.03, 0.03, 0.28)
		var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.vertex_color_use_as_albedo = true
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_color = Color(2, 2, 2, 1)
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA; m.distance_fade_min_distance = 0.5; m.distance_fade_max_distance = 1.8   # a spark at the camera is not a white plank over the view
		_spark_mesh.material = m
	p.mesh = _spark_mesh; p.explosiveness = 0.95; p.randomness = 0.5
	p.direction = dir; p.spread = spread; p.initial_velocity_min = speed * 0.35; p.initial_velocity_max = speed
	p.gravity = Vector3(0, -14, 0); p.damping_min = 0.5; p.damping_max = 1.5
	p.scale_amount_min = 1.0; p.scale_amount_max = 1.0
	p.particle_flag_align_y = false
	p.color_ramp = _ramp([Color(1, 1, 0.85, 1), color, Color(color.r * 0.6, color.g * 0.3, 0.05, 0.0)], [0.0, 0.3, 1.0])
	FxPool.start(p, parent, pos)

static func _debris(parent: Node3D, pos: Vector3, count: int, speed: float) -> void:
	if count <= 0: return
	var p := FxPool.take("debris", count, 1.4, pos)
	if p == null: return
	if _chip_mesh == null:
		_chip_mesh = BoxMesh.new(); _chip_mesh.size = Vector3(0.16, 0.1, 0.13)
		var m := StandardMaterial3D.new(); m.albedo_color = Color(0.2, 0.17, 0.15); m.roughness = 0.9
		_chip_mesh.material = m
	p.mesh = _chip_mesh; p.explosiveness = 0.95; p.randomness = 0.6
	p.direction = Vector3.UP; p.spread = 75.0; p.initial_velocity_min = speed * 0.3; p.initial_velocity_max = speed
	p.gravity = Vector3(0, -18, 0); p.angle_min = 0; p.angle_max = 360; p.angular_velocity_min = -540; p.angular_velocity_max = 540
	p.scale_amount_min = 0.5; p.scale_amount_max = 1.5
	FxPool.start(p, parent, pos)

static func impact(parent: Node3D, pos: Vector3, normal: Vector3) -> void:
	if MatterFx.impact(parent, pos, normal): return   # the surface's own answer: sparks on metal, splinters in wood, dust on dirt
	var n := normal if normal != Vector3.ZERO else Vector3.UP
	_sparks(parent, pos + n * 0.03, n, 55.0, int(9 * Quality.dust_scale()) + 2, 6.0, 0.35, Color(1.0, 0.65, 0.2))
	_flash(parent, pos + n * 0.2, Color(1.0, 0.8, 0.5), 2.2, 3.0, 0.09)
	var puff := _ramp([Color(0.5, 0.48, 0.45, 0.0), Color(0.5, 0.48, 0.45, 0.35), Color(0.45, 0.43, 0.4, 0.0)], [0.0, 0.2, 1.0])
	if Quality.level() >= 1: _puff(parent, pos + n * 0.1, smoke_texture(), false, 3, 0.7, 0.35, Vector2(0.4, 1.0), puff, Vector3(0, 0.4, 0), n, 35.0, 2.0)
	_decal(parent, pos + n * 0.01, n, 0.28, false, 10.0)
	Sfx.play("impact", pos)

static func _ribbon_shader() -> Shader:
	if _ribbon == null: _ribbon = load("res://gfx/ribbon.gdshader")
	return _ribbon

## A flat energy ribbon from a to b, facing the camera; the mesh must be rebuilt when the camera moves.
static func ribbon_mesh(mesh: ImmediateMesh, points: PackedVector3Array, cam_pos: Vector3, width: float, color: Color, taper := 0.0) -> void:
	mesh.clear_surfaces()
	if points.size() < 2: return
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in points.size():
		var tangent := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var side := tangent.cross((cam_pos - points[i]).normalized()).normalized()
		var k := float(i) / (points.size() - 1)
		var w := width * (1.0 - taper * absf(k * 2.0 - 1.0))
		mesh.surface_set_color(color); mesh.surface_set_uv(Vector2(0, k)); mesh.surface_add_vertex(points[i] - side * w)
		mesh.surface_set_color(color); mesh.surface_set_uv(Vector2(1, k)); mesh.surface_add_vertex(points[i] + side * w)
	mesh.surface_end()

static func ribbon_material(power := 1.6) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = _ribbon_shader(); m.set_shader_parameter("edge_power", power)
	return m

## Class TRY (small): the thin streak of a shot, 80 ms, no light, no particles.
static func tracer(parent: Node3D, from: Vector3, to: Vector3, color := Color(1.0, 0.8, 0.4)) -> void:
	var len := from.distance_to(to)
	if len < 0.3: return
	var dir := (to - from) / len
	var seg := minf(len, 4.5)
	var mi := FxPool.acquire("tracer") as MeshInstance3D
	var im: ImmediateMesh
	if mi == null:
		mi = MeshInstance3D.new(); im = ImmediateMesh.new(); mi.mesh = im
		mi.material_override = ribbon_material(1.2); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-200, -200, -200), Vector3(400, 400, 400))
		FxPool.adopt(mi, "tracer")
	else: im = mi.mesh as ImmediateMesh
	im.clear_surfaces()
	FxPool.seat(mi, parent); mi.global_transform = Transform3D.IDENTITY
	var cam_ref: WeakRef = weakref(parent.get_viewport().get_camera_3d())
	var mi_ref: WeakRef = weakref(mi)
	var core := Color(color.r * 3.0, color.g * 3.0, color.b * 3.0, 1.0)
	var t := mi.create_tween()
	t.tween_method(func(k: float):
		if mi_ref.get_ref() == null: return
		var cam := cam_ref.get_ref() as Camera3D
		var head := from + dir * (k * len)
		var tail := from + dir * maxf(k * len - seg, 0.0)
		var cp: Vector3 = cam.global_position if cam else head + Vector3.UP * 3.0
		ribbon_mesh(im, PackedVector3Array([tail, tail.lerp(head, 0.5), head]), cp, 0.012, core, 0.0)
		, 0.0, 1.0, 0.08)
	_free_later(mi, 0.12)

static func dust(parent: Node3D, pos: Vector3, color: Color, count := 5, size := 0.5, speed := 1.2, up := 0.6) -> void:
	if Quality.level() == 0 and count > 3: count = 3
	var c := Color(color.r * 0.9 + 0.08, color.g * 0.9 + 0.07, color.b * 0.9 + 0.06, 0.0)
	var ramp := _ramp([Color(c, 0.0), Color(c, 0.5), Color(c, 0.0)], [0.0, 0.2, 1.0])
	_puff(parent, pos + Vector3.UP * 0.08, smoke_texture(), false, count, 0.9, size, Vector2(speed * 0.4, speed), ramp, Vector3(0, up, 0), Vector3.UP, 80.0, 2.0)

## Block break: textured cubes of the block that was removed (the same tile, so they read as the block's own pieces).
static func block_debris(parent: Node3D, pos: Vector3, layer: int, count := 14) -> void:
	var p := FxPool.take("bdeb", maxi(4, int(count * Quality.dust_scale())), 1.0, pos)
	if p == null: return
	if not _debris_mats.has(layer):
		var bm := BoxMesh.new(); bm.size = Vector3.ONE * 0.2
		var m := ShaderMaterial.new(); m.shader = load("res://gfx/debris.gdshader")
		m.set_shader_parameter("tiles", BlockAtlas.texture_array()); m.set_shader_parameter("layer", float(layer))
		bm.material = m
		_debris_mats[layer] = bm
	p.mesh = _debris_mats[layer]; p.explosiveness = 0.95; p.randomness = 0.5
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; p.emission_box_extents = Vector3.ONE * 0.38
	p.direction = Vector3.UP; p.spread = 180.0; p.initial_velocity_min = 1.8; p.initial_velocity_max = 4.6
	p.gravity = Vector3(0, -17, 0); p.angle_min = 0; p.angle_max = 360; p.angular_velocity_min = -400; p.angular_velocity_max = 400
	p.scale_amount_min = 0.5; p.scale_amount_max = 1.1
	p.scale_amount_curve = _curve([Vector2(0, 1), Vector2(0.75, 1), Vector2(1, 0)])
	FxPool.start(p, parent, pos)

## A lower graphics level has a smaller ring of decals: the marks beyond it go now, not when they have faded.
static func _on_setting(key: String) -> void:
	if key != Quality.KEY: return
	while _decals.size() > FxPool.decal_cap():
		var old: Variant = _decals.pop_front()
		if not is_instance_valid(old): continue
		var tw: Tween = (old as Node).get_meta("tw") if (old as Node).has_meta("tw") else null
		if tw != null: tw.kill()
		FxPool.release(old as Node3D)

## Draws one of every pooled effect once, tiny and in front of the camera, so the first real explosion or hit does not stop the
## frame to compile its shaders; also fills the decal ring and the spare nodes of the pool. Call it when a world has loaded.
static func warm(world: Node3D) -> void:
	if Net.is_dedicated() or _warmed or not world.is_inside_tree() or Config.args.has("no-fx-warm"): return   # the switch is for the first-use measurement of tests/pl2_fx.gd
	_warmed = true
	if not Config.setting_changed.is_connected(_on_setting): Config.setting_changed.connect(_on_setting)
	var tree := world.get_tree()
	for i in 40:   # the camera appears a little after the world
		if world.get_viewport().get_camera_3d() != null: break
		await tree.create_timer(0.25).timeout
		if not is_instance_valid(world) or not world.is_inside_tree(): _warmed = false; return
	var cam := world.get_viewport().get_camera_3d()
	if cam == null: _warmed = false; return
	var at := cam.global_position - cam.global_basis.z * 2.5
	FxPool.quiet = true
	var ramp := _ramp([Color(1, 1, 1, 0), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)], [0.0, 0.2, 1.0])
	for i in FxPool.KEEP:   # KEEP of each kind at once: the pool then holds the spare nodes a quiet game keeps, and a storm trims back to them
		for additive: bool in [true, false]:
			_puff(world, at, smoke_texture(), additive, 3, 0.3, 0.01, Vector2(0.01, 0.02), ramp, Vector3.ZERO, Vector3.UP, 180.0, 1.0, Vector3(0.02, 0.02, 0.02))
		_puff(world, at, soft_texture(), false, 3, 0.3, 0.01, Vector2(0.01, 0.02), ramp, Vector3.ZERO)
		_sparks(world, at, Vector3.UP, 10.0, 3, 0.05, 0.3, Color(1, 0.7, 0.3))
		_debris(world, at, 3, 0.05)
		block_debris(world, at, 0, 4)
		_sprite(world, at, Color(1, 1, 1, 0.01), 0.001, 0.001, 0.3)
		_shockwave(world, at, 0.001)
		MatterFx.splash(world, at, 0.0)   # the ring (culling off) and the lit see-through droplets are their own pipelines: 330 ms at the first splash otherwise
		tracer(world, at, at + Vector3(0.0, 0.31, 0.0), Color(1, 1, 1, 0.0))
	BlockFx.warm(world, at)
	_decal(world, at, Vector3.UP, 0.001, true, 0.2)
	_decal(world, at, Vector3.UP, 0.001, false, 0.2)
	if Quality.level() > 0: for i in FxPool.decal_cap(): _decal(world, at + Vector3(0, 0.0001 * i, 0), Vector3.UP, 0.001, false, 0.3)
	await tree.create_timer(0.1).timeout
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	FxPool.quiet = false
