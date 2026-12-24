class_name LbDefs
extends RefCounted
## Logic blocks (moonshot 18): the block ids of the signal blocks and what they mean. Wire, switch, lamp and the five facing blocks (AND, OR, XOR, NOT, delay) are
## ordinary blocks in data/blocks.json (keys `lb_*`); the state that the eye should see lives in the id (`lb_wire` / `lb_wire_on`), the facing of a gate in four ids
## (`lb_and`, `lb_and_1`, `lb_and_2`, `lb_and_3` = north, east, south, west). Variants carry `"alt": "<base key>"` so the spawn menu and the middle-click pick show only the base.
enum {NONE, WIRE, SWITCH, LAMP, AND, OR, XOR, NOT, DELAY, PORT}
const BASES := {WIRE: "lb_wire", SWITCH: "lb_switch", LAMP: "lb_lamp", AND: "lb_and", OR: "lb_or", XOR: "lb_xor", NOT: "lb_not", DELAY: "lb_delay"}
const NAMES := {WIRE: "Signal wire", SWITCH: "Switch", LAMP: "Signal lamp", AND: "AND gate", OR: "OR gate", XOR: "XOR gate", NOT: "NOT gate", DELAY: "Delay", PORT: "Block port"}
const FACE_NAMES := ["north", "east", "south", "west"]
## Neighbours: the four horizontal directions in facing order, then up and down.
const DIRS: Array[Vector3i] = [Vector3i(0, 0, -1), Vector3i(1, 0, 0), Vector3i(0, 0, 1), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0)]
## The delay settings a USE cycles through, in seconds.
const DELAYS := [0.25, 0.5, 1.0, 2.0, 4.0]

static var _kind := PackedByteArray()      ## block id -> kind
static var _face := PackedByteArray()      ## block id -> facing 0..3
static var _on := PackedByteArray()        ## block id -> 1 for the lit variant
static var _ids := {}                      ## (kind * 8 + facing) * 2 + on -> block id
static var _built := false

static func ensure() -> void:
	if _built: return
	_kind.resize(maxi(Registry.blocks.size(), 1)); _face.resize(_kind.size()); _on.resize(_kind.size())
	for id in range(1, Registry.blocks.size()):
		var key := str(Registry.blocks[id].key)
		if not key.begins_with("lb_"): continue
		var on := key.ends_with("_on")
		var base := key.trim_suffix("_on")
		var f := 0
		if base.length() > 2 and base[base.length() - 2] == "_" and base[base.length() - 1] in ["1", "2", "3"]:
			f = int(base[base.length() - 1]); base = base.substr(0, base.length() - 2)
		for k: int in BASES:
			if BASES[k] == base:
				_kind[id] = k; _face[id] = f; _on[id] = 1 if on else 0
				_ids[(k * 8 + f) * 2 + (1 if on else 0)] = id
	_built = true

static func kind(id: int) -> int:
	ensure()
	return _kind[id] if id >= 0 and id < _kind.size() else NONE
static func facing(id: int) -> int: return _face[id] if id >= 0 and id < _face.size() else 0
static func is_on(id: int) -> bool: return id >= 0 and id < _on.size() and _on[id] == 1
static func id_for(k: int, f := 0, on := false) -> int:
	ensure()
	return int(_ids.get((k * 8 + f) * 2 + (1 if on else 0), 0))
static func is_facing_kind(k: int) -> bool: return k >= AND and k <= DELAY
static func is_gate(k: int) -> bool: return k >= AND and k <= NOT

## Facing (0 north, 1 east, 2 south, 3 west) of a player who looks along `yaw` (Godot yaw: 0 looks to -Z).
static func facing_of_yaw(yaw: float) -> int:
	var x := -sin(yaw); var z := -cos(yaw)
	if absf(x) > absf(z): return 1 if x > 0.0 else 3
	return 0 if z < 0.0 else 2

## The key of a `lb_*` block turned by `quarters` quarter turns (a pasted blueprint that is rotated keeps its gates pointing the right way).
static func turned_key(key: String, quarters: int) -> String:
	ensure()
	var id := Registry.block_id(key) if Registry.block_ids.has(key) else 0
	var k := kind(id)
	if id == 0 or not is_facing_kind(k): return key
	var to := id_for(k, posmod(facing(id) + quarters, 4), is_on(id))
	return str(Registry.blocks[to].key) if to != 0 else key
