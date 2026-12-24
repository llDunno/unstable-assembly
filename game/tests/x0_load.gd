extends Node
## Loads every script of the game (not the tests) so a parse error anywhere shows up. Prints PASS when all load.
##   ./gd run -- --no-ui --no-save --test=res://tests/x0_load.gd
func _ready() -> void:
	var bad := 0
	var n := 0
	for f in _scripts("res://"):
		n += 1
		if load(f) == null: bad += 1; print("[x0] cannot load ", f)
	print("[x0] %d scripts, %s" % [n, "PASS" if bad == 0 else "FAIL (%d)" % bad])
	get_tree().quit(bad)

func _scripts(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"): out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if d in [".godot", "addons", "tests", "tools_dev"]: continue
		out.append_array(_scripts(dir.path_join(d)))
	return out
