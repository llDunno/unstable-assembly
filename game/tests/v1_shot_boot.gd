extends SceneTree
## Starts the Machine Zoo as a listen host without the main scene (the main scene stalls on the hidden desktop of this machine) and runs the picture script.
## ./gd shot 200 -s res://tests/v1_shot_boot.gd
func _init() -> void:
	await process_frame
	var g := root.get_node("Game")
	var err = g.host_game("machine_zoo", "sandbox", 33605)
	print("[v1s] hosted ", err)
	root.add_child(load("res://tests/v1_shot.gd").new())
