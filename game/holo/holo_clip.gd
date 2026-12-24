class_name HoloClip
extends RefCounted
## Team V6 (Tabletop Replay Hologram). A moment of a game as a small, bounded model: a 32 x 32 x 32 block cut-out of the world, the props that
## were in it (at most 80) and the players (at most 8), sampled 10 times a second for at most 16 seconds. It is made on a client from what
## the replay recorder (replay/recorder.gd) holds, sent to the server in at most 32 parts, kept there and sent to everybody, late joiners
## included. Names never travel with it (only peer ids; a viewer looks them up, and only when the clip says names may show). What the
## server and a client decode is checked field by field: a damaged or hostile clip is refused, never half shown.
## Bytes: zstd of the fields below, at most MAX_BYTES (builders drop detail until it fits).
const MAGIC := "BYHL"
const VERSION := 1
const SIZE := 32                  ## cells along each side of the cut-out
const SCALE := 1.0 / 16.0         ## the model is drawn at 1:16, so the cut-out is a 2 m cube
const MAX_BYTES := 128 * 1024     ## of the compressed clip
const MAX_RAW := 1024 * 1024      ## what a clip may unpack to
const MAX_PROPS := 80
const MAX_PLAYERS := 8
const MAX_FRAMES := 161           ## 16 s at 10 Hz
const MAX_EVENTS := 6000          ## block changes
const MAX_SECONDS := 16.0
const MARGIN := 8.0               ## cells beyond the cut-out in which a position is still stored

var hz := 10
var origin := Vector3i.ZERO       ## world cell of the cut-out's corner (the clip's cells are relative to it)
var names := false                ## the sender allows names to show
var terrain := PackedInt32Array() ## SIZE^3 block ids at the first frame, index (y * SIZE + z) * SIZE + x
var events := PackedInt32Array()  ## block changes as (frame, cell index, id) triples, sorted by frame
var prop_defs: Array = []         ## [[def id, tint]] per prop slot
var player_ids := PackedInt32Array()   ## the peer id of each player slot
var frames: Array = []            ## per frame {p: [[slot, pos, quat]], pg: [slot], q: [[slot, pos, yaw, flags]], qg: [slot]}

func duration() -> float: return float(maxi(frames.size() - 1, 0)) / float(hz)

# --- quantising -----------------------------------------------------------------------------------------------
static func _qpos(v: float) -> int: return clampi(roundi((v + MARGIN) / (SIZE + 2.0 * MARGIN) * 65535.0), 0, 65535)
static func _dpos(q: int) -> float: return float(q) / 65535.0 * (SIZE + 2.0 * MARGIN) - MARGIN

## Smallest-three quaternion in 32 bits: two bits say which component is left out, three of ten bits hold the others.
static func pack_quat(q: Quaternion) -> int:
	var c := [q.x, q.y, q.z, q.w]
	var big := 0
	for i in 4: if absf(c[i]) > absf(c[big]): big = i
	var sgn := -1.0 if c[big] < 0.0 else 1.0
	var out := big
	var k := 0
	for i in 4:
		if i == big: continue
		out |= clampi(roundi((c[i] * sgn * 0.70710678 + 0.5) * 1023.0), 0, 1023) << (2 + 10 * k)
		k += 1
	return out

static func unpack_quat(v: int) -> Quaternion:
	var big := v & 3
	var c := [0.0, 0.0, 0.0, 0.0]
	var sum := 0.0
	var k := 0
	for i in 4:
		if i == big: continue
		var f := (float((v >> (2 + 10 * k)) & 1023) / 1023.0 - 0.5) / 0.70710678
		c[i] = f; sum += f * f; k += 1
	c[big] = sqrt(maxf(0.0, 1.0 - sum))
	return Quaternion(c[0], c[1], c[2], c[3]).normalized()

