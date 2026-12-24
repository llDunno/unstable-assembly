extends Node
## Integration check: loads every script of the project (all folders under res://, no addons) so that a parse error or a missing name shows up.
## ./gd run -- --no-ui --test=res://tests/pl3_load_all.gd   (also grep the output for "SCRIPT ERROR" / "Parse Error": the engine prints them while loading)
var bad := 0
var n := 0

func _walk(dir: String) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			n += 1
			var s: Resource = load(dir.path_join(f))
			if s == null or (s is GDScript and not (s as GDScript).can_instantiate() and not (s as GDScript).is_abstract()):
				bad += 1; print("[pl3load] cannot load ", dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if d.begins_with(".") or d == "addons": continue
		_walk(dir.path_join(d))

func _ready() -> void:
	_walk("res://")
	print("[pl3load] ", n, " scripts, ", "ALL OK" if bad == 0 else "%d BAD" % bad)
	get_tree().quit(1 if bad > 0 else 0)
