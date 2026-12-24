class_name MatterView
extends Node
## Client side of PropMatter (clients and the listen host, never a dedicated server): flames, halos and real light for
## lit and burning props, and the effects the server announces (breaking, splashes, steam, ignition). Lit props are the
## fixtures of states.json (candles, torches, lamps, stoves) that are on, and everything that burns. A small pool of
## omni lights is moved to the nearest of them and flickers; its size follows the quality level (none, 4, 8). Flames are
## child nodes of their prop, so they move with it, and are switched off beyond FAR metres.

const FAR := 55.0
const LIGHT_FAR := 38.0
const LOOP_FAR := 24.0
const MAX_LOOPS := 2

var matter: PropMatter

var _fix := {}              ## pid -> entry of a lit fixture
var _burn := {}             ## pid -> entry of a burning prop
var _lights: Array[OmniLight3D] = []
var _drip := {}                    ## pid -> {root, p}: drips of wet props
var _flame_mat: StandardMaterial3D
var _flame_add: StandardMaterial3D
var _halo_mat: ShaderMaterial
var _clatter: MatterClatter
var _t := 0.0
var _clock := 0.0
var _loop_keys: Array[String] = []

func _ready() -> void:
	name = "View"
	var w := matter.world
	w.props.prop_added.connect(refresh)
	w.props.prop_removed.connect(_forget)
	w.props.prop_swapped.connect(func(p: Prop, _o: String): refresh(p))
	Config.setting_changed.connect(func(k: String): if Quality.is_key(k): _resize())
	_resize()
	_clatter = MatterClatter.new(); _clatter.matter = matter
	add_child(_clatter)
	for p: Prop in w.props.props.values(): refresh(p)

func _exit_tree() -> void:
	for k in _loop_keys: MatSound.stop_loop(k)
	MatSound.clear()
	MatterFx.clear_cache()

func _pool_size() -> int: return [0, 4, 8][Quality.level()]

func _resize() -> void:
	var n := _pool_size()
	while _lights.size() > n: _lights.pop_back().queue_free()
	while _lights.size() < n:
		var l := OmniLight3D.new(); l.omni_range = 6.0; l.light_energy = 0.0; l.shadow_enabled = false; l.omni_attenuation = 1.5
		add_child(l); _lights.append(l)

# --- what is lit and burning --------------------------------------------------------------------------------------

func flags_changed(pid: int) -> void:
	var p: Prop = matter.world.props.props.get(pid)
	if p != null: refresh(p)

## Builds or removes the flame nodes of a prop after its definition or flags changed.
func refresh(p: Prop) -> void:
	if p == null or not is_instance_valid(p): return
	var pid := p.pid
	var f: Dictionary = PropState.fixture(p.def_id)
	var want_fix := not f.is_empty() and matter.is_lit(p)
	var have_fix: Dictionary = _fix.get(pid, {})
	if want_fix and (have_fix.is_empty() or have_fix.def != p.def_id):
		_drop(_fix, pid)
		_fix[pid] = _build_fixture(p, f)
	elif not want_fix and not have_fix.is_empty():
		_drop(_fix, pid)
	var want_drip: bool = matter.flags.get(pid, 0) & PropMatter.WET != 0 and Quality.level() >= 1
	if want_drip and not _drip.has(pid): _drip[pid] = _build_drip(p)
	elif not want_drip and _drip.has(pid): _drop(_drip, pid)
	var want_burn := matter.is_burning(p)
	if want_burn and _burn.has(pid) and _burn[pid].def != p.def_id: _drop(_burn, pid)   # wreckage: a flame sized for the new shape
	if want_burn and not _burn.has(pid): _burn[pid] = _build_fire(p)
	elif not want_burn and _burn.has(pid): _drop(_burn, pid)

func _forget(p: Prop) -> void:
	_fix.erase(p.pid); _burn.erase(p.pid); _drip.erase(p.pid)

