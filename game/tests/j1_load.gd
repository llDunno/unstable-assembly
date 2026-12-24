extends Node
## Loads every script of the Forge, the wardrobe and the store so that parse errors show up. ./gd run -- --no-ui --no-save --test=res://tests/j1_load.gd
func _scan(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir): if f.ends_with(".gd"): out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir): _scan(dir.path_join(d), out)

func _ready() -> void:
	var files := []
	for d in ["res://forge", "res://wardrobe", "res://share", "res://tests"]: _scan(d, files)
	var bad := 0
	for f: String in files:
		if not f.begins_with("res://tests/") or f.get_file().begins_with("j1_"):
			if load(f) == null: bad += 1; print("[test] FAIL does not load: ", f)
	print("[test] ", "PASS" if bad == 0 else "FAIL", " j1_load: %d scripts, %d bad" % [files.size(), bad])
	get_tree().quit(1 if bad else 0)
