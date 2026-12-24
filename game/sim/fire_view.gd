class_name FireView
extends Node3D
## Flames, embers, smoke and light of every burning cell, for the local player. Three layers, from cheap to rich:
##  1. a MultiMesh of one shaded cube per burning cell (sim/fire_block.gdshader): charring, glowing cracks and flame
##     tongues on every face, seen from any distance, one draw call;
##  2. billboard flames, embers and smoke on the cells nearest to the camera (a pool whose size follows Quality);
##  3. a few warm lights on the nearest groups of flames (also Quality), flickering.
## Players that burn get flames and a light on their avatar; the local player a flickering screen edge.
const CAPACITY := 256
const UPDATE := 0.25
const SLOTS := [0, 12, 16]          ## particle slots per quality level (16 particles each at High: with the bursts they stay under FxPool's cap of 400)
const LIGHTS := [0, 2, 4]
const RANGE := [0.0, 38.0, 64.0]
static var _flame_tex: Texture2D
static var _ember_tex: Texture2D
static var _crackle: AudioStreamWAV
static var _shader: Shader
var world: World
var _cells := {}                    ## Vector3i -> clock time of ignition
var _mm: MultiMesh
var _mmi: MultiMeshInstance3D
var _mat: ShaderMaterial
var _slots: Array[Slot] = []
var _lights: Array[OmniLight3D] = []
var _t := 0.0
var _dirty := true
var _people := {}                   ## peer -> Node3D of flames on an avatar
var _burn_overlay: ColorRect
var _burn_mat: ShaderMaterial
var _local_burning := false
var _clock := 0.0
var _snd: AudioStreamPlayer3D

class Slot extends Node3D:
	var cell := Vector3i(-1, -1, -1)
	var flame: CPUParticles3D
	var embers: CPUParticles3D
	var smoke: CPUParticles3D

static func clear_cache() -> void: _flame_tex = null; _ember_tex = null; _shader = null; _crackle = null

## Teardrop flame silhouette, white, soft edged and wavering; colour comes from the particle ramp.
static func flame_texture() -> Texture2D:
	if _flame_tex != null: return _flame_tex
	var n := FastNoiseLite.new(); n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; n.frequency = 0.045; n.seed = 21
	var w := 48; var h := 96
	var im := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var t := 1.0 - float(y) / (h - 1)            # 0 at the base, 1 at the tip
		var half := 0.46 * pow(maxf(1.0 - t, 0.0), 0.62) * smoothstep(0.0, 0.14, t + 0.04)
		for x in w:
			var fx := float(x) / (w - 1) - 0.5 + n.get_noise_2d(x * 1.4, y) * 0.10 * t
			var edge := 0.0 if half < 0.025 else smoothstep(half, half * 0.45, absf(fx))
			var core := 1.0 - t * 0.3
			im.set_pixel(x, y, Color(1, 1, 1, clampf(edge * core, 0.0, 1.0)))
	_flame_tex = ImageTexture.create_from_image(im)
	return _flame_tex

## Three seconds of fire: a low rumble and random crackles, made once from noise, played as a loop.
static func crackle() -> AudioStreamWAV:
	if _crackle != null: return _crackle
	var rate := 22050
	var n := rate * 3
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	var data := PackedByteArray(); data.resize(n * 2)
	var low := 0.0
	var click := 0.0
	for i in n:
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.035
		if rng.randf() < 0.0011: click = rng.randf_range(0.35, 1.0)
		var s := low * 0.45 + click * rng.randf_range(-1.0, 1.0) * 0.55
		click *= 0.982
		data.encode_s16(i * 2, clampi(int(s * 16000.0), -32768, 32767))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = rate; w.stereo = false; w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD; w.loop_begin = 0; w.loop_end = n
	_crackle = w
	return w

static func ember_texture() -> Texture2D:
	if _ember_tex != null: return _ember_tex
	_ember_tex = SimFx.drop_texture()
	return _ember_tex

