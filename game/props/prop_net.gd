class_name PropNet
## OWNER B. Message ids 40-79 (props, constraints, tools) and small shared helpers.
const SPAWN_REQ := 40     ## C->S [def_id, pos, yaw, frozen]
const UNDO_REQ := 41      ## C->S []
const CLEANUP_REQ := 42   ## C->S []
const ADD := 43           ## S->C [fresh, entries]; entry = [pid, def_index, xf, owner, frozen, tint, held_peer, grab_local, held_kind]
const DEL := 44           ## S->C [pid, broke]
const STATE := 45         ## S->C [pid, frozen, tint, owner]
const POSE := 46          ## S->C [bytes] exact poses of props that fell asleep: tick u16, then pid u16 + 7 floats
const SNAP := 47          ## S->C unreliable [bytes]: tick u16, then pid u16 + Proto.put_pos + Proto.put_quat (14 bytes each)
const CON_ADD := 48       ## S->C [entries]; entry = [cid, kind, a, b, owner, params]
const CON_DEL := 49       ## S->C [cid]
const TOOL_REQ := 50      ## C->S [tool, action, pid, pos, normal, f]
const TOOL_AIM := 51      ## C->S unreliable [dir, dist]
const HELD := 52          ## S->C [pid, peer, grab_local, kind]
const DENY := 53          ## S->C [reason]
const THRUST := 54        ## C->S [on]
const THRUST_STATE := 55  ## S->C [peer, on]
const FX := 56            ## S->C [name, pos, color]
const SEL := 57           ## S->C [pid] weld/rope/axis selection highlight (0 clears)
const TEST_A := 78        ## reserved for tests
const TEST_B := 79

const MAX_SNAP_PROPS := 48
const SNAP_HZ := 20.0
const REACH := 12.0
const TOOL_RANGE := 60.0

## Token bucket shared by the managers: store maps peer -> [tokens, last_time].
static func take(store: Dictionary, peer: int, rate: float, burst: float) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	var t: Array = store.get_or_add(peer, [burst, now])
	t[0] = minf(burst, t[0] + (now - t[1]) * rate); t[1] = now
	if t[0] < 1.0: return false
	t[0] -= 1.0
	return true

## True if u16 tick a is newer than b (wrap-around aware).
static func newer(a: int, b: int) -> bool:
	return a != b and ((a - b) & 0xffff) < 0x8000

static func player_info(peer: int) -> PlayerInfo:
	return Game.players.get(peer)