## A wet prop drips from its underside for as long as the WET flag is set (30 s after the last wash).
func _build_drip(p: Prop) -> Dictionary:
	var root := Node3D.new(); root.name = "Drips"
	p.add_child(root)
	var d := CPUParticles3D.new()
	var q := QuadMesh.new(); q.size = Vector2.ONE; q.material = SimFx.particle_material(SimFx.drop_texture(), false)
	d.mesh = q; d.amount = 6; d.lifetime = 0.8; d.randomness = 0.6; d.local_coords = false
	d.direction = Vector3.DOWN; d.spread = 6.0; d.initial_velocity_min = 0.0; d.initial_velocity_max = 0.3
	d.gravity = Vector3(0, -9.8, 0); d.scale_amount_min = 0.04; d.scale_amount_max = 0.07
	d.color_ramp = Fx._ramp([Color(0.75, 0.9, 1.0, 0.0), Color(0.75, 0.9, 1.0, 0.85), Color(0.7, 0.85, 1.0, 0.0)], [0.0, 0.15, 1.0])
	d.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	d.emission_box_extents = Vector3(maxf(p.size.x * 0.4, 0.02), 0.02, maxf(p.size.z * 0.4, 0.02))
	d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(d); d.position = Vector3(0, -p.size.y * 0.45, 0)
	d.emitting = false
	return {"root": root, "p": d}

func _drop(store: Dictionary, pid: int) -> void:
	var e: Dictionary = store.get(pid, {})
	store.erase(pid)
	if e.has("root") and is_instance_valid(e.root): e.root.queue_free()

func _material_flame(additive: bool) -> StandardMaterial3D:
	var cached: StandardMaterial3D = _flame_add if additive else _flame_mat
	if cached: return cached
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.vertex_color_use_as_albedo = true; m.albedo_texture = MatterFx.flame_texture()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive: m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.billboard_keep_scale = true; m.disable_receive_shadows = true
	m.particles_anim_h_frames = 1; m.particles_anim_v_frames = 1
	if additive: _flame_add = m
	else: _flame_mat = m
	return m

## The glow of a lit lamp or flame: a camera facing quad with a round falloff drawn in the shader (additive, no fog).
## Written as a shader because the tone mapper's white point is 6: a stock unshaded 1.0 would be nearly invisible.
func _material_halo() -> ShaderMaterial:
	if _halo_mat: return _halo_mat
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled, cull_disabled;
uniform vec4 tint : source_color = vec4(1.0);
uniform float strength = 5.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}
void fragment() {
	float d = clamp(1.0 - length(UV - vec2(0.5)) * 2.0, 0.0, 1.0);
	ALBEDO = tint.rgb * strength;
	ALPHA = d * d * d * tint.a;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	_halo_mat = m
	return m

## One flame: tongues of orange that fade to red (alpha blended, so they read by day), or blue (additive, gas) and, for
## big flames, a smaller pale core on top (additive).
func _flame_emitter(parent: Node3D, pos: Vector3, size: float, amount: int, box: Vector3, blue := false, life := 0.55, core := true) -> CPUParticles3D:
	var main := _tongues(parent, pos, size, amount, box, blue, life, false)
	if core and not blue and Quality.level() >= 1: main.set_meta("core", _tongues(parent, pos, size * 0.55, int(amount * 0.7), box * 0.5, false, life * 0.8, true))
	return main

func _tongues(parent: Node3D, pos: Vector3, size: float, amount: int, box: Vector3, blue: bool, life: float, core: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new(); q.size = Vector2(0.8, 1.0); q.material = _material_flame(blue or core)
	p.mesh = q; p.amount = maxi(3, int(amount * [0.5, 0.8, 1.0][Quality.level()])); p.lifetime = life; p.randomness = 0.6
	p.local_coords = false
	p.direction = Vector3.UP; p.spread = 9.0; p.initial_velocity_min = size / life * 0.7; p.initial_velocity_max = size / life * 1.3
	p.gravity = Vector3(0, size * 0.8, 0); p.damping_min = 0.0; p.damping_max = 0.3
	p.tangential_accel_min = -size * 2.0; p.tangential_accel_max = size * 2.0
	p.scale_amount_min = size * 0.75; p.scale_amount_max = size * 1.35
	p.scale_amount_curve = Fx._curve([Vector2(0, 0.5), Vector2(0.2, 1.0), Vector2(1, 0.12)])
	p.angle_min = -16.0; p.angle_max = 16.0; p.angular_velocity_min = -70.0; p.angular_velocity_max = 70.0
	if box != Vector3.ZERO:
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; p.emission_box_extents = box
	else:
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; p.emission_sphere_radius = size * 0.1
	if blue:
		p.color_ramp = Fx._ramp([Color(0.5, 0.75, 1.0, 0.0), Color(0.55, 0.78, 1.0, 0.95), Color(0.28, 0.45, 1.0, 0.6), Color(0.1, 0.15, 0.6, 0.0)], [0.0, 0.12, 0.55, 1.0])
	elif core:
		p.color_ramp = Fx._ramp([Color(1.0, 0.95, 0.75, 0.0), Color(1.0, 0.93, 0.6, 0.85), Color(1.0, 0.7, 0.25, 0.4), Color(1.0, 0.4, 0.1, 0.0)], [0.0, 0.12, 0.5, 1.0])
	else:
		p.color_ramp = Fx._ramp([Color(1.0, 0.75, 0.2, 0.0), Color(1.0, 0.52, 0.06, 1.0), Color(0.95, 0.24, 0.03, 0.95), Color(0.55, 0.08, 0.02, 0.0)], [0.0, 0.08, 0.5, 1.0])
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p); p.position = pos
	p.emitting = true
	return p

## The stream of a tap or hydrant: white-blue drops thrown along the fixture's `dir`, falling back with gravity. A hydrant (up) is
## launched fast enough to reach about `reach` metres, a sink (down) just runs.
func _jet(parent: Node3D, pos: Vector3, f: Dictionary) -> CPUParticles3D:
	var up: bool = (f.dir as Vector3).y > 0.0
	var p := CPUParticles3D.new()
	var q := QuadMesh.new(); q.size = Vector2.ONE; q.material = SimFx.particle_material(SimFx.drop_texture(), false)
	var speed: float = sqrt(2.0 * 9.8 * float(f.reach)) if up else 2.0
	p.mesh = q; p.amount = maxi(8, int((90 if up else 54) * [0.4, 0.7, 1.0][Quality.level()])); p.lifetime = 2.0 * speed / 9.8 if up else 0.55
	p.local_coords = false; p.randomness = 0.3
	p.direction = f.dir; p.spread = 7.0 if up else 3.0
	p.initial_velocity_min = speed * 0.92; p.initial_velocity_max = speed * 1.05
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.14 if up else 0.11; p.scale_amount_max = 0.24 if up else 0.17
	p.color_ramp = Fx._ramp([Color(0.8, 0.93, 1.0, 0.0), Color(0.78, 0.92, 1.0, 0.9), Color(0.6, 0.82, 1.0, 0.55), Color(0.6, 0.8, 1.0, 0.0)], [0.0, 0.08, 0.6, 1.0])
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p); p.position = pos
	p.emitting = true
	return p