func _ready() -> void:
	name = "Fire"
	_shader = load("res://sim/fire_block.gdshader")
	_mat = ShaderMaterial.new(); _mat.shader = _shader
	var box := BoxMesh.new(); box.size = Vector3.ONE * 1.035; box.material = _mat
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D; _mm.use_custom_data = true
	_mm.mesh = box; _mm.instance_count = CAPACITY; _mm.visible_instance_count = 0
	_mmi = MultiMeshInstance3D.new(); _mmi.multimesh = _mm
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mmi.custom_aabb = AABB(Vector3(-100, -100, -100), Vector3(4300, 800, 4300))   # any world size, up to WorldSize.MAX
	add_child(_mmi)
	_snd = AudioStreamPlayer3D.new(); _snd.stream = crackle(); _snd.unit_size = 4.0; _snd.max_distance = 48.0; _snd.volume_db = -16.0
	if AudioServer.get_bus_index("SFX") >= 0: _snd.bus = "SFX"
	add_child(_snd)
	var smoke := SmokeView.new(); smoke.world = world; smoke.fire = self; add_child(smoke)
	_resize_pools()
	Config.setting_changed.connect(func(k: String) -> void: if Quality.is_key(k): _resize_pools())
	_burn_mat = ShaderMaterial.new(); _burn_mat.shader = load("res://sim/burn_overlay.gdshader")
	var layer := CanvasLayer.new(); layer.layer = 1; add_child(layer)
	_burn_overlay = ColorRect.new(); _burn_overlay.material = _burn_mat
	_burn_overlay.set_anchors_preset(Control.PRESET_FULL_RECT); _burn_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_burn_overlay.visible = false
	layer.add_child(_burn_overlay)

func _exit_tree() -> void: FxPool.set_ambient("fire", 0)

func has(cell: Vector3i) -> bool: return _cells.has(cell)

## True while the local player is on fire.
func local_burning() -> bool: return _local_burning

func count() -> int: return _cells.size()

# --- messages ------------------------------------------------------------------------------------

## FIRE message: ignited cells (x, y, z, 0) and cells that went out (x, y, z, kind).
func apply(on: PackedInt32Array, off: PackedInt32Array) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for i in range(0, on.size() - 3, 4):
		var c := Vector3i(on[i], on[i + 1], on[i + 2])
		if not _cells.has(c): _cells[c] = now
	for i in range(0, off.size() - 3, 4):
		var c := Vector3i(off[i], off[i + 1], off[i + 2])
		if _cells.erase(c): _went_out(c, off[i + 3])
	_dirty = true

func _went_out(c: Vector3i, kind: int) -> void:
	var p := Vector3(c) + Vector3.ONE * 0.5
	var fx: SimFx = (get_parent() as SimView).fx
	match kind:
		SimFire.OUT_WATER: fx.steam(p, 1.0)
		SimFire.OUT_BURNT:
			var sp := SimFx.ramp([Color(1.0, 0.9, 0.5, 0.0), Color(1.0, 0.55, 0.15, 1.0), Color(0.6, 0.12, 0.03, 0.0)], [0.0, 0.1, 1.0])
			fx.burst(p, SimFx.drop_texture(), true, 10, 0.9, 0.07, Vector2(1.0, 3.0), sp, Vector3(0, 1.5, 0), Vector3.UP, 70.0, Vector3(0.35, 0.3, 0.35))
			var s := SimFx.ramp([Color(0.1, 0.1, 0.1, 0.0), Color(0.16, 0.15, 0.15, 0.5), Color(0.2, 0.2, 0.2, 0.0)], [0.0, 0.2, 1.0])
			fx.burst(p, Fx.smoke_texture(), false, 6, 2.2, 1.2, Vector2(0.4, 1.0), s, Vector3(0.3, 1.0, 0.1), Vector3.UP, 30.0, Vector3(0.3, 0.2, 0.3))
		SimFire.OUT_SMOTHER:
			Fx.dust(world, p + Vector3.UP * 0.4, Color(0.7, 0.62, 0.45), 4, 0.5, 0.8, 0.2)

