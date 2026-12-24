class_name Prop
extends RigidBody3D
## OWNER B. One physics prop (or vehicle). On remote clients it is a frozen kinematic mirror.
## Colliders carry meta kind = "prop", ref = pid.
const PALETTE: Array[Color] = [
	Color("e53935"), Color("fb8c00"), Color("fdd835"), Color("7cb342"), Color("2e7d32"), Color("00acc1"), Color("1e88e5"), Color("3949ab"),
	Color("8e24aa"), Color("ec407a"), Color("6d4c41"), Color("ffffff"), Color("bdbdbd"), Color("616161"), Color("212121"), Color("f5deb3")]
const EXPLOSIVE := ["proto_barrel_c", "dungeon_keg", "dungeon_keg_decorated"]
const IMPACT_MIN := 2.0        ## speed lost in one step above which PropManager.prop_impact is emitted
const INTERP := 0.1            ## mirrors render this far behind the newest snapshot
const SHADER := """shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
instance uniform vec4 tint : source_color = vec4(0.0);
instance uniform vec4 glow : source_color = vec4(0.0);
void vertex() { VERTEX += NORMAL * 0.004 / max(length(MODEL_MATRIX[0].xyz), 0.001); }
void fragment() {
	vec3 c = tint.rgb; float a = tint.a;
	if (glow.a > 0.0) { c = mix(c, glow.rgb, glow.a); a = max(a, glow.a * 0.5); EMISSION = glow.rgb * glow.a * 0.5; }
	ALBEDO = c; ALPHA = a; ROUGHNESS = 0.7;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	if (glow.a > 0.0) { ALPHA = a * (0.25 + 0.75 * rim); EMISSION = glow.rgb * glow.a * (0.4 + 1.6 * rim); }
}"""
static var _phys := {}  ## material id -> PhysicsMaterial (friction and bounce from data/materials.json)
static var _overlay: ShaderMaterial
static var _force_sleep := -1.0

const FAST_SQ := 100.0      ## squared speed (10 m/s) above which a big prop is swept for collisions (continuous_cd)
var _ccd_base := false      ## small or light props, and vehicles: continuous_cd is decided once in _apply_def
var pid := 0            ## network id, > 0
var def_id := ""
var def := {}           ## Registry.prop(def_id)
var owner_peer := 0     ## 0 = map/server
var user_frozen := false  ## frozen by a tool
var tint := 0           ## 0 none, 1..16 = PALETTE[tint - 1]
var health := 100.0
var held_by := 0
var last_toucher := 0   ## peer to credit for kills caused by this prop
var grab_local := Vector3.ZERO  ## physgun grab point in local space (replicated for the beam)
var held_kind := ""
var mat := 0            ## material id (Materials), from the def id's name rules
var brittle := 0        ## 0-3 from the material: lowers hit points and the speed that breaks it
var ext_force := Vector3.ZERO  ## server: extra force in N applied every physics step while awake (buoyancy, wind, jets)
var size := Vector3.ONE
var max_health := 100.0
var breakable := true
var explosive := false
var mirror := false
var broken := false
var asleep := false     ## mirrors: exact pose received, snapshots older than pose_tick are ignored
var pose_tick := 0
var impact_grace := 0.25
var _highlight := 0
var _meshes: Array[MeshInstance3D] = []
var _visual: Node3D
var _prev_v := Vector3.ZERO
var _idle := 0.0
var _samples: Array = []  ## mirrors: [time, pos, quat]
var pred: HoldPredict     ## mirrors: the local holder predicts this prop (see tools_game/hold_predict.gd)
var snap_xf := Transform3D()  ## mirrors: pose interpolated from the snapshots
var _blend := Vector3.ZERO    ## mirrors: offset left over from the prediction, fades out after release
var _blend_t := 0.0
var ext_off := Vector3.ZERO   ## mirrors: welded to a prop this client holds: the same displacement as the held prop (see HoldPredict)
var _smooth := false          ## server body held by this (listen host) player: the visual is interpolated every rendered frame
var _xf_prev := Transform3D()
var _xf_cur := Transform3D()
const BLEND_T := 0.35
## --- how mirrors are drawn (POLISH item 83). SWITCH POINT for the optimisation stage: --------------------------------------------------
## render_rate_mirrors  true: PropManager._process poses every moving mirror in every drawn frame (the snapshots played INTERP behind, evaluated
##                      for the time of the frame), the physics tick only fills in when no frame came (a slow frame rate).
##                      false: the older way, the 60 Hz physics tick only (a 144 Hz screen then shows 2.4 frames of the same pose).
## mirror_far           mirrors farther than this from the camera (metres) are posed at the physics tick only.
## mirror_budget_us     microseconds one frame may spend posing; the rest waits for the physics tick.
## mirror_us, mirror_poses count the time and the number of poses (reset them to measure; tests and the overlay read them).
static var render_rate_mirrors := true
static var mirror_far := 120.0
static var mirror_budget_us := 3000
static var mirror_us := 0
static var mirror_poses := 0
static var mirror_loop_us := 0   ## the whole of PropManager._process (the poses and the walk over the list)
const MIRROR_GAP := 0.002      ## a pose younger than this (seconds) is current: the tick does not pose again
var _posed_t := 0.0
var _seg_t0 := 0.0          ## the snapshot segment being played, as a polynomial in f = (t - _seg_t0) / _seg_span (cached: a drawn frame is one cheap sum)
var _seg_t1 := -1.0         ## _seg_t1 < _seg_t0: nothing cached
var _seg_span := 1.0
var _c0 := Vector3.ZERO
var _c1 := Vector3.ZERO
var _c2 := Vector3.ZERO
var _c3 := Vector3.ZERO
var _qa := Quaternion.IDENTITY
var _qb := Quaternion.IDENTITY