func _halo(parent: Node3D, pos: Vector3, size: float, color: Color, alpha := 0.5) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new(); q.size = Vector2.ONE * size
	var m := _material_halo().duplicate() as ShaderMaterial
	m.set_shader_parameter("tint", Color(color.r, color.g, color.b, alpha))
	q.material = m
	mi.mesh = q; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi); mi.position = pos
	return mi

func _build_fixture(p: Prop, f: Dictionary) -> Dictionary:
	var root := Node3D.new(); root.name = "Lit"
	p.add_child(root)
	var pts: Array[Vector3] = []
	for a: Vector3 in f.at: pts.append(a * p.size)
	var e := {"def": p.def_id, "root": root, "particles": [], "halo": null, "pull": 0.0, "color": f.color, "energy": f.energy, "range": f.range,
		"pid": p.pid, "seed": float(p.pid) * 1.7, "kind": f.kind, "loop": f.kind == "burner" or float(f.size) >= 0.15, "base": Vector3.ZERO, "near": false}
	var centre := Vector3.ZERO
	for pt in pts: centre += pt
	if not pts.is_empty(): centre /= float(pts.size())
	e.base = centre
	match str(f.kind):
		"flame":
			for pt in pts:
				var fl := _flame_emitter(root, pt, f.size, 10 if f.size < 0.12 else 20, Vector3.ZERO)
				e.particles.append(fl)
				if fl.has_meta("core"): e.particles.append(fl.get_meta("core"))
		"burner":
			for pt in pts if float(f.size) > 0.0 else []:   # one ring of small blue tongues per burner
				var ring := _flame_emitter(root, pt + Vector3(0, 0.01, 0), 0.14, 24, Vector3.ZERO, true, 0.3)
				ring.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
				ring.emission_ring_axis = Vector3.UP; ring.emission_ring_height = 0.0
				ring.emission_ring_radius = float(f.size); ring.emission_ring_inner_radius = float(f.size) * 0.8
				e.particles.append(ring)
		"tap":
			if not pts.is_empty(): e.particles.append(_jet(root, pts[0], f))
	if f.halo > 0.0: e.halo = _halo(root, centre, f.halo, f.color, 0.5 if f.kind == "flame" else 0.9)   # a lamp shade has to read as lit in daylight too
	e.pull = 0.0 if f.kind == "flame" else clampf(maxf(p.size.x, p.size.z) * 0.5 + 0.1, 0.2, 0.8)   # clear of the shade or housing
	return e

