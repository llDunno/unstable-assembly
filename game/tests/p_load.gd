extends Node
## Loads every party mode and helper so that parse errors show up. ./gd run -- --no-save --test=res://tests/p_load.gd
func _ready() -> void:
	var bad := 0
	for id in ["koth", "gungame", "hideseek", "traitor"]:
		var m := Registry.new_mode(id)
		if m == null or m.title() == "": bad += 1
		print("[test] loaded ", id, " ", m.title() if m else "NULL")
		m.free()
	print("[test] ", "PASS" if bad == 0 else "FAIL", " load")
	get_tree().quit(bad)
