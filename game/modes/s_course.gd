class_name SCourse
extends RefCounted
## OWNER S. A surf course: stages, each with a start pad, a gate, optional checkpoints, a kill floor and pieces (ramps and
## boxes). Pure data, safe to build from a network message or a shared code (from_dict clamps everything). The mover
## and the run simulation use only brushes() and the zone tests; visuals live in SCourseView.
const MAX_STAGES := 12
const MAX_PIECES := 220
const MAX_CPS := 4
const MAX_STRIP_PTS := 82
const RAMP_LEN := Vector2(2.0, 16.0)
const RAMP_W := Vector2(2.0, 14.0)
const RAMP_ANGLE := Vector2(35.0, 62.0)
const GRID := 0.25
const START_CAP := 9.0

var name := "Course"
var vmax := 45.0
var accent := Color(0.3, 0.8, 1.0)
var stages: Array[Dictionary] = []
var _spaces: Array[SSpace] = []
var _kin := -1.0

# --- piece constructors (used by the maps, the turtle and the editor) --------------
## Ramp: `p` is the middle of the up-slope edge of the surface, `yaw` the travel heading, `roll` the tilt of the surface
## about the travel axis (positive = right edge high), `pitch` how steeply the travel axis descends.
static func ramp(p: Vector3, yaw: float, length: float, width: float, roll: float, pitch: float, thick := 1.0) -> Dictionary:
	return {"t": "r", "p": p, "yaw": yaw, "len": length, "w": width, "roll": roll, "pitch": pitch, "th": thick}

## Strip: a ribbon of surface through cross sections, `pts` = low edge, high edge, low edge, high edge ... (at least two
## sections). Neighbouring strips that share section points have no seam between them.
static func strip(pts: PackedVector3Array, thick := 1.0) -> Dictionary:
	return {"t": "s", "pts": pts, "th": thick}

static func box(centre: Vector3, size: Vector3, yaw := 0.0) -> Dictionary:
	return {"t": "b", "p": centre, "sz": size, "yaw": yaw}

## The piece `pc` with the motion `mv` (see SMotion). The piece stays as drawn at clock 0.
static func moving(pc: Dictionary, mv: Dictionary) -> Dictionary:
	var m := SMotion.clean(mv, pc.t, (pc.pts as PackedVector3Array).size() / 2 if pc.t == "s" else 2)
	if not m.is_empty(): pc["mv"] = m
	return pc

static func new_stage(start: Vector3, yaw: float, gate: Vector3, gate_size: Vector3, kill_y: float, gate_yaw := 0.0) -> Dictionary:
	return {"start": {"p": start, "yaw": yaw, "sz": Vector2(10, 10)}, "gate": {"p": gate, "sz": gate_size, "yaw": gate_yaw}, "path": PackedVector3Array(), "pside": PackedFloat32Array(), "bot_target": 1.6,
		"kill": kill_y, "cps": [], "pieces": []}

## Orientation of a ramp piece: x across, y out of the surface, -z along the travel direction.
static func ramp_basis(d: Dictionary) -> Basis:
	return Basis.from_euler(Vector3(-deg_to_rad(d.pitch), d.yaw, deg_to_rad(d.roll)), EULER_ORDER_YXZ)

## [centre, basis, half] of the solid of a piece.
static func piece_solid(d: Dictionary) -> Array:
	if d.t == "r":
		var b := ramp_basis(d)
		return [d.p + b * Vector3(0.0, -d.th * 0.5, -d.len * 0.5), b, Vector3(d.w * 0.5, d.th * 0.5, d.len * 0.5)]
	return [d.p, Basis(Vector3.UP, d.yaw), (d.sz as Vector3) * 0.5]

# --- queries --------------------------------------------------------------------------
## Fastest a moving piece of the course travels, in m/s (0 for a course that stands still). The server's movement check allows for it.
func kinetic_speed() -> float:
	if _kin < 0.0:
		_kin = 0.0
		for s in stages:
			for pc: Dictionary in s.pieces: if pc.has("mv"): _kin = maxf(_kin, SMotion.peak_speed(pc.mv))
	return _kin

## How fast a moving piece near `pos` in `stage` can carry a player, m/s (0 away from every moving piece). The movement check allows for it.
func kinetic_speed_at(stage: int, pos: Vector3) -> float:
	if not has_motion(): return 0.0
	var v := 0.0
	for m: SMover in space(stage).movers: if m.near(pos): v = maxf(v, m.speed())
	return v

func has_motion() -> bool:
	for s in stages:
		for pc: Dictionary in s.pieces: if pc.has("mv"): return true
	return false

func stage_count() -> int: return stages.size()

