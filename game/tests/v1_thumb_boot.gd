extends SceneTree
## Renders the two part thumbnails without the main scene: ./gd shot 60 -s res://tests/v1_thumb_boot.gd
func _init() -> void:
	await process_frame
	root.add_child(load("res://parts/gen_part_thumbs.gd").new())
