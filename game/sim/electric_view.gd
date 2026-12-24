class_name ElectricView
extends Node3D
## Client look of electricity: every live block is a cube of crawling blue arcs (one MultiMesh and one shader), sparks jump
## off the live cells nearest to the camera, a few cool lights and a hum follow them, a shock flashes the screen and a trip
## clacks. Cosmetic: nothing here is read back. Not created on a dedicated server. The state is SimElectric.live and `info`.
const CAPACITY := SimElectric.LIVE_CAP
const SPARKS := [0, 3, 6]          ## spark jumps per 0.25 s by Quality
const LIGHTS := [0, 1, 3]
const NEAR := 48.0
static var _shader: Shader
static var _snd := {}
var el: SimElectric
var _mm: MultiMesh
var _mmi: MultiMeshInstance3D
var _mat: ShaderMaterial
var _slot := {}                    ## cell -> index in the MultiMesh
var _cells: Array[Vector3i] = []
var _lights: Array[OmniLight3D] = []
var _hum: AudioStreamPlayer3D
var _clack: AudioStreamPlayer3D
var _zapper: AudioStreamPlayer3D
var _flash: ColorRect
var _flash_a := 0.0
var _t := 0.0
var _clock := 0.0
var _slow := 0.0

static func clear_cache() -> void: _shader = null; _snd.clear()

## 0.35 s of a buzzing zap: noise through a falling saw, made once.
static func _zap_stream() -> AudioStreamWAV: return _make("zap", 0.35, _zap_sample, false)

static func _zap_sample(i: int, n: int, rng: RandomNumberGenerator) -> float:
	var k := float(i) / float(n)
	var saw := fmod(float(i) * 0.031, 1.0) * 2.0 - 1.0
	return (saw * 0.5 + rng.randf_range(-1.0, 1.0) * 0.5) * pow(1.0 - k, 1.6) * (0.6 + 0.4 * sin(float(i) * 0.02))

## The relay of a tripping breaker: a click, a gap, a thud.
static func _clack_stream() -> AudioStreamWAV: return _make("clack", 0.3, _clack_sample, false)

static func _clack_sample(i: int, _n: int, rng: RandomNumberGenerator) -> float:
	var t := float(i) / 22050.0
	var a := rng.randf_range(-1.0, 1.0) * exp(-t * 90.0)
	var b := sin(t * 2.0 * PI * 90.0) * exp(-(t - 0.12) * 28.0) if t > 0.12 else 0.0
	return a * 0.9 + b * 0.8

## A 100 Hz mains hum with harmonics, one second, looped.
static func _hum_stream() -> AudioStreamWAV: return _make("hum", 1.0, _hum_sample, true)

static func _hum_sample(i: int, _n: int, _rng: RandomNumberGenerator) -> float:
	var t := float(i) / 22050.0
	return (sin(t * 2.0 * PI * 100.0) * 0.5 + sin(t * 2.0 * PI * 200.0) * 0.25 + sin(t * 2.0 * PI * 300.0) * 0.12) * 0.6

static func _make(key: String, secs: float, fn: Callable, looped: bool) -> AudioStreamWAV:
	if _snd.has(key): return _snd[key]
	var rate := 22050
	var n := int(rate * secs)
	var rng := RandomNumberGenerator.new(); rng.seed = 77
	var data := PackedByteArray(); data.resize(n * 2)
	for i in n: data.encode_s16(i * 2, clampi(int(float(fn.call(i, n, rng)) * 14000.0), -32768, 32767))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = rate; w.stereo = false; w.data = data
	if looped: w.loop_mode = AudioStreamWAV.LOOP_FORWARD; w.loop_begin = 0; w.loop_end = n
	_snd[key] = w
	return w

func _ready() -> void:
	_shader = load("res://sim/electric.gdshader")
	_mat = ShaderMaterial.new(); _mat.shader = _shader
	var box := BoxMesh.new(); box.size = Vector3.ONE * 1.02; box.material = _mat
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D; _mm.use_custom_data = true
	_mm.mesh = box; _mm.instance_count = CAPACITY; _mm.visible_instance_count = 0
	_mmi = MultiMeshInstance3D.new(); _mmi.multimesh = _mm
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mmi.custom_aabb = AABB(Vector3(-1024, -64, -1024), Vector3(2048, 512, 2048))
	add_child(_mmi)
	_hum = _player(_hum_stream(), 6.0, 36.0, -14.0)
	_clack = _player(_clack_stream(), 8.0, 50.0, -4.0)
	_zapper = _player(_zap_stream(), 8.0, 50.0, -2.0)
	_resize_lights()
	Config.setting_changed.connect(func(k: String) -> void: if Quality.is_key(k): _resize_lights())
	var layer := CanvasLayer.new(); layer.layer = 1; add_child(layer)
	_flash = ColorRect.new(); _flash.color = Color(0.75, 0.9, 1.0, 0.0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT); _flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_flash)
	cells_changed(PackedInt32Array(), PackedInt32Array())
	var init := PackedInt32Array()
	for c: Vector3i in el.live: init.append(c.x); init.append(c.y); init.append(c.z)
	if not init.is_empty(): cells_changed(init, PackedInt32Array())

func _exit_tree() -> void: clear_cache()

