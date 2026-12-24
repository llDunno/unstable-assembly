extends Node
## The faults the Yard crew change answers, seen on a Yard without it (the same probes as tests/rf_yard_crew.gd, no crew class needed):
## no figures, a lamp counter that waits for a press, no traffic light.
##   ./gd run -- --host --map=yard --port=35702 --no-save --no-ui --beacon=false --test=res://tests/rf_yard_before.gd
func _ready() -> void:
	get_tree().create_timer(40.0).timeout.connect(func() -> void: print("[rf0] timeout"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	while Game.world == null or Game.world.players.local == null: await get_tree().process_frame
	await get_tree().create_timer(3.0).timeout
	var w: World = Game.world
	var crews := w.find_children("YardCrew", "", true, false).size()
	var avatars := w.find_children("*", "Avatar", true, false).size()
	var chips := []
	for pid: int in w.logic.gadgets:
		var g: Gadget = w.logic.gadgets[pid]
		if g.kind == "chip": chips.append(g)
	var t0 := chips.map(func(g: Gadget) -> String: return str(g.outs.get("Text", "")))
	await get_tree().create_timer(5.0).timeout
	var t1 := chips.map(func(g: Gadget) -> String: return str(g.outs.get("Text", "")))
	print("[rf0] crew nodes ", crews, ", avatars in the world ", avatars, ", chips ", chips.size(), ", Text before ", t0, " after 5 s ", t1)
	print("[rf0] ", "FAULTS PRESENT" if crews == 0 and chips.size() == 1 and t0 == t1 else "no fault seen")
	get_tree().quit(0)
