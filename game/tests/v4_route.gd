extends Node
## Routes of the fortress truck: a loop around the Flatgrass, a long straight on the Town, nothing on a map that is too cramped to pass.
## ./gd run -- --server --port=33701 --no-save --map=flatgrass|town --mode=sandbox --test=res://tests/v4_route.gd
func _ready() -> void: _run.call_deferred()

func _run() -> void:
	await get_tree().create_timer(1.0).timeout
	var w := Game.world
	var t := V4Truck.new(w)
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	var r := t.find_route(w, rng)
	var length := 0.0
	for i in r.size(): length += r[i].distance_to(r[(i + 1) % r.size()]) if t.loop or i < r.size() - 1 else 0.0
	print("[v4_route] ", Game.map_id, " route ", r, " loop ", t.loop, " length ", length)
	var ok := r.size() >= 2 and (length >= 250.0 if Game.map_id == "flatgrass" else length >= 40.0)
	print("[v4_route] ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)
