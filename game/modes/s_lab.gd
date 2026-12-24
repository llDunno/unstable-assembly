class_name SLab
extends RefCounted
## OWNER S. The ramp editor's course format: a short program for the SBuild turtle (start a stage, lay a chute or wall, leave a
## gap, add a checkpoint, finish with a gate). Programs are small enough to share as text, and SLab.build() turns one into a
## SCourse every machine builds identically. Also the store for saved courses (user://surf_courses/).
const MAX_ITEMS := 160
const DIR := "user://surf_courses/"
const KINDS := ["V", "L", "R"]

static var active := {}       ## the program the "surf_custom" map plays (set by the lab or loaded from a file)

static func new_program(name := "My course") -> Dictionary:
	return {"name": name, "vmax": 45.0, "items": []}

## `mv` (optional) makes the run a moving piece: {k: slide | lift | swing, amp, per, hold, ph} (SMotion; the builder finds the direction).
static func run_item(kind: String, length: float, turn: float, descent: float, roll: float, width: float, mv := {}) -> Dictionary:
	var it := {"t": "run", "k": kind, "len": length, "turn": turn, "descent": descent, "roll": roll, "width": width}
	if not mv.is_empty(): it["mv"] = mv
	return it

## The motion of an editor item: kind, amplitude (metres, or degrees for a swing), cycle and rest in ticks, phase. {} when it stands still.
static func clean_motion(v: Variant) -> Dictionary:
	if not v is Dictionary or str(v.get("k", "")) not in SMotion.KINDS: return {}
	var k := str(v.k)
	var per := clampi(int(_f(v.get("per"), 60.0, 1200.0, 240.0)), SMotion.PER.x, SMotion.PER.y) & ~1
	var amp := _f(v.get("amp"), -SMotion.AMP_SWING.y if k == SMotion.SWING else -SMotion.AMP_MOVE.y, SMotion.AMP_SWING.y if k == SMotion.SWING else SMotion.AMP_MOVE.y, 4.0)
	if k == SMotion.SWING: amp = clampf(absf(amp), SMotion.AMP_SWING.x, SMotion.AMP_SWING.y)
	elif absf(amp) < SMotion.AMP_MOVE.x: amp = SMotion.AMP_MOVE.x
	return {"k": k, "amp": amp, "per": per, "hold": clampi(int(_f(v.get("hold"), 0.0, 300.0, 40.0)), 0, per / 4), "ph": posmod(int(_f(v.get("ph"), 0.0, 100000.0, 0.0)), per)}

# --- sanitising --------------------------------------------------------------------------------
static func _f(v: Variant, lo: float, hi: float, def: float) -> float:
	return clampf(float(v), lo, hi) if (v is float or v is int) and is_finite(float(v)) else def

static func sanitize(d: Variant) -> Dictionary:
	var out := new_program()
	if not d is Dictionary: return out
	out.name = str(d.get("name", "My course")).substr(0, 24)
	out.vmax = _f(d.get("vmax"), 20.0, 60.0, 45.0)
	var items = d.get("items")
	if not items is Array: return out
	for it in items:
		if out.items.size() >= MAX_ITEMS: break
		if not it is Dictionary: continue
		match it.get("t"):
			"start":
				var p = it.get("p")
				if p is Vector3 and (p as Vector3).is_finite():
					out.items.append({"t": "start", "p": (p as Vector3).clamp(Vector3(2, 6, 2), Vector3(126, 110, 126)), "yaw": _f(it.get("yaw"), -360.0, 360.0, 0.0)})
			"run":
				var k := str(it.get("k", "V"))
				if k in KINDS:
					out.items.append(run_item(k, _f(it.get("len"), 2.0, 16.0, 6.0), _f(it.get("turn"), -30.0, 30.0, 0.0), _f(it.get("descent"), 0.0, 40.0, 12.0),
						_f(it.get("roll"), 46.0, 62.0, 55.0), _f(it.get("width"), 3.0, 14.0, 7.0), clean_motion(it.get("mv"))))
			"gap": out.items.append({"t": "gap", "len": _f(it.get("len"), 1.0, 14.0, 4.0)})
			"shift": out.items.append({"t": "shift", "v": _f(it.get("v"), -8.0, 8.0, 0.0)})
			"lower": out.items.append({"t": "lower", "v": _f(it.get("v"), 0.0, 8.0, 1.0)})
			"cp": out.items.append({"t": "cp"})
			"gate": out.items.append({"t": "gate"})
	return out

# --- build -----------------------------------------------------------------------------------------
## The turtle after replaying `items` up to the open end of the last stage, or null when no stage is open.
class Replay extends RefCounted:
	var course := SCourse.new()
	var b: SBuild
	var stage := {}
	var low_y := INF
	var open := false

