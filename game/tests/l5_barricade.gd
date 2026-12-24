extends Node
## Barricade on a new map: the Beacon and the four gates are where the map says, and walkers can find a way from every gate to the Beacon.
## ./gd run -- --server --map=frostline --mode=barricade --port=31440 --no-save --test=res://tests/l5_barricade.gd
## (--out=<dir> writes <dir>/values.barricade_map.json for the polish gate: the gate runs it on Town, the first map offered for the mode)
func _ready() -> void:
	get_tree().create_timer(30.0).timeout.connect(func() -> void: print("[l5b] FAIL timeout"); get_tree().quit(1))
	_run.call_deferred()

func _run() -> void:
	while Game.world == null or Game.world.mode == null or not Game.world.mode.get("_layout_done"): await get_tree().create_timer(0.2).timeout
	var w := Game.world; var m: Object = w.mode
	var ok := true
	var paths := 0
	print("[l5b] map %s beacon %s gates %s" % [Game.map_id, m.beacon, m.gates])
	ok = ok and m.gates.size() == 4
	for g: Vector3 in m.gates:
		var path: bool = w.npcs.path_exists(g, m.beacon)
		print("[l5b] gate %s -> beacon: %s" % [g, "path" if path else "NO PATH"])
		ok = ok and path
		if path: paths += 1
	var out := str(Config.args.get("out", ""))
	if out != "":
		var f := FileAccess.open(out.path_join("values.barricade_map.json"), FileAccess.WRITE)
		var k := "barricade_map.%s." % Game.map_id
		if f: f.store_string(JSON.stringify({k + "gates": m.gates.size(), k + "paths": paths, k + "beacon_on_ground": 1 if absf(m.beacon.y - world_ground(w, m.beacon)) < 1.1 else 0}, " "))
	print("[l5b] ", "PASS" if ok else "FAIL"); get_tree().quit(0 if ok else 1)

## The Beacon stands on the ground of its map, not on a pillar or a roof (it once stood on the lamp in the middle of the Town plaza, where no walker can go).
func world_ground(w: World, p: Vector3) -> float:
	return float(w.map.surface_y(p.x, p.z))