func _build_fire(p: Prop) -> Dictionary:
	var root := Node3D.new(); root.name = "Burning"
	p.add_child(root)
	var len := p.size.length()
	var size := clampf(len * 0.3, 0.3, 1.2)
	var half := p.size * 0.5
	var box := Vector3(maxf(half.x * 0.75, 0.05), maxf(half.y * 0.35, 0.04), maxf(half.z * 0.75, 0.05))
	var e := {"root": root, "particles": [], "halo": null, "pull": 0.0, "color": Color(1.0, 0.55, 0.2), "energy": 1.4 + clampf(len, 0.0, 3.0) * 0.6,
		"range": 5.0 + clampf(len, 0.0, 4.0) * 1.5, "seed": float(p.pid) * 2.3, "kind": "fire", "def": p.def_id, "loop": true, "base": Vector3(0, half.y * 0.5, 0), "near": false}
	var glow := CPUParticles3D.new()
	var gq := QuadMesh.new(); gq.size = Vector2.ONE; gq.material = Fx._particle_mat(Fx.soft_texture(), true)
	glow.mesh = gq; glow.amount = maxi(3, int(7 * [0.5, 0.8, 1.0][Quality.level()])); glow.lifetime = 0.8; glow.local_coords = false; glow.randomness = 0.5
	glow.direction = Vector3.UP; glow.spread = 20.0; glow.initial_velocity_min = 0.3; glow.initial_velocity_max = 0.8
	glow.scale_amount_min = size * 1.1; glow.scale_amount_max = size * 1.8
	glow.color_ramp = Fx._ramp([Color(1.0, 0.5, 0.15, 0.0), Color(1.0, 0.5, 0.15, 0.28), Color(1.0, 0.3, 0.05, 0.0)], [0.0, 0.3, 1.0])
	glow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; glow.emission_box_extents = box
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(glow); glow.position = Vector3(0, half.y * 0.45, 0)
	glow.emitting = true
	e.particles.append(glow)
	var flames := _flame_emitter(root, Vector3(0, half.y * 0.45, 0), size, clampi(int(len * 12.0), 12, 36), box)
	e.particles.append(flames)
	if flames.has_meta("core"): e.particles.append(flames.get_meta("core"))
	var ramp := Fx._ramp([Color(0.15, 0.14, 0.14, 0.0), Color(0.18, 0.17, 0.17, 0.5), Color(0.3, 0.3, 0.3, 0.0)], [0.0, 0.2, 1.0])
	var smoke := CPUParticles3D.new()
	var q := QuadMesh.new(); q.size = Vector2.ONE; q.material = Fx._particle_mat(Fx.smoke_texture(), false)
	smoke.mesh = q; smoke.amount = maxi(3, int(5 * [0.4, 0.75, 1.0][Quality.level()])); smoke.lifetime = 2.2; smoke.local_coords = false
	smoke.direction = Vector3.UP; smoke.spread = 14.0; smoke.initial_velocity_min = 0.8; smoke.initial_velocity_max = 1.5; smoke.gravity = Vector3(0, 0.6, 0)
	smoke.scale_amount_min = size * 0.9; smoke.scale_amount_max = size * 1.5
	smoke.scale_amount_curve = Fx._curve([Vector2(0, 0.4), Vector2(1, 1.8)])
	smoke.color_ramp = ramp; smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; smoke.emission_box_extents = box
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(smoke); smoke.position = Vector3(0, half.y * 0.9, 0)
	smoke.emitting = true
	e.particles.append(smoke)
	e.halo = _halo(root, Vector3(0, half.y * 0.5, 0), size * 1.8, Color(1.0, 0.55, 0.2))
	return e

# --- per frame ------------------------------------------------------------------------------------------------------

