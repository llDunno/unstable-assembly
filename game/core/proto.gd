class_name Proto
## Message ids, channels and payload checks. Every network message goes through Net with one of these ids.
const VERSION := 6   ## 3: key-pair identity handshake; 4: wardrobe and sharing messages 380-399; 5: streamed large worlds (WORLD_INFO, COLUMN, view-relative snapshot positions); 6: script panels 640-649 (SuiMsg), the old HUD message 437 and request 438 are gone
const CH_CTRL := 0   ## reliable
const CH_WORLD := 1  ## reliable (chunks, block edits)
const CH_SNAP := 2   ## unreliable ordered, server -> client
const CH_INPUT := 3  ## unreliable ordered, client -> server

# core 0-19
const HELLO := 0
const WELCOME := 1
const KICK := 2
const PLAYER_LEAVE := 4
const PLAYER_INFO := 5
const SESSION := 6
const WORLD_READY := 7
const SYNC_DONE := 8
const MODE_STATE := 9
const ANNOUNCE := 10
const LOADOUT := 11
const CHALLENGE := 240   ## S->C [32 random bytes] sent as soon as a client connects; HELLO must sign it
const PULSE := 630       ## S->C [] every PULSE_EVERY seconds to every connected client, so a client can tell within about 1.5 s that the server went quiet (ui/link_banner.gd)
const PULSE_EVERY := 0.4
# Wardrobe 380-399 (docs/WARDROBE.md section 9). 380-382, 385 (policy, sent by X3's Looks), 390-391 belong to the wardrobe screens.
const OUTFIT_SET := 380     ## C->S outfit
const OUTFIT := 381         ## S->all validated outfit
const OUTFIT_DENY := 382    ## S->C reason code per piece
const ITEM_NEED := 383      ## both ways [ids: concatenated 32-byte item ids, at most 8]
const ITEM_DATA := 384      ## both ways, world channel [id, part, total, bytes]
const LOOKS_POLICY := 385   ## S->C [level, item triangles, player triangles, accessories, uniform]
const SHELF_REQ := 386      ## C->S [page, filter]
const SHELF_LIST := 387     ## S->C [total, page, filter, heads]
const SHELF_PIN := 388      ## admin C->S [id, pin]
const ITEM_OFFER := 389     ## C->S [id, to_peer]; S->C [id, from name, item name, triangles, point]
const KIT_OFFER := 390
const KIT_ANSWER := 391
const ITEM_REPORT := 392    ## C->S [id, wearer, reason 1-6]
const REPORT_QUEUE := 393   ## S->admins [rows]
const MOD_ACTION := 394     ## admin C->S [action, id, peer]
const ITEM_HIDDEN := 395    ## S->all [id, hidden]
const BAKE_CHECK := 396     ## C->S [id, the client's bake hash ("" when it could not build it), wants the server's mesh]
const BAKE_ANSWER := 397    ## S->C [id, same hash, the server's hash, the server's mesh follows]
const BAKE_MESH := 398      ## S->C world channel [id, part, total, bytes]: the server's baked mesh of an item (ForgeWear.pack)
# A (world) 20-39
const CHUNK := 20
const CHUNK_ACK := 21
const BLOCK_REQ := 22
const BLOCK_SET := 23
const BLOCK_DENY := 24   ## S->C world channel [cell, the block the server holds there, session]: the client puts it back; one of an earlier session is ignored
const WORLD_INFO := 25   ## S->C before the first column of a streamed world: size, seed, view and collision radius
const COLUMN := 26       ## S->C one column (16 x 16 blocks, full height)
const COLUMN_DROP := 27  ## S->C columns the client may free
const BLOCK_SETW := 28   ## S->C edits with 32 bit coordinates (streamed worlds)
# B (props, tools) 40-79; C (player, combat) 80-99; E (modes, vehicles) 100-119; D (services, chat) 120-139.
# Owners declare their own ids as constants in their own files, inside their range.

const F := TYPE_FLOAT
const I := TYPE_INT
const S := TYPE_STRING
const V3 := TYPE_VECTOR3
const V3I := TYPE_VECTOR3I
const B := TYPE_BOOL
const ARR := TYPE_ARRAY
const DICT := TYPE_DICTIONARY
const BYTES := TYPE_PACKED_BYTE_ARRAY

