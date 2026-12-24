class_name NpcView
extends Node3D
## OWNER N, looks by C2. Client-side look of one npc: an undead built from the Quaternius human body (UndeadBuild), interpolated between snapshots.
## The three levels of detail are three shared meshes (near under 12 m, mid under 35 m, far beyond: under 900 triangles) swapped on one skeleton; the
## animation is stepped by hand and slower the farther away it is (see step()); nothing here allocates per frame. The playback speed of walking and running
## clips follows the speed the npc really moves at, so the feet do not slide on the ground.
const STATE_ANIMS := ["idle", "walk", "run", "windup", "attack", "hit", "break"]
const INTERP := 0.1
const NEAR2 := 144.0       ## squared distances of the detail levels (12 m, 35 m) and their hysteresis
const MID2 := 1225.0
const HYST := 1.21

var nid := 0
var kind := ""
var data := {}
var state := 0
var dead := false
var variant := 0
var detail := -1
var _char: Node3D
var _body: MeshInstance3D
var _ap: AnimationPlayer
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _k := 1.0
var _yaw := 0.0
var _yaw_to := 0.0
var _anim := ""
var _accum := 0.0
var _die_t := 0.0
var _speed := 1.0
var _scale := 1.0
var _mps := 0.0              ## measured speed of the npc (m/s), smoothed
var _vy := 0.0               ## measured vertical speed
var _since_push := 0.0
var _rising := false
var _hit_end := false
var _climbing := false
var _clip_speed := {}        ## clip -> speed meta (m/s at model scale 1)
var _clip_rise := 0.0
var _clip_len := {}

func setup(id: int, k: String, pos: Vector3, yaw: float, rise := false) -> void:
	NSfx.install_exit_hook()
	nid = id; kind = k; data = NpcKinds.data(k)
	name = "Npc%d" % id
	variant = UndeadBuild.variant_of(k, id)
	_from = pos; _to = pos; _yaw = yaw; _yaw_to = yaw
	position = pos; rotation.y = yaw
	var d := _wanted_detail(_dist2(), -1)
	_make(d)
	_ap = AnimationPlayer.new(); _ap.name = "AnimationPlayer"
	_char.add_child(_ap)
	var lib := UndeadBuild.library(UndeadBuild.sex_of(k, variant))
	_ap.add_animation_library("", lib)
	_ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for a in lib.get_animation_list():
		if String(a).begins_with(k + "_"):
			var an := lib.get_animation(a)
			_clip_speed[a] = float(an.get_meta("speed", 0.0))
			_clip_len[a] = an.length
	_scale = _char.scale.y
	_clip_rise = float(_ap.get_animation("climber_climb").get_meta("rise", 1.0)) if _ap.has_animation("climber_climb") else 1.0
	if rise and _ap.has_animation(k + "_rise"):
		_rising = true
		_play("rise", 0.0)
	else:
		_play("idle", 0.0)
		_ap.seek(randf() * 1.2, true)

func _dist2() -> float:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return global_position.distance_squared_to(cam.global_position) if cam != null else 400.0

static func _wanted_detail(d2: float, cur: int) -> int:
	var h := 1.0 if cur < 0 else HYST
	if cur == 0: return 0 if d2 < NEAR2 * h else (1 if d2 < MID2 else 2)
	if cur == 1: return 0 if d2 < NEAR2 / HYST else (1 if d2 < MID2 * h else 2)
	if cur == 2: return 0 if d2 < NEAR2 / HYST else (1 if d2 < MID2 / HYST else 2)
	return 0 if d2 < NEAR2 else (1 if d2 < MID2 else 2)

func _make(d: int) -> void:
	detail = d
	_char = UndeadBuild.instance(kind, variant, d)
	_char.name = "Character"
	add_child(_char)
	_body = UndeadBuild.body_mesh(_char)

