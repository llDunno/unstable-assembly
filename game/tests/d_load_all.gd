extends Node
## Loads every script of the front end so that parse errors show up. Prints PASS when all load.
func _ready() -> void:
	var bad := 0
	for dir in ["res://ui", "res://connect", "res://audio", "res://assets/theme"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd") and load(dir.path_join(f)) == null: bad += 1; print("[test] cannot load ", dir, "/", f)
	print("[test] ", "PASS" if bad == 0 else "FAIL", " scripts load")
	get_tree().quit(bad)
