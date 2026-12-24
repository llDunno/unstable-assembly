extends Node
## Prints the baked root-motion ground speed (m/s) of the clips of the packs' *_RM files: the authority for how fast a clip really walks.
## ./gd run -- --no-ui --no-save --test=res://../tools/characters/undead_rm.gd [--only=Walk,Zombie]
func _ready() -> void:
	var q := ProjectSettings.globalize_path("res://").trim_suffix("/")
	while not DirAccess.dir_exists_absolute(q + "/.tools/dl/quaternius"): q = q.get_base_dir()
	q += "/.tools/dl/quaternius"
	var only: PackedStringArray = str(Config.args.get("only", "")).split(",", false)
	for f: String in ["/x_universal-animation-library/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard_RM.glb",
			"/x_universal-animation-library-2/Universal Animation Library 2[Standard]/Unreal-Godot/UAL2_Standard_RM.glb"]:
		var doc := GLTFDocument.new(); var st := GLTFState.new()
		if doc.append_from_file(q + f, st) != OK: print("cannot load ", f); continue
		var sc := doc.generate_scene(st)
		var ap: AnimationPlayer = sc.find_children("*", "AnimationPlayer", true, false)[0]
		for n in ap.get_animation_list():
			if only.size() > 0:
				var ok := false
				for s in only: if String(n).contains(s): ok = true
				if not ok: continue
			var a := ap.get_animation(n)
			var line := "%-26s len %.2f" % [n, a.length]
			for t in a.get_track_count():
				var bn := String(a.track_get_path(t)).get_slice(":", 1)
				if a.track_get_type(t) == Animation.TYPE_POSITION_3D and (bn == "root"):
					var p0: Vector3 = a.position_track_interpolate(t, 0.0)
					var p1: Vector3 = a.position_track_interpolate(t, a.length)
					var d := p1 - p0
					line += "  root move (%.2f %.2f %.2f) = %.2f m/s horizontal" % [d.x, d.y, d.z, Vector2(d.x, d.z).length() / a.length]
			print(line)
		sc.free()
	get_tree().quit()
