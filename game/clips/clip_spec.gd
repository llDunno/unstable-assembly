class_name ClipSpec
extends RefCounted
## OWNER H. The edit decisions of one clip (trim, camera, slow motion, caption, format) and the maths that turn them
## into a clip time and a camera for every output frame. Plain Dictionaries so they can be saved as JSON.
const ASPECTS := {"16:9": Vector2i(16, 9), "9:16": Vector2i(9, 16)}
## id -> [label, aspect, width, height, video Mbit/s]
const PRESETS := {
	"discord": ["Discord (720p)", "16:9", 1280, 720, 4.0],
	"hd": ["HD (1080p)", "16:9", 1920, 1080, 8.0],
	"vertical": ["Vertical (1080x1920)", "9:16", 1080, 1920, 8.0],
	"small": ["Small (480p)", "16:9", 854, 480, 2.0],
	"vertical_small": ["Vertical small (720x1280)", "9:16", 720, 1280, 4.0],
}
const CAMERAS := ["mine", "follow_player", "follow_prop", "orbit", "free"]
const CAMERA_LABELS := {"mine": "My view", "follow_player": "Follow a player", "follow_prop": "Follow a prop", "orbit": "Orbit a point", "free": "Free camera"}
const MAX_KEYS := 4
const CAPTION_MAX := 80

static func default(data: ReplayData) -> Dictionary:
	var t_in: float = float(data.meta.get("t_in", data.t_start()))
	var t_out: float = float(data.meta.get("t_out", data.t_end()))
	return {"v": 1, "in": t_in, "out": t_out, "preset": "discord", "aspect": "16:9", "width": 1280, "height": 720, "mbit": 4.0,
		"camera": "mine", "target": 0, "orbit": {"center": [0.0, 0.0, 0.0], "radius": 9.0, "height": 3.5, "speed": 18.0, "auto": true},
		"keys": [], "slow": {"on": false, "t0": 0.0, "t1": 0.0, "factor": 0.5},
		"caption": "", "caption_pos": "bottom", "watermark": true, "hide_names": bool(data.meta.get("hide_default", false)),
		"killfeed": true, "fps": 30}

static func apply_preset(spec: Dictionary, id: String) -> void:
	var p: Array = PRESETS.get(id, PRESETS.discord)
	spec.preset = id; spec.aspect = p[1]; spec.width = p[2]; spec.height = p[3]; spec.mbit = p[4]

static func normalise(spec: Dictionary, data: ReplayData) -> Dictionary:
	var s := default(data).merged(spec, true)
	var lo := data.t_start(); var hi := data.t_end()
	s["in"] = clampf(float(s["in"]), lo, hi)
	s["out"] = clampf(float(s["out"]), float(s["in"]) + 0.5, maxf(hi, float(s["in"]) + 0.5))
	if float(s["out"]) - float(s["in"]) > ReplayMsg.MAX_CLIP: s["out"] = float(s["in"]) + ReplayMsg.MAX_CLIP
	s["caption"] = str(s["caption"]).substr(0, CAPTION_MAX)
	var sl: Dictionary = s["slow"]
	sl["t0"] = clampf(float(sl["t0"]), float(s["in"]), float(s["out"])); sl["t1"] = clampf(float(sl["t1"]), sl["t0"], float(s["out"]))
	sl["factor"] = 0.25 if float(sl["factor"]) < 0.4 else 0.5
	if float(sl["t1"]) - float(sl["t0"]) < 0.1: sl["on"] = false
	var keys: Array = s["keys"]
	if keys.size() > MAX_KEYS: keys.resize(MAX_KEYS)
	return s

static func size(spec: Dictionary) -> Vector2i: return Vector2i(int(spec.width), int(spec.height))

## Output length in seconds.
static func out_duration(spec: Dictionary) -> float:
	var d := float(spec["out"]) - float(spec["in"])
	var sl: Dictionary = spec["slow"]
	if sl.on: d += (float(sl.t1) - float(sl.t0)) * (1.0 / float(sl.factor) - 1.0)
	return d

## Clip time (recorder clock) shown at output time s.
static func clip_time(spec: Dictionary, s: float) -> float:
	var t_in := float(spec["in"])
	var sl: Dictionary = spec["slow"]
	if not sl.on: return minf(t_in + s, float(spec["out"]))
	var a := float(sl.t0) - t_in
	var f := float(sl.factor)
	var len_slow := (float(sl.t1) - float(sl.t0)) / f
	if s <= a: return t_in + s
	if s <= a + len_slow: return float(sl.t0) + (s - a) * f
	return minf(float(sl.t1) + (s - a - len_slow), float(spec["out"]))

## Output time at which clip time t is shown (inverse of clip_time).
static func out_time(spec: Dictionary, t: float) -> float:
	var t_in := float(spec["in"])
	var sl: Dictionary = spec["slow"]
	if not sl.on or t <= float(sl.t0): return t - t_in
	var f := float(sl.factor)
	var a := float(sl.t0) - t_in
	if t <= float(sl.t1): return a + (t - float(sl.t0)) / f
	return a + (float(sl.t1) - float(sl.t0)) / f + (t - float(sl.t1))

