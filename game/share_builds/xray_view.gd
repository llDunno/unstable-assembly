class_name XRayView
extends Node3D
## OWNER L2. Signal x-ray (key \\, or the toggle in the workshop): every wire glows through walls, a spark runs along a wire
## each time its value changes, the value is written at the middle of the wire, and each chip shows its last event and how busy
## it is. Values come from the server only while the x-ray is on (ShareManager.XRAY).
const RANGE := 40.0
const MAX_LABELS := 40
const PULSE_SECONDS := 0.6
var sc: BuildShareClient
var lm: LogicManager
var values := {}      ## "pid|out" -> [text, msec of the last change]
var chips := {}       ## pid -> [state, last event, msec of the last change]
var _im := ImmediateMesh.new()
var _mesh: MeshInstance3D
var _labels: Array[Label3D] = []
var _open := false

func setup(c: BuildShareClient) -> void:
	sc = c; lm = c.world.logic
	_mesh = MeshInstance3D.new(); _mesh.mesh = _im; _mesh.top_level = true
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED; mat.no_depth_test = true; mat.render_priority = 3
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mesh.material_override = mat; _mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	set_active(false)

func set_active(on: bool) -> void:
	visible = on
	set_process(on)
	if not on:
		_im.clear_surfaces()
		for l in _labels: l.visible = false
	else:
		values.clear(); chips.clear()

func on_data(entries: Array) -> void:
	var now := Time.get_ticks_msec()
	for e: Array in entries:
		if e[0] == 0:
			var key := "%d|%s" % [e[1], e[2]]
			var old: Variant = values.get(key)
			values[key] = [e[3], now if old == null or old[0] != e[3] else old[1]]
		else:
			var old: Variant = chips.get(e[1])
			chips[e[1]] = [e[2], e[3], now if old == null or old[1] != e[3] else old[2]]

func _label(i: int) -> Label3D:
	while _labels.size() <= i:
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.no_depth_test = true; l.fixed_size = true; l.pixel_size = 0.0011
		l.font_size = 40; l.outline_size = 10; l.outline_modulate = Color(0, 0, 0, 0.9); l.render_priority = 5; l.top_level = true
		add_child(l); _labels.append(l)
	return _labels[i]

func _process(_dt: float) -> void:
	_im.clear_surfaces()
	var cam := get_viewport().get_camera_3d()
	if cam == null or lm == null or lm.client == null or lm.client.wire_view == null: return
	var wv := lm.client.wire_view
	var now := Time.get_ticks_msec()
	var cpos := cam.global_position
	var used := 0
	var near: Array = []
	for w: Array in lm.wires:
		var a: Variant = wv.end_of(w[0]); var b: Variant = wv.end_of(w[2])
		if a == null or b == null: continue
		var mid := ((a as Vector3) + (b as Vector3)) * 0.5
		var d := cpos.distance_to(mid)
		if d < RANGE: near.append([d, w, a, b])
	near.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	_open = false
	for item: Array in near:
		var w: Array = item[1]
		var v: Variant = values.get("%d|%s" % [w[0], w[1]])
		var text: String = v[0] if v != null else "?"
		var live := text != "0" and text != "\"\"" and text != "?"
		var age: float = (now - int(v[1])) / 1000.0 if v != null else 99.0
		var base := Color(1.0, 0.72, 0.25, 0.95) if live else Color(0.35, 0.55, 0.75, 0.75)
		var wd := maxf(0.03, float(item[0]) * 0.004)   # never thinner than a couple of pixels
		_ribbon(item[2], item[3], base, cpos, wd, 0.0, 1.0)
		if age < PULSE_SECONDS:
			var t := age / PULSE_SECONDS
			_ribbon(item[2], item[3], Color(1, 1, 1, 1.0 - t * 0.4), cpos, wd * 2.6, maxf(0.0, t - 0.12), minf(1.0, t + 0.04))
		if used < MAX_LABELS:
			var l := _label(used); used += 1
			var a: Vector3 = item[2]; var b: Vector3 = item[3]
			l.global_position = (a + b) * 0.5 + Vector3.DOWN * minf(0.12 * a.distance_to(b), 1.2) * 0.9 + Vector3.UP * 0.12
			l.offset = Vector2.ZERO
			l.text = text; l.modulate = Color(1, 0.9, 0.55) if live else Color(0.7, 0.8, 0.95)
			l.visible = true
	for pid: int in chips:
		var pa: Variant = wv.end_of(pid)
		if pa == null or cpos.distance_to(pa) > RANGE or used >= MAX_LABELS + 8: continue
		var c: Array = chips[pid]
		var l := _label(used); used += 1
		l.global_position = (pa as Vector3) + Vector3.UP * 0.55
		l.offset = Vector2(0, 150)   # above the chip's own status label
		var fresh := (now - int(c[2])) / 1000.0 < 1.0
		l.text = "%s\n%s" % [c[1], c[0]]
		l.modulate = Color(1, 1, 1) if fresh else Color(0.85, 0.88, 0.95)
		l.visible = true
	if _open: _im.surface_end()
	for i in range(used, _labels.size()): _labels[i].visible = false

## A camera-facing ribbon along the sagging wire between a and b, from fraction t0 to t1.
func _ribbon(a: Vector3, b: Vector3, col: Color, cam_pos: Vector3, width: float, t0: float, t1: float) -> void:
	var len := a.distance_to(b)
	var segs := clampi(int(len * 2.0), 3, 16)
	var prev := _at(a, b, len, t0)
	for i in range(1, segs + 1):
		var t := lerpf(t0, t1, float(i) / segs)
		var p := _at(a, b, len, t)
		var side := (p - prev).cross(cam_pos - (p + prev) * 0.5).normalized() * width
		if not side.is_zero_approx():
			if not _open: _im.surface_begin(Mesh.PRIMITIVE_TRIANGLES); _open = true
			for v in [prev - side, prev + side, p + side, prev - side, p + side, p - side]:
				_im.surface_set_color(col); _im.surface_add_vertex(v)
		prev = p

func _at(a: Vector3, b: Vector3, len: float, t: float) -> Vector3:
	return a.lerp(b, t) + Vector3.DOWN * sin(t * PI) * minf(0.12 * len, 1.2)