static func replay(prog: Dictionary) -> Replay:
	var r := Replay.new()
	r.course.name = prog.name; r.course.vmax = prog.vmax
	for it: Dictionary in prog.items:
		match it.t:
			"start": _start(r, it)
			"run":
				if r.open:
					if it.has("mv"): r.b.moving(it.mv)
					r.b.run(it.len, it.turn, it.k, it.roll, it.width, it.descent)
					if it.has("mv"): r.b.still()
			"gap": if r.open: r.b.advance(it.len)
			"shift": if r.open: r.b.shift(it.v)
			"lower": if r.open: r.b.lower(it.v)
			"cp":
				if r.open and r.stage.cps.size() < SCourse.MAX_CPS:
					r.b.flush()
					r.stage.cps.append({"p": r.b.p + Vector3(0, 1.2, 0), "yaw": r.b.yaw, "sz": Vector2(8, 8)})
			"gate": if r.open: _gate(r)
	return r

static func _start(r: Replay, it: Dictionary) -> void:
	var hb := Basis(Vector3.UP, deg_to_rad(it.yaw))
	var fwd := hb * Vector3(0, 0, -1)
	var b := SBuild.new()
	b.slab(it.p, 10.0, 10.0, 1.5, deg_to_rad(it.yaw))
	b.at(it.p + fwd * 7.0 - Vector3(0, 2.0, 0), it.yaw, 10.0)
	r.b = b; r.open = true; r.low_y = INF
	r.stage = SCourse.new_stage(it.p, deg_to_rad(it.yaw), it.p, Vector3(10, 11, 3), 0.0)
	r.stage.start.sz = Vector2(10, 10)

static func _gate(r: Replay) -> void:
	var b := r.b
	b.flush()
	var gate_pos := b.p - b.heading_vec() * 2.2 + Vector3(0, 3.6, 0)
	var s := r.stage
	s.gate.p = gate_pos; s.gate.yaw = b.yaw
	s.pieces = b.pieces; s.path = b.trail; s.pside = b.sides
	var low := b.p.y
	for pc: Dictionary in s.pieces:
		if pc.t == "s": for v: Vector3 in pc.pts: low = minf(low, v.y - pc.th)
		else: low = minf(low, (pc.p as Vector3).y - 2.0)
	s.kill = maxf(low - 14.0, -18.0)
	r.course.stages.append(s)
	r.open = false

## Is the turtle still inside the playable box? (the server refuses movement outside it)
static func inside(p: Vector3) -> bool:
	return p.x > 1.0 and p.x < 127.0 and p.z > 1.0 and p.z < 127.0 and p.y > -10.0 and p.y < 115.0

## The course the program describes (only stages that end in a gate), or null.
static func build(prog: Dictionary) -> SCourse:
	var r := replay(prog)
	for i in r.course.stages.size(): pass
	return r.course if not r.course.stages.is_empty() else null

# --- sharing and files ----------------------------------------------------------------------------------
static func encode(prog: Dictionary) -> PackedByteArray:
	var raw := var_to_bytes(prog)
	var out := PackedByteArray(); out.resize(4); out.encode_u32(0, raw.size())
	out.append_array(raw.compress(FileAccess.COMPRESSION_DEFLATE))
	return out

static func decode(b: PackedByteArray) -> Dictionary:
	if b.size() < 8: return {}
	var n := b.decode_u32(0)
	if n > 60000: return {}
	var raw := b.slice(4).decompress(n, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() != n: return {}
	var d = bytes_to_var(raw)
	return sanitize(d) if d is Dictionary else {}

static func share_code(prog: Dictionary) -> String: return "SURF1:" + Marshalls.raw_to_base64(encode(prog))

static func from_share_code(s: String) -> Dictionary:
	s = s.strip_edges()
	if not s.begins_with("SURF1:") or s.length() > 90000: return {}
	return decode(Marshalls.base64_to_raw(s.trim_prefix("SURF1:")))

static func save_file(prog: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute(DIR)
	var path := DIR + str(prog.name).validate_filename().replace(" ", "_") + ".course"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null: return ""
	f.store_string(share_code(prog))
	return path

static func load_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	return from_share_code(FileAccess.get_file_as_string(path))

static func list_files() -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(DIR): if f.ends_with(".course"): out.append(DIR + f)
	out.sort()
	return out

## For drawing while editing: the finished stages plus the open one (with its gate at the turtle).
static func display_course(prog: Dictionary) -> SCourse:
	var r := replay(prog)
	if r.open:
		r.b.flush()
		var s := r.stage
		s.pieces = r.b.pieces; s.path = r.b.trail; s.pside = r.b.sides
		s.gate.p = r.b.p - r.b.heading_vec() * 2.2 + Vector3(0, 3.6, 0); s.gate.yaw = r.b.yaw
		s.kill = -20.0
		r.course.stages.append(s)
	return r.course if not r.course.stages.is_empty() else null

## A small starter course for an empty server: one chute from a pad.
static func demo() -> Dictionary:
	var p := new_program("Demo chute")
	p.items.append({"t": "start", "p": Vector3(64, 40, 100), "yaw": 0.0})
	for i in 6: p.items.append(run_item("V", 8.0, 6.0 if i % 2 == 0 else -6.0, 12.0, 55.0, 8.0))
	p.items.append({"t": "gate"})
	return p
