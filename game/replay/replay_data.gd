class_name ReplayData
extends RefCounted
## OWNER H. One replay: a start keyframe (blocks, props, constraints, players), a stream of 30 Hz frames and a
## list of events. The same object is the recorder's output, the file format (.byr) and the player's input.
## Never stored: chat, addresses, uids, passwords.
const MAGIC := "BYRP"
const FORMAT := 1
const WIDE_FLAGS := 2                ## bit of a frame's first byte: player flags are 32 bits (older replays have 16)
const CHUNKS := 192
const CELL := 128 * 48 * 128
const MAX_RAW := 256 * 1024 * 1024   ## decompressed size a file may claim
const MAX_PROPS := 1000              ## the live game caps props at 400
const MAX_LIST := 20000              ## constraints, infos and events

var meta := {}                    ## map, mode, me (peer id), project, version, duration, created
var key := {}                     ## {t, chunks: Array[PackedByteArray], props: Array, cons: Array, infos: Array}
var times := PackedFloat64Array() ## frame times (seconds on the recorder clock)
var frames: Array[PackedByteArray] = []
var events: Array = []            ## [t, kind, ...args], sorted by t

func t_start() -> float: return float(key.get("t", 0.0))
func t_end() -> float: return times[times.size() - 1] if times.size() > 0 else t_start()
func duration() -> float: return t_end() - t_start()

## First frame index whose time is >= t.
func frame_at(t: float) -> int:
	var lo := 0; var hi := times.size()
	while lo < hi:
		var mid := (lo + hi) >> 1
		if times[mid] < t: lo = mid + 1
		else: hi = mid
	return lo

func first_event(t: float) -> int:
	var lo := 0; var hi := events.size()
	while lo < hi:
		var mid := (lo + hi) >> 1
		if float(events[mid][0]) < t: lo = mid + 1
		else: hi = mid
	return lo

# --- frame codec ----------------------------------------------------------------------------------------
## cam: Transform3D or null. players: [{id, pos, vel, yaw, pitch, flags}]. props: already packed with put_prop(), n of them.
## veh: [[pid, speed, steer]].
static func encode_frame(cam: Variant, fov: float, players: Array, props: PackedByteArray, props_n: int, veh: Array) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u8((1 if cam != null else 0) | WIDE_FLAGS)
	if cam != null:
		var xf: Transform3D = cam
		_put_v3(b, xf.origin); put_quat(b, xf.basis.get_rotation_quaternion()); b.put_float(fov)
	b.put_u8(mini(players.size(), 255))
	for p: Dictionary in players:
		b.put_u16(p.id); _put_v3(b, p.pos)
		for i in 3: b.put_16(clampi(roundi(p.vel[i] * 100.0), -32000, 32000))
		b.put_16(clampi(roundi(wrapf(p.yaw, -PI, PI) * 1000.0), -3200, 3200))
		b.put_8(clampi(roundi(p.pitch / 1.5708 * 127.0), -127, 127))
		b.put_u32(p.flags)
	b.put_u16(mini(props_n, 65535))
	b.put_data(props)
	b.put_u8(mini(veh.size(), 255))
	for e: Array in veh:
		b.put_u16(e[0]); b.put_16(clampi(roundi(e[1] * 100.0), -32000, 32000)); b.put_16(clampi(roundi(e[2] * 1000.0), -3000, 3000))
	return b.data_array

## Returns {cam: Transform3D or null, fov, players: [...], props: [[pid, pos, quat]], veh: [[pid, speed, steer]]}.
static func decode_frame(bytes: PackedByteArray) -> Dictionary:
	var b := StreamPeerBuffer.new(); b.data_array = bytes
	var out := {"cam": null, "fov": 80.0, "players": [], "props": [], "veh": []}
	var head := b.get_u8()
	var wide := head & WIDE_FLAGS != 0
	if head & 1 != 0:
		var o := _get_v3(b); var q := get_quat(b)
		out.cam = Transform3D(Basis(q), o); out.fov = b.get_float()
	for i in b.get_u8():
		var id := b.get_u16(); var pos := _get_v3(b)
		var vel := Vector3(b.get_16(), b.get_16(), b.get_16()) * 0.01
		var yaw := b.get_16() / 1000.0; var pitch := b.get_8() / 127.0 * 1.5708
		out.players.append({"id": id, "pos": pos, "vel": vel, "yaw": yaw, "pitch": pitch, "flags": b.get_u32() if wide else b.get_u16()})
	for i in b.get_u16():
		var pid := b.get_u16(); var pos := _get_v3(b)
		out.props.append([pid, pos, get_quat(b)])
	for i in b.get_u8():
		out.veh.append([b.get_u16(), b.get_16() / 100.0, b.get_16() / 1000.0])
	return out

