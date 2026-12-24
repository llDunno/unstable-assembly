extends Node
## V2: the impact rule inside round modes. Fort Wars breaks nothing by default (the host option or the twist "Wrecking props" lifts it to walls), and not while the teams are still building.
## ./gd run -- --host --map=arena --mode=fortwars --port=33638 --no-ui --no-save --rule-scale=0.2 --test=res://tests/v2_twist.gd
## ./gd run -- --host --map=arena --mode=brawl --port=33639 --no-ui --no-save --rule-scale=0.2 --test=res://tests/v2_twist.gd
const T := preload("res://tests/b_util.gd")

func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void: T.ok(false, "timeout"); T.finish(get_tree(), "v2_twist"))
	while Game.world == null or Game.players.is_empty(): await get_tree().process_frame
	await get_tree().create_timer(1.5).timeout
	var w: World = Game.world
	var mode := w.mode as RoundMode
	if mode.id == "fortwars":
		T.ok(w.impacts.level() == 0, "Fort Wars: nothing breaks by default (level %d)" % w.impacts.level())
		Config.args["impact_blocks"] = "2"
		T.ok(w.impacts.level() == 2, "the host option turns walls on (level %d)" % w.impacts.level())
		T.ok(w.impacts._quiet() == (mode.phase != GameMode.Phase.PLAY), "but only in the fight (phase %d, quiet %s)" % [mode.phase, str(w.impacts._quiet())])
		while mode.phase != GameMode.Phase.PLAY: await get_tree().create_timer(0.2).timeout
		T.ok(not w.impacts._quiet(), "the fight: props break walls")
		Config.args["impact_blocks"] = "0"
		T.ok(w.impacts.level() == 0, "a host can switch it off")
		Config.args["impact_blocks"] = "3"
		T.ok(w.impacts.level() == 3, "or up to everything")
	else:
		T.ok(w.impacts.level() == 0, "Brawl: nothing breaks by default")
		T.ok(mode.mx.add("wrecking"), "the twist is accepted")
		T.ok(w.impacts.level() == 2, "with the twist on, walls break (level %d)" % w.impacts.level())
		mode.mx.active.erase("wrecking")
		T.ok(w.impacts.level() == 0, "and not without it")
		var opt := ModeOptions.find("brawl", "impact_blocks")
		T.ok(not opt.is_empty() and int(opt.default) == 0, "the pause menu offers the option in Brawl")
		T.ok(ModeOptions.find("fortwars", "impact_blocks").default == 0, "Fort Wars shows 0 (off) as its default")
	T.finish(get_tree(), "v2_twist")
