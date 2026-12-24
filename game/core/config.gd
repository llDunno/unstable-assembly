extends Node
## Autoload "Config": command line, server.cfg and user settings.
## Command line options come after "--", e.g.  UnstableAssembly.exe -- --server --port=24565
signal setting_changed(key: String)
signal rule_changed(key: String)   ## a host rule changed through set_rule (the /rule command)

const DEFAULT_PORT := 24565
var args := {}
var settings := ConfigFile.new()
var server := ConfigFile.new()
var rule_scale := 1.0  ## multiplies round phase durations; tests use small values
var _rules_live := {}  ## rule key -> value set at run time, lasts until the process ends or reset_rule()

func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var s := a.trim_prefix("--")
		var i := s.find("=")
		if i < 0: args[s] = true
		else: args[s.substr(0, i)] = s.substr(i + 1)
	rule_scale = maxf(0.001, float(args.get("rule-scale", 1.0)))
	settings.load("user://settings.cfg")
	var path: String = args.get("config", "")
	if path.is_empty(): path = OS.get_executable_path().get_base_dir().path_join("server.cfg")
	if (is_dedicated() or args.has("relay")) and FileAccess.file_exists(path):
		if server.load(path) == OK: print("[config] loaded ", path)
		else: printerr("[config] could not parse ", path)

func is_dedicated() -> bool:
	return args.has("server") or (OS.has_feature("dedicated_server") and not args.has("connect"))

## Server value: command line wins, then server.cfg [server], then the default. Keys use underscores;
## the command line accepts dashes too.
func sv(key: String, default: Variant) -> Variant:
	var v = args.get(key, args.get(key.replace("_", "-"), server.get_value("server", key, default)))
	if v is String:
		match typeof(default):
			TYPE_INT: return int(v)
			TYPE_FLOAT: return float(v)
			TYPE_BOOL: return v.to_lower() in ["1", "true", "yes", "on"]
	return v

## Host rule `key` (see Rules) for the running mode, or for `mode_id`: live value, command line, server.cfg [rules],
## then the built-in default. Levels are "off" | "contained" | "on", `thrown_damage` is a bool.
func rule(key: String, mode_id := "") -> Variant:
	if not Rules.KEYS.has(key):
		push_error("Unknown rule " + key); return null
	if mode_id == "": mode_id = Game.mode_id
	if _rules_live.has(key): return _rules_live[key]
	var v: Variant = args.get("rule_" + key, args.get("rule-" + key))
	if v == null and server.has_section_key("rules", mode_id + "." + key): v = server.get_value("rules", mode_id + "." + key)
	if v == null and server.has_section_key("rules", key): v = server.get_value("rules", key)
	var n: Variant = Rules.normalise(key, v) if v != null else null
	return n if n != null else Rules.default_of(key, mode_id)

## Sets a host rule until the process ends. False when the key or value is not valid.
func set_rule(key: String, value: Variant) -> bool:
	var n: Variant = Rules.normalise(key, value)
	if n == null: return false
	_rules_live[key] = n
	rule_changed.emit(key)
	return true

## Drops the live value of a rule: the command line, server.cfg or the default applies again.
func reset_rule(key: String) -> void:
	if _rules_live.erase(key): rule_changed.emit(key)

## A value of the kind the caller expects. settings.cfg is a text file people edit: a value of another type (quality="loud",
## name=[1, 2]) is turned into the expected kind where that is plain (3 for a switch, "5" for a number) and is otherwise ignored,
## so no caller meets a type it cannot use.
func setting(key: String, default: Variant) -> Variant:
	var v: Variant = settings.get_value("user", key, default)
	var t := typeof(v)
	if t == typeof(default) or default == null: return v
	match typeof(default):
		TYPE_BOOL:
			if t == TYPE_INT or t == TYPE_FLOAT: return v != 0
			if t == TYPE_STRING: return default if not (v as String).to_lower() in ["true", "false", "1", "0"] else (v as String).to_lower() in ["true", "1"]
		TYPE_INT, TYPE_FLOAT:   # whole and fractional numbers are one kind here: a stored 0.25 stays 0.25 for a caller whose default is 1
			if t == TYPE_INT or t == TYPE_FLOAT: return v
			if t == TYPE_BOOL: return int(v)
			if t == TYPE_STRING and (v as String).is_valid_int(): return (v as String).to_int()
			if t == TYPE_STRING and (v as String).is_valid_float(): return (v as String).to_float()
		TYPE_STRING, TYPE_STRING_NAME:
			if t == TYPE_STRING or t == TYPE_STRING_NAME: return str(v)
			if t == TYPE_INT or t == TYPE_FLOAT: return str(v)
	return default

func set_setting(key: String, value: Variant) -> void:
	settings.set_value("user", key, value)
	if not args.has("no-save"): settings.save("user://settings.cfg")
	setting_changed.emit(key)