## One prop: id, position, rotation (6 bytes: x, y, z of the quaternion with w >= 0; w is rebuilt).
static func put_prop(b: StreamPeerBuffer, pid: int, pos: Vector3, q: Quaternion) -> void:
	b.put_u16(pid); b.put_float(pos.x); b.put_float(pos.y); b.put_float(pos.z)
	if q.w < 0.0: q = Quaternion(-q.x, -q.y, -q.z, -q.w)
	b.put_16(roundi(q.x * 32767.0)); b.put_16(roundi(q.y * 32767.0)); b.put_16(roundi(q.z * 32767.0))

static func put_quat(b: StreamPeerBuffer, q: Quaternion) -> void:
	if q.w < 0.0: q = Quaternion(-q.x, -q.y, -q.z, -q.w)
	b.put_16(roundi(q.x * 32767.0)); b.put_16(roundi(q.y * 32767.0)); b.put_16(roundi(q.z * 32767.0))

static func get_quat(b: StreamPeerBuffer) -> Quaternion:
	var x := b.get_16() / 32767.0; var y := b.get_16() / 32767.0; var z := b.get_16() / 32767.0
	return Quaternion(x, y, z, sqrt(maxf(0.0, 1.0 - x * x - y * y - z * z))).normalized()

static func _put_v3(b: StreamPeerBuffer, v: Vector3) -> void:
	b.put_float(v.x); b.put_float(v.y); b.put_float(v.z)

static func _get_v3(b: StreamPeerBuffer) -> Vector3:
	return Vector3(b.get_float(), b.get_float(), b.get_float())

# --- slicing and files ------------------------------------------------------------------------------------
## Copy of the data from the keyframe `k` up to t_to (references, nothing is duplicated except the arrays).
static func slice(k: Dictionary, src_times: PackedFloat64Array, src_frames: Array[PackedByteArray], src_events: Array, t_to: float, m: Dictionary) -> ReplayData:
	var r := ReplayData.new()
	r.meta = m.duplicate(true); r.key = k
	var t0: float = k.t
	for i in src_times.size():
		if src_times[i] >= t0 and src_times[i] <= t_to:
			r.times.append(src_times[i]); r.frames.append(src_frames[i])
	for e: Array in src_events:
		if float(e[0]) >= t0 and float(e[0]) <= t_to: r.events.append(e)
	r.meta["duration"] = r.duration()
	return r

func save(path: String) -> Error:
	var d := {"magic": MAGIC, "format": FORMAT, "meta": meta, "key": key, "times": times, "frames": frames, "events": events}
	var raw := var_to_bytes(d)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null: return FileAccess.get_open_error()
	f.store_32(raw.size())
	f.store_buffer(raw.compress(FileAccess.COMPRESSION_ZSTD))
	var err := f.get_error()
	f.close()
	return err

## Null when the file is missing, damaged or not a replay.
static func load_file(path: String) -> ReplayData:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 8: return null
	var n := f.get_32()
	if n <= 0 or n > MAX_RAW: return null
	var raw := f.get_buffer(f.get_length() - 4).decompress(n, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != n: return null
	var d: Variant = bytes_to_var(raw)
	if not d is Dictionary or d.get("magic", "") != MAGIC or int(d.get("format", 0)) > FORMAT: return null
	var r := ReplayData.new()
	if not (d.get("meta") is Dictionary and d.get("key") is Dictionary and d.get("times") is PackedFloat64Array and d.get("frames") is Array and d.get("events") is Array): return null
	r.meta = d.meta; r.key = d.key; r.times = d.times; r.events = d.events
	if r.times.size() != (d.frames as Array).size() or not r.key.get("chunks") is Array or (r.key.chunks as Array).size() != CHUNKS: return null
	for k in ["props", "cons", "infos"]:
		if r.key.has(k) and not r.key[k] is Array: return null
	if (r.key.get("props", []) as Array).size() > MAX_PROPS or (r.key.get("cons", []) as Array).size() > MAX_LIST \
			or (r.key.get("infos", []) as Array).size() > MAX_LIST or r.events.size() > MAX_LIST * 10: return null
	for c in r.key.chunks:
		if not c is PackedByteArray or (c as PackedByteArray).size() > 65536: return null
	for fr in d.frames:
		if not fr is PackedByteArray: return null
		r.frames.append(fr)
	return r