func space(stage: int) -> SSpace:
	if _spaces.size() != stages.size(): _build_spaces()
	return _spaces[clampi(stage, 0, _spaces.size() - 1)]

func _build_spaces() -> void:
	_spaces.clear()
	for s in stages:
		var sp := SSpace.new()
		for pc: Dictionary in s.pieces:
			if pc.has("mv"): sp.add_mover(SMover.new(pc))
			else:
				for b in piece_brushes(pc): sp.add(b)
		_spaces.append(sp)

## The solids of one piece for the mover.
static func piece_brushes(pc: Dictionary) -> Array[SBrush]:
	var out: Array[SBrush] = []
	if pc.t == "s":
		for poly in strip_polys(pc): out.append(SBrush.from_polygon(poly, pc.th))
	else:
		var sol := piece_solid(pc)
		out.append(SBrush.from_box(sol[0], sol[1], sol[2]))
	return out

## Triangles [a, b, c] of a strip's surface.
static func strip_tris(pc: Dictionary) -> Array:
	var pts: PackedVector3Array = pc.pts
	var out := []
	for k in range(0, pts.size() - 3, 2):
		out.append([pts[k], pts[k + 1], pts[k + 2]])
		out.append([pts[k + 1], pts[k + 3], pts[k + 2]])
	return out

## The strip as flat convex polygons: consecutive quads that lie in one plane (and keep the outline convex) become one
## polygon, so ramps that share a plane are a single solid and have no internal edge to catch on. Quads that are not
## flat become two triangles.
static func strip_polys(pc: Dictionary) -> Array[PackedVector3Array]:
	var pts: PackedVector3Array = pc.pts
	var out: Array[PackedVector3Array] = []
	var lows := PackedVector3Array(); var highs := PackedVector3Array()
	var plane := Plane()
	for k in range(0, pts.size() - 3, 2):
		var l0 := pts[k]; var h0 := pts[k + 1]; var l1 := pts[k + 2]; var h1 := pts[k + 3]
		var q := Plane(l0, h0, l1)
		var flat := absf(q.distance_to(h1)) < 0.002 and q.normal.is_finite()
		if flat and not lows.is_empty() and _same_plane(plane, q) and _convex_with(lows, highs, l1, h1):
			lows.append(l1); highs.append(h1)
			continue
		_flush_poly(out, lows, highs)
		lows = PackedVector3Array(); highs = PackedVector3Array()
		if flat:
			lows.append(l0); lows.append(l1); highs.append(h0); highs.append(h1); plane = q
		else:
			out.append(PackedVector3Array([l0, h0, l1])); out.append(PackedVector3Array([h0, h1, l1]))
	_flush_poly(out, lows, highs)
	return out

static func _same_plane(a: Plane, b: Plane) -> bool:
	return a.normal.dot(b.normal) > 0.99999 and absf(a.d - b.d) < 0.002

static func _flush_poly(out: Array[PackedVector3Array], lows: PackedVector3Array, highs: PackedVector3Array) -> void:
	if lows.size() < 2: return
	var poly := PackedVector3Array(lows)
	for i in range(highs.size() - 1, -1, -1): poly.append(highs[i])
	out.append(poly)

## Would the outline lows -> highs (reversed) stay convex when the section (l, h) is appended?
static func _convex_with(lows: PackedVector3Array, highs: PackedVector3Array, l: Vector3, h: Vector3) -> bool:
	var poly := PackedVector3Array(lows); poly.append(l)
	poly.append(h)
	for i in range(highs.size() - 1, -1, -1): poly.append(highs[i])
	var n := poly.size()
	var sign := 0.0
	var nrm := Plane(lows[0], highs[0], lows[1]).normal
	for i in n:
		var c := (poly[(i + 1) % n] - poly[i]).cross(poly[(i + 2) % n] - poly[(i + 1) % n]).dot(nrm)
		if absf(c) < 1e-6: continue
		if sign == 0.0: sign = signf(c)
		elif signf(c) != sign: return false
	return true

func start_xf(stage: int, cp := -1) -> Transform3D:
	var s := stages[clampi(stage, 0, stages.size() - 1)]
	var z: Dictionary = s.start if cp < 0 or cp >= s.cps.size() else s.cps[cp]
	return Transform3D(Basis(Vector3.UP, z.yaw), z.p)

## The stage whose start pad is nearest to the point.
func stage_at(pos: Vector3) -> int:
	var best := 0; var bd := INF
	for i in stages.size():
		var d := (stages[i].start.p as Vector3).distance_to(pos)
		if d < bd: bd = d; best = i
	return best