# --- cameras -----------------------------------------------------------------------------------------------------
## Stateful camera: keeps its own smoothing between frames.
class Rig extends RefCounted:
	var yaw := 0.0
	var primed := false
	var last_xf := Transform3D.IDENTITY

	## Returns {xf, fov}. `t` is clip time; the stage has already advanced to it.
	func evaluate(spec: Dictionary, stage: ReplayStage, t: float, dt: float) -> Dictionary:
		var mode: String = spec.camera
		var rec := stage.recorded_camera()
		var fov := float(rec.get("fov", 80.0))
		var xf: Transform3D = rec.get("xf", Transform3D(Basis(), Vector3(64, 30, 64)))
		var rel := t - float(spec["in"])
		stage.set_first_person(false)
		match mode:
			"mine":
				if rec.is_empty(): xf = last_xf if primed else xf
				var head := stage.player_pos(stage.me) + Vector3.UP * 1.6
				stage.set_first_person(xf.origin.distance_to(head) < 0.9)
			"follow_player":
				var id := int(spec.target) if spec.target != 0 and stage.avatar_of(int(spec.target)) != null else stage.me
				var av := stage.avatar_of(id)
				if av != null:
					var p := av.position + Vector3.UP * 1.3
					var want := av.rotation.y
					yaw = want if not primed else lerp_angle(yaw, want, minf(1.0, dt * 3.0))
					var back := Basis(Vector3.UP, yaw) * Vector3(0.0, 0.0, 1.0)
					xf = _look(p + back * 4.6 + Vector3.UP * 1.1, p)
					fov = 72.0
			"follow_prop":
				var pid := int(spec.target)
				var c := stage.prop_pos(pid)
				if c != Vector3.ZERO:
					var r := 4.0 + 1.5 * _prop_radius(stage, pid)
					var a := rel * 0.25 + 0.6
					xf = _look(c + Vector3(sin(a) * r, 1.8 + r * 0.25, cos(a) * r), c)
					fov = 70.0
			"orbit":
				var o: Dictionary = spec.orbit
				var c := Vector3(o.center[0], o.center[1], o.center[2])
				var a := deg_to_rad(float(o.speed)) * rel + 0.8
				xf = _look(c + Vector3(sin(a), 0.0, cos(a)) * float(o.radius) + Vector3.UP * float(o.height), c + Vector3.UP * 1.0)
				fov = 65.0
			"free":
				var keys: Array = spec.keys
				if not keys.is_empty(): xf = _free(keys, rel); fov = _free_fov(keys, rel)
		primed = true
		last_xf = xf
		return {"xf": xf, "fov": fov}

	static func _prop_radius(stage: ReplayStage, pid: int) -> float:
		var p: Prop = stage._props.get(pid)
		return p.radius() if p != null else 1.0

	static func _look(from: Vector3, at: Vector3) -> Transform3D:
		if from.distance_squared_to(at) < 0.0001: return Transform3D(Basis(), from)
		return Transform3D(Basis.looking_at((at - from).normalized(), Vector3.UP), from)

	## keys: [{t, pos [x,y,z], yaw, pitch, fov}] sorted by t (seconds after the start of the trimmed clip).
	static func _free(keys: Array, rel: float) -> Transform3D:
		var pair := _pair(keys, rel)
		var a: Dictionary = pair[0]; var b: Dictionary = pair[1]; var k: float = pair[2]
		var pa := Vector3(a.pos[0], a.pos[1], a.pos[2]); var pb := Vector3(b.pos[0], b.pos[1], b.pos[2])
		var yaw_ := lerp_angle(float(a.yaw), float(b.yaw), k); var pit := lerpf(float(a.pitch), float(b.pitch), k)
		return Transform3D(Basis.from_euler(Vector3(pit, yaw_, 0.0)), pa.lerp(pb, k))

	static func _free_fov(keys: Array, rel: float) -> float:
		var pair := _pair(keys, rel)
		return lerpf(float(pair[0].fov), float(pair[1].fov), float(pair[2]))

	static func _pair(keys: Array, rel: float) -> Array:
		if keys.size() == 1 or rel <= float(keys[0].t): return [keys[0], keys[0], 0.0]
		for i in keys.size() - 1:
			if rel <= float(keys[i + 1].t):
				var k := clampf((rel - float(keys[i].t)) / maxf(float(keys[i + 1].t) - float(keys[i].t), 0.001), 0.0, 1.0)
				return [keys[i], keys[i + 1], k * k * (3.0 - 2.0 * k)]
		return [keys.back(), keys.back(), 0.0]

## Camera node settings for the output aspect: horizontal field of view for portrait, vertical for landscape.
static func apply_camera(cam: Camera3D, fov_v: float, size_: Vector2i) -> void:
	if size_.x >= size_.y:
		cam.keep_aspect = Camera3D.KEEP_HEIGHT; cam.fov = clampf(fov_v, 30.0, 110.0)
	else:
		cam.keep_aspect = Camera3D.KEEP_WIDTH
		var h := rad_to_deg(2.0 * atan(tan(deg_to_rad(clampf(fov_v, 30.0, 110.0)) * 0.5) * 16.0 / 9.0))
		cam.fov = clampf(h * 0.78, 60.0, 100.0)
