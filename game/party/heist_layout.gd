class_name HeistLayout
extends RefCounted
## Team V5, Heist Night: where everything stands on Vault Row. Two vaults of 32 x 32 blocks (bedrock walls 24 high, a 5 x 5 gate in the south wall), the
## build area inside them (30 x 22 x 30 above a concrete floor), the core against the back wall, a glass balcony over the back wall where the defenders
## watch during the break-in, and a yard in front of every gate.
const SIZE := 32
const FLOOR_Y := 4
const BUILD_H := 22          ## building reaches y 5 .. 26
const WALL_TOP := 28
const GATE_W := 5
const GATE_H := 5
const DECK_Y := 29           ## the balcony floor (glass); players stand on y 30

## Minimum corner of the outer vault of a team (1 or 2).
static func vault_min(team: int) -> Vector3i: return Vector3i(10 if team <= 1 else 86, FLOOR_Y, 24)
static func interior_min(team: int) -> Vector3i: return vault_min(team) + Vector3i(1, 1, 1)
static func interior_max(team: int) -> Vector3i: return vault_min(team) + Vector3i(SIZE - 2, BUILD_H, SIZE - 2)
static func gate_x(team: int) -> int: return vault_min(team).x + SIZE / 2 - 1    ## the middle column of the gate
static func in_interior(team: int, c: Vector3i) -> bool:
	var a := interior_min(team); var b := interior_max(team)
	return c.x >= a.x and c.x <= b.x and c.y >= a.y and c.y <= b.y and c.z >= a.z and c.z <= b.z
static func point_inside(team: int, p: Vector3) -> bool: return in_interior(team, Vector3i(p.floor()))

## The core: 2 x 2 x 2 against the back wall, in the colour of the defenders.
static func core_min(team: int) -> Vector3i: return Vector3i(vault_min(team).x + SIZE / 2 - 1, FLOOR_Y + 1, vault_min(team).z + 3)
static func core_key(team: int) -> String: return "core_red" if team <= 1 else "core_blue"
static func core_center(team: int) -> Vector3: return Vector3(core_min(team)) + Vector3.ONE

## True for cells the defenders may not build in: the shell around the core (one block all round) and the way from the gate to the core's front.
static func reserved(team: int, c: Vector3i) -> bool:
	var k := core_min(team)
	if c.x >= k.x - 1 and c.x <= k.x + 2 and c.y >= k.y - 1 and c.y <= k.y + 2 and c.z >= k.z - 1 and c.z <= k.z + 2: return true
	var v := vault_min(team)
	var gx := gate_x(team)
	return c.x >= gx - 2 and c.x <= gx + 2 and c.y >= FLOOR_Y + 1 and c.y <= FLOOR_Y + GATE_H and c.z >= v.z + SIZE - 4 and c.z <= v.z + SIZE - 2

## The cell in front of the core where the way from the gate ends.
static func goal_cell(team: int) -> Vector3i: return core_min(team) + Vector3i(0, 0, 2)
static func start_cell(team: int) -> Vector3i: return Vector3i(gate_x(team), FLOOR_Y + 1, vault_min(team).z + SIZE - 2)

## Does a player standing at `feet` touch the core of `team`?
static func touches_core(team: int, feet: Vector3) -> bool:
	var k := Vector3(core_min(team))
	return feet.x > k.x - 0.8 and feet.x < k.x + 2.8 and feet.z > k.z - 0.8 and feet.z < k.z + 2.8 and feet.y > k.y - 0.6 and feet.y < k.y + 2.6

static func defender_xf(team: int, slot: int) -> Transform3D:
	var v := vault_min(team)
	var at := Vector3(v.x + SIZE / 2 + (float(slot % 5) - 2.0) * 1.6, float(FLOOR_Y + 1), v.z + SIZE - 6 - float(slot / 5) * 1.6)
	return MapUtil.face(at, Vector3(at.x, at.y, v.z))

## The yard in front of the gate, where the attackers start.
static func attacker_xf(team: int, slot: int) -> Transform3D:
	var v := vault_min(team)
	var at := Vector3(gate_x(team) + 0.5 + (float(slot % 5) - 2.0) * 1.8, float(FLOOR_Y + 1), v.z + SIZE + 4.0 + float(slot / 5) * 1.6 + float(slot % 2) * 2.2)   # every second thief a step back: nobody stands beside the next one's camera
	return MapUtil.face(at, Vector3(gate_x(team) + 0.5, at.y, v.z + SIZE))   # every thief looks at the gate (before: straight ahead, so the first slots faced the wall beside it)

## The balcony over the back wall, where the defenders of `team` watch (they are frozen there).
static func deck_xf(team: int, slot: int) -> Transform3D:
	var v := vault_min(team)
	var at := Vector3(v.x + SIZE / 2 + (float(slot % 5) - 2.0) * 1.5 + 0.5, float(DECK_Y + 1), v.z + 2.0 + float(slot / 5) * 1.4)
	return MapUtil.face(at, Vector3(at.x, 8, v.z + 4))