## BURN message: a player starts or stops burning.
func set_burning(peer: int, on: bool) -> void:
	if peer == Net.my_id():
		_local_burning = on
		return
	if not on:
		var n: Node3D = _people.get(peer)
		if n != null and is_instance_valid(n): n.queue_free()
		_people.erase(peer)
		return
	if _people.has(peer) and is_instance_valid(_people[peer]): return
	var avatar := world.players.node_of(peer)
	if avatar == null: return
	var holder := Node3D.new(); holder.name = "Burning"
	holder.position = Vector3(0, 0.9, 0)
	holder.add_child(_flame_emitter(14, 0.9, 0.55, Vector3(0.28, 0.6, 0.28), 1.4))
	holder.add_child(_smoke_emitter(3, Vector3(0.2, 0.7, 0.2)))
	var l := OmniLight3D.new(); l.light_color = Color(1.0, 0.55, 0.2); l.light_energy = 1.4; l.omni_range = 5.0; l.shadow_enabled = false
	holder.add_child(l)
	avatar.add_child(holder)
	_people[peer] = holder

# --- pools -----------------------------------------------------------------------------------

func _resize_pools() -> void:
	var lv := Quality.level()
	for s in _slots: s.flame.amount = 7 if lv < 2 else 10; s.embers.amount = 2 if lv < 2 else 3; s.smoke.amount = 2 if lv < 2 else 3   # a change of level reaches the slots that exist
	while _slots.size() > SLOTS[lv]: _slots.pop_back().queue_free()
	while _slots.size() < SLOTS[lv]:
		var s := Slot.new()
		s.flame = _flame_emitter(7 if lv < 2 else 10, 0.75, 0.95, Vector3(0.4, 0.08, 0.4), 1.6)
		s.embers = _ember_emitter(2 if lv < 2 else 3)
		s.smoke = _smoke_emitter(2 if lv < 2 else 3, Vector3(0.3, 0.1, 0.3))
		s.add_child(s.flame); s.add_child(s.embers); s.add_child(s.smoke)
		s.visible = false
		add_child(s); _slots.append(s)
	while _lights.size() > LIGHTS[lv]: _lights.pop_back().queue_free()
	while _lights.size() < LIGHTS[lv]:
		var l := OmniLight3D.new(); l.light_color = Color(1.0, 0.56, 0.22); l.omni_range = 9.0; l.omni_attenuation = 1.5
		l.light_energy = 0.0; l.shadow_enabled = false
		add_child(l); _lights.append(l)
	_mmi.visible = true