func _player(s: AudioStream, unit: float, dist: float, db: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new(); p.stream = s; p.unit_size = unit; p.max_distance = dist; p.volume_db = db
	if AudioServer.get_bus_index("SFX") >= 0: p.bus = "SFX"
	add_child(p)
	return p

func _resize_lights() -> void:
	var n: int = LIGHTS[Quality.level()]
	while _lights.size() > n: _lights.pop_back().queue_free()
	while _lights.size() < n:
		var l := OmniLight3D.new(); l.light_color = Color(0.5, 0.78, 1.0); l.omni_range = 6.0; l.light_energy = 0.0; l.shadow_enabled = false
		add_child(l); _lights.append(l)

## Live cells arrived (`on`) or went dead (`off`), x, y, z triplets.
func cells_changed(on: PackedInt32Array, off: PackedInt32Array) -> void:
	if _mm == null: return
	for i in range(0, off.size() - 2, 3):
		var c := Vector3i(off[i], off[i + 1], off[i + 2])
		if not _slot.has(c): continue
		var idx: int = _slot[c]
		var last: Vector3i = _cells[_cells.size() - 1]
		_cells[idx] = last; _slot[last] = idx
		_place(idx, last)
		_cells.pop_back(); _slot.erase(c)
	for i in range(0, on.size() - 2, 3):
		var c2 := Vector3i(on[i], on[i + 1], on[i + 2])
		if _slot.has(c2) or _cells.size() >= CAPACITY: continue
		_slot[c2] = _cells.size(); _cells.append(c2)
		_place(_cells.size() - 1, c2)
	_mm.visible_instance_count = _cells.size()

func _place(idx: int, c: Vector3i) -> void:
	_mm.set_instance_transform(idx, Transform3D(Basis(), Vector3(c) + Vector3.ONE * 0.5))
	_mm.set_instance_custom_data(idx, Color(fmod(float(c.x * 7 + c.y * 13 + c.z * 29), 17.0) / 17.0, 0, 0, 0))

## A shock (kind 0, `peer` is the victim) or a trip (kind 1).
var _flash_at := -9.0

func zap(kind: int, pos: Vector3, peer: int) -> void:
	SoundTable.heard("trip" if kind == SimElectric.ZAP_TRIP else "zap", pos)
	if kind == SimElectric.ZAP_TRIP:
		_clack.global_position = pos; _clack.play()
		_sparks(pos, 18)
		return
	_zapper.global_position = pos; _zapper.play()
	_sparks(pos, 12)
	if peer == Net.my_id() and _clock - _flash_at >= 2.0 and Comfort.flash_gate("screen"):   # a strobe at 2 Hz on a live floor is no fun: one flash per 2 s, and never over 3 a second of everything together
		_flash_a = 0.55; _flash_at = _clock

func _sparks(pos: Vector3, count: int) -> void:
	var fx: SimFx = el.sim.view.fx if el.sim.view != null else null
	if fx == null: return
	var g := SimFx.ramp([Color(0.8, 0.95, 1.0, 0.0), Color(0.85, 0.95, 1.0, 1.0), Color(0.4, 0.7, 1.0, 0.0)], [0.0, 0.1, 1.0])
	fx.burst(pos, SimFx.drop_texture(), true, count, 0.35, 0.07, Vector2(1.5, 4.5), g, Vector3(0, -7, 0), Vector3.UP, 180.0)

func _process(dt: float) -> void:
	_clock += dt; _t += dt; _slow += dt
	_mat.set_shader_parameter("clock", _clock)
	if _flash_a > 0.0:
		_flash_a = maxf(0.0, _flash_a - dt * 2.2)
		_flash.color.a = _flash_a * Comfort.flash()
	if _t >= 0.25:
		_t = 0.0
		_jump()
	if _slow >= 0.5:
		_slow = 0.0
		_follow()
	for l in _lights:
		if l.light_energy > 0.0: l.light_energy = float(l.get_meta("base", 1.0)) * (0.7 + 0.6 * randf())

func _jump() -> void:
	if _cells.is_empty(): return
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	var fx: SimFx = el.sim.view.fx if el.sim.view != null else null
	if fx == null: return
	var g := SimFx.ramp([Color(0.8, 0.95, 1.0, 0.0), Color(0.9, 0.97, 1.0, 1.0), Color(0.4, 0.7, 1.0, 0.0)], [0.0, 0.1, 1.0])
	for i in int(SPARKS[Quality.level()]):
		var c: Vector3i = _cells[randi() % _cells.size()]
		var pos := Vector3(c) + Vector3(randf(), 1.0, randf())
		if pos.distance_to(cam.global_position) > NEAR: continue
		fx.burst(pos, SimFx.drop_texture(), true, 4, 0.3, 0.06, Vector2(1.0, 3.0), g, Vector3(0, -6, 0), Vector3.UP, 160.0)

## Moves the hum and the lights to the live cells nearest to the camera.
func _follow() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _cells.is_empty():
		if _hum.playing: _hum.stop()
		for l in _lights: l.light_energy = 0.0
		return
	var cp := cam.global_position
	var near: Array = []
	for c: Vector3i in _cells:
		var d := Vector3(c).distance_squared_to(cp)
		if near.size() < _lights.size() + 1: near.append([d, c]); near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		elif d < float(near[near.size() - 1][0]): near[near.size() - 1] = [d, c]; near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var best: Vector3 = Vector3(near[0][1]) + Vector3.ONE * 0.5
	if best.distance_to(cp) < NEAR:
		_hum.global_position = best
		if not _hum.playing: _hum.play()
	elif _hum.playing: _hum.stop()
	for i in _lights.size():
		var l := _lights[i]
		if i < near.size() and Vector3(near[i][1]).distance_to(cp) < NEAR:
			l.global_position = Vector3(near[i][1]) + Vector3(0.5, 1.2, 0.5)
			l.set_meta("base", 1.6)
			if l.light_energy == 0.0: l.light_energy = 1.6
		else: l.light_energy = 0.0
