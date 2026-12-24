extends Node
## Integration (V0): every variant and option of the six teams is reachable where the host looks (host dialog and pause menu draw ModeOptions.for_mode), valid,
## unique per mode, off by default, and its vote entry is applied by exactly one of the two vote helpers (V3's {key, value} and V4's {key: int}).
## ./gd run -- --no-ui --no-save --test=res://tests/v0_options.gd
var fails := 0

func _check(ok: bool, what: String) -> void:
	print("[v0_options] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

func _ready() -> void:
	await get_tree().process_frame
	var variant_keys := {}
	for mode: String in RoundVariants.TABLE: variant_keys[mode] = RoundVariants.TABLE[mode].key
	for mode: String in V4Variants.TABLE: variant_keys[mode] = V4Variants.TABLE[mode].key
	_check(variant_keys.size() == 11, "eleven named variants: seven of V3 and four of V4 (%d)" % variant_keys.size())
	for mode: String in Registry.MODES:
		var seen := {}
		for o: Dictionary in ModeOptions.for_mode(mode):
			_check(not seen.has(o.key), "%s: option %s is listed once" % [mode, o.key]); seen[o.key] = true
			if not (o.has("label") and o.has("kind") and o.has("default") and str(o.get("help", "")) != ""): _check(false, "%s: option %s has label, kind, default and help" % [mode, o.key])
	for mode: String in variant_keys:
		var o := ModeOptions.find(mode, variant_keys[mode])
		_check(not o.is_empty(), "%s: the variant is in the host dialog and the pause menu as %s" % [mode, variant_keys[mode]])
		_check(not o.is_empty() and not bool(ModeOptions.value(o)) and int(ModeOptions.value(o)) == 0 if o.get("kind", "") == "choice" else not bool(ModeOptions.value(o)), "%s: the normal rules are the default" % mode)
		_check(Registry.MODES.has(mode), "%s: the mode exists" % mode)
	# the other new options
	_check(not ModeOptions.find("sandbox", "impact_blocks").is_empty() and not ModeOptions.find("fortwars", "impact_blocks").is_empty(), "props break blocks: option in the sandbox and in Fort Wars")
	_check(not ModeOptions.find("sandbox", "overnight").is_empty() and not ModeOptions.find("millrace", "overnight").is_empty(), "overnight machines: option in the sandbox and in Millrace")
	for mode: String in ["timeloop", "telephone", "heist"]:
		_check(Registry.MODES.has(mode) and ModeOptions.for_mode(mode).size() > 0, "%s: the party mode has host options" % mode)
	# the vote: an option of V3 is not swallowed by V4's helper and the other way round
	Config.args.erase("fortwars_swap"); Config.args.erase("turncoat_variant")
	RoundVariants.apply_vote(["arena", "fortwars", "x", {"key": "fortwars_swap", "value": true}])
	V4Variants.apply_vote(["arena", "fortwars", "x", {"key": "fortwars_swap", "value": true}])
	_check(str(Config.args.get("fortwars_swap", "")) == "true" and not Config.args.has("key") and not Config.args.has("value"), "a V3 vote option sets its key and nothing else")
	V4Variants.apply_vote(["bunker", "traitor", "x", {"turncoat_variant": 1}])
	RoundVariants.apply_vote(["bunker", "traitor", "x", {"turncoat_variant": 1}])
	_check(str(Config.args.get("turncoat_variant", "")) == "1", "a V4 vote option sets its key")
	Config.args.erase("fortwars_swap"); Config.args.erase("turncoat_variant")
	print("[v0_options] ", "PASS" if fails == 0 else "FAIL", " ", fails, " failed")
	get_tree().quit(0 if fails == 0 else 1)
