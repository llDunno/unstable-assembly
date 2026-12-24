extends Node
## Loads every trailer script so that compile errors print in seconds: tools/trailer_check.sh
func _ready() -> void:
	var bad := 0
	for dir: String in ["res://trailer/", "res://trailer/takes/"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd") and f != "check_scripts.gd":
				var s := ResourceLoader.load(dir + f, "", ResourceLoader.CACHE_MODE_IGNORE)
				if s == null or (s is GDScript and not (s as GDScript).can_instantiate() and f != "cam_path.gd"):
					print("[check] BAD ", dir + f); bad += 1
	print("[check] ", "all trailer scripts compile" if bad == 0 else "%d scripts do not compile" % bad)
	get_tree().quit(bad)
