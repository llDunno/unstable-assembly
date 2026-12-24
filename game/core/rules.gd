class_name Rules
extends RefCounted
## Host rules of the depth layer: what nature may do. Elements take a level: "off" (does nothing), "contained"
## (acts, but stops 32 cells from where a player started it), "on". Read them through Config.rule(); change them
## with Config.set_rule() or the /rule command. Order of precedence: live (/rule), command line `--rule_fire=on`,
## server.cfg `[rules]` as `sandbox.fire="on"` (one mode) or `fire="on"` (all modes), then DEFAULTS for the mode,
## then DEFAULTS for every mode. All numbers and defaults are guesses to tune (docs/DEPTH.md section 2).

const LEVELS := ["off", "contained", "on"]
const CONTAIN_RADIUS := 32   ## cells from the start of an effect that "contained" allows
## Rules whose element is not in this build: they can be set and read, nothing reacts to them. `/rule` says so. None now.
const INACTIVE: Array[String] = []
const KEYS := {
	"fire": "level",            ## burning blocks, props and players, spreading
	"water": "level",           ## water cells flowing and draining
	"loose": "level",           ## sand, gravel, snow, charcoal falling
	"electric": "level",        ## live metal and water, supply and demand (sim/sim_electric.gd)
	"thrown_damage": "bool",    ## fast props hurt players
	"debris": "level",          ## blocks cut off from the ground fall as bodies (debris/): contained = only blasts, fire and other non-hand cuts, small pieces, few bodies
	"bhop": "bool",             ## hold jump while moving: each landing adds a little speed up to a cap (player/hop.gd); on in Sandbox, off in the round modes
	"writing": "bool",          ## books, menus, plaques and gravestones can be written on (props/prop_text.gd)
}
## "" holds the defaults of every mode; a mode id overrides single keys.
const DEFAULTS := {
	"": {"fire": "on", "water": "on", "loose": "on", "electric": "on", "thrown_damage": true, "debris": "contained", "writing": true, "bhop": false},
	"sandbox": {"bhop": true, "fire": "contained", "water": "contained", "electric": "contained", "thrown_damage": false, "debris": "contained"},
	"fortwars": {"debris": "on"},
	"millrace": {"fire": "contained", "water": "contained", "electric": "contained", "thrown_damage": false},
	"barricade": {"fire": "off", "debris": "off"},
	"racecircuit": {"fire": "off", "thrown_damage": false}, "racedownhill": {"fire": "off", "thrown_damage": false}, "racerelay": {"fire": "off", "thrown_damage": false},
	"laststand": {"debris": "off"}, "brawl": {"debris": "off"}, "gungame": {"debris": "off"}, "prophunt": {"debris": "off"},
	"heist": {"fire": "off", "debris": "off", "thrown_damage": false},
	"telephone": {"fire": "off", "water": "off", "thrown_damage": false, "debris": "off"},
	"timeloop": {"fire": "off", "water": "off", "thrown_damage": false, "debris": "off"},
	"traitor": {"debris": "off"}, "skystack": {"debris": "off"}, "slipstream": {"debris": "off"},
}

## The value as the rule's type (a level string or a bool), or null when it is not valid for this key.
static func normalise(key: String, value: Variant) -> Variant:
	match KEYS.get(key, ""):
		"level":
			var s := str(value).to_lower()
			return s if s in LEVELS else null
		"bool":
			if value is bool: return value
			var s := str(value).to_lower()
			if s in ["1", "true", "yes", "on"]: return true
			if s in ["0", "false", "no", "off"]: return false
	return null

## The built-in default of `key` in `mode_id`.
static func default_of(key: String, mode_id: String) -> Variant:
	if mode_id == "lastzone" and key == "debris" and V4Variants.active("lastzone"): return "off"   ## The Ground Leaves removes whole columns: no loose bodies from that
	var m: Dictionary = DEFAULTS.get(mode_id, {})
	return m[key] if m.has(key) else DEFAULTS[""][key]
