class_name FloodCrews
extends RefCounted
## Crews of the flood mode: who sails on which boatyard, what a raft may cost and where a crew may build. A crew is one boatyard
## (map point "rafts"); with the "teams" option only the first and the third are used. The crew of a player lives in
## PlayerInfo.meta["crew"] on the server; clients read it from the mode state.
const NAMES := ["Orange", "Blue", "Green", "Purple"]
const COLORS := [Color(1.0, 0.55, 0.15), Color(0.3, 0.55, 1.0), Color(0.35, 0.85, 0.4), Color(0.72, 0.4, 0.95)]
const ORDER := [0, 2, 1, 3]            ## the order boatyards are filled: two players sit on opposite sides
const POINTS_PER_PLAYER := 90          ## raft points of every player, pooled by the crew
const ZONE_HALF := 11.0                ## a crew builds in a square of this half width around its boatyard
const ZONE_HEIGHT := 16.0
const PER_M3 := 4.0

## Raft points of a prop: its volume, plus a surcharge for explosives and gadgets. Vehicles cannot be spawned (0 = refused).
static func cost(def_id: String) -> int:
	var d: Dictionary = Registry.prop(def_id)
	if d.is_empty() or d.get("vehicle", false): return 0
	var s := Registry.prop_size(def_id)
	var c := maxi(1, roundi(s.x * s.y * s.z * PER_M3))
	if Materials.fuel[Materials.of_prop(def_id)] == Materials.FUSE: c += 4
	if d.get("gadget", "") != "": c += 3
	return c

static func color(i: int) -> Color: return COLORS[clampi(i, 0, COLORS.size() - 1)]

## True when `pos` is inside the building zone of the boatyard at `pad`.
static func in_zone(pad: Vector3, pos: Vector3) -> bool:
	return absf(pos.x - pad.x) <= ZONE_HALF and absf(pos.z - pad.z) <= ZONE_HALF and pos.y >= pad.y - 3.0 and pos.y <= pad.y + ZONE_HEIGHT
