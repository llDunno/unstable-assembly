extends Node
## Loads every Slipstream script, so a parse error shows up at once: ./gd run -- --no-ui --no-save --test=res://tests/s_load.gd
func _ready() -> void:
	var bad := 0
	for dir in ["res://modes/", "res://maps/", "res://player/"]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gd") or not (f.begins_with("s_") or f.begins_with("surf_") or f == "slipstream.gd" or f == "local_controller.gd" or f == "player_manager.gd"): continue
			var s = load(dir + f)
			if s == null or not s is GDScript or not (s as GDScript).can_instantiate() and not (s as GDScript).get_instance_base_type() == "":
				print("[test] FAIL load ", dir + f); bad += 1
	print("[test] ", "PASS s_load" if bad == 0 else "FAIL s_load")
	get_tree().quit(1 if bad else 0)