## Swaps the mesh (and nothing else) for another level of detail.
func set_detail(d: int) -> void:
	if d == detail or _body == null: return
	detail = d
	var tpl := UndeadBuild.template(kind, variant, d)
	var src := UndeadBuild.body_mesh(tpl)
	_body.mesh = src.mesh
	_body.set_blend_shape_value(0, src.get_blend_shape_value(0))

func push(pos: Vector3, yaw: float, st: int) -> void:
	var dt := maxf(_since_push, 0.016)
	if _since_push < 0.6:
		var dv := pos - _to
		var h := Vector2(dv.x, dv.z).length() / dt
		_mps = lerpf(_mps, h, 0.5)
		_vy = lerpf(_vy, dv.y / dt, 0.5)
	else:
		_mps = 0.0; _vy = 0.0
	_since_push = 0.0
	_from = position; _to = pos; _k = 0.0
	_yaw_to = yaw
	if st != state:
		state = st
		if not dead and not _rising: _enter(st)

func _enter(st: int) -> void:
	_hit_end = false
	match st:
		0: _play("idle")
		1: _play("walk")
		2: _play("run")
		3: _play("windup"); _speed = clampf(0.5 / maxf(float(data.windup), 0.2), 0.5, 1.6)
		4: _play("attack"); _speed = 1.0
		5: _play("hit"); _speed = 1.0; _hit_end = true
		6: _play("attack"); _speed = 1.0
	if st != 3 and st != 4 and st != 6 and st != 5: _speed = 1.0

func _play(a: String, blend := 0.12) -> void:
	var nm := "%s_%s" % [kind, a]
	if nm == _anim or not _ap.has_animation(nm): return
	_anim = nm
	_ap.play(nm, blend)

func die(dir: Vector3) -> void:
	dead = true; _die_t = 3.0
	state = -1; _rising = false
	_play("death", 0.1)
	_speed = 1.0
	if dir.length() > 0.1: _yaw_to = atan2(-dir.x, -dir.z)

## Called every frame by NpcManager: `lod` is how many frames to skip between animation updates, `d2` the squared distance to the camera.
func step(dt: float, frame: int, lod: int, d2 := -1.0) -> bool:
	_since_push += dt
	if _k < 1.0:
		_k = minf(_k + dt / INTERP, 1.0)
		position = _from.lerp(_to, _k)
	rotation.y = lerp_angle(rotation.y, _yaw_to, minf(dt * 12.0, 1.0))
	if d2 >= 0.0:
		var want := _wanted_detail(d2, detail)
		if want != detail: set_detail(want)
	_accum += dt
	if lod > 0 and (frame + nid) % lod != 0: return false
	_pace()
	_ap.speed_scale = _speed
	_ap.advance(_accum); _accum = 0.0
	if not dead:
		if _rising and not _ap.is_playing():
			_rising = false; _anim = ""
			_enter(state)
		elif _hit_end and state == 5 and not _ap.is_playing():
			_hit_end = false; _play("idle", 0.1)
		elif state == 6 and _anim.ends_with("_attack") and not _ap.is_playing():
			_anim = ""; _play("attack", 0.05)
	else:
		_die_t -= dt * maxf(lod, 1)
		if _die_t < 1.0: _char.position.y = -(1.0 - _die_t) * 0.9
		if _die_t <= 0.0: return true
	return false

## Playback speed of the gait follows the real speed.
func _pace() -> void:
	if dead or _rising: return
	if _since_push > 0.6: _mps = 0.0; _vy = 0.0
	if kind == "climber" and _vy > 1.0 and (state == 1 or state == 2):
		if not _climbing:
			_climbing = true; _play("climb", 0.1)
		_speed = clampf(_vy * float(_clip_len.get("climber_climb", 0.67)) / (_clip_rise * _scale), 0.6, 2.4)
		return
	if _climbing:
		_climbing = false; _anim = ""; _enter(state)
	if state == 1 or state == 2:
		var cs: float = _clip_speed.get(_anim, 0.0)
		if cs > 0.1:
			var want := maxf(_mps, 0.15) / (cs * _scale)
			_speed = clampf(want, 0.55, 1.9)
