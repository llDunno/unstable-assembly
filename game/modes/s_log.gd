class_name SLog
extends RefCounted
## OWNER S. Input logs. One tick is three bytes: key bits and the view yaw quantised to 16 bits. The run simulation takes
## exactly these values, so a log replays to the same state on every machine.
const FWD := 1
const BACK := 2
const LEFT := 4
const RIGHT := 8
const JUMP := 16
const RESTART_STAGE := 32
const RESTART_MAP := 64
const MAX_BYTES := 3 * 40000

static func quant_yaw(yaw: float) -> int: return int(roundf(wrapf(yaw, 0.0, TAU) / TAU * 65536.0)) & 0xffff
static func yaw_of(q: int) -> float: return q / 65536.0 * TAU

static func keys_from(move: Vector2, jump: bool, restart_stage: bool, restart_map: bool) -> int:
	var k := 0
	if move.y < -0.3: k |= FWD
	if move.y > 0.3: k |= BACK
	if move.x < -0.3: k |= LEFT
	if move.x > 0.3: k |= RIGHT
	if jump: k |= JUMP
	if restart_stage: k |= RESTART_STAGE
	if restart_map: k |= RESTART_MAP
	return k

static func push(log: PackedByteArray, keys: int, yaw_q: int) -> void:
	log.append(keys); log.append(yaw_q & 0xff); log.append(yaw_q >> 8)

static func count(log: PackedByteArray) -> int: return log.size() / 3
static func keys_at(log: PackedByteArray, i: int) -> int: return log[i * 3]
static func yaw_q_at(log: PackedByteArray, i: int) -> int: return log[i * 3 + 1] | (log[i * 3 + 2] << 8)

static func pack(log: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray(); out.resize(4); out.encode_u32(0, log.size())
	out.append_array(log.compress(FileAccess.COMPRESSION_DEFLATE))
	return out

static func unpack(b: PackedByteArray) -> PackedByteArray:
	if b.size() < 6: return PackedByteArray()
	var n := b.decode_u32(0)
	if n > MAX_BYTES or n % 3 != 0: return PackedByteArray()
	var raw := b.slice(4).decompress(n, FileAccess.COMPRESSION_DEFLATE)
	return raw if raw.size() == n else PackedByteArray()