func setup(p_pid: int, p_def_id: String, p_mirror: bool) -> void:
	pid = p_pid; def_id = p_def_id; def = Registry.prop(p_def_id); mirror = p_mirror
	name = "Prop%d" % pid
	set_meta("kind", "prop"); set_meta("ref", pid)
	collision_layer = Layers.PROPS
	collision_mask = Layers.WORLD | Layers.PROPS | Layers.PLAYERS
	can_sleep = true
	linear_damp = 0.05; angular_damp = 0.6
	set_process(false)
	_apply_def()
	if mirror:
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		freeze = true
		set_physics_process(false)
	else:
		contact_monitor = true; max_contacts_reported = 4   # prop_impact names what was hit

## Everything that depends on the definition: shapes, mass, material, hit points, visual. Used by setup and reshape.
func _apply_def() -> void:
	size = Registry.prop_size(def_id)
	for s: Shape3D in Registry.prop_shapes(def_id):
		var cs := CollisionShape3D.new(); cs.shape = s; add_child(cs)
	var m := clampf(float(def.get("mass", 10.0)), 0.5, 5000.0)
	mass = m
	mat = Materials.of_prop(def_id)
	brittle = Materials.brittle[mat]
	physics_material_override = _material_for(mat)
	continuous_cd = maxf(size.x, maxf(size.y, size.z)) < 0.8 or m < 8.0
	_ccd_base = continuous_cd or bool(def.get("vehicle", false))
	breakable = m < 700.0
	max_health = clampf(25.0 + m * 0.7, 30.0, 400.0) * Materials.hp_scale(brittle)
	health = max_health
	explosive = def_id in EXPLOSIVE
	if not Net.is_dedicated():
		_visual = Registry.prop_visual(def_id)
		add_child(_visual)
		_collect(_visual)

static func _material_for(mat_id: int) -> PhysicsMaterial:
	if not _phys.has(mat_id):
		var pm := PhysicsMaterial.new()
		pm.friction = Materials.friction[mat_id]; pm.bounce = Materials.bounce[mat_id]
		_phys[mat_id] = pm
	return _phys[mat_id]

## Server and mirrors: become another definition in place. The body keeps its pose, velocity, owner, tint, frozen
## state, welds and everything else keyed by the node; only shapes, mass, material, hit points and visual change.
func reshape(new_def_id: String) -> void:
	var smooth := _smooth
	smooth_visual(false)   # it keeps the old visual's offset
	for c in get_children():
		if c is CollisionShape3D: remove_child(c); c.queue_free()
	if _visual != null: remove_child(_visual); _visual.queue_free(); _visual = null
	_meshes.clear()
	def_id = new_def_id; def = Registry.prop(new_def_id)
	broken = false
	_apply_def()
	if not mirror and not freeze: sleeping = false
	apply_look()
	if smooth: smooth_visual(true)