static func check(data: Array, schema: Array) -> bool:
	if data.size() != schema.size(): return false
	for i in data.size():
		var v = data[i]
		if typeof(v) != schema[i]: return false
		match typeof(v):
			TYPE_FLOAT: if not is_finite(v): return false
			TYPE_VECTOR3: if not (v as Vector3).is_finite(): return false
			TYPE_STRING: if (v as String).length() > 512: return false
			TYPE_ARRAY: if (v as Array).size() > 64: return false
			TYPE_DICTIONARY: if (v as Dictionary).size() > 32: return false
			TYPE_PACKED_BYTE_ARRAY: if (v as PackedByteArray).size() > 4096: return false
	return true

# --- quantisation helpers -------------------------------------------------
const POS_MIN := Vector3(-64, -64, -64)  ## default worlds: positions cover -64..192 on each axis, ~4 mm steps
const POS_RANGE := 256.0
const LARGE_RANGE := 512.0   ## streamed worlds: a 512 m cube around a view origin, ~8 mm steps
const LARGE_GRID := 128.0    ## the origin snaps to this grid
const INTEREST := 176.0      ## streamed worlds: snapshots only carry things this close to the viewer (below 192, the encodable reach)

static var large := false    ## set by VoxelWorld on both sides when the world is streamed
static var pos_min := POS_MIN
static var pos_range := POS_RANGE

## Sender: encode the following positions relative to the viewer (no-op in default worlds). Call end_view() after.
static func begin_view(viewer: Vector3) -> void:
	if not large: return
	var o := (viewer / LARGE_GRID).round() * LARGE_GRID
	pos_min = o - Vector3.ONE * (LARGE_RANGE * 0.5); pos_range = LARGE_RANGE

static func end_view() -> void:
	pos_min = POS_MIN; pos_range = POS_RANGE

## True when `p` is within the snapshot interest of `viewer` (always in default worlds).
static func near(viewer: Vector3, p: Vector3) -> bool:
	return not large or (absf(p.x - viewer.x) < INTEREST and absf(p.z - viewer.z) < INTEREST and absf(p.y - viewer.y) < INTEREST)

## Snapshot header: the view origin (6 bytes) in streamed worlds, nothing otherwise. Call after begin_view().
static func write_origin(b: StreamPeerBuffer) -> void:
	if not large: return
	var o := (pos_min + Vector3.ONE * (LARGE_RANGE * 0.5)) / LARGE_GRID
	for i in 3: b.put_16(roundi(o[i]))

static func read_origin(b: StreamPeerBuffer) -> void:
	if not large: return
	var o := Vector3(b.get_16(), b.get_16(), b.get_16()) * LARGE_GRID
	pos_min = o - Vector3.ONE * (LARGE_RANGE * 0.5); pos_range = LARGE_RANGE

static func put_pos(b: StreamPeerBuffer, p: Vector3) -> void:
	for i in 3: b.put_u16(clampi(roundi((p[i] - pos_min[i]) / pos_range * 65535.0), 0, 65535))

static func get_pos(b: StreamPeerBuffer) -> Vector3:
	var v := Vector3()
	for i in 3: v[i] = b.get_u16() / 65535.0 * pos_range + pos_min[i]
	return v

## Smallest-three quaternion in 6 bytes.
static func put_quat(b: StreamPeerBuffer, q: Quaternion) -> void:
	q = q.normalized()
	var c: Array[float] = [q.x, q.y, q.z, q.w]
	var big := 0
	for i in 4: if absf(c[i]) > absf(c[big]): big = i
	var s := -1.0 if c[big] < 0.0 else 1.0
	var out: Array[int] = []
	for i in 4: if i != big: out.append(clampi(roundi((c[i] * s / 0.70710678 * 0.5 + 0.5) * 32767.0), 0, 32767))
	b.put_u16(out[0] | ((big & 1) << 15)); b.put_u16(out[1] | ((big >> 1) << 15)); b.put_u16(out[2])

static func get_quat(b: StreamPeerBuffer) -> Quaternion:
	var a := b.get_u16(); var d := b.get_u16(); var e := b.get_u16()
	var big := (a >> 15) | ((d >> 15) << 1)
	var o: Array[float] = []
	for r: int in [a & 0x7fff, d & 0x7fff, e & 0x7fff]: o.append((r / 32767.0 - 0.5) * 2.0 * 0.70710678)
	o.insert(big, sqrt(maxf(0.0, 1.0 - o[0] * o[0] - o[1] * o[1] - o[2] * o[2])))
	return Quaternion(o[0], o[1], o[2], o[3]).normalized()
