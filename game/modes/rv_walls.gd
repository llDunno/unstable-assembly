class_name RvWalls
extends RvBase
## TEAM V3, Hide and Seek variant "Inside The Walls" (idea 122). Hiders may dig into the ground and seal themselves in with blocks,
## during the hiding phase and during the hunt. Seekers have ten digs each (the block in their hand breaks blocks, nothing else)
## and a listening tool: a heartbeat sounds by itself when a hider is within 3 m, and the tool (key B or the button) tells how close
## the nearest hider is, up to 12 m, and whether they are above or below. Tagging needs a clear line: no tagging through a wall.
const DIGS := 10
const HEARD_RADIUS := 3.0
const BANDS := [3.0, 6.0, 12.0]     ## band 3 / 2 / 1 distances in metres
## Hiders dig at most this many blocks below the ground of the map. A deeper hole would need more than the seekers' 10 digs to open,
## and a hider nobody can reach would win every round.
const MAX_DEPTH := 4
const TOOL_GAP := 1.2
const BEAT_GAP := 1.5
var _tool_at := {}
var _beat_t := 0.0

func key() -> String: return "walls"
func rules() -> Array:
	return ["Hiders can dig into the ground (4 blocks deep at most) and seal themselves in with blocks.",
		"Seekers have 10 digs each (the block in your hand digs) and a listening tool: a heartbeat sounds within 3 m, and B (or the button) says how close the nearest hider is and whether they are above or below.",
		"You cannot tag through a wall: dig down to them."]
func chip() -> String: return ""
func extra() -> Dictionary:
	var d := {}
	for p: PlayerInfo in mode.members(2): d[p.id] = digs_left(p)
	return {"digs": d, "max": DIGS}

func digs_left(p: PlayerInfo) -> int: return maxi(0, DIGS - int(p.meta.get("digs_used", 0)))

func play_started() -> void:
	for p: PlayerInfo in mode.members(): p.meta["digs_used"] = 0
	mode.push_state()

func joined(p: PlayerInfo) -> void: p.meta["digs_used"] = 0

# --- rules ----------------------------------------------------------------------------------------------------------
func too_deep(cell: Vector3i) -> bool:
	return float(cell.y) < floorf(world.map.surface_y(cell.x, cell.z)) - float(MAX_DEPTH)

func can_edit(p: PlayerInfo, cell: Vector3i, id: int) -> bool:
	if p.team == 1:
		if id == 0 and too_deep(cell):
			mode.announce_to(p, "Too deep: seekers could never reach you", BYTheme.AMBER, 1.5)
			return false
		return mode.phase == GameMode.Phase.BUILD or mode.phase == GameMode.Phase.PLAY
	return mode.phase == GameMode.Phase.PLAY and p.team == 2 and id == 0 and digs_left(p) > 0

func loadout(p: PlayerInfo) -> Array:
	if p.team == 1 and mode.phase == GameMode.Phase.PLAY: return ["block:planks", "block:stone", "block:concrete"]
	if p.team == 2 and mode.phase == GameMode.Phase.PLAY:
		var l: Array = []
		if HideSeek.melee_item() != "": l.append(HideSeek.melee_item())
		if digs_left(p) > 0: l.append("block:planks")
		return l
	return []

## A seeker's dig was made: count it and take the block out of the hand after the last one.
func block_changed(_cell: Vector3i, old: int, new: int, by: int) -> void:
	var p: PlayerInfo = Game.players.get(by)
	if p == null or p.team != 2 or mode.phase != GameMode.Phase.PLAY or old == 0 or new != 0: return
	p.meta["digs_used"] = int(p.meta.get("digs_used", 0)) + 1
	var left_n := digs_left(p)
	mode.announce_to(p, "Digs left: %d" % left_n, BYTheme.AMBER, 1.2)
	if left_n == 0: Game.set_loadout(p, mode.get_loadout(p))
	mode.push_state()

## Seekers tag with a clear line only.
func clear_line(a: PlayerInfo, b: PlayerInfo) -> bool:
	var space := world.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(a.position + Vector3.UP * 1.0, b.position + Vector3.UP * 1.0, Layers.WORLD)
	return space.intersect_ray(q).is_empty()

# --- listening ------------------------------------------------------------------------------------------------------
## [band 0..3, vertical -1 below / 0 level / 1 above, metres] for the nearest living hider, or [0, 0, 0] when none is near.
func reading(s: PlayerInfo) -> Array:
	var best := 1e9; var dy := 0.0
	for h: PlayerInfo in mode.members(1):
		if not h.alive: continue
		var d := (h.position + Vector3.UP).distance_to(s.position + Vector3.UP)
		if d < best: best = d; dy = h.position.y - s.position.y
	var band := 0
	if best <= BANDS[0]: band = 3
	elif best <= BANDS[1]: band = 2
	elif best <= BANDS[2]: band = 1
	var vert := 1 if dy > 1.2 else (-1 if dy < -1.2 else 0)
	return [band, vert if band > 0 else 0, snappedf(best, 0.1) if band > 0 else 0.0]

func on_listen(peer: int) -> void:
	var s: PlayerInfo = Game.players.get(peer)
	if s == null or s.team != 2 or not s.alive or mode.phase != GameMode.Phase.PLAY or not applies(): return
	var now := Time.get_ticks_msec() / 1000.0
	if now < float(_tool_at.get(peer, 0.0)): return
	_tool_at[peer] = now + mode.sc(TOOL_GAP)
	Net.send(peer, RoundVariants.LISTEN_REPLY, reading(s))

func tick(dt: float) -> void:
	if mode.phase != GameMode.Phase.PLAY or not applies(): return
	_beat_t -= dt
	if _beat_t > 0.0: return
	_beat_t = mode.sc(BEAT_GAP)
	for s: PlayerInfo in mode.members(2):
		if not s.alive: continue
		var r := reading(s)
		if int(r[0]) == 3: Net.send(s.id, RoundVariants.LISTEN_REPLY, r)