# --- encoding ------------------------------------------------------------------------------------------------
func encode() -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_data(MAGIC.to_utf8_buffer()); b.put_u8(VERSION); b.put_u8(hz); b.put_u16(frames.size())
	b.put_u8(origin.x); b.put_u8(origin.y); b.put_u8(origin.z); b.put_u8(1 if names else 0)
	b.put_u8(prop_defs.size())
	for d: Array in prop_defs:
		var s := str(d[0]).to_utf8_buffer()
		b.put_u8(s.size()); b.put_data(s); b.put_u8(int(d[1]))
	b.put_u8(player_ids.size())
	for id in player_ids: b.put_u16(id)
	for id in terrain: b.put_u16(id)
	b.put_u32(events.size() / 3)
	for k in events.size() / 3: b.put_u16(events[k * 3]); b.put_u32(events[k * 3 + 1]); b.put_u16(events[k * 3 + 2])
	for f: Dictionary in frames:
		b.put_u8(f.p.size())
		for e: Array in f.p:
			b.put_u8(e[0]); var p: Vector3 = e[1]
			b.put_u16(_qpos(p.x)); b.put_u16(_qpos(p.y)); b.put_u16(_qpos(p.z)); b.put_u32(pack_quat(e[2]))
		b.put_u8(f.pg.size())
		for s in f.pg: b.put_u8(s)
		b.put_u8(f.q.size())
		for e: Array in f.q:
			b.put_u8(e[0]); var p: Vector3 = e[1]
			b.put_u16(_qpos(p.x)); b.put_u16(_qpos(p.y)); b.put_u16(_qpos(p.z))
			b.put_u8(roundi(wrapf(float(e[2]), 0.0, TAU) / TAU * 255.0) & 255); b.put_u32(int(e[3]))
		b.put_u8(f.qg.size())
		for s in f.qg: b.put_u8(s)
	var raw := b.data_array
	var out := PackedByteArray(); out.resize(4); out.encode_u32(0, raw.size())
	out.append_array(raw.compress(FileAccess.COMPRESSION_ZSTD))
	return out