func _collect(n: Node) -> void:
	if n is MeshInstance3D: _meshes.append(n)
	for c in n.get_children(): _collect(c)

## What this body touched last step: a Prop, a block chunk body, a player proxy (meta kind, ref), or null.
func _impact_other() -> Node:
	if not contact_monitor: return null
	for b in get_colliding_bodies():
		if b != self: return b
	return null

func radius() -> float: return size.length() * 0.5

func tint_color() -> Color:
	return PALETTE[tint - 1] if tint > 0 else Color(0, 0, 0, 0)

## Tint and highlight are per-instance shader parameters on one shared overlay material.
func apply_look() -> void:
	if _meshes.is_empty(): return
	if _overlay == null:
		var sh := Shader.new(); sh.code = SHADER
		_overlay = ShaderMaterial.new(); _overlay.shader = sh
	var on := tint > 0 or _highlight > 0
	var tc := tint_color(); tc.a = 0.72 if tint > 0 else 0.0
	var gc: Color = Palette.highlight(_highlight)
	for m in _meshes:
		m.material_overlay = _overlay if on else null
		if on:
			m.set_instance_shader_parameter("tint", tc)
			m.set_instance_shader_parameter("glow", gc)

func set_tint(i: int) -> void:
	tint = clampi(i, 0, PALETTE.size()); apply_look()

## 0 none, 1 held, 2 selected, 3 hover
func set_highlight(i: int) -> void:
	if i == _highlight: return
	_highlight = i; apply_look()

func highlight() -> int: return _highlight

## Server: freeze or release the body. Frozen bodies are static until a tool unfreezes them.
func set_frozen_state(on: bool) -> void:
	user_frozen = on
	if on:
		freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		freeze = true
	else:
		freeze = false
		sleeping = false
		impact_grace = 0.3

# --- mirrors -------------------------------------------------------------------
## t: time on the local clock at which the server sent this state (see PropManager._snap_time)
func push_sample(pos: Vector3, quat: Quaternion, t: float) -> void:
	if not _samples.is_empty() and t <= _samples[_samples.size() - 1][0]: t = _samples[_samples.size() - 1][0] + 0.001
	_samples.append([t, pos, quat])
	_seg_t1 = -1.0   # the neighbours of the cached segment changed
	if _samples.size() > 8: _samples.pop_front()
	if pred != null: pred.on_sample(t, pos, quat)
	set_physics_process(true)
	var m := get_parent() as PropManager
	if m != null: m.live[pid] = self

func teleport_to(xf: Transform3D) -> void:
	_samples.clear(); _seg_t1 = -1.0
	snap_xf = xf
	global_transform = xf

static func _hermite(a: Vector3, b: Vector3, ma: Vector3, mb: Vector3, f: float, span: float) -> Vector3:
	var f2 := f * f; var f3 := f2 * f
	return a * (2.0 * f3 - 3.0 * f2 + 1.0) + ma * span * (f3 - 2.0 * f2 + f) + b * (-2.0 * f3 + 3.0 * f2) + mb * span * (f3 - f2)

