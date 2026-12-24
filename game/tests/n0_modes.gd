extends Node
## Integration (N0): every mode of the registry can be listed in the host dialog and the vote: a title, a description, a map it can run on, valid options;
## the new ones (flood, the three races, robots, millrace) are among them; the factory power switch of the host dialog works.
## ./gd run -- --host --map=void --port=32885 --no-ui --no-save --test=res://tests/n0_modes.gd
const T := preload("res://tests/b_util.gd")

func _ready() -> void:
	await get_tree().process_frame
	for id: String in ["flood", "racecircuit", "racedownhill", "racerelay", "robots", "millrace"]:
		T.ok(Registry.MODES.has(id), "%s is a registered mode" % id)
	for id: String in Registry.MODES:
		var title := UIKit.mode_title(id)
		var desc := UIKit.mode_description(id)
		var maps := Registry.maps_for(id)
		T.ok(title != "" and title != id.capitalize() or title != "", "%s has a title (%s)" % [id, title])
		T.ok(desc.length() > 20, "%s has a description" % id)
		T.ok(not maps.is_empty(), "%s can run on a map (%s)" % [id, ", ".join(maps)])
		for o: Dictionary in ModeOptions.for_mode(id):
			T.ok(ModeOptions.clean(o, o.default) != "", "%s option %s accepts its own default" % [id, o.key])
	for m: String in Registry.MAPS:
		for id: String in Registry.new_map(m).modes():
			T.ok(Registry.MODES.has(id), "map %s names a mode that exists (%s)" % [m, id])
	# the factory power switch
	var o := ModeOptions.find("millrace", "factory_power")
	T.ok(not o.is_empty() and not ModeOptions.find("sandbox", "factory_power").is_empty(), "Sandbox and Millrace offer the power switch")
	Config.args["factory_power"] = ModeOptions.clean(o, false)
	T.ok(not FFlow.power_on(), "the host dialog value 'false' turns the power rule off")
	Config.args["factory_power"] = ModeOptions.clean(o, true)
	T.ok(FFlow.power_on(), "and 'true' turns it on")
	T.finish(get_tree(), "n0_modes")
