class_name Mutators
extends RefCounted
## The twelve round mutators (docs/LOOP_AND_CLIPS.md A2) and the rules for which mode may use which. A mutator is a
## rule override applied by MxRules through the hooks of RoundMode; this file holds only the catalogue, the draw and
## the queue that carries a choice from the end screen of one round into the world of the next.
const ALL := {
	"low_gravity": {"name": "Low gravity", "desc": "Everyone and everything falls slowly."},
	"one_hit": {"name": "One-hit blasters", "desc": "One hit from anyone and you are out."},
	"giant_props": {"name": "Giant props", "desc": "Every prop is almost twice as big."},
	"slippery": {"name": "Slippery floor", "desc": "Ice rules: starting and stopping take time."},
	"no_jumping": {"name": "No jumping", "desc": "The floor is all you get."},
	"double_speed": {"name": "Double speed", "desc": "Everybody runs twice as fast."},
	"barrel_rain": {"name": "Barrel rain", "desc": "Explosive barrels fall from the sky every 30 seconds."},
	"physgun_only": {"name": "Physgun only", "desc": "No guns. Throw things at each other."},
	"tiny_pads": {"name": "Tiny pads", "desc": "The stack pads shrink to 4 by 4."},
	"fog": {"name": "Fog", "desc": "You cannot see further than a few blocks."},
	"barrel_people": {"name": "Everyone is a barrel", "desc": "Nobody can tell who is who."},
	"swap_places": {"name": "Swap places", "desc": "Two players trade places every 45 seconds."},
	"wrecking": {"name": "Wrecking props", "desc": "Fast, heavy props break the walls they hit."},
}
const COMMON := ["low_gravity", "slippery", "double_speed", "fog"]
## Per mode: the mutators that make sense there. A mode that is not listed gets none.
const FOR_MODE := {
	"brawl": ["low_gravity", "one_hit", "giant_props", "slippery", "no_jumping", "double_speed", "barrel_rain", "physgun_only", "fog", "barrel_people", "swap_places", "wrecking"],
	"fortwars": ["low_gravity", "giant_props", "slippery", "double_speed", "barrel_rain", "fog", "swap_places", "wrecking"],
	"skystack": ["low_gravity", "giant_props", "slippery", "no_jumping", "double_speed", "tiny_pads", "fog", "swap_places"],
	"prophunt": ["low_gravity", "slippery", "double_speed", "fog"],
	"hideseek": ["low_gravity", "slippery", "double_speed", "fog"],
	"traitor": ["low_gravity", "one_hit", "slippery", "double_speed", "fog"],
	"gungame": ["low_gravity", "one_hit", "slippery", "no_jumping", "double_speed", "barrel_rain", "fog", "barrel_people", "swap_places"],
	"koth": ["low_gravity", "one_hit", "giant_props", "slippery", "double_speed", "barrel_rain", "physgun_only", "fog", "barrel_people", "swap_places", "wrecking"],
	"racecircuit": ["low_gravity", "slippery", "double_speed", "fog", "barrel_rain"], "racedownhill": ["low_gravity", "slippery", "fog", "barrel_rain"], "racerelay": ["low_gravity", "slippery", "double_speed", "fog"],
	"flood": ["low_gravity", "one_hit", "giant_props", "double_speed", "barrel_rain", "physgun_only", "fog"],
	"deadlands": COMMON + ["wrecking"], "lastzone": COMMON + ["wrecking"], "barricade": COMMON, "laststand": COMMON,
}
const MAX_ACTIVE := 3
const NONE := ""   ## the vote's "No twist"

## Carried from the end of one round into the next world (the world is rebuilt every round, statics are not).
static var queue: Array = []
static var chain := false       ## true when the next world follows a finished round, so it must have a twist

static var _stamp := 0

## A new host or join (even with the same process) starts with no Game Master, night or queued twist from the one before.
static func network_session_check() -> void:
	var peer := Net.multiplayer.multiplayer_peer
	var s := peer.get_instance_id() if peer != null else 0
	if s == _stamp: return
	_stamp = s
	queue = []; chain = false
	MxGm.peer = 0
	MxNight.reset()

static func allowed(mode_id: String) -> Array:
	if CartLibrary.is_cart_mode(mode_id): return _cart_allowed(mode_id)
	return FOR_MODE.get(mode_id, [])

## A cartridge takes the twists that fit its own settings: the common ones, the fighting ones when players can hurt each other,
## giant props when they may spawn props.
static func _cart_allowed(mode_id: String) -> Array:
	var out: Array = COMMON.duplicate()
	var c := CartLibrary.of_mode(mode_id)
	if c != null:
		if c.pvp: out.append_array(["one_hit", "physgun_only", "barrel_people"])
		if c.spawn_props: out.append("giant_props")
		if c.teams == false and c.pvp: out.append("swap_places")
	return out
static func is_allowed(mode_id: String, id: String) -> bool: return id in allowed(mode_id)
static func title(id: String) -> String: return "No twist" if id == NONE else str(ALL.get(id, {}).get("name", id))
static func blurb(id: String) -> String: return "The normal rules." if id == NONE else str(ALL.get(id, {}).get("desc", ""))

## Up to `n` mutators allowed in every one of `modes`; when that leaves too few, the first mode's own list fills up.
static func draw(all_modes: Array, n: int, exclude: Array = []) -> Array:
	var modes := all_modes.filter(func(m: String): return not allowed(m).is_empty())   # a mode without twists accepts anything
	if modes.is_empty(): return []
	var pool: Array = []
	for id: String in ALL:
		if id in exclude: continue
		var ok := true
		for m: String in modes: if not is_allowed(m, id): ok = false
		if ok: pool.append(id)
	pool.shuffle()
	if pool.size() < n and not modes.is_empty():
		var extra: Array = allowed(modes[0]).filter(func(id): return id not in pool and id not in exclude)
		extra.shuffle()
		pool.append_array(extra)
	return pool.slice(0, n)

## The queued mutators that this mode accepts. A round that follows another has the normal rules unless players voted for a twist (or a host queued one);
## only a challenge night (`chain`) draws one for every round, and it says so before it starts.
static func take_for(mode_id: String) -> Array:
	var out: Array = queue.filter(func(id): return is_allowed(mode_id, id)).slice(0, MAX_ACTIVE)
	if out.is_empty() and chain:
		out = draw([mode_id], 1, ["wrecking"])   # props break walls only when somebody chose it
	queue = []; chain = false
	return out
