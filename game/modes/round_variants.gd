class_name RoundVariants
extends RefCounted
## TEAM V3. Named round variants of the seven round modes. A variant changes a mode's rules, so it is a host option
## (mode_options.gd, host dialog, pause menu) and the end-screen vote of that mode offers it as one more choice; the
## normal rules stay as they were. Every variant is a small helper class (RvBase, files rv_*.gd) that the mode creates
## when it starts: the mode calls its hooks, RoundMode.state() carries its state to the clients (state["rv"]) and
## RvClient shows the rules and the panels. Message ids 580 to 589.
const PICK := 580          ## C->S [layout index] the player in last place picks the next arena layout (Brawl)
const LISTEN := 581        ## C->S [] a seeker uses the listening tool (Hide and Seek)
const LISTEN_REPLY := 582  ## S->C [band 0..3, vertical -1/0/1, metres] the answer to LISTEN
const TABLE := {
	"fortwars": {"key": "fortwars_swap", "name": "Swap Sides", "script": "res://modes/rv_swap.gd",
		"help": "Two halves. After the first the teams swap forts and attack what they designed."},
	"skystack": {"key": "skystack_tower", "name": "One Shared Tower", "script": "res://modes/rv_tower.gd",
		"help": "Up to six players stack one tower in turns of ten seconds. Whoever brings it down is out."},
	"prophunt": {"key": "prophunt_spot", "name": "Spot The Difference", "script": "res://modes/rv_spot.gd",
		"help": "Seekers study the room and leave, hiders add themselves, seekers come back and look for what changed."},
	"brawl": {"key": "brawl_rearrange", "name": "Last Place Rearranges", "script": "res://modes/rv_rearrange.gd",
		"help": "Every minute the player in last place picks the next cover layout of the arena."},
	"koth": {"key": "koth_grows", "name": "The Hill Grows", "script": "res://modes/rv_hill.gd",
		"help": "Every ten seconds the hill is held, a pillar under it rises one block."},
	"gungame": {"key": "gungame_rungs", "name": "Not All Rungs Are Guns", "script": "res://modes/rv_rungs.gd",
		"help": "Four rungs of the ladder need a gravity gun, a barrel, a vehicle or a trap instead of a gun."},
	"hideseek": {"key": "hideseek_walls", "name": "Inside The Walls", "script": "res://modes/rv_walls.gd",
		"help": "Hiders may dig into the ground and seal themselves in. Seekers get ten digs and a listening tool."},
}

static func has(mode_id: String) -> bool: return TABLE.has(mode_id)
static func key_of(mode_id: String) -> String: return str(TABLE[mode_id].key) if TABLE.has(mode_id) else ""
static func name_of(mode_id: String) -> String: return str(TABLE[mode_id].name) if TABLE.has(mode_id) else ""

## The host option of the mode's variant, in the shape of mode_options.gd, or an empty list.
static func options(mode_id: String) -> Array:
	if not TABLE.has(mode_id): return []
	var t: Dictionary = TABLE[mode_id]
	return [{"key": t.key, "label": "Variant: " + str(t.name), "kind": "bool", "default": false, "help": t.help}]

static func is_on(mode_id: String) -> bool:
	return TABLE.has(mode_id) and bool(Config.sv(str(TABLE[mode_id].key), false))

## Called by RoundMode.on_start: the helper of this mode's variant, or null when the normal rules are chosen.
static func make(mode: RoundMode) -> RvBase:
	if not is_on(mode.id): return null
	return (load(str(TABLE[mode.id].script)) as GDScript).new(mode) as RvBase

## Network handlers every peer registers with its mode (only the server's run).
static func net_setup(mode: RoundMode) -> void:
	Net.on_server(PICK, func(peer: int, d: Array): if mode.rv != null: mode.rv.on_pick(peer, int(d[0])), [Proto.I], 4.0)
	Net.on_server(LISTEN, func(peer: int, _d: Array): if mode.rv != null: mode.rv.on_listen(peer), [], 4.0)

# --- the vote ------------------------------------------------------------------------------------
## One more option for the end screen: the rematch with the variant switched the other way round. [] when the mode has none.
static func vote_option(mode: RoundMode, label_of: Callable) -> Array:
	if not TABLE.has(mode.id): return []
	var on := is_on(mode.id)
	var t: Dictionary = TABLE[mode.id]
	var label: String = str(label_of.call(mode.id, Game.map_id))
	return [Game.map_id, mode.id, ("Normal rules: " if on else (str(t.name) + ": ")) + label, {"key": t.key, "value": not on}]

## The winning option may carry a variant switch (4th entry): write it to the config before the next world is made.
static func apply_vote(opt: Array) -> void:
	if opt.size() < 4 or not (opt[3] is Dictionary) or not (opt[3].has("key") and opt[3].has("value")): return   # V4 options carry {config key: int} instead
	Config.args[str(opt[3].key)] = "true" if bool(opt[3].value) else "false"