## Poses this mirror for the local time `now` (seconds): the snapshots are played INTERP behind. False = nothing moves any more, stop calling.
func mirror_pose(now: float) -> bool:
	var t0 := Time.get_ticks_usec()
	var keep := true
	var rt := now - INTERP
	if rt >= _seg_t0 and rt < _seg_t1:   # inside the cached segment: three multiplications and a slerp
		var f := (rt - _seg_t0) / _seg_span
		snap_xf = Transform3D(Basis(_qa.slerp(_qb, f)), ((_c3 * f + _c2) * f + _c1) * f + _c0)
		if pred == null: _apply_pose()
		_posed_t = now
		mirror_us += Time.get_ticks_usec() - t0; mirror_poses += 1
		return true
	var n := _samples.size()
	if n == 0: return false
	var i := 0
	while i < n - 2 and _samples[i + 1][0] <= rt: i += 1
	if i > 1: _samples = _samples.slice(i - 1); i = 1; n = _samples.size()
	var a: Array = _samples[i]
	var pos: Vector3 = a[1]; var q: Quaternion = a[2]
	if n >= i + 2 and rt > a[0]:
		var b: Array = _samples[i + 1]
		var span := maxf(b[0] - a[0], 0.001)
		var f := clampf((rt - a[0]) / span, 0.0, 1.0)
		var ma: Vector3 = (b[1] - a[1]) / span
		var mb := ma
		if i > 0: ma = (b[1] - _samples[i - 1][1]) / maxf(b[0] - _samples[i - 1][0], 0.001)
		if n >= i + 3: mb = (_samples[i + 2][1] - a[1]) / maxf(_samples[i + 2][0] - a[0], 0.001)
		pos = _hermite(a[1], b[1], ma, mb, f, span)
		q = a[2].slerp(b[2], f)
		if rt <= b[0] and span > 0.0011:   # keep the segment: p(f) = a (2f3 - 3f2 + 1) + ma span (f3 - 2f2 + f) + b (3f2 - 2f3) + mb span (f3 - f2)
			var va: Vector3 = a[1]; var vb: Vector3 = b[1]; var sa := ma * span; var sb := mb * span
			_c0 = va; _c1 = sa; _c2 = (vb - va) * 3.0 - sa * 2.0 - sb; _c3 = (va - vb) * 2.0 + sa + sb
			_qa = a[2]; _qb = b[2]; _seg_t0 = a[0]; _seg_t1 = b[0]; _seg_span = span
		if rt > b[0] and n == i + 2:   # starved: carry on a little with the last velocity
			var v: Vector3 = (b[1] - a[1]) / span
			pos = b[1] + v * minf(rt - b[0], 0.1) if v.length() < 40.0 else b[1]
			q = b[2]
			if rt - b[0] > 0.3: keep = false
	elif n == i + 1 and rt - a[0] > 0.3: keep = false
	snap_xf = Transform3D(Basis(q), pos)
	if pred == null: _apply_pose()
	_posed_t = now
	mirror_us += Time.get_ticks_usec() - t0; mirror_poses += 1
	return keep

## Nothing to play: leave the manager's list and the physics tick.
func stop_mirror() -> void:
	set_physics_process(false)
	var m := get_parent() as PropManager
	if m != null: m.live.erase(pid)

func _apply_pose() -> void:
	var off := Vector3.ZERO
	if _blend_t > 0.0:
		var k := _blend_t / BLEND_T
		off = _blend * (k * k * (3.0 - 2.0 * k))
	global_transform = Transform3D(snap_xf.basis, snap_xf.origin + off + ext_off)

## Mirrors, every rendered frame: the predicted pose while this client holds the prop, then the fade back to the snapshots.
func _process(dt: float) -> void:
	if _smooth:
		var f := 0.5 + Engine.get_physics_interpolation_fraction()   # half a tick of lead so the visual does not trail the body
		var xf := Transform3D(_xf_prev.basis.slerp(_xf_cur.basis, f), _xf_prev.origin.lerp(_xf_cur.origin, f))
		if _visual != null: _visual.global_transform = xf * _visual_local
		if _pivot != null: _pivot.global_transform = xf
		return
	if pred != null:
		global_transform = pred.step(dt, snap_xf)
	elif _blend_t > 0.0:
		_blend_t = maxf(_blend_t - dt, 0.0)
		_apply_pose()
		if _blend_t <= 0.0: set_process(false)
	else: set_process(false)

var _visual_local := Transform3D.IDENTITY
var _pivot: Node3D   ## shown_parent()

## The host sees the real bodies: a moving one is shown interpolated between two physics ticks (the same switch as the mirrors, render_rate_mirrors), so a
## crate that flies at 144 frames a second moves in every frame. The body itself, its collision and everything that reads global_transform stay at the tick;
## smooth_visual() only moves the picture. Not for a body the host holds (the hold code smooths that one) and not on a dedicated server (no picture).
func _auto_smooth() -> void:
	if not render_rate_mirrors or _visual == null or held_by == Net.my_id(): return
	var moving := linear_velocity.length_squared() > 0.04 or angular_velocity.length_squared() > 0.16
	if moving != _smooth: smooth_visual(moving)

