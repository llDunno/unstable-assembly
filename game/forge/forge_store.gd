class_name ForgeStore
extends RefCounted
## Client-side and server-side storage of baked custom props (binary parts that do not live in Registry.props), plus the
## visuals that wait for a bake to arrive. Cleared whenever a World is built.
static var bakes := {}      ## def id -> {mesh: PackedByteArray (raw FGM1), lod: PackedByteArray, ids: PackedByteArray, mat: int}
static var hidden := {}     ## def id -> true: the host hid it
static var visuals := {}    ## def id -> Array of ForgeVisual nodes (refreshed when a bake or a hide arrives)

static func clear() -> void:
	bakes.clear(); visuals.clear(); hidden.clear()

static func put(id: String, bake: Dictionary) -> void:
	bakes[id] = bake
	for v: Variant in visuals.get(id, []):
		if is_instance_valid(v): v.call("refresh")

static func has_bake(id: String) -> bool: return bakes.has(id)
