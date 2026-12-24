class_name SFx
extends Node
## OWNER S. The feel of speed, client only: wider field of view and a little camera roll with speed, wind that rises with it,
## and light trails behind the runners. Runs after the local controller each frame so it can adjust its camera.
const MIX := 22050
var client: SClient
var _wind: AudioStreamPlayer
var _trails := {}               ## node -> STrail
var _fov_add := 0.0
var _roll := 0.0

func _ready() -> void:
	process_priority = 100
	if DisplayServer.get_name() == "headless": return
	_wind = AudioStreamPlayer.new(); _wind.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	_wind.stream = _wind_stream(); _wind.volume_db = -60.0
	add_child(_wind); _wind.play()

static func _wind_stream() -> AudioStreamWAV:
	var n := MIX * 3
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var raw := PackedFloat32Array(); raw.resize(n)
	var a := 0.0; var b := 0.0; var c := 0.0
	for i in n:
		var w := rng.randf() * 2.0 - 1.0
		a += (w - a) * 0.10; b += (a - b) * 0.16; c += (b - c) * 0.35
		raw[i] = c * 2.4 + (a - b) * 0.9
	var fade := 3000
	for i in fade:   # make the loop seamless
		var t := float(i) / fade
		raw[i] = raw[i] * t + raw[n - fade + i] * (1.0 - t)
	var bytes := PackedByteArray(); bytes.resize((n - fade) * 2)
	for i in n - fade: bytes.encode_s16(i * 2, int(clampf(raw[i], -1.0, 1.0) * 14000.0))
	var s := AudioStreamWAV.new(); s.format = AudioStreamWAV.FORMAT_16_BITS; s.mix_rate = MIX; s.data = bytes
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD; s.loop_begin = 0; s.loop_end = n - fade
	return s

func _process(dt: float) -> void:
	var c := client.local()
	if c == null or client.driver == null: return
	var sp := client.driver.speed() if not client.spectating() else client.spec_speed()
	var vmax := client.course.vmax
	var k := clampf((sp - 10.0) / maxf(vmax - 10.0, 1.0), 0.0, 1.0)
	_fov_add = lerpf(_fov_add, k * 24.0 * Comfort.fov_kick(), minf(dt * 4.0, 1.0))
	if not client.spectating():
		c.cam.fov = float(Config.setting("fov", 80)) + _fov_add
		var lat := 0.0
		var d := client.driver
		if d.sim.st.touching:
			var right := Basis.from_euler(Vector3(0, c.yaw, 0)) * Vector3.RIGHT
			lat = d.sim.st.vel.dot(right)
		_roll = lerpf(_roll, clampf(-lat * 0.0035, -0.07, 0.07) * Comfort.fov_kick(), minf(dt * 6.0, 1.0))
		c.cam.global_transform.basis = c.cam.global_transform.basis * Basis(Vector3.FORWARD, _roll)
	if _wind != null:
		var w := pow(clampf((sp - 6.0) / 38.0, 0.0, 1.0), 1.4)
		_wind.volume_db = lerpf(-50.0, -8.0, w) if w > 0.01 else -80.0
		_wind.pitch_scale = 0.75 + 0.9 * w
	_update_trails(dt)

func _update_trails(dt: float) -> void:
	var cam := client.local().cam if client.local() != null else null
	var live := {}
	var pm: PlayerManager = client.mode.world.players
	var nodes: Array = []
	if pm.local != null and not client.spectating(): nodes.append([pm.local, client.driver.speed(), pm.local.global_position])
	for peer in pm._remotes:
		var r: RemotePlayer = pm._remotes[peer]
		if is_instance_valid(r): nodes.append([r, r.vel.length(), r.pos])
	for e in nodes:
		var n: Node3D = e[0]
		var t: STrail = _trails.get(n)
		if t == null:
			t = STrail.new(); add_child(t); _trails[n] = t
		t.feed(dt, e[2] + Vector3(0, 0.85, 0), e[1], cam)
		live[n] = true
	for n in _trails.keys():
		if not live.has(n) or not is_instance_valid(n):
			(_trails[n] as STrail).queue_free(); _trails.erase(n)

## A fading ribbon behind one runner.
class STrail extends MeshInstance3D:
	const N := 28
	var pts: Array[Vector3] = []
	var _im := ImmediateMesh.new()
	var _speed := 0.0
	func _ready() -> void:
		top_level = true; mesh = _im; cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.vertex_color_use_as_albedo = true; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.cull_mode = BaseMaterial3D.CULL_DISABLED
		material_override = m
	func feed(_dt: float, p: Vector3, speed: float, cam: Camera3D) -> void:
		_speed = speed
		if pts.is_empty() or pts.back().distance_to(p) > 0.25:
			pts.append(p)
			if pts.size() > N: pts.pop_front()
		_im.clear_surfaces()
		if speed < 14.0 or pts.size() < 3:
			if speed < 14.0 and not pts.is_empty(): pts.pop_front()
			return
		var k := clampf((speed - 14.0) / 30.0, 0.0, 1.0)
		var eye := cam.global_position if cam != null else p + Vector3(0, 2, 5)
		_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in pts.size():
			var a := float(i) / (pts.size() - 1)
			var dir := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var side := dir.cross((eye - pts[i]).normalized()).normalized() * (0.05 + 0.10 * a) * (0.6 + k)
			var col := Color(0.55, 0.85, 1.0, a * a * (0.15 + 0.45 * k))
			_im.surface_set_color(col); _im.surface_add_vertex(pts[i] - side)
			_im.surface_set_color(col); _im.surface_add_vertex(pts[i] + side)
		_im.surface_end()
