extends Node
## H test: every script of the replay and clip code parses and loads.
func _ready() -> void:
	var bad := 0
	for dir in ["res://replay", "res://clips"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd"):
				var s: Script = load(dir + "/" + f)
				if s == null or not s.can_instantiate() and not s.is_abstract(): print("FAIL ", f); bad += 1
	print("[test] ", "PASS" if bad == 0 else "FAIL", " scripts load")
	get_tree().quit(0 if bad == 0 else 1)