func _process(dt: float) -> void:
	_clock += dt
	for l in _lights:
		if l.light_energy > 0.0: l.light_energy = float(l.get_meta("base", 1.0)) * _flicker(float(l.get_meta("seed", 0.0)))
	var cam := get_viewport().get_camera_3d()
	for store: Dictionary in [_fix, _burn]:
		for pid: int in store:
			var e: Dictionary = store[pid]
			if e.get("near", false) and e.halo != null and is_instance_valid(e.halo):
				var h := e.halo as MeshInstance3D
				h.scale = Vector3.ONE * (0.92 + 0.08 * _flicker(float(e.seed)))
				if float(e.pull) > 0.0 and cam != null:   # in front of the lamp housing, not inside it
					var root := e.root as Node3D
					var at := root.to_global(e.base)
					h.global_position = at + (cam.global_position - at).normalized() * float(e.pull)
	_t -= dt
	if _t > 0.0: return
	_t = 0.2
	_update()

func _flicker(seed_: float) -> float:
	var t := _clock * 9.0 + seed_
	return 1.0 + 0.09 * sin(t * 1.7) + 0.06 * sin(t * 3.1 + 1.3) + 0.04 * sin(t * 7.3 + 0.4)

func _update() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	var cp := cam.global_position
	var cands: Array = []
	for store: Dictionary in [_fix, _burn]:
		for pid: int in store:
			var e: Dictionary = store[pid]
			var root: Node3D = e.root
			if not is_instance_valid(root) or not root.is_inside_tree(): continue
			var pos := root.to_global(e.base)
			var d := pos.distance_to(cp)
			var near := d < FAR
			for pt: CPUParticles3D in e.particles:
				if is_instance_valid(pt) and pt.emitting != near: pt.emitting = near
			if e.halo != null and is_instance_valid(e.halo):
				(e.halo as MeshInstance3D).visible = near
				e.near = near
			if d < LIGHT_FAR and float(e.energy) > 0.0: cands.append([d * d / float(e.energy), pos, e])
	for pid: int in _drip:
		var de: Dictionary = _drip[pid]
		var dp: CPUParticles3D = de.p
		if is_instance_valid(dp): dp.emitting = (de.root as Node3D).global_position.distance_to(cp) < 24.0
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in _lights.size():
		var l := _lights[i]
		if i < cands.size():
			var e: Dictionary = cands[i][2]
			l.global_position = cands[i][1]
			l.light_color = e.color; l.omni_range = e.range
			var lum := float(e.energy) * matter.world.sim.electric.dim(int(e.get("pid", 0)))   # a brown-out dims a mains lamp
			l.set_meta("base", lum); l.set_meta("seed", float(e.seed))
			if l.light_energy == 0.0: l.light_energy = lum
		else:
			l.light_energy = 0.0
	# crackling fire loops for the nearest big flames
	var keep: Array[String] = []
	var n := 0
	for c: Array in cands:
		var e: Dictionary = c[2]
		if not e.loop or n >= MAX_LOOPS or sqrt(float(c[0]) * float(e.energy)) > LOOP_FAR: continue
		var key := "fire%d" % int(e.seed * 10.0)
		MatSound.loop(key, 0, "fire", c[1], 0.7 if e.kind != "burner" else 0.25)
		keep.append(key); n += 1
	for k in _loop_keys: if k not in keep: MatSound.stop_loop(k)
	_loop_keys = keep

# --- effects announced by the server ----------------------------------------------------------------------------------

func fx(kind: String, pos: Vector3, amount: float, mat: int, color: Color) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null and cam.global_position.distance_to(pos) > 80.0: return
	var parent: Node3D = matter.world
	match kind:
		"use":
			Sfx.play("toggle", pos)
			if amount > 0.5 and MatSound.family(mat) == "plastic": MatSound.play_named(MatSound.pick("ignite", 2), pos, 0.3, 1.4)
		"break": MatterFx.debris(parent, pos, mat, amount, color)
		"splash": MatterFx.splash(parent, pos, amount, mat)
		"ignite": MatterFx.ignite(parent, pos + Vector3.UP * 0.1, amount)
		"douse": MatterFx.steam(parent, pos, amount)
		"burnout": MatterFx.burnout(parent, pos, amount)
		"cooked": MatterFx.cooked(parent, pos)
		"fizz":
			MatterFx.steam(parent, pos, 0.2)
		"cut": MatSound.play("hit", mat, pos, 0.7, 2.0)
