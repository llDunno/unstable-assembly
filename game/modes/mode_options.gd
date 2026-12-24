class_name ModeOptions
extends RefCounted
## Host options of the modes. Until now they existed only as server.cfg keys (barricade_waves, deadlands_days,
## deadlands_pvp, lastzone_squad). A mode declares them here as a small list, the host dialog and the pause menu draw
## the controls from it, and every change goes through Config so that the mode reads it with Config.sv() as before.
## Option = {key, label, kind: "bool" | "choice" | "int", default, [values, names] for choice, [min, max] for int, help}.
const POWER := {"key": "factory_power", "label": "Machines need power", "kind": "bool", "default": true,
	"help": "Assemblers, loaders and other machines only work on a power net (a generator or a water wheel). Off: they run free."}
const OVERNIGHT := {"key": "overnight", "label": "Overnight machines", "kind": "bool", "default": false,
	"help": "While nobody is online, chips and logic blocks inside the area of a working Anchor keep running at a low speed (up to the Anchor's hour limit). Off: only the machines run, from their measured rates."}
## The modes where props may break blocks; the variant is a level (impact/impact_breaks.gd) and the default differs per mode.
const IMPACT_MODES := ["sandbox", "fortwars", "barricade", "deadlands", "lastzone", "laststand", "koth", "brawl", "gungame", "flood", "skystack"]
const TABLE := {
	"sandbox": [POWER, OVERNIGHT],
	"millrace": [POWER, OVERNIGHT, {"key": "factory_pause_unwatched", "label": "Pause unwatched factories", "kind": "bool", "default": true,
		"help": "Machines far from every player and every Anchor stand still. Off: the whole world works all the time (needs a strong server)."}],
	"racecircuit": [{"key": "race_laps", "label": "Laps", "kind": "int", "default": 3, "min": 1, "max": 9, "help": "Laps of the circuit."}],
	"flood": [{"key": "flood_crews", "label": "Crews", "kind": "choice", "default": 0, "values": [0, 1, 2],
		"names": ["Automatic", "Everybody on their own raft", "Two teams"], "help": "Who shares a boatyard and a raft."}],
	"timeloop": [{"key": "timeloop_minutes", "label": "Time limit", "kind": "choice", "default": 25, "values": [15, 25, 40], "names": ["15 minutes", "25 minutes", "40 minutes"],
		"help": "How long the whole run may take. The loop itself is always 30 seconds."}],
	"heist": [{"key": "heist_build_minutes", "label": "Build time", "kind": "choice", "default": 8, "values": [4, 6, 8], "names": ["4 minutes", "6 minutes", "8 minutes"], "help": "How long both teams build their vaults."},
		{"key": "heist_attack_minutes", "label": "Break-in time", "kind": "choice", "default": 4, "values": [3, 4, 5], "names": ["3 minutes", "4 minutes", "5 minutes"], "help": "How long the thieves have in each of the two break-ins."}],
	"telephone": [{"key": "telephone_build_seconds", "label": "Build time", "kind": "choice", "default": 90, "values": [60, 90, 120], "names": ["60 seconds", "90 seconds", "120 seconds"], "help": "How long each build step takes."},
		{"key": "telephone_typing", "label": "Players type the names", "kind": "bool", "default": true, "help": "Off: names are picked from a ready-made list, nobody types. Also the case when chat is switched off."}],
	"barricade": [{"key": "barricade_waves", "label": "Waves", "kind": "choice", "default": 0, "values": [0, 5, 10],
		"names": ["Players vote", "5 waves (15 min)", "10 waves (30 min)"], "help": "Fix the length of the run instead of letting players vote."}],
	"deadlands": [
		{"key": "deadlands_days", "label": "Days", "kind": "int", "default": 1, "min": 1, "max": 7, "help": "Day and night cycles in one run."},
		{"key": "deadlands_pvp", "label": "Player damage", "kind": "bool", "default": false, "help": "Let players hurt each other."}],
	"lastzone": [{"key": "lastzone_squad", "label": "Squad size", "kind": "choice", "default": 0, "values": [0, 1, 2, 3, 4],
		"names": ["Automatic", "Solo", "Duos", "Trios", "Squads of four"], "help": "How many players share a squad."}],
}
## For every mode with rounds: the twist system.
const ROUNDS := [
	{"key": "mutators", "label": "Round twists", "kind": "bool", "default": true, "help": "At the end of a round players can vote for a twist such as low gravity. Without a vote the next round has the normal rules."},
	{"key": "mutator_ballot", "label": "Mid-round rule ballot", "kind": "bool", "default": false, "help": "Halfway through a round players vote on one more twist. Off unless you turn it on."},
]

static func for_mode(mode_id: String) -> Array:
	var out: Array = (TABLE.get(mode_id, []) as Array).duplicate()
	if mode_id in IMPACT_MODES: out.append(impact_option(mode_id))
	out.append_array(RoundVariants.options(mode_id))
	out.append_array(V4Variants.options_for(mode_id))
	if Registry.MODES.has(mode_id) and mode_id not in ["sandbox", "slipstream", "millrace", "timeloop", "telephone", "heist"]: out.append_array(ROUNDS)
	return out

## "Props break blocks": off, soft blocks, walls, everything. The default is the mode's own (ImpactBreaks.DEFAULTS).
static func impact_option(mode_id: String) -> Dictionary:
	return {"key": "impact_blocks", "label": "Props break blocks", "kind": "choice", "default": ImpactBreaks.level_default(mode_id), "values": [0, 1, 2, 3], "names": ImpactBreaks.LEVEL_NAMES,
		"help": "Fast, heavy props break the blocks they hit: soft ones (planks, glass, dirt), walls too (up to concrete), or everything. A thrown fridge goes through planks and bounces off concrete."}

static func find(mode_id: String, key: String) -> Dictionary:
	for o: Dictionary in for_mode(mode_id): if o.key == key: return o
	return {}

static func value(o: Dictionary) -> Variant: return Config.sv(o.key, o.default)

## The same option as a string the config understands, clamped to what the declaration allows. "" = not valid.
static func clean(o: Dictionary, v: Variant) -> String:
	match o.kind:
		"bool": return "true" if str(v).to_lower() in ["1", "true", "yes", "on"] else "false"
		"int":
			if not str(v).is_valid_int(): return ""
			return str(clampi(int(str(v)), int(o.min), int(o.max)))
		"choice":
			if not str(v).is_valid_int() or int(str(v)) not in o.values: return ""
			return str(int(str(v)))
	return ""

static func set_value(o: Dictionary, v: Variant) -> bool:
	var s := clean(o, v)
	if s == "": return false
	Config.args[o.key] = s
	return true

## key -> current value, for the mode state that clients show.
static func snapshot(mode_id: String) -> Dictionary:
	var d := {}
	for o: Dictionary in for_mode(mode_id): d[o.key] = value(o)
	return d
