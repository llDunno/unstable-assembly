class_name WorldSize
extends RefCounted
## World size choice: presets, parsing of the server.cfg / command line value (`world_size = huge` or `1024x128x1024`),
## and plain-language guidance. The measured technical limit is MAX_XZ x MAX_Y; everything below is only advice.

const PRESETS := {
	"standard": Vector3i(128, 48, 128), "wide": Vector3i(256, 64, 256), "large": Vector3i(512, 96, 512),
	"huge": Vector3i(1024, 128, 1024), "giant": Vector3i(2048, 256, 2048)}
const ORDER := ["standard", "wide", "large", "huge", "giant"]
const MAX_XZ := 4096     ## beyond this float precision of physics (about 0.5 mm per step at 4 km) and 16 bit view origins stop being safe
const MAX_Y := 512
const MIN_STREAM := 64

## "huge", "1024x128x1024" or "1024" (height 128). Anything else gives the default size.
static func parse(s: String) -> Vector3i:
	s = s.strip_edges().to_lower()
	if s == "": return VoxelWorld.SIZE
	if PRESETS.has(s): return PRESETS[s]
	var parts := s.replace(",", "x").split("x")
	var v := VoxelWorld.SIZE
	if parts.size() == 1 and parts[0].is_valid_int():
		var n := int(parts[0]); v = Vector3i(n, clampi(n / 8, 64, 256), n)
	elif parts.size() == 3 and parts[0].is_valid_int() and parts[1].is_valid_int() and parts[2].is_valid_int():
		v = Vector3i(int(parts[0]), int(parts[1]), int(parts[2]))
	else: return VoxelWorld.SIZE
	return fit(v)

## Multiples of 16, inside the technical limits.
static func fit(v: Vector3i) -> Vector3i:
	return Vector3i(clampi((v.x + 8) / 16 * 16, MIN_STREAM, MAX_XZ), clampi((v.y + 8) / 16 * 16, 32, MAX_Y), clampi((v.z + 8) / 16 * 16, MIN_STREAM, MAX_XZ))

## The size this server uses for `map`: default unless the map can stream and a size was asked for.
static func resolve(map: MapDef) -> Vector3i:
	if not map.large_ok(): return VoxelWorld.SIZE
	var s := str(Config.sv("world_size", ""))
	return map.default_size() if s == "" else parse(s)

static func label(v: Vector3i) -> String: return "%d x %d x %d" % [v.x, v.y, v.z]

## Rough numbers for the warning text: server memory in MB for the terrain in memory, grows with players.
static func memory_mb(players: int) -> int: return 120 + 18 * players

static func advice(key: String) -> String:
	match key:
		"standard": return "Works on any computer. The whole world is loaded at once."
		"wide": return "Streamed world. Fine for a home PC and about 8 friends."
		"large": return "Streamed world with a long walk between places. A normal PC hosts up to about 8 players."
		"huge": return "Warning: needs a reasonably strong host (4+ cores). Terrain is created while you explore, and every player keeps roughly 5 to 10 MB of the world in the host's memory."
		"giant": return "Warning: very large, meant for a strong dedicated server. Exploring creates terrain constantly (CPU), saved changes grow on disk, and more than 8 players is not recommended."
	return ""