## A clip from bytes, or null when they are not a well-formed clip within every limit. Reads no mesh or texture: the server may call it.
## `skip_terrain`: the server only checks the clip and needs its length, so it does not unpack the blocks.
static func decode(bytes: PackedByteArray, skip_terrain := false) -> HoloClip:
	if bytes.size() < 12 or bytes.size() > MAX_BYTES: return null
	var n := bytes.decode_u32(0)
	if n < 32 or n > MAX_RAW: return null
	var raw := bytes.slice(4).decompress(n, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != n: return null
	var b := StreamPeerBuffer.new(); b.data_array = raw
	var c := HoloClip.new()
	if b.get_data(4)[1].get_string_from_utf8() != MAGIC: return null
	if b.get_u8() != VERSION: return null
	c.hz = b.get_u8()
	var nf := b.get_u16()
	if c.hz < 2 or c.hz > 30 or nf < 2 or nf > MAX_FRAMES: return null
	c.origin = Vector3i(b.get_u8(), b.get_u8(), b.get_u8())
	if c.origin.x > 128 - SIZE or c.origin.z > 128 - SIZE or c.origin.y > 48 - SIZE: return null
	c.names = b.get_u8() == 1
	var np := b.get_u8()
	if np > MAX_PROPS: return null
	for i in np:
		var len := b.get_u8()
		if len == 0 or len > 80 or b.get_available_bytes() < len + 1: return null
		var id := (b.get_data(len)[1] as PackedByteArray).get_string_from_utf8()
		if not Registry.has_prop(id): return null
		c.prop_defs.append([id, clampi(b.get_u8(), 0, 16)])
	var nq := b.get_u8()
	if nq > MAX_PLAYERS: return null
	for i in nq: c.player_ids.append(b.get_u16())
	if b.get_available_bytes() < SIZE * SIZE * SIZE * 2 + 4: return null
	if skip_terrain: b.seek(b.get_position() + SIZE * SIZE * SIZE * 2)
	else:
		c.terrain.resize(SIZE * SIZE * SIZE)
		for i in c.terrain.size(): c.terrain[i] = b.get_u16()
	var ne := b.get_u32()
	if ne > MAX_EVENTS or b.get_available_bytes() < ne * 8: return null
	for k in ne:
		var fr := b.get_u16(); var cell := b.get_u32(); var id := b.get_u16()
		if fr >= nf or cell >= SIZE * SIZE * SIZE: return null
		c.events.append_array([fr, cell, id])
	for fi in nf:
		if b.get_available_bytes() < 4: return null
		var f := {"p": [], "pg": [], "q": [], "qg": []}
		var cnt := b.get_u8()
		if b.get_available_bytes() < cnt * 11: return null
		for k in cnt:
			var slot := b.get_u8()
			if slot >= np: return null
			f.p.append([slot, Vector3(_dpos(b.get_u16()), _dpos(b.get_u16()), _dpos(b.get_u16())), unpack_quat(b.get_u32())])
		cnt = b.get_u8()
		if b.get_available_bytes() < cnt + 1: return null
		for k in cnt:
			var slot := b.get_u8()
			if slot >= np: return null
			f.pg.append(slot)
		cnt = b.get_u8()
		if b.get_available_bytes() < cnt * 12 + 1: return null
		for k in cnt:
			var slot := b.get_u8()
			if slot >= nq: return null
			f.q.append([slot, Vector3(_dpos(b.get_u16()), _dpos(b.get_u16()), _dpos(b.get_u16())), float(b.get_u8()) / 255.0 * TAU, b.get_u32()])
		cnt = b.get_u8()
		if b.get_available_bytes() < cnt: return null
		for k in cnt:
			var slot := b.get_u8()
			if slot >= nq: return null
			f.qg.append(slot)
		c.frames.append(f)
	if b.get_available_bytes() != 0: return null
	return c

# --- building one from a replay -----------------------------------------------------------------------------------
## The moment before `t_end` (or the end of `d`) as a clip, `seconds` long at most. `names` = the sender allows names to show. Returns
## null when `d` holds nothing in the world's playable box. `focus` (a world position) is the middle of the cut-out; when it is not
## given the best highlight, the busiest place or the local player decides.
static func from_replay(d: ReplayData, seconds := 15.0, allow_names := false, focus: Variant = null) -> HoloClip:
	if d == null or d.times.size() < 2 or d.key.is_empty(): return null
	var t1 := float(d.meta.get("t_out", d.t_end()))
	var t0 := maxf(float(d.meta.get("t_in", d.t_start())), t1 - minf(seconds, MAX_SECONDS))
	var me := int(d.meta.get("me", 0))
	var sim := _Sim.new(d)
	var f: Vector3 = focus if focus is Vector3 else sim.find_focus(t0, t1, me)
	var origin := Vector3i(clampi(floori(f.x) - SIZE / 2, 0, 128 - SIZE), clampi(floori(f.y) - 10, 0, 48 - SIZE), clampi(floori(f.z) - SIZE / 2, 0, 128 - SIZE))
	for attempt in 3:
		var clip := sim.run(origin, t0, t1, [10, 5, 5][attempt], [MAX_PROPS, MAX_PROPS, 40][attempt])
		clip.names = allow_names
		var bytes := clip.encode()
		if bytes.size() <= MAX_BYTES: return clip
	return null

## Walks a ReplayData the way ReplayStage does (poses, props that appear and go, players, block edits) without drawing anything.
class _Sim extends RefCounted:
	var d: ReplayData
	var _props := {}      ## pid -> [def, tint, pos, quat, present]
	var _players := {}    ## id -> [pos, yaw, flags]
	var _vol := {}        ## chunk index -> PackedByteArray (copied)
	var _edits: Array = []   ## block edits seen: [t, cell, id]

	func _init(data: ReplayData) -> void: d = data

	## Where the action was: the best highlight's place, else where props moved most, else the local player.
	func find_focus(t0: float, t1: float, me: int) -> Vector3:
		var best := -1; var at := Vector3.ZERO
		for e: Array in d.events:
			if e[1] == "hl" and float(e[0]) >= t0 and float(e[0]) <= t1 and int(e[3]) >= best: best = int(e[3]); at = e[5]
		if best >= 0: return at
		var first := {}; var last := {}
		for i in d.frames.size():
			if d.times[i] < t0 or d.times[i] > t1: continue
			for e: Array in ReplayData.decode_frame(d.frames[i]).props:
				if not first.has(e[0]): first[e[0]] = e[1]
				last[e[0]] = e[1]
		var sum := Vector3.ZERO; var w := 0.0
		for pid: int in last:
			var dist := (last[pid] as Vector3).distance_to(first[pid])
			if dist > 0.5: sum += (last[pid] as Vector3) * dist; w += dist
		if w > 0.0: return sum / w
		for i in range(d.frames.size() - 1, -1, -1):
			for p: Dictionary in ReplayData.decode_frame(d.frames[i]).players: if p.id == me: return p.pos
		return Vector3(64, 12, 64)

	func _cell_id(chunks: Array, x: int, y: int, z: int) -> int:
		var ci := ((y >> 4) * 8 + (z >> 4)) * 8 + (x >> 4)
		var cd: PackedByteArray = _vol[ci] if _vol.has(ci) else (chunks[ci] as PackedByteArray)
		if cd.is_empty(): return 0
		var k := (y & 15) * 256 + (z & 15) * 16 + (x & 15)
		if cd.size() == 8192: return cd[k * 2] | (cd[k * 2 + 1] << 8)
		return cd[k]

	func run(origin: Vector3i, t0: float, t1: float, hz: int, max_props: int) -> HoloClip:
		var clip := HoloClip.new()
		clip.hz = hz; clip.origin = origin
		_props.clear(); _players.clear(); _vol.clear()
		var key := d.key
		for e: Array in key.props: _props[e[0]] = [e[1], e[2], e[3], e[4], true]
		var chunks: Array = key.chunks
		# terrain at t0: the keyframe, then the block edits up to t0 (the ones after t0 become the clip's events)
		var edits := PackedInt32Array()   # (t index placeholder) handled below
		var ei := 0
		var ev: Array = d.events
		var terrain := PackedInt32Array(); terrain.resize(SIZE * SIZE * SIZE)
		for y in SIZE: for z in SIZE: for x in SIZE: terrain[(y * SIZE + z) * SIZE + x] = _cell_id(chunks, origin.x + x, origin.y + y, origin.z + z)
		var n := maxi(2, mini(MAX_FRAMES, int(floor((t1 - t0) * hz)) + 1))
		var emitted := {}     # pid -> quantised pose last sent
		var slots := {}       # pid -> slot
		var pslots := {}      # peer -> slot
		var shown := {}       # pid -> bool
		var qshown := {}
		var fi := 0
		var nfr := d.times.size()
		var cur_players := {}
		for i in n:
			var t := t0 + float(i) / float(hz)
			while ei < ev.size() and float(ev[ei][0]) <= t:
				var e: Array = ev[ei]; ei += 1
				match e[1]:
					"padd": _props[e[2]] = [e[3], e[4], e[5], e[6], true]
					"pdel": if _props.has(e[2]): _props[e[2]][4] = false
					"ptint": if _props.has(e[2]): _props[e[2]][1] = e[3]
					"blk", "blkw": _edit(e, origin, terrain, clip, i)
			while fi < nfr and d.times[fi] <= t:
				var fr := ReplayData.decode_frame(d.frames[fi]); fi += 1
				for pr: Array in fr.props: if _props.has(pr[0]): _props[pr[0]][2] = pr[1]; _props[pr[0]][3] = pr[2]
				cur_players.clear()
				for p: Dictionary in fr.players: cur_players[p.id] = [p.pos, p.yaw, p.flags]
			var fd := {"p": [], "pg": [], "q": [], "qg": []}
			for pid: int in _props:
				var pr: Array = _props[pid]
				var local := (pr[2] as Vector3) - Vector3(origin)
				var inside: bool = pr[4] and local.x > -2.0 and local.x < SIZE + 2.0 and local.y > -2.0 and local.y < SIZE + 2.0 and local.z > -2.0 and local.z < SIZE + 2.0
				if not inside:
					if shown.get(pid, false): shown[pid] = false; fd.pg.append(slots[pid])
					continue
				if not slots.has(pid):
					if clip.prop_defs.size() >= max_props: continue
					slots[pid] = clip.prop_defs.size(); clip.prop_defs.append([pr[0], pr[1]])
				var key_q := [HoloClip._qpos(local.x), HoloClip._qpos(local.y), HoloClip._qpos(local.z), HoloClip.pack_quat(pr[3])]
				if shown.get(pid, false) and emitted.get(pid) == key_q: continue
				shown[pid] = true; emitted[pid] = key_q
				fd.p.append([slots[pid], local, pr[3]])
			for id: int in cur_players:
				var q: Array = cur_players[id]
				var local := (q[0] as Vector3) - Vector3(origin)
				var inside := local.x > -3.0 and local.x < SIZE + 3.0 and local.y > -3.0 and local.y < SIZE + 3.0 and local.z > -3.0 and local.z < SIZE + 3.0
				if not inside:
					if qshown.get(id, false): qshown[id] = false; fd.qg.append(pslots[id])
					continue
				if not pslots.has(id):
					if clip.player_ids.size() >= MAX_PLAYERS: continue
					pslots[id] = clip.player_ids.size(); clip.player_ids.append(id)
				qshown[id] = true
				fd.q.append([pslots[id], local, q[1], q[2]])
			clip.frames.append(fd)
		clip.terrain = terrain
		return clip

	## Block edits are folded into the terrain when they happen before the first frame and kept as events after it.
	func _edit(e: Array, origin: Vector3i, terrain: PackedInt32Array, clip: HoloClip, frame: int) -> void:
		var packed: PackedInt32Array = e[2]
		var wide: bool = e[1] == "blkw"
		var step := 2 if wide else 1
		for k in range(0, packed.size() - (step - 1), step):
			var cell: int; var id: int
			if wide: cell = packed[k]; id = packed[k + 1]
			else: cell = packed[k] >> 8; id = packed[k] & 255
			var x := cell & 127; var z := (cell >> 7) & 127; var y := cell >> 14
			var lx := x - origin.x; var ly := y - origin.y; var lz := z - origin.z
			if lx < 0 or ly < 0 or lz < 0 or lx >= SIZE or ly >= SIZE or lz >= SIZE: continue
			var idx := (ly * SIZE + lz) * SIZE + lx
			if frame == 0: terrain[idx] = id
			elif clip.events.size() / 3 < MAX_EVENTS: clip.events.append_array([frame, idx, id])
