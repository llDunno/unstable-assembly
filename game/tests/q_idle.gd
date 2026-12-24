extends Node
## A client that joins and stands still for a while. ./gd run -- --no-ui --no-save --connect=127.0.0.1:P --test=res://tests/q_idle.gd [--seconds=80]
func _ready() -> void:
	await get_tree().create_timer(float(Config.args.get("seconds", 80))).timeout
	get_tree().quit(0)