func kill_y(stage: int) -> float: return stages[clampi(stage, 0, stages.size() - 1)].kill

func in_start(stage: int, feet: Vector3) -> bool:
	var z: Dictionary = stages[clampi(stage, 0, stages.size() - 1)].start
	var sz: Vector2 = z.sz
	return absf(feet.x - z.p.x) <= sz.x * 0.5 and absf(feet.z - z.p.z) <= sz.y * 0.5 and feet.y >= z.p.y - 1.5 and feet.y <= z.p.y + 2.5

## Did the hull pass through the gate (from behind to the front, inside its frame) between two feet positions?
func gate_crossed(stage: int, from_feet: Vector3, to_feet: Vector3) -> bool:
	var g: Dictionary = stages[clampi(stage, 0, stages.size() - 1)].gate
	var basis := Basis(Vector3.UP, g.yaw)
	var n := basis * Vector3(0, 0, -1)
	var ca: Vector3 = from_feet + Vector3(0.0, 0.9, 0.0) - g.p
	var cb: Vector3 = to_feet + Vector3(0.0, 0.9, 0.0) - g.p
	var da := ca.dot(n); var db := cb.dot(n)
	if da >= 0.0 or db < 0.0: return false
	var hit: Vector3 = (ca.lerp(cb, da / (da - db)))
	var local := basis.inverse() * hit
	var h: Vector3 = g.sz * 0.5
	return absf(local.x) <= h.x and absf(local.y) <= h.y

## Highest checkpoint of the stage whose zone holds the feet position, or -1.
func cp_at(stage: int, feet: Vector3) -> int:
	var cps: Array = stages[clampi(stage, 0, stages.size() - 1)].cps
	for i in range(cps.size() - 1, -1, -1):
		var z: Dictionary = cps[i]
		var sz: Vector2 = z.sz
		if absf(feet.x - z.p.x) <= sz.x * 0.5 and absf(feet.z - z.p.z) <= sz.y * 0.5 and feet.y >= z.p.y - 1.0 and feet.y <= z.p.y + 2.5: return i
	return -1

## Where a stage lies: bounds of all its pieces (for the minimap-free camera and the validator).
func stage_bounds(stage: int) -> AABB:
	var s := stages[stage]
	var bb := AABB(s.start.p, Vector3.ZERO)
	for pc: Dictionary in s.pieces:
		if pc.t == "s":
			for v: Vector3 in pc.pts: bb = bb.expand(v).expand(v - Vector3(0, pc.th, 0))
		else:
			var sol := piece_solid(pc)
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					for sz in [-1.0, 1.0]:
						bb = bb.expand(sol[0] + sol[1].x * sol[2].x * sx + sol[1].y * sol[2].y * sy + sol[1].z * sol[2].z * sz)
		if pc.has("mv"):
			for v in SMover.points_of(pc):
				if pc.mv.k == SMotion.SWING:
					for f in [0.25, 0.5, 0.75, 1.0]: bb = bb.expand(Basis(pc.mv.ax, deg_to_rad(float(pc.mv.amp) * f)) * (v - pc.mv.piv) + pc.mv.piv)
				else: bb = bb.expand(v + (pc.mv.ax as Vector3) * float(pc.mv.amp))
	return bb.expand(s.gate.p)

# --- data -----------------------------------------------------------------------------
func to_dict() -> Dictionary:
	return {"name": name, "vmax": vmax, "accent": accent, "stages": stages.duplicate(true)}

func encode() -> PackedByteArray:
	var raw := var_to_bytes(to_dict())
	var out := PackedByteArray(); out.resize(4); out.encode_u32(0, raw.size())
	out.append_array(raw.compress(FileAccess.COMPRESSION_DEFLATE))
	return out

