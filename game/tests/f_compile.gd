extends Node
## Loads every script under res://logic so that parse errors show up. Run: ./gd run -- --no-ui --test=res://tests/f_compile.gd
func _ready() -> void:
	var bad := 0
	for f in DirAccess.get_files_at("res://logic"):
		if not f.ends_with(".gd"): continue
		var s: Script = load("res://logic/" + f)
		if s == null or not s.can_instantiate() and not f.begins_with("bl_vm"):
			print("FAIL: cannot load ", f); bad += 1
	print("[f_compile] ", "ok" if bad == 0 else "%d bad" % bad)
	get_tree().quit(bad)
