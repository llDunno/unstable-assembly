extends Node
## Loads every Z script so parse errors show up. ./gd run -- --server --port=26300 --no-save --test=res://tests/z_load.gd
func _ready() -> void:
	var bad := 0
	for p in ["res://modes/barricade.gd", "res://modes/last_stand.gd", "res://modes/z_ui.gd", "res://modes/z_view.gd", "res://modes/z_ls_ui.gd", "res://modes/z_ls_view.gd", "res://modes/z_dev.gd", "res://maps/bunker.gd"]:
		var s: Variant = load(p)
		if s == null or not (s as GDScript).can_instantiate(): bad += 1; print("[test] FAIL ", p)
	print("[test] ", "PASS" if bad == 0 else "FAIL", " z_load")
	get_tree().quit(bad)
