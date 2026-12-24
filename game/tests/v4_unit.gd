extends Node
## The variants of Turncoat, Last Stand, Barricade and Last Zone as host options and as vote offers (modes/v4_variants.gd). No world needed.
## ./gd run -- --no-ui --no-save --test=res://tests/v4_unit.gd
var fails := 0

func _check(ok: bool, what: String) -> void:
	print("[v4_unit] ", "ok   " if ok else "FAIL ", what)
	if not ok: fails += 1

func _ready() -> void:
	await get_tree().process_frame
	var keys := {"traitor": "turncoat_variant", "laststand": "laststand_variant", "barricade": "barricade_variant", "lastzone": "lastzone_variant"}
	for mode: String in keys:
		var o := ModeOptions.find(mode, keys[mode])
		_check(not o.is_empty() and o.kind == "choice" and o.values == [0, 1] and (o.names as Array).size() == 2 and str(o.help) != "", "%s has the host option %s with two names and a help text" % [mode, keys[mode]])
		_check(int(ModeOptions.value(o)) == 0, "%s: the normal rules are the default" % mode)
		_check(ModeOptions.clean(o, 1) == "1" and ModeOptions.clean(o, 7) == "" and ModeOptions.clean(o, "x") == "", "%s: the option takes 0 and 1 only" % mode)
	_check(ModeOptions.find("sandbox", "turncoat_variant").is_empty() and ModeOptions.find("koth", "barricade_variant").is_empty(), "no other mode shows a variant")
	_check(ModeOptions.find("barricade", "barricade_waves").size() > 0 and ModeOptions.find("lastzone", "lastzone_squad").size() > 0, "the old options are still there")
	_check("bunker" in Registry.maps_for("traitor") and "town" in Registry.maps_for("traitor"), "Turncoat can be played on the Bunker and on the Town")
	_check("flatgrass" in Registry.maps_for("barricade") and "bunker" in Registry.maps_for("laststand"), "Barricade can be played on the Flatgrass, Last Stand on the Bunker")
	_check(not V4Variants.active("lastzone", "wasteland"), "the variant is off until the host chooses it")
	_check(Rules.default_of("debris", "lastzone") == "contained", "Last Zone with the normal rules keeps the debris rule it always had (contained)")
	ModeOptions.set_value(ModeOptions.find("lastzone", "lastzone_variant"), 1)
	_check(Rules.default_of("debris", "lastzone") == "off" and Rules.default_of("debris", "brawl") == "off" and Rules.default_of("fire", "lastzone") == "on", "only the variant turns the debris of Last Zone off")
	_check(V4Variants.active("lastzone", "wasteland"), "chosen: it is on")
	ModeOptions.set_value(ModeOptions.find("traitor", "turncoat_variant"), 1)
	_check(V4Variants.active("traitor", "bunker") and not V4Variants.active("traitor", "town"), "Turncoat's variant needs the Bunker")
	ModeOptions.set_value(ModeOptions.find("barricade", "barricade_variant"), 1)
	_check(V4Variants.active("barricade", "flatgrass") and V4Variants.active("barricade", "town") and not V4Variants.active("barricade", "meadow"), "Rolling Fortress runs on the Flatgrass and the Town")
	ModeOptions.set_value(ModeOptions.find("laststand", "laststand_variant"), 1)
	_check(V4Variants.active("laststand", "bunker") and not V4Variants.active("laststand", "farmstead"), "Keep The Lights On needs the Bunker")
	_check(ModeOptions.snapshot("barricade").get("barricade_variant") == 1, "the mode state for the clients carries the choice")
	# the vote
	for k: String in keys.values(): Config.args[k] = "0"
	var opts: Array = [["wasteland", "lastzone", "Rematch: Last Zone on Wasteland"], ["bunker", "laststand", "Last Stand on Bunker"], ["town", "brawl", "Brawl on Town"]]
	var flipped := 0
	var always := Callable(func(_m: String) -> bool: return true)
	var same_size := true
	var tagged := true
	for i in 300:
		var out: Array = V4Variants.augment(opts.duplicate(true), "lastzone", always)
		if out.size() != opts.size(): same_size = false
		if out[0].slice(0, 3) != opts[0] or int(out[0][3].values()[0]) != 0: tagged = false
		for o: Array in out:
			if o[1] == "brawl" and o.size() != 3: tagged = false
			if o[1] != "brawl" and (o.size() != 4 or not (o[3] is Dictionary)): tagged = false
		for o: Array in out: if o.size() == 4 and int(o[3].values()[0]) == 1: flipped += 1
	_check(same_size and tagged, "the vote keeps its number of options; options of a mode with a variant carry the choice, the rematch stays the rematch")
	_check(flipped > 60 and flipped < 240, "in about half of the votes one option offers the variant (%d of 300)" % flipped)
	var o2: Array = V4Variants.augment([["bunker", "traitor", "Turncoat on Bunker"], ["bunker", "laststand", "x"], ["bunker", "laststand", "y"]], "traitor", always)
	var any_variant := false
	for i in 200:
		for o: Array in V4Variants.augment([["town", "traitor", "x"], ["bunker", "traitor", "y"], ["town", "traitor", "z"]], "traitor", always):
			if o.size() == 4 and int(o[3].values()[0]) == 1: any_variant = true; _check(o[0] == "bunker" and "The Base Turns On You" in str(o[2]), "the Turncoat variant is offered on the Bunker: %s" % o[2]); break
		if any_variant: break
	_check(any_variant and not o2.is_empty(), "a Turncoat vote can offer the variant")
	Config.args["lastzone_variant"] = "0"
	V4Variants.apply_vote(["wasteland", "lastzone", "x", {"lastzone_variant": 1}])
	_check(V4Variants.active("lastzone", "wasteland"), "a won vote writes the choice into the config")
	V4Variants.apply_vote(["wasteland", "lastzone", "x"])
	_check(V4Variants.active("lastzone", "wasteland"), "an option without a choice leaves the config alone")
	print("[v4_unit] ", "PASS" if fails == 0 else "FAIL")
	get_tree().quit(0 if fails == 0 else 1)