func _flame_emitter(amount: int, life: float, size: float, extents: Vector3, rise: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new(); q.size = Vector2(1.0, 1.5); q.material = SimFx.particle_material(flame_texture(), false)
	p.mesh = q; p.amount = amount; p.lifetime = life; p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; p.emission_box_extents = extents
	p.direction = Vector3.UP; p.spread = 14.0
	p.initial_velocity_min = 0.1; p.initial_velocity_max = 0.5
	p.gravity = Vector3(0, rise, 0); p.damping_min = 0.4; p.damping_max = 0.9
	p.scale_amount_min = size * 0.7; p.scale_amount_max = size * 1.25
	p.scale_amount_curve = SimFx.curve([Vector2(0, 0.5), Vector2(0.25, 1.0), Vector2(1, 0.15)])
	p.color_ramp = SimFx.ramp([Color(1.0, 0.7, 0.16, 0.0), Color(1.0, 0.58, 0.1, 1.0), Color(0.98, 0.3, 0.04, 0.9), Color(0.55, 0.06, 0.02, 0.0)], [0.0, 0.16, 0.55, 1.0])
	p.randomness = 0.7
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	return p

func _ember_emitter(amount: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new(); q.size = Vector2.ONE; q.material = SimFx.particle_material(ember_texture(), true)
	p.mesh = q; p.amount = amount; p.lifetime = 1.7; p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; p.emission_box_extents = Vector3(0.4, 0.1, 0.4)
	p.direction = Vector3.UP; p.spread = 38.0
	p.initial_velocity_min = 0.9; p.initial_velocity_max = 2.4
	p.gravity = Vector3(0.25, 0.7, 0.1); p.damping_min = 0.3; p.damping_max = 0.8
	p.scale_amount_min = 0.045; p.scale_amount_max = 0.09
	p.scale_amount_curve = SimFx.curve([Vector2(0, 1), Vector2(0.6, 0.8), Vector2(1, 0)])
	p.color_ramp = SimFx.ramp([Color(1.0, 0.9, 0.5, 1.0), Color(1.0, 0.5, 0.12, 1.0), Color(0.7, 0.15, 0.04, 0.0)], [0.0, 0.45, 1.0])
	p.randomness = 0.9
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	return p

func _smoke_emitter(amount: int, extents: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new(); q.size = Vector2.ONE; q.material = SimFx.particle_material(Fx.smoke_texture(), false)
	p.mesh = q; p.amount = amount; p.lifetime = 3.2; p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; p.emission_box_extents = extents
	p.direction = Vector3.UP; p.spread = 18.0
	p.initial_velocity_min = 0.5; p.initial_velocity_max = 1.1
	p.gravity = Vector3(0.28, 0.75, 0.12); p.damping_min = 0.2; p.damping_max = 0.5
	p.scale_amount_min = 0.7; p.scale_amount_max = 1.2
	p.scale_amount_curve = SimFx.curve([Vector2(0, 0.4), Vector2(0.4, 1.0), Vector2(1, 2.2)])
	p.color_ramp = SimFx.ramp([Color(0.12, 0.11, 0.1, 0.0), Color(0.16, 0.15, 0.14, 0.45), Color(0.22, 0.22, 0.22, 0.0)], [0.0, 0.18, 1.0])
	p.randomness = 0.6
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	return p

# --- frame -----------------------------------------------------------------------------------------

func _process(dt: float) -> void:
	_clock = Time.get_ticks_msec() / 1000.0
	_mat.set_shader_parameter("clock", _clock)
	_t -= dt
	if _dirty: _rebuild_overlay()
	if _t <= 0.0:
		_t = UPDATE
		_assign()
	_flicker()
	_burn_overlay.visible = _local_burning
	if _local_burning:
		_burn_mat.set_shader_parameter("clock", 1.0 if Comfort.reduced_motion() else _clock)   # reduced motion: the flames at the edge stand still
		_burn_mat.set_shader_parameter("level", Comfort.flash())

func _rebuild_overlay() -> void:
	_dirty = false
	var i := 0
	for c: Vector3i in _cells:
		if i >= CAPACITY: break
		_mm.set_instance_transform(i, Transform3D(Basis(), Vector3(c) + Vector3.ONE * 0.5))
		_mm.set_instance_custom_data(i, Color(float(hash(c) & 255) / 255.0, 0.0, float(_cells[c]), 0.0))
		i += 1
	_mm.visible_instance_count = i
	_t = 0.0

## Give the particle slots to the burning cells nearest to the camera and the lights to the nearest groups.
func _assign() -> void:
	var lv := Quality.level()
	var cam := get_viewport().get_camera_3d()
	if cam == null or _cells.is_empty(): _snd.stop()
	if cam == null or _cells.is_empty() or lv == 0:
		for s in _slots: s.visible = false; _set_slot(s, false)
		for l in _lights: l.light_energy = 0.0
		FxPool.set_ambient("fire", 0)
		return
	var at := cam.global_position
	_sound(at)
	var near: Array[Vector3i] = []
	var max_d2: float = RANGE[lv] * RANGE[lv]
	for c: Vector3i in _cells:
		if (Vector3(c) + Vector3.ONE * 0.5).distance_squared_to(at) <= max_d2: near.append(c)
	near.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return Vector3(a).distance_squared_to(at) < Vector3(b).distance_squared_to(at))
	if near.size() > _slots.size(): near.resize(_slots.size())
	var want := {}
	for c in near: want[c] = true
	var free: Array[Slot] = []
	for s in _slots:
		if want.has(s.cell): want.erase(s.cell)   # already shown
		else: free.append(s)
	var v := world.voxels
	for c: Vector3i in want:
		var s: Slot = free.pop_back()
		if s == null: break
		s.cell = c
		s.global_position = Vector3(c) + Vector3(0.5, 1.0, 0.5)
	for s in free:
		s.cell = Vector3i(-1, -1, -1)
	for s in _slots:
		var live := s.cell.x >= 0 and _cells.has(s.cell)
		s.visible = live
		_set_slot(s, live and not v.is_solid(s.cell + Vector3i.UP))
		if live: s.global_position = Vector3(s.cell) + Vector3(0.5, 1.0, 0.5)
	var lit := 0
	for s in _slots: if s.flame.emitting: lit += s.flame.amount + (s.embers.amount if s.embers.emitting else 0) + s.smoke.amount
	FxPool.set_ambient("fire", lit)   # the bursts of FxPool get the cap minus this
	_place_lights(near, at)

## The crackle plays at the burning cell nearest to the camera, louder for bigger fires around it.
func _sound(at: Vector3) -> void:
	var best := Vector3.ZERO
	var bd := INF
	var group := 0
	for c: Vector3i in _cells:
		var p := Vector3(c) + Vector3.ONE * 0.5
		var d := p.distance_squared_to(at)
		if d < bd: bd = d; best = p
	for c: Vector3i in _cells: if (Vector3(c) + Vector3.ONE * 0.5).distance_squared_to(best) < 36.0: group += 1
	_snd.global_position = best
	_snd.volume_db = -17.0 + minf(float(group), 16.0) * 0.55
	if not _snd.playing:
		_snd.pitch_scale = randf_range(0.92, 1.08)
		_snd.play(randf() * 2.0)

func _set_slot(s: Slot, on: bool) -> void:
	if s.flame.emitting != on:
		s.flame.emitting = on; s.embers.emitting = on and Quality.level() >= 1; s.smoke.emitting = on

func _place_lights(near: Array[Vector3i], at: Vector3) -> void:
	var used: Array[Vector3] = []
	for l in _lights: l.set_meta("target", 0.0)
	var li := 0
	for c in near:
		if li >= _lights.size(): break
		var p := Vector3(c) + Vector3(0.5, 0.8, 0.5)
		var ok := true
		for u in used: if u.distance_to(p) < 4.5: ok = false
		if not ok: continue
		used.append(p)
		var group := 0
		for o: Vector3i in _cells: if Vector3(o).distance_squared_to(p) < 20.0: group += 1
		var l := _lights[li]; li += 1
		l.global_position = p
		l.set_meta("target", clampf(0.9 + group * 0.22, 1.0, 3.2) * clampf(1.4 - p.distance_to(at) / 70.0, 0.3, 1.0))
		l.omni_range = 7.0 + minf(group, 12) * 0.5

func _flicker() -> void:
	var t := _clock
	for i in _lights.size():
		var l := _lights[i]
		var target: float = l.get_meta("target", 0.0)
		var f := 0.82 + 0.18 * sin(t * 11.0 + i * 2.1) * sin(t * 7.3 + i) + 0.1 * sin(t * 23.0 + i * 5.0)
		l.light_energy = lerpf(l.light_energy, target * f, 0.25)
