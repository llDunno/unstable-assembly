extends Node
## Team V5: the next-mode vote after a round of a mode that takes twists still offers the party modes (they take no twists themselves).
## ./gd run -- --host --map=arena --mode=brawl --port=33726 --no-ui --no-save --test=res://tests/v5_vote.gd
const T := preload("res://tests/b_util.gd")

func _ready() -> void:
	get_tree().create_timer(100.0).timeout.connect(func(): T.ok(false, "timeout"); T.finish(get_tree(), "v5_vote"))
	await get_tree().process_frame
	var m := Game.world.mode as RoundMode
	for i in 3:
		var p := PlayerInfo.new(); p.id = 41 + i; p.name = "Mate%d" % (i + 1); p.alias = "mate%d" % (i + 1); p.ready = true; p.alive = true; Game.players[p.id] = p; m.joined(p)
	T.ok(m.id == "brawl" and not Mutators.allowed("brawl").is_empty() and Mutators.allowed("timeloop").is_empty(), "brawl takes twists, Time Loop takes none")
	var seen := {}
	var twists_ok := true
	for i in 150:
		m._make_vote()
		for o: Array in m.vote_options: seen[o[1]] = true
		for id: String in m.mutator_options:
			if id == "": continue   # "No twist" fits every option
			for o: Array in m.vote_options: if not Mutators.allowed(o[1]).is_empty() and not Mutators.is_allowed(o[1], id): twists_ok = false
		if seen.has("timeloop") and seen.has("telephone") and i > 20: break
	T.ok(seen.has("timeloop") and seen.has("telephone") and not seen.has("heist"), "the vote after brawl offers the party modes of the second row, not Heist Night (%s)" % ", ".join(seen.keys()))
	T.ok(twists_ok, "every drawn twist fits every option that takes twists")
	T.ok(Mutators.take_for("heist").is_empty(), "a party mode takes no twist")
	T.finish(get_tree(), "v5_vote")
