extends Node
## Whole-game screenshot tour, run through ./gd shot:
##   ./gd shot 60 -- --host --port=25020 --no-save --map=<map> --mode=<mode> --test=res://tests/int_shot.gd --out=<prefix>
## Spawns a few things around the local player and saves shots/<prefix>_*.png next to game/.
var out := "int"
var dir := ""

func _ready() -> void:
	out = Config.args.get("out", "int")
	dir = Config.args.get("shots", ProjectSettings.globalize_path("res://").path_join("../shots"))   # --shots=<folder> for exported builds
	DirAccess.make_dir_recursive_absolute(dir)
	get_tree().create_timer(140.0).timeout.connect(func(): print("[int] FAIL timeout"); get_tree().quit(1))
	await _wait(4.0)
	var w := Game.world
	var pm := w.players
	if pm.local == null: print("[int] FAIL no local player"); get_tree().quit(1); return
	await _snap("spawn")
	var eye: Vector3 = pm.eye(Game.me())
	var fwd: Vector3 = pm.look(Game.me()); fwd.y = 0.0; fwd = fwd.normalized()
	var side := fwd.cross(Vector3.UP)
	var ids := ["proto_box_a", "dungeon_barrel_large", "furniture_couch", "proto_barrel_c", "kitchen_fridge_a", "proto_pallet_large"]
	for i in ids.size():
		w.props.spawn(ids[i], Transform3D(Basis(), eye + fwd * 6.0 + side * (i - 2.5) * 1.8 + Vector3.UP), 1)
	if Registry.has_prop("vehicle_truck_red"):
		w.props.spawn("vehicle_truck_red", Transform3D(Basis(Vector3.UP, 0.6), eye + fwd * 11.0 + side * 3.0 + Vector3.UP * 2.0), 1)
	await _wait(3.0)
	await _snap("props")
	for i in 9:
		Game.select(i)
		await _wait(0.15)
		if Game.hotbar[i] in ["tool:physgun", "weapon:blaster", "block:planks"]:
			await _wait(0.5); await _snap(Game.hotbar[i].replace(":", "_"))
	w.combat.explode(eye + fwd * 9.0, 3.5, 40.0, 1)
	await _wait(0.12)
	await _snap("explosion")
	print("[int] PASS")
	get_tree().quit(0)

func _wait(s: float) -> void: await get_tree().create_timer(s).timeout

func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("%s_%s.png" % [out, n]))