## Server bodies only: show the prop interpolated between physics ticks while the local player holds it.
func smooth_visual(on: bool) -> void:
	if _visual == null or mirror or on == _smooth: return
	_smooth = on
	if on:
		process_priority = -90   # before the nodes that read shown_xf() in the same frame (a rider, a seat)
		_visual_local = _visual.transform
		_xf_prev = global_transform; _xf_cur = global_transform
	else:
		_visual.transform = _visual_local
		if _pivot != null: _pivot.transform = Transform3D.IDENTITY
	set_process(on)

## Where the prop is drawn (the interpolated visual while smoothing, else the body).
func shown_xf() -> Transform3D:
	return _visual.global_transform * _visual_local.affine_inverse() if _smooth and _visual != null else global_transform

## A node to hang things on that are part of the prop's picture (lamps, wheels, flames): it sits at the body (so local positions are the body's) and follows the drawn
## pose while the host shows the body interpolated. A plain child of the prop would follow the physics tick, up to 0.3 m behind at 20 m/s.
func shown_parent() -> Node3D:
	if _pivot == null:
		_pivot = Node3D.new(); _pivot.name = "Shown"; add_child(_pivot)
	return _pivot

## True while the picture is drawn off the body (the host's moving props); things that follow the body should then use shown_xf().
func is_smoothed() -> bool: return _smooth and _visual != null

func begin_pred(p: HoldPredict) -> void:
	pred = p; _blend_t = 0.0
	set_process(true)

## A prop welded to the one this client holds: draw it moved by the same displacement as the held prop.
func follow_held(off: Vector3) -> void:
	if not mirror: return
	global_position += off - ext_off
	ext_off = off

## The holder let go (or the weld went): slide back from the displaced pose to the snapshots.
func end_follow() -> void:
	if ext_off == Vector3.ZERO: return
	_blend = ext_off; ext_off = Vector3.ZERO
	_blend_t = BLEND_T if _blend.length() > 0.01 else 0.0
	set_process(_blend_t > 0.0)

## The holder let go: keep the displayed pose and slide back to the server's pose instead of jumping.
func end_pred() -> void:
	if pred == null: return
	pred.finish()
	pred = null
	_blend = global_position - snap_xf.origin
	_blend_t = BLEND_T if _blend.length() > 0.01 else 0.0
	set_process(_blend_t > 0.0)

# --- server simulation ---------------------------------------------------------
func _physics_process(dt: float) -> void:
	if mirror:
		var now := Time.get_ticks_usec() * 0.000001
		if render_rate_mirrors and now - _posed_t < MIRROR_GAP: return   # a drawn frame posed it a moment ago
		if not mirror_pose(now): stop_mirror()
		return
	if _smooth: _xf_prev = _xf_cur; _xf_cur = global_transform
	if freeze or sleeping:
		_prev_v = Vector3.ZERO; _idle = 0.0
		if _smooth and held_by != Net.my_id(): smooth_visual(false)   # at rest: the body itself is shown again
		return
	_auto_smooth()
	if ext_force != Vector3.ZERO: apply_central_force(ext_force)
	var v := linear_velocity
	if not _ccd_base:   # big props are too costly to sweep all the time, but a crate that falls 14 m (24 m/s, 0.4 m a step) went through the ground
		var fast := v.length_squared() > FAST_SQ
		if fast != continuous_cd: continuous_cd = fast
	if impact_grace > 0.0: impact_grace -= dt
	elif held_by == 0:
		var lost := (_prev_v - v).length()
		if lost > IMPACT_MIN and v.length() < _prev_v.length() * 0.95:
			var mgr := get_parent() as PropManager
			if mgr:
				mgr.prop_impact.emit(self, lost, _impact_other())
				var limit := Materials.break_dv(brittle)
				if breakable and lost > limit: mgr.damage(self, (lost - limit) * 2.8, last_toucher)
	_prev_v = v
	if held_by == 0 and v.length_squared() < 0.0025 and angular_velocity.length_squared() < 0.01:
		_idle += dt
		if _force_sleep < 0.0: _force_sleep = float(Config.sv("force_sleep", 30.0))
		if _idle > _force_sleep: sleeping = true; _idle = 0.0
	else:
		_idle = 0.0