static func decode(b: PackedByteArray) -> SCourse:
	if b.size() < 8: return null
	var n := b.decode_u32(0)
	if n > 400000: return null
	var raw := b.slice(4).decompress(n, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() != n: return null
	var d = bytes_to_var(raw)
	return from_dict(d) if d is Dictionary else null

## Text for sharing: base64 of encode().
func share_code() -> String: return Marshalls.raw_to_base64(encode())

static func from_share_code(s: String) -> SCourse:
	var s2 := s.strip_edges()
	if s2.length() > 200000: return null
	return decode(Marshalls.base64_to_raw(s2))

static func _num(v: Variant, lo: float, hi: float, def: float) -> float:
	return clampf(float(v), lo, hi) if (v is float or v is int) and is_finite(float(v)) else def

static func _v3(v: Variant, def := Vector3.ZERO, lim := 400.0) -> Vector3:
	if v is Vector3 and (v as Vector3).is_finite(): return (v as Vector3).clamp(Vector3.ONE * -lim, Vector3.ONE * lim)
	return def

static func _v2(v: Variant, lo: float, hi: float, def: Vector2) -> Vector2:
	if v is Vector2 and (v as Vector2).is_finite(): return (v as Vector2).clamp(Vector2.ONE * lo, Vector2.ONE * hi)
	return def

## Builds a course from untrusted data. Returns null when it has no usable stage.
static func from_dict(d: Dictionary) -> SCourse:
	var c := SCourse.new()
	c.name = str(d.get("name", "Course")).substr(0, 24)
	c.vmax = _num(d.get("vmax"), 20.0, 60.0, 45.0)
	var ac = d.get("accent")
	if ac is Color: c.accent = ac
	var raw = d.get("stages")
	if not raw is Array: return null
	for sd in raw:
		if c.stages.size() >= MAX_STAGES: break
		if not sd is Dictionary: continue
		var st := _clean_stage(sd)
		if not st.is_empty(): c.stages.append(st)
	return c if not c.stages.is_empty() else null

static func _clean_stage(sd: Dictionary) -> Dictionary:
	var s0 = sd.get("start"); var g0 = sd.get("gate")
	if not s0 is Dictionary or not g0 is Dictionary: return {}
	var s := new_stage(_v3(s0.get("p")), _num(s0.get("yaw"), -TAU, TAU, 0.0), _v3(g0.get("p")),
		_v3(g0.get("sz"), Vector3(8, 6, 4), 40.0).max(Vector3.ONE), _num(sd.get("kill"), -18.0, 200.0, 0.0), _num(g0.get("yaw"), -TAU, TAU, 0.0))
	s.bot_target = _num(sd.get("bot_target"), 0.2, 6.0, 1.6)
	var path = sd.get("path")
	if path is PackedVector3Array and path.size() <= 400:
		for v: Vector3 in path: s.path.append(_v3(v))
		var ps = sd.get("pside")
		if ps is PackedFloat32Array and ps.size() == path.size(): s.pside = ps
	s.start.sz = _v2(s0.get("sz"), 2.0, 30.0, Vector2(10, 10))
	for z in sd.get("cps", []):
		if s.cps.size() >= MAX_CPS: break
		if z is Dictionary: s.cps.append({"p": _v3(z.get("p")), "yaw": _num(z.get("yaw"), -TAU, TAU, 0.0), "sz": _v2(z.get("sz"), 2.0, 30.0, Vector2(8, 8))})
	for pc in sd.get("pieces", []):
		if s.pieces.size() >= MAX_PIECES: break
		if not pc is Dictionary: continue
		if pc.get("t") == "r":
			s.pieces.append(ramp(_v3(pc.get("p")), _num(pc.get("yaw"), -TAU, TAU, 0.0), _num(pc.get("len"), RAMP_LEN.x, RAMP_LEN.y, 8.0),
				_num(pc.get("w"), RAMP_W.x, RAMP_W.y, 6.0), _num(pc.get("roll"), -80.0, 80.0, 50.0), _num(pc.get("pitch"), -10.0, 50.0, 10.0), _num(pc.get("th"), 0.4, 3.0, 1.0)))
			_keep_motion(s, pc)
		elif pc.get("t") == "s":
			var pts = pc.get("pts")
			if pts is PackedVector3Array and pts.size() >= 4 and pts.size() <= MAX_STRIP_PTS and pts.size() % 2 == 0:
				var clean := PackedVector3Array()
				for v: Vector3 in pts: clean.append(_v3(v))
				s.pieces.append(strip(clean, _num(pc.get("th"), 0.4, 3.0, 1.0)))
				_keep_motion(s, pc)
		elif pc.get("t") == "b":
			s.pieces.append(box(_v3(pc.get("p")), _v3(pc.get("sz"), Vector3(4, 1, 4), 120.0).max(Vector3.ONE * 0.25), _num(pc.get("yaw"), -TAU, TAU, 0.0)))
			_keep_motion(s, pc)
	return s

## Copies the motion of the untrusted piece `src` onto the piece just added to the stage (at most SMotion.MAX_MOVERS per stage).
static func _keep_motion(s: Dictionary, src: Dictionary) -> void:
	if not src.has("mv"): return
	var n := 0
	for pc: Dictionary in s.pieces: if pc.has("mv"): n += 1
	if n >= SMotion.MAX_MOVERS: return
	var last: Dictionary = s.pieces.back()
	var m := SMotion.clean(src.mv, last.t, (last.pts as PackedVector3Array).size() / 2 if last.t == "s" else 2)
	if not m.is_empty(): last["mv"] = m
